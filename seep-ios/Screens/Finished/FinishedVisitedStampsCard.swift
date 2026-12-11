import SwiftUI

/// 이룬 싶 탭 '다녀온 곳' 카드 (GH-170 R-3): "다녀온 곳 **n곳** · n개 지역 ›" + 최근 도장 최대 4개(점선 원 + 장소 이름)
struct FinishedVisitedStampsCard: View {
    private static let stampDiameter: CGFloat = 52

    let summary: VisitedStampsSummary
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    titleText
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.gray4)
                }
                HStack(alignment: .top, spacing: 8) {
                    ForEach(summary.recentStamps) { stamp in
                        VStack(spacing: 8) {
                            StampCircle(emoji: stamp.emoji, diameter: Self.stampDiameter, tiltDegrees: stamp.tiltDegrees)
                            Text(verbatim: stamp.placeName)
                                .font(.appleMedium(size: 12))
                                .foregroundStyle(Color.gray4)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    // 4개보다 적으면 왼쪽부터 같은 폭으로 채운다
                    ForEach(summary.recentStamps.count..<VisitedStampsSummary.recentLimit, id: \.self) { _ in
                        Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.gray1, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityAddTraits(.isButton)
    }

    private var title: String {
        Strings.Finished.VisitedCard.titleFormat(summary.count, summary.regionCount)
    }

    /// 도장 수만 seep-blue
    private var titleText: Text {
        let full = title
        let highlight = Strings.Finished.VisitedCard.countHighlightFormat(summary.count)
        let normal: (String) -> Text = { Text(verbatim: $0).font(.appleSemiBold(size: 16)).foregroundStyle(Color.gray5) }
        guard let range = full.range(of: highlight) else { return normal(full) }
        let tail = String(full[range.upperBound...])
        return normal(String(full[..<range.lowerBound]))
            + Text(verbatim: String(full[range])).font(.appleBold(size: 16)).foregroundStyle(Color.seepBlue)
            + Text(verbatim: tail).font(.appleMedium(size: 16)).foregroundStyle(Color.gray4)
    }
}
