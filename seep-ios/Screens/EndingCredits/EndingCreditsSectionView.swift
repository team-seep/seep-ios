import SwiftUI

/// 크레딧을 그리는 치수. 화면과 영상이 같은 뷰를 쓰고 보이는 높이만 다르다 (GH-212)
struct EndingCreditsLayout: Equatable {
    /// 첫 장면에서 제목이 놓일 자리와 마지막 장면의 높이를 정한다
    let viewportHeight: CGFloat
    /// 마지막 장면 아래에 버튼이 얹히는 높이. 영상에는 버튼이 없어 0
    var endingBottomInset: CGFloat = 0
}

/// 크레딧 한 덩어리: 작은 제목(Medium 13 `gray4`) + 줄들(SemiBold 16 `gray5`), 가운데 정렬.
/// 부르는 쪽이 다크 색으로 고정한다 (R-9)
struct EndingCreditsSectionView: View {
    let section: EndingCredits.Section
    let photo: CGImage?
    let layout: EndingCreditsLayout

    private static let sectionSpacing: CGFloat = 72
    private static let titleTopRatio: CGFloat = 0.3

    var body: some View {
        content
            .multilineTextAlignment(.center)
            .padding(.horizontal, 32)
            .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var content: some View {
        switch section {
        case .title(let emoji, let title):
            VStack(spacing: 16) {
                if !emoji.isEmpty {
                    Text(verbatim: emoji)
                        .font(.system(size: 44))
                        .accessibilityHidden(true)
                }
                Text(verbatim: title)
                    .font(.appleBold(size: 26))
                    .foregroundStyle(Color.gray5)
                    .accessibilityAddTraits(.isHeader)
            }
            .padding(.top, layout.viewportHeight * Self.titleTopRatio)
            .padding(.bottom, Self.sectionSpacing)
        case .lead:
            credit(Strings.EndingCredits.lead, lines: [Strings.EndingCredits.leadMe])
        case .companions(let names):
            credit(Strings.EndingCredits.companions, lines: names)
        case .steps(let steps, let moreCount):
            credit(Strings.EndingCredits.steps, lines: steps + (moreCount > 0 ? [Strings.EndingCredits.stepsMoreFormat(moreCount)] : []))
        case .period(let dates, let length):
            credit(Strings.EndingCredits.period, lines: [dates, length])
        case .journals(let journals):
            credit(Strings.EndingCredits.journals, lines: journals.map(Strings.EndingCredits.quoteFormat))
        case .savings(let amount):
            credit(Strings.EndingCredits.savings, lines: [amount])
        case .ending(let hasPhoto, let note):
            ending(hasPhoto: hasPhoto, note: note)
        }
    }

    private func credit(_ title: String, lines: [String]) -> some View {
        VStack(spacing: 12) {
            Text(verbatim: title)
                .font(.appleMedium(size: 13))
                .foregroundStyle(Color.gray4)
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(verbatim: line)
                    .font(.appleSemiBold(size: 16))
                    .lineSpacing(4)
                    .foregroundStyle(Color.gray5)
            }
        }
        .accessibilityElement(children: .combine)
        .padding(.bottom, Self.sectionSpacing)
    }

    private func ending(hasPhoto: Bool, note: String?) -> some View {
        VStack(spacing: 28) {
            if hasPhoto {
                Color.gray2
                    .frame(width: 160, height: 200)
                    .overlay {
                        if let photo {
                            Image(decorative: photo, scale: 1)
                                .resizable()
                                .scaledToFill()
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)
            }
            if let note {
                Text(verbatim: Strings.EndingCredits.quoteFormat(note))
                    .font(.appleMedium(size: 16))
                    .lineSpacing(4)
                    .foregroundStyle(Color.gray5)
            }
            Text(Strings.EndingCredits.finished)
                .font(.appleExtraBold(size: 26))
                .foregroundStyle(Color.gray5)
            Assets.Icons.icLogoWhite.swiftUIImage
                .resizable()
                .scaledToFit()
                .frame(height: 24)
                .accessibilityHidden(true)
        }
        .padding(.bottom, layout.endingBottomInset)
        .frame(minHeight: layout.viewportHeight)
    }
}

/// 위아래 끝에서 글이 바탕으로 스며들게 하는 그림자. 화면과 영상에 똑같이 얹는다
struct EndingCreditsFade: View {
    static let heightRatio: CGFloat = 0.12

    let height: CGFloat
    let edge: VerticalEdge

    var body: some View {
        LinearGradient(
            colors: [Color.gray1, Color.gray1.opacity(0)],
            startPoint: edge == .top ? .top : .bottom,
            endPoint: edge == .top ? .bottom : .top
        )
        .frame(height: height * Self.heightRatio)
    }
}
