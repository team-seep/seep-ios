import CoreGraphics
import Foundation
import Observation

extension EndingCreditsViewModel {
    enum Action: Equatable {
        case onAppear
        /// 첫 장면부터 마지막 장면까지 거리를 쟀다. 처음이면 재생을 시작한다. 스스로 움직이지 않는 모드에서는 보내지 않는다 (R-8)
        case layoutMeasured(distance: Double)
        /// 화면을 누르고 있는 동안 멈춘다 (R-7)
        case pressChanged(isPressing: Bool)
        case sceneActiveChanged(isActive: Bool)
        /// 직접 스크롤하는 모드로 바뀌었거나 돌아왔다. 재생 중에 켜도 시간이 흐르지 않게 멈춘다 (R-8)
        case readingModeChanged(isReading: Bool)
        /// 마지막 장면에 닿을 때가 됐다
        case scrollFinished
        /// 직접 스크롤하는 글에서 맨 아래까지 봤다 (R-8)
        case scrolledToEnd
        case tapReplay
        case tapMakeVideo
        case videoSheetDismissed
        case tapClose
        case routeHandled
    }

    struct State: Equatable {
        var credits: EndingCredits
        /// 이룬 날 사진. 아직 못 읽었으면 nil 이고 자리만 비워 둔다
        var photo: CGImage?
        /// 거리를 재기 전에는 nil
        var timeline: EndingCreditsTimeline?
        var playback = EndingCreditsPlayback()
        /// 마지막 장면에서 멈췄다. "다시 보기"·"영상으로 보내기"를 보인다 (R-7)
        var isAtEnd = false
    }

    enum Route: Equatable {
        case videoSheet(EndingCreditsVideoViewModel)
        case dismiss
    }

    struct Config {
        let wish: Wish
    }

    struct Dependency {
        let photoStorage: WishPhotoStorage
        let videoMaker: EndingCreditsVideoMaking
        let logManager: LogManagerProtocol
        let now: () -> Date
        let calendar: Calendar

        init(
            photoStorage: WishPhotoStorage = WishPhotoStorageImpl.shared,
            videoMaker: EndingCreditsVideoMaking = EndingCreditsVideoMaker(),
            logManager: LogManagerProtocol = LogManager.shared,
            now: @escaping () -> Date = Date.init,
            calendar: Calendar = .current
        ) {
            self.photoStorage = photoStorage
            self.videoMaker = videoMaker
            self.logManager = logManager
            self.now = now
            self.calendar = calendar
        }
    }
}

/// 이룬 싶 엔딩 크레딧 재생 (GH-212 R-6~R-9)
@Observable
final class EndingCreditsViewModel {
    /// 사진 칸(가로 160pt)의 3배 화면·영상에 넉넉한 크기
    private static let photoPixelSize = 1080

    let screenName: ScreenName = .endingCredits
    private(set) var state: State
    private(set) var route: Route?

    private let wish: Wish
    private let dependency: Dependency
    private var isPressing = false
    private var isSceneActive = true
    private var isReading = false
    /// 끝까지 본 로그는 열 때마다 한 번. 다시 보기는 세지 않는다
    private var hasSentEndImpression = false
    private var videoViewModel: EndingCreditsVideoViewModel?

    init(config: Config, dependency: Dependency = Dependency()) {
        self.wish = config.wish
        self.dependency = dependency
        let hasPhoto = dependency.photoStorage.photoURL(fileName: config.wish.finishPhotoFileName) != nil
        state = State(credits: EndingCredits(wish: config.wish, hasPhoto: hasPhoto, calendar: dependency.calendar))
    }

    func send(_ action: Action) {
        switch action {
        case .onAppear:
            loadPhoto()
        case .layoutMeasured(let distance):
            applyLayout(distance: distance)
        case .pressChanged(let isPressing):
            self.isPressing = isPressing
            updatePlayback()
        case .sceneActiveChanged(let isActive):
            isSceneActive = isActive
            updatePlayback()
        case .readingModeChanged(let isReading):
            self.isReading = isReading
            updatePlayback()
        case .scrollFinished:
            finishScroll()
        case .scrolledToEnd:
            sendEndImpressionIfNeeded()
        case .tapReplay:
            state.playback = EndingCreditsPlayback()
            state.isAtEnd = false
            updatePlayback()
        case .tapMakeVideo:
            presentVideoSheet()
        case .videoSheetDismissed:
            videoViewModel?.send(.closed)
            videoViewModel = nil
        case .tapClose:
            route = .dismiss
        case .routeHandled:
            route = nil
        }
    }

    private func loadPhoto() {
        guard state.photo == nil, state.credits.hasPhoto else { return }
        dependency.photoStorage.loadThumbnail(fileName: wish.finishPhotoFileName, maxPixelSize: Self.photoPixelSize) { [weak self] image in
            guard let self else { return }
            if let image {
                state.photo = image
            } else {
                // 파일은 있는데 읽지 못했다. 빈 칸을 남기지 않고 사진만 뺀다
                state.credits = EndingCredits(wish: wish, hasPhoto: false, calendar: dependency.calendar)
            }
        }
    }

    // MARK: 재생

    private func applyLayout(distance: Double) {
        guard distance > 0 else { return }
        let timeline = EndingCreditsTimeline(distance: distance)
        if let previous = state.timeline {
            guard previous != timeline else { return }
            state.playback.rescale(by: timeline.scrollDuration / previous.scrollDuration, at: dependency.now())
        }
        state.timeline = timeline
        updatePlayback()
    }

    private func updatePlayback() {
        guard state.timeline != nil, !state.isAtEnd else { return }
        if isPressing || !isSceneActive || isReading {
            state.playback.pause(at: dependency.now())
        } else {
            state.playback.resume(at: dependency.now())
        }
    }

    private func finishScroll() {
        guard let timeline = state.timeline, !state.isAtEnd,
              state.playback.elapsed(at: dependency.now()) >= timeline.scrollDuration else { return }
        state.playback.pause(at: dependency.now())
        state.isAtEnd = true
        sendEndImpressionIfNeeded()
    }

    private func sendEndImpressionIfNeeded() {
        guard !hasSentEndImpression else { return }
        hasSentEndImpression = true
        dependency.logManager.sendEvent(event: ImpressionEvent(
            screen: screenName,
            objectType: .card,
            objectId: .endingCreditsEnd
        ))
    }

    // MARK: 영상

    private func presentVideoSheet() {
        dependency.videoMaker.removeLeftovers()
        let viewModel = EndingCreditsVideoViewModel(
            config: .init(wish: wish, photo: state.photo),
            dependency: .init(
                videoMaker: dependency.videoMaker,
                logManager: dependency.logManager,
                calendar: dependency.calendar
            )
        )
        videoViewModel = viewModel
        route = .videoSheet(viewModel)
    }
}

extension EndingCredits {
    var hasPhoto: Bool {
        sections.contains { section in
            if case .ending(let hasPhoto, _) = section { return hasPhoto }
            return false
        }
    }
}
