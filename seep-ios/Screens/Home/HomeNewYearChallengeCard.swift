import SwiftUI

/// 홈 새해 챌린지 카드에 그릴 값 (GH-166 R-3, R-5)
struct HomeNewYearChallengeCard: Equatable {
    let challenge: NewYearChallenge
    let endDate: Date?
    /// 진행 표시(목표에서 멈춤)
    let displayCount: Int
    let isCompleted: Bool

    var goal: Int { challenge.goal }
}

/// 홈 새해 챌린지 카드 (디자인 C안 calm). 라운드 12는 회고 배너와 같고 바탕 새벽빛 그라데이션만 이벤트 전용이다.
/// 다 채우면 "n개 다 적었어요!" + 공유하기 알약이 되고, 누르면 완료·공유 화면을 연다 (R-3 ~ R-5).
/// 닫기는 X 대신 오른쪽 아래 "오늘 하루 보지 않기" 글자 버튼이다 — 기간 내내가 아니라 그날만 숨긴다 (GH-178 R-8)
struct HomeNewYearChallengeCardView: View {
    let card: HomeNewYearChallengeCard
    let onTap: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Button(action: onTap) {
                HStack(spacing: 4) {
                    VStack(alignment: .leading, spacing: 6) {
                        if let endDate = card.endDate {
                            Text(verbatim: Strings.Challenge.Newyear.Card.captionFormat(DisplayDate.monthDay(endDate)))
                                .font(.appleMedium(size: 12))
                                .foregroundStyle(Assets.Images.newyearCaption.swiftUIColor)
                                // 영어처럼 긴 언어는 날짜가 잘리지 않게 두 줄까지 (TC-18)
                                .lineLimit(2)
                                .minimumScaleFactor(0.9)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if card.isCompleted {
                            Text(verbatim: Strings.Challenge.Newyear.Card.completedFormat(card.goal))
                                .font(.appleBold(size: 16))
                                .foregroundStyle(Color.gray5)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            Text(Strings.Challenge.Newyear.Card.share)
                                .font(.appleBold(size: 13))
                                .foregroundStyle(Color.onAccent)
                                .padding(.horizontal, 14)
                                .frame(height: 28)
                                .background(Color.seepBlue, in: Capsule())
                                .padding(.top, 2)
                        } else {
                            titleText
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            NewYearChallengeProgressBar(filled: card.displayCount, total: card.goal, color: .seepBlue)
                                .frame(maxWidth: 160)
                                .padding(.top, 4)
                        }
                    }
                    Spacer(minLength: 4)
                    Assets.Images.imgNewyearChallengeBanner.swiftUIImage
                        .resizable()
                        .scaledToFit()
                        .frame(width: 92, height: 72)
                        .accessibilityHidden(true)
                    Assets.Icons.icRightArrow.swiftUIImage
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 20, height: 20)
                        .foregroundStyle(Color.gray5)
                }
                .padding(.leading, 16)
                .padding(.trailing, 8)
                .padding(.top, 14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HStack(spacing: 0) {
                Spacer(minLength: 0)
                Button(action: onClose) {
                    Text(Strings.Challenge.Newyear.Card.hideToday)
                        .font(.appleMedium(size: 12))
                        .foregroundStyle(Color.gray4)
                        .underline()
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 40)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .background(
            LinearGradient(
                colors: [
                    Assets.Images.newyearDawnTop.swiftUIColor,
                    Assets.Images.newyearDawnMiddle.swiftUIColor,
                    Assets.Images.newyearDawnBottom.swiftUIColor
                ],
                startPoint: .top,
                endPoint: .bottom
            ),
            in: RoundedRectangle(cornerRadius: 12)
        )
        // 이벤트 전용 밝은 새벽빛 바탕이라 다크 모드에서도 라이트 토큰으로 그려 대비를 지킨다
        .environment(\.colorScheme, .light)
    }

    private var titleText: Text {
        var attributed = AttributedString(Strings.Challenge.Newyear.Card.titleFormat(card.displayCount, card.goal))
        attributed.font = .appleSemiBold(size: 16)
        attributed.foregroundColor = .gray5
        if let range = attributed.range(of: Strings.Challenge.Newyear.Card.countFormat(card.displayCount, card.goal), options: .backwards) {
            attributed[range].font = .appleExtraBold(size: 16)
            attributed[range].foregroundColor = .seepBlue
        }
        return Text(attributed)
    }
}
