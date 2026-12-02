import SwiftUI

/// 새해 챌린지 완료·공유 화면 (GH-166 R-11, R-12). 챌린지 화면·홈 카드에서 `.seepFullScreenCover`로 열린다.
/// "위시 고치기"는 연 쪽이 받아 이 화면을 닫고 챌린지 화면을 보인다 (GH-178 R-10)
struct NewYearChallengeCompleteScreen: View {
    @State private var viewModel: NewYearChallengeCompleteViewModel
    private let onEditWishes: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var cardWidth: CGFloat = 0
    @State private var shareImage: Image?

    private let horizontalInset: CGFloat = 20

    init(challenge: NewYearChallenge, onEditWishes: @escaping () -> Void) {
        self.onEditWishes = onEditWishes
        _viewModel = State(initialValue: NewYearChallengeCompleteViewModel(config: .init(challenge: challenge)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Spacer()
                Button {
                    viewModel.send(.tapClose)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(Color.gray5)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(Strings.Challenge.Newyear.Complete.close))
            }
            .padding(.horizontal, 8)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    NewYearChallengeHeadline.text(
                        full: Strings.Challenge.Newyear.Complete.headlineFormat(String(viewModel.state.year), viewModel.state.goal),
                        bold: Strings.Challenge.Newyear.Complete.headlineBoldFormat(viewModel.state.goal),
                        highlight: Strings.Challenge.Newyear.headlineHighlightFormat(viewModel.state.goal),
                        highlightColor: .tennisGreen
                    )
                    .lineSpacing(9)
                    .foregroundStyle(Color.gray5)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)

                    NewYearChallengeShareCard(year: viewModel.state.year, goal: viewModel.state.goal, items: viewModel.state.wishes)
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { cardWidth = $0 }
                        .padding(.top, 28)
                }
                .padding(.horizontal, horizontalInset)
                .padding(.top, 8)
                .padding(.bottom, 24)
                .frame(maxWidth: SeepLayout.maxContentWidth, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)

            VStack(spacing: 8) {
                shareButton
                Button {
                    viewModel.send(.tapEditWishes)
                } label: {
                    Text(Strings.Challenge.Newyear.Complete.editWishes)
                        .font(.appleBold(size: 16))
                        .foregroundStyle(Color.gray5)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(Color.gray1, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                Button {
                    viewModel.send(.tapClose)
                } label: {
                    Text(Strings.Challenge.Newyear.Complete.later)
                        .font(.appleMedium(size: 14))
                        .foregroundStyle(Color.gray4)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, horizontalInset)
            .padding(.bottom, 12)
            .frame(maxWidth: SeepLayout.maxContentWidth)
            .frame(maxWidth: .infinity)
        }
        .background(Color.gray2.ignoresSafeArea())
        .trackScreen(viewModel.screenName)
        .onAppear { viewModel.send(.onAppear) }
        .onChange(of: viewModel.state.wishes) { _, _ in renderShareImage() }
        .onChange(of: cardWidth) { _, _ in renderShareImage() }
        .onChange(of: viewModel.route) { _, route in handle(route) }
    }

    @ViewBuilder
    private var shareButton: some View {
        let label = Text(Strings.Challenge.Newyear.Complete.share)
            .font(.appleExtraBold(size: 17))
            .foregroundStyle(Color.onAccent)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(Color.tennisGreen, in: Capsule())
        if let shareImage {
            ShareLink(
                item: shareImage,
                preview: SharePreview(Strings.Challenge.Newyear.Complete.share, image: shareImage)
            ) {
                label
            }
            .buttonStyle(.plain)
            .simultaneousGesture(TapGesture().onEnded { viewModel.send(.didTapShare) })
        } else {
            label.opacity(0.6)
        }
    }

    /// 카드를 그린 이미지를 미리 만들어 둔다. `ShareLink`는 누르는 순간 항목이 있어야 한다
    private func renderShareImage() {
        guard !viewModel.state.wishes.isEmpty, cardWidth > 0 else { return }
        shareImage = NewYearChallengeShareImageRenderer.render(
            year: viewModel.state.year,
            goal: viewModel.state.goal,
            items: viewModel.state.wishes,
            cardWidth: cardWidth
        )
    }

    private func handle(_ route: NewYearChallengeCompleteViewModel.Route?) {
        guard let route else { return }
        switch route {
        case .dismiss:
            dismiss()
        case .editWishes:
            onEditWishes()
        }
        viewModel.send(.routeHandled)
    }
}
