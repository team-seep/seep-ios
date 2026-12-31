import CoreGraphics
import Foundation
import Observation

extension EndingCreditsVideoViewModel {
    enum Action: Equatable {
        case setIncluded(EndingCredits.OptionalItem, Bool)
        case tapSend
        case tapCancel
        /// 앱이 뒤로 가면 인코더가 멈춘다. 만들던 것을 버리고, 돌아오면 알린다 (R-12)
        case enteredBackground
        case becameActive
        /// 시트가 닫혔다. 만들던 것을 멈추고 만든 파일을 지운다
        case closed
        case routeHandled
    }

    struct Option: Equatable, Identifiable {
        let item: EndingCredits.OptionalItem
        let title: String
        /// 무엇이 나가는지 보고 고르게 하는 글: 사람 이름·금액 (R-10)
        let detail: String?
        var isIncluded: Bool

        var id: EndingCredits.OptionalItem { item }
    }

    struct State: Equatable {
        /// 값이 있는 항목만 (R-10)
        var options: [Option]
        /// 만드는 중이면 0~1. nil 이면 만들고 있지 않다
        var progress: Double?
    }

    enum Route: Equatable {
        case share(URL)
        case toast(String)
    }

    struct Config {
        let wish: Wish
        /// 이룬 날 사진. nil 이면 사진 없음
        let photo: CGImage?
    }

    struct Dependency {
        let videoMaker: EndingCreditsVideoMaking
        let logManager: LogManagerProtocol
        let calendar: Calendar
    }
}

/// "영상에 넣을 것" 시트 (GH-212 R-10~R-12)
@Observable
final class EndingCreditsVideoViewModel {
    let screenName: ScreenName = .endingCredits
    private(set) var state: State
    private(set) var route: Route?

    private let config: Config
    private let dependency: Dependency
    @ObservationIgnored private var task: Task<Void, Never>?
    /// 만든 영상. 고른 것이 그대로면 다시 만들지 않는다
    @ObservationIgnored private var videos: [Set<EndingCredits.OptionalItem>: URL] = [:]
    private var wasInterrupted = false

    init(config: Config, dependency: Dependency) {
        self.config = config
        self.dependency = dependency
        state = State(options: EndingCredits.availableItems(wish: config.wish, hasPhoto: config.photo != nil).map { item in
            // 금액은 남에게 보이기 부담스러울 수 있어 모은 돈만 꺼 둔다 (R-10)
            Option(item: item, title: item.title, detail: Self.detail(of: item, wish: config.wish), isIncluded: item != .savings)
        })
    }

    /// 시트 닫힘을 못 받고 화면째 사라져도 파일을 남기지 않는다
    deinit {
        task?.cancel()
        videos.values.forEach(dependency.videoMaker.removeVideo(at:))
    }

    func send(_ action: Action) {
        switch action {
        case .setIncluded(let item, let isIncluded):
            guard state.progress == nil, let index = state.options.firstIndex(where: { $0.item == item }) else { return }
            state.options[index].isIncluded = isIncluded
        case .tapSend:
            makeVideo()
        case .tapCancel:
            cancel()
        case .enteredBackground:
            guard state.progress != nil else { return }
            cancel()
            wasInterrupted = true
        case .becameActive:
            guard wasInterrupted else { return }
            wasInterrupted = false
            route = .toast(Strings.EndingCredits.Video.failed)
        case .closed:
            cancel()
            videos.values.forEach(dependency.videoMaker.removeVideo(at:))
            videos = [:]
        case .routeHandled:
            route = nil
        }
    }

    private var excludedItems: Set<EndingCredits.OptionalItem> {
        Set(state.options.filter { !$0.isIncluded }.map(\.item))
    }

    private func makeVideo() {
        guard state.progress == nil else { return }
        let excluded = excludedItems
        if let url = videos[excluded] {
            share(url)
            return
        }
        state.progress = 0
        let credits = EndingCredits(
            wish: config.wish,
            hasPhoto: config.photo != nil,
            excluding: excluded,
            calendar: dependency.calendar
        )
        let photo = credits.hasPhoto ? config.photo : nil
        let videoMaker = dependency.videoMaker
        task = Task { @MainActor [weak self] in
            do {
                let url = try await videoMaker.makeVideo(credits: credits, photo: photo) { [weak self] progress in
                    // 취소한 뒤 늦게 온 진행률이 화면을 다시 만드는 중으로 돌리지 않게 한다
                    guard let self, !Task.isCancelled, state.progress != nil else { return }
                    state.progress = progress
                }
                guard let self, !Task.isCancelled else {
                    videoMaker.removeVideo(at: url)
                    return
                }
                videos[excluded] = url
                state.progress = nil
                share(url)
            } catch {
                guard let self, !Task.isCancelled else { return }
                state.progress = nil
                route = .toast(Strings.EndingCredits.Video.failed)
            }
        }
    }

    private func cancel() {
        task?.cancel()
        task = nil
        state.progress = nil
    }

    private func share(_ url: URL) {
        dependency.logManager.sendEvent(event: ClickEvent(
            screen: screenName,
            objectType: .button,
            objectId: .shareEndingCredits
        ))
        route = .share(url)
    }

    private static func detail(of item: EndingCredits.OptionalItem, wish: Wish) -> String? {
        switch item {
        case .companions: return wish.companions.map(\.name).joined(separator: ", ")
        case .savings: return EndingCredits.savingsText(wish: wish)
        case .journals, .photo, .note: return nil
        }
    }
}

extension EndingCreditsVideoViewModel: Identifiable, Equatable {
    static func == (lhs: EndingCreditsVideoViewModel, rhs: EndingCreditsVideoViewModel) -> Bool {
        lhs === rhs
    }
}

private extension EndingCredits.OptionalItem {
    var title: String {
        switch self {
        case .companions: return Strings.EndingCredits.companions
        case .journals: return Strings.EndingCredits.journals
        case .photo: return Strings.EndingCredits.Video.photo
        case .note: return Strings.EndingCredits.Video.note
        case .savings: return Strings.EndingCredits.savings
        }
    }
}
