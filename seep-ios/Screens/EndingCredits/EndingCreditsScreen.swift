import SwiftUI

/// 이룬 싶 엔딩 크레딧 (GH-212 R-6~R-9). 이룬 싶 상세·홈 토스트에서 `.seepFullScreenCover`로 열린다.
/// 화면 모드와 상관없이 다크 색이고, "동작 줄이기"·VoiceOver 에서는 직접 스크롤하는 글로 보인다
struct EndingCreditsScreen: View {
    @State private var viewModel: EndingCreditsViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverOn
    @State private var videoSheet: EndingCreditsVideoViewModel?

    init(wish: Wish) {
        _viewModel = State(initialValue: EndingCreditsViewModel(config: .init(wish: wish)))
    }

    var body: some View {
        credits
            .overlay(alignment: .topTrailing) { closeButton }
            // 다크 고정은 크레딧에만. 위에 뜨는 시트는 사용자가 고른 화면 모드를 따른다 (R-9)
            .environment(\.colorScheme, .dark)
            // 라이트 모드의 검은 상태 바 글자가 어두운 바탕에 묻히고, 영화처럼 보이게 숨긴다
            .statusBarHidden()
            .trackScreen(viewModel.screenName)
            .onAppear { viewModel.send(.onAppear) }
            .onChange(of: scenePhase) { _, phase in
                viewModel.send(.sceneActiveChanged(isActive: phase == .active))
            }
            .onChange(of: isReading, initial: true) { _, isReading in
                viewModel.send(.readingModeChanged(isReading: isReading))
            }
            .onChange(of: viewModel.route) { _, route in handle(route) }
            .seepSheet(item: $videoSheet, onDismiss: { viewModel.send(.videoSheetDismissed) }) { videoViewModel in
                EndingCreditsVideoSheet(viewModel: videoViewModel)
            }
    }

    /// 스스로 움직이지 않고 직접 스크롤해 읽는 모드 (R-8)
    private var isReading: Bool { reduceMotion || isVoiceOverOn }

    @ViewBuilder
    private var credits: some View {
        if isReading {
            EndingCreditsReadingView(viewModel: viewModel)
        } else {
            EndingCreditsPlayingView(viewModel: viewModel)
        }
    }

    private var closeButton: some View {
        Button {
            viewModel.send(.tapClose)
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Color.gray4)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(Strings.EndingCredits.close))
        .padding(.top, 4)
        .padding(.trailing, 12)
    }

    private func handle(_ route: EndingCreditsViewModel.Route?) {
        guard let route else { return }
        switch route {
        case .videoSheet(let videoViewModel):
            videoSheet = videoViewModel
        case .dismiss:
            dismiss()
        }
        viewModel.send(.routeHandled)
    }
}

/// 아래에서 위로 스스로 올라가는 크레딧 (R-6, R-7)
private struct EndingCreditsPlayingView: View {
    let viewModel: EndingCreditsViewModel
    @GestureState private var isPressing = false

    /// 마지막 장면의 글이 버튼에 가리지 않게 비우는 높이
    private static let endingBottomInset: CGFloat = 110

    var body: some View {
        GeometryReader { proxy in
            let layout = EndingCreditsLayout(viewportHeight: proxy.size.height, endingBottomInset: Self.endingBottomInset)
            TimelineView(.animation(paused: !viewModel.state.playback.isPlaying)) { context in
                EndingCreditsColumn(state: viewModel.state, layout: layout)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                        viewModel.send(.layoutMeasured(distance: height - proxy.size.height))
                    }
                    .offset(y: -offset(at: context.date))
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
            .clipped()
            .overlay(alignment: .top) { EndingCreditsFade(height: proxy.size.height, edge: .top) }
            .overlay(alignment: .bottom) { EndingCreditsFade(height: proxy.size.height, edge: .bottom) }
        }
        .background(Color.gray1)
        .ignoresSafeArea()
        .contentShape(Rectangle())
        // 손가락을 떼거나 시스템이 제스처를 끊어도 @GestureState 는 꼭 false 로 돌아온다
        .gesture(DragGesture(minimumDistance: 0).updating($isPressing) { _, isPressing, _ in isPressing = true })
        .onChange(of: isPressing) { _, isPressing in
            viewModel.send(.pressChanged(isPressing: isPressing))
        }
        .overlay(alignment: .bottom) {
            if viewModel.state.isAtEnd {
                EndingCreditsButtons(viewModel: viewModel, showsReplay: true)
                    .padding(.bottom, 16)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.4), value: viewModel.state.isAtEnd)
        .task(id: viewModel.state.playback) { await waitForEnd() }
    }

    private func offset(at date: Date) -> Double {
        let state = viewModel.state
        return state.timeline?.offset(at: state.playback.elapsed(at: date)) ?? 0
    }

    /// 재생 상태가 바뀔 때마다 남은 시간을 다시 재서 마지막 장면에 닿을 때 알린다
    private func waitForEnd() async {
        while !Task.isCancelled, viewModel.state.playback.isPlaying, !viewModel.state.isAtEnd, let timeline = viewModel.state.timeline {
            let remaining = timeline.scrollDuration - viewModel.state.playback.elapsed(at: Date())
            try? await Task.sleep(for: .seconds(max(remaining, 0.02)))
            guard !Task.isCancelled else { return }
            viewModel.send(.scrollFinished)
        }
    }
}

/// 직접 스크롤하는 크레딧. 버튼은 맨 아래에 있다 (R-8)
private struct EndingCreditsReadingView: View {
    let viewModel: EndingCreditsViewModel

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    EndingCreditsColumn(state: viewModel.state, layout: EndingCreditsLayout(viewportHeight: proxy.size.height * 0.8))
                    EndingCreditsButtons(viewModel: viewModel, showsReplay: false)
                        .padding(.bottom, 24)
                }
            }
            .scrollIndicators(.hidden)
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentSize.height > 0 && geometry.visibleRect.maxY >= geometry.contentSize.height - 40
            } action: { _, isAtBottom in
                if isAtBottom { viewModel.send(.scrolledToEnd) }
            }
        }
        .background(Color.gray1.ignoresSafeArea())
    }
}

private struct EndingCreditsColumn: View {
    let state: EndingCreditsViewModel.State
    let layout: EndingCreditsLayout

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(state.credits.sections.enumerated()), id: \.offset) { _, section in
                EndingCreditsSectionView(section: section, photo: state.photo, layout: layout)
            }
        }
        .frame(maxWidth: SeepLayout.maxContentWidth)
        .frame(maxWidth: .infinity)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct EndingCreditsButtons: View {
    let viewModel: EndingCreditsViewModel
    let showsReplay: Bool

    var body: some View {
        VStack(spacing: 4) {
            SeepCTA(title: Strings.EndingCredits.makeVideo) { viewModel.send(.tapMakeVideo) }
            if showsReplay {
                Button {
                    viewModel.send(.tapReplay)
                } label: {
                    Text(Strings.EndingCredits.replay)
                        .font(.appleBold(size: 14))
                        .foregroundStyle(Color.gray4)
                        .frame(minWidth: 88, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// 엔딩 크레딧을 `seepFullScreenCover(item:)`로 띄우기 위한 감싸개
struct EndingCreditsPresentation: Identifiable, Equatable {
    let wish: Wish
    var id: String { wish.id }
}

/// 어느 탭에 있든 크레딧을 띄운다. 아이폰·아이패드 루트가 같이 쓴다
struct EndingCreditsPresenter: ViewModifier {
    @Environment(AppRouter.self) private var router

    func body(content: Content) -> some View {
        @Bindable var router = router
        content.seepFullScreenCover(item: $router.endingCredits) { EndingCreditsScreen(wish: $0.wish) }
    }
}
