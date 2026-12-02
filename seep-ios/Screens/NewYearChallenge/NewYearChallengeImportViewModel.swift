import Foundation
import Observation

extension NewYearChallengeImportViewModel {
    enum Action: Equatable {
        case onAppear
        case selectCategory(Category)
        /// 검색어. 위시 검색과 같은 규칙(제목·메모·태그)으로 거른다
        case keywordChanged(String)
        /// 줄을 눌러 고르거나 푼다. 카테고리를 바꿔도 고른 것은 남는다
        case tapWish(id: String)
        /// "n개 담기"
        case tapConfirm
        case tapClose
        case routeHandled
    }

    struct State: Equatable {
        var category: Category = .wantToDo
        var keyword = ""
        /// 이 카테고리에서 가져올 수 있는 위시(아직 안 이뤘고 챌린지에 안 담긴 것), 최근에 만든 순
        var rows: [Row] = []
        var selectedIds: Set<String> = []

        var canConfirm: Bool { !selectedIds.isEmpty }
    }

    /// 가져오기 한 줄. `Wish ==`는 id 만 비교해 보여 줄 값만 담는다
    struct Row: Equatable, Identifiable {
        let id: String
        let emoji: String
        let title: String
        let tag: String?

        init(wish: Wish) {
            id = wish.id
            emoji = wish.emoji
            title = wish.title
            tag = wish.hashtag.isEmpty ? nil : HashtagType.displayName(for: wish.hashtag)
        }
    }

    enum Route: Equatable {
        /// 시트를 닫는다. 담았으면 개수, 그냥 닫았으면 nil
        case finished(count: Int?)
        case errorAlert(message: String)
    }

    struct Config {
        let challenge: NewYearChallenge
    }

    struct Dependency {
        let wishRepository: WishRepository
        let logManager: LogManagerProtocol
        let calendar: Calendar

        init(
            wishRepository: WishRepository = WishRepositoryImpl(),
            logManager: LogManagerProtocol = LogManager.shared,
            calendar: Calendar = .current
        ) {
            self.wishRepository = wishRepository
            self.logManager = logManager
            self.calendar = calendar
        }
    }
}

/// "기존 위시에서 가져오기" 시트 (GH-178 R-15). 기간 전에 만든 아직 안 이룬 위시를 카테고리별로 보여 주고, 여러 개 골라 챌린지에 넣는다.
/// 챌린지에서 뺀 위시도 여기서 다시 넣을 수 있다
@Observable
final class NewYearChallengeImportViewModel {
    let screenName: ScreenName = .newyearChallengeImport
    private(set) var state = State()
    private(set) var route: Route?

    private let config: Config
    private let dependency: Dependency
    /// 카테고리별 후보. 검색어가 바뀌면 다시 읽지 않고 이걸 거른다
    private var candidates: [Wish] = []

    init(config: Config, dependency: Dependency = Dependency()) {
        self.config = config
        self.dependency = dependency
    }

    func send(_ action: Action) {
        switch action {
        case .onAppear:
            reload()

        case .selectCategory(let category):
            guard state.category != category else { return }
            state.category = category
            reload()

        case .keywordChanged(let keyword):
            state.keyword = keyword
            rebuildRows()

        case .tapWish(let id):
            if state.selectedIds.contains(id) {
                state.selectedIds.remove(id)
            } else {
                state.selectedIds.insert(id)
            }

        case .tapConfirm:
            confirm()

        case .tapClose:
            route = .finished(count: nil)

        case .routeHandled:
            route = nil
        }
    }

    private func reload() {
        let range = config.challenge.dateRange(calendar: dependency.calendar)
        candidates = dependency.wishRepository
            .fetchWishes(category: state.category, sort: .latestOrder, isOnlyFinished: false)
            .filter { wish in
                guard !wish.isSuccess else { return false }
                guard let range else { return true }
                return wish.challengeJoinedAt(challengeId: config.challenge.id, from: range.from, to: range.to) == nil
            }
        rebuildRows()
    }

    private func rebuildRows() {
        let wishes: [Wish]
        if let keyword = WishSearchMatcher.normalize(state.keyword) {
            wishes = candidates.filter { WishSearchMatcher.matches(wish: $0, keyword: keyword) }
        } else {
            wishes = candidates
        }
        state.rows = wishes.map(Row.init(wish:))
    }

    private func confirm() {
        guard state.canConfirm else { return }
        let ids = Array(state.selectedIds).sorted()
        switch dependency.wishRepository.updateChallengeMembership(wishIds: ids, challengeId: config.challenge.id, state: .added) {
        case .success:
            dependency.logManager.sendEvent(event: ClickEvent(
                screen: screenName,
                objectType: .button,
                objectId: .confirmImportChallengeWishes,
                extraParameters: [.count: ids.count]
            ))
            route = .finished(count: ids.count)
        case .failure(let error):
            route = .errorAlert(message: error.localizedDescription)
        }
    }
}
