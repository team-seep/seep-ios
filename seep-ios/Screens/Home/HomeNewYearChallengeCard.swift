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
/// 다 채우면 "n개 다 적었어요!"가 된다 (R-3 ~ R-5). 본문(›)은 늘 챌린지 화면을 열어 다 채운 뒤에도 위시를 고칠 수 있다 (GH-178 R-10).
/// 아래 줄: 왼쪽 '공유하기'(완료일 때만, 완료·공유 화면) · 오른쪽 "오늘 하루 보지 않기"(그날만 숨김, GH-178 R-8, R-9)
struct HomeNewYearChallengeCardView: View {
    let card: HomeNewYearChallengeCard
    let onTap: () -> Void
    let onShare: () -> Void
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

            // 공유하기·오늘 하루 보지 않기를 한 줄(세로 가운데)에. 긴 언어로 한 줄에 안 들어가면 두 줄로 내려 겹치지 않게 한다 (GH-178 R-9)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 8) {
                    if card.isCompleted { shareButton }
                    Spacer(minLength: 0)
                    hideTodayButton
                }
                VStack(alignment: .leading, spacing: 0) {
                    if card.isCompleted { shareButton }
                    HStack(spacing: 0) {
                        Spacer(minLength: 0)
                        hideTodayButton
                    }
                }
            }
            .padding(.leading, 16)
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

    private var shareButton: some View {
        Button(action: onShare) {
            Text(Strings.Challenge.Newyear.Card.share)
                .font(.appleBold(size: 13))
                .foregroundStyle(Color.onAccent)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 14)
                .frame(height: 28)
                .background(Color.seepBlue, in: Capsule())
                // 알약은 28pt 이지만 누르는 영역은 44pt
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var hideTodayButton: some View {
        Button(action: onClose) {
            Text(Strings.Challenge.Newyear.Card.hideToday)
                .font(.appleMedium(size: 12))
                .foregroundStyle(Color.gray4)
                .underline()
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 16)
                .frame(minHeight: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
