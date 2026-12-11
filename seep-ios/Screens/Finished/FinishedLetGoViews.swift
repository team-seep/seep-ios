import SwiftUI

/// [이룬 싶 n | 보내준 싶 n] 전환 (GH-132 R-6). 작성 화면 카테고리 선택과 같은 `category-track` 트랙 위 `seep-blue` 알약
struct FinishedListSwitch: View {
    let finishedCount: Int
    let letGoCount: Int
    let selected: FinishedList
    let onSelect: (FinishedList) -> Void

    var body: some View {
        HStack(spacing: 4) {
            segment(.finished, title: Strings.Finished.Switch.finishedFormat(finishedCount))
            segment(.letGo, title: Strings.Finished.Switch.letGoFormat(letGoCount))
        }
        .padding(.horizontal, 9)
        .frame(height: 48)
        .background(Color.categoryTrack, in: Capsule())
        .animation(.easeInOut(duration: 0.2), value: selected)
        .sensoryFeedback(.impact(weight: .light), trigger: selected)
    }

    private func segment(_ list: FinishedList, title: String) -> some View {
        let isSelected = selected == list
        return Button {
            onSelect(list)
        } label: {
            Text(verbatim: title)
                .font(isSelected ? .appleExtraBold(size: 14) : .appleMedium(size: 14))
                .foregroundStyle(isSelected ? Color.onAccent : Color.categoryTextOff)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .frame(height: 30)
                .background {
                    if isSelected {
                        Capsule()
                            .fill(Color.seepBlue)
                            .shadow(color: .black.opacity(0.15), radius: 1.5, y: 2)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// 보내준 싶 목록: 보낸 달 제목 + 줄 카드. 줄을 누르면 상세, 길게 누르면 다시 꺼내기 · 완전히 지우기 (GH-132 R-6, R-7)
struct FinishedLetGoList: View {
    let sections: [LetGoSection]
    /// 아이패드 상세 열에 떠 있는 위시 (GH-99)
    let selectedId: String?
    let onTap: (String) -> Void
    let onRestore: (String) -> Void
    let onDelete: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(sections) { section in
                Text(verbatim: section.title)
                    .font(.appleMedium(size: 14))
                    .foregroundStyle(Color.gray4)
                    .padding(.top, 4)
                    .padding(.leading, 2)
                    .accessibilityAddTraits(.isHeader)
                ForEach(section.rows) { row in
                    Button {
                        onTap(row.id)
                    } label: {
                        LetGoRow(model: row)
                            .padSelectionBorder(isSelected: selectedId == row.id)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button {
                            onRestore(row.id)
                        } label: {
                            Label {
                                Text(Strings.LetGo.Menu.restore)
                            } icon: {
                                Image(systemName: "arrow.uturn.backward")
                            }
                        }
                        Button(role: .destructive) {
                            onDelete(row.id)
                        } label: {
                            Label {
                                Text(Strings.LetGo.Menu.deleteForever)
                            } icon: {
                                Image(systemName: "trash")
                            }
                        }
                    }
                }
            }
        }
    }
}

/// 보내준 싶 한 줄: 흐린 이모지(0.5) · `gray4` 제목 SemiBold 16 · "{일}일 보냄 · {칩}" Regular 14 `gray4` · “한 줄” Regular 14 `gray5`
private struct LetGoRow: View {
    let model: LetGoRowModel

    var body: some View {
        HStack(spacing: 12) {
            Text(verbatim: model.emoji)
                .font(.system(size: 30))
                .frame(width: 40)
                .opacity(0.5)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: model.title)
                    .font(.appleSemiBold(size: 16))
                    .foregroundStyle(Color.gray4)
                    .lineLimit(1)
                Text(verbatim: model.subtitle)
                    .font(.appleRegular(size: 14))
                    .foregroundStyle(Color.gray4)
                    .lineLimit(1)
                if let note = model.note {
                    Text(verbatim: note)
                        .font(.appleRegular(size: 14))
                        .foregroundStyle(Color.gray5)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .frame(minHeight: 70)
        .background(Color.gray1, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }
}
