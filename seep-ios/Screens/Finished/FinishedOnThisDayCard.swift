import SwiftUI

/// "**1년 전 오늘** 이룬 싶 2025년 11월 9일" + 줄(이모지 · 제목 · 소감 · 사진) / 여러 개면 "**예전 오늘** 이룬 싶 n개" + 줄마다 "n년 전 · 소감 또는 날짜" (GH-131 R-2, R-3).
/// 연말 회고·배지 카드와 같은 gray1 카드, 강조는 seep-blue, 줄 사이 gray2-5 1pt 구분선
struct FinishedOnThisDayCard: View {
    let card: OnThisDayCard
    let thumbnail: (Wish) -> CGImage?
    let onTapWish: (String) -> Void
    let onNeedThumbnail: (String, Int) -> Void

    private static let thumbnailSide: CGFloat = 56

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            header
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(card.rows.enumerated()), id: \.element.id) { index, entry in
                if index > 0 {
                    Rectangle()
                        .fill(Color.gray2_5)
                        .frame(height: 1)
                }
                row(entry)
            }
        }
        .padding(.top, 14)
        .padding(.horizontal, 14)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.gray1, in: RoundedRectangle(cornerRadius: 12))
    }

    // MARK: Subviews

    private var header: Text {
        let full: String
        let highlight: String
        if card.isGrouped {
            full = Strings.Finished.OnThisDay.groupTitleFormat(card.totalCount)
            highlight = Strings.Finished.OnThisDay.groupHighlight
        } else {
            let yearsAgo = card.rows.first?.yearsAgo ?? 1
            full = Strings.Finished.OnThisDay.singleTitleFormat(yearsAgo)
            highlight = Strings.Finished.OnThisDay.singleHighlightFormat(yearsAgo)
        }
        var title = Self.highlighted(full, highlight: highlight)
        if !card.isGrouped, let finishDay = card.rows.first?.finishDay {
            title = title
                + Text(verbatim: "  ")
                + Text(verbatim: DisplayDate.yearMonthDay(finishDay)).font(.appleMedium(size: 12)).foregroundStyle(Color.gray4)
        }
        return title
    }

    /// 강조 부분만 seep-blue Bold. 번역에서 강조 부분을 못 찾으면 한 색으로 둔다
    private static func highlighted(_ full: String, highlight: String) -> Text {
        guard let range = full.range(of: highlight) else {
            return Text(verbatim: full).font(.appleSemiBold(size: 16)).foregroundStyle(Color.gray5)
        }
        return Text(verbatim: String(full[..<range.lowerBound])).font(.appleSemiBold(size: 16)).foregroundStyle(Color.gray5)
            + Text(verbatim: highlight).font(.appleBold(size: 16)).foregroundStyle(Color.seepBlue)
            + Text(verbatim: String(full[range.upperBound...])).font(.appleSemiBold(size: 16)).foregroundStyle(Color.gray5)
    }

    private func row(_ entry: OnThisDayEntry) -> some View {
        Button {
            onTapWish(entry.id)
        } label: {
            HStack(spacing: 12) {
                Text(verbatim: entry.wish.emoji)
                    .font(.system(size: 28))
                    .frame(width: 36)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: entry.wish.title)
                        .font(.appleSemiBold(size: 16))
                        .foregroundStyle(Color.gray5)
                        .lineLimit(2)
                    if let detail = detail(entry) {
                        Text(verbatim: detail)
                            .font(.appleRegular(size: 13))
                            .foregroundStyle(Color.gray4)
                            .lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !card.isGrouped, FinishedViewModel.thumbnailFileName(of: entry.wish) != nil {
                    thumbnailView(entry)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.gray3)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// 하나: 소감(없으면 없음). 여럿: "n년 전 · 소감 또는 이룬 날짜" (R-2, R-3)
    private func detail(_ entry: OnThisDayEntry) -> String? {
        let note = entry.wish.finishNote.trimmingCharacters(in: .whitespacesAndNewlines)
        let quotedNote = note.isEmpty ? nil : Strings.Finished.OnThisDay.noteFormat(note)
        guard card.isGrouped else { return quotedNote }
        return Strings.Finished.OnThisDay.rowDetailFormat(
            Strings.Finished.OnThisDay.yearsAgoFormat(entry.yearsAgo),
            quotedNote ?? DisplayDate.yearMonthDay(entry.finishDay)
        )
    }

    private func thumbnailView(_ entry: OnThisDayEntry) -> some View {
        Color.gray2
            .overlay {
                if let image = thumbnail(entry.wish) {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .scaledToFill()
                }
            }
            .frame(width: Self.thumbnailSide, height: Self.thumbnailSide)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .accessibilityHidden(true)
            .onAppear { onNeedThumbnail(entry.id, Int(Self.thumbnailSide * displayScale)) }
    }
}
