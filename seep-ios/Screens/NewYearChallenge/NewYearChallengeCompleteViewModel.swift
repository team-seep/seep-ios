import Foundation
import Observation

extension NewYearChallengeCompleteViewModel {
    enum Action: Equatable {
        case onAppear
        /// "공유하기" — 공유 시트는 View 의 `ShareLink`가 연다 (R-12)
        case didTapShare
        /// "다음에 할게요"·X
        case tapClose
        /// "위시 고치기" → 챌린지 화면 (GH-178 R-10)
        case tapEditWishes
        case routeHandled
    }

    struct State: Equatable {
        let year: Int
        let goal: Int
        /// 공유 카드에 들어가는 먼저 담은 싶 (목표 개수까지, R-12)
        var wishes: [ShareItem] = []
    }

    /// 공유 카드 한 줄. 제목이 길면 화면에서 한 줄로 말줄임한다
    struct ShareItem: Equatable, Identifiable {
        let id: String
        let emoji: String
        let title: String
    }

    enum Route: Equatable {
        case dismiss
        /// 닫고 챌린지 화면으로. 연 쪽(홈·챌린지 화면)이 처리한다
        case editWishes
    }

    struct Config {
        let challenge: NewYearChallenge
    }

    struct Dependency {
        let wishRepository: WishRepository
        let store: NewYearChallengeStoring
        let logManager: LogManagerProtocol
        let calendar: Calendar

        init(
            wishRepository: WishRepository = WishRepositoryImpl(),
            store: NewYearChallengeStoring = Preference.shared,
            logManager: LogManagerProtocol = LogManager.shared,
            calendar: Calendar = .current
        ) {
            self.wishRepository = wishRepository
            self.store = store
            self.logManager = logManager
            self.calendar = calendar
        }
    }
}

/// 새해 챌린지 완료·공유 화면 (GH-166 R-11, R-12)
@Observable
final class NewYearChallengeCompleteViewModel {
    let screenName: ScreenName = .newyearChallengeComplete
    private(set) var state: State
    private(set) var route: Route?

    private let config: Config
    private let dependency: Dependency

    init(config: Config, dependency: Dependency = Dependency()) {
        self.config = config
        self.dependency = dependency
        self.state = State(year: config.challenge.targetYear, goal: config.challenge.goal)
    }

    func send(_ action: Action) {
        switch action {
        case .onAppear:
            let progress = NewYearChallengeProgress.make(
                challenge: config.challenge,
                wishRepository: dependency.wishRepository,
                calendar: dependency.calendar
            )
            state.wishes = progress.shareWishes.map { ShareItem(id: $0.id, emoji: $0.emoji, title: $0.title) }
            // 보였으니 이 기기에서 다시 저절로 띄우지 않는다. 처음이면 완료 이벤트 (R-11, TC-24)
            _ = config.challenge.markCompletedIfNeeded(progress: progress, store: dependency.store, logManager: dependency.logManager)

        case .didTapShare:
            dependency.logManager.sendEvent(event: ClickEvent(
                screen: screenName,
                objectType: .button,
                objectId: .shareNewyearChallenge
            ))

        case .tapClose:
            route = .dismiss

        case .tapEditWishes:
            dependency.logManager.sendEvent(event: ClickEvent(
                screen: screenName,
                objectType: .button,
                objectId: .editNewyearChallengeWishes
            ))
            route = .editWishes

        case .routeHandled:
            route = nil
        }
    }
}
