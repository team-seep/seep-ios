import SwiftUI

/// 이룬 싶 상세의 "둘의 한마디" (GH-223 R-5, 디자인 ②·③).
/// 내 칸 = `gray2`, 잠긴 상대 칸 = `gray3` 점선, 열린 상대 칸 = `category-track`
struct DetailNoteSection: View {
    let note: DetailTogetherViewModel.NoteSection
    let partnerName: String
    let onLeave: () -> Void
    let onWithdraw: () -> Void

    var body: some View {
        DocumentSection(title: Strings.Together.Note.title) {
            VStack(alignment: .leading, spacing: 8) {
                switch note {
                case .empty:
                    footer(Strings.Together.Note.empty, action: Strings.Together.Note.leave, onTap: onLeave)
                case .partnerOnly:
                    lockedCell(Strings.Together.Note.lockedLeftFormat(name))
                    footer(Strings.Together.Note.leaveToOpen, action: Strings.Together.Note.leave, onTap: onLeave)
                case .mineOnly(let mine):
                    cell(label: Strings.Together.Detail.checkedByMe, text: mine, background: .gray2)
                    lockedCell(Strings.Together.Note.lockedWaitingFormat(name))
                    footer(Strings.Together.Note.notVisibleFormat(name), action: Strings.Together.Note.withdraw, onTap: onWithdraw)
                case .opening(let mine):
                    cell(label: Strings.Together.Detail.checkedByMe, text: mine, background: .gray2)
                    lockedCell(Strings.Together.Note.lockedOfflineFormat(name))
                    footer(nil, action: Strings.Together.Note.withdraw, onTap: onWithdraw)
                case .opened(let mine, let partner):
                    cell(label: Strings.Together.Detail.checkedByMe, text: mine, background: .gray2)
                    cell(label: name, text: partner, background: .categoryTrack)
                }
            }
        }
    }

    private var name: String { TogetherName.display(partnerName) }

    private func cell(label: String, text: String, background: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: label)
                .font(.appleMedium(size: 12))
                .foregroundStyle(Color.gray4)
            Text(verbatim: text)
                .font(.appleRegular(size: 16))
                .foregroundStyle(Color.gray5)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(background, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }

    private func lockedCell(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: name)
                .font(.appleMedium(size: 12))
                .foregroundStyle(Color.gray4)
            HStack(spacing: 8) {
                Text(verbatim: "🔒")
                    .font(.system(size: 14))
                    .accessibilityHidden(true)
                Text(verbatim: text)
                    .font(.appleMedium(size: 14))
                    .foregroundStyle(Color.gray4)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(Color.gray3, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
        }
        .accessibilityElement(children: .combine)
    }

    private func footer(_ text: String?, action: String, onTap: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            if let text {
                Text(verbatim: text)
                    .font(.appleMedium(size: 13))
                    .foregroundStyle(Color.gray4)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            TextActionButton(title: action, font: .appleBold(size: 14), action: onTap)
                .fixedSize()
        }
    }
}
