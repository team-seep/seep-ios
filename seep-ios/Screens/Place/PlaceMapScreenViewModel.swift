import Foundation
import Observation

extension PlaceMapScreenViewModel {
    enum Action: Equatable {
        /// 처음 열 때·상세에서 돌아올 때 다시 불러온다 (GH-31 R-6)
        case onAppear
        /// 핀 선택(빈 곳을 눌러 풀리면 nil)
        case selectPin(wishId: String?)
        /// 아래 위시 카드 탭
        case tapCard
        /// 아이패드 목록 열에서 위시를 고름 → 지도가 그 핀으로 옮긴다 (GH-99 R-10, TC-11)
        case selectListWish(wishId: String)
        /// 위쪽 세그먼트 '가고 싶은 곳'·'다녀온 곳' (GH-170 R-8)
        case selectFilter(PlaceMapFilter)
        case routeHandled
    }

    struct State: Equatable {
        /// 지금 필터. 저장하지 않는다 (GH-170 R-12)
        var filter: PlaceMapFilter = .want
        /// 핀으로 보일 위시. '가고 싶은 곳' = 장소 있음 + 미완료 + 가고 싶어요, '다녀온 곳' = 도장 조건(이룸)·최근 이룬 순 (GH-170 R-8)
        var wishes: [Wish] = []
        var selectedWishId: String?
        /// 처음 불러왔을 때와 필터를 바꿀 때 모든 핀이 들어오게 영역을 맞춘다 (R-6, GH-170 R-13). 돌아올 때는 보던 영역을 유지한다
        var cameraFit: CameraFit?
        /// 핀 하나로 옮기는 요청 (아이패드 목록에서 골랐을 때)
        var cameraFocus: CameraFocus?

        var count: Int { wishes.count }
        var isEmpty: Bool { wishes.isEmpty }
        var selectedWish: Wish? { wishes.first { $0.id == selectedWishId } }
    }

    /// 영역 맞추기 요청. `id`가 바뀔 때마다 View 가 카메라를 옮긴다
    struct CameraFit: Equatable {
        let id: Int
        let wishIds: [String]
    }

    /// 핀 하나로 옮기기 요청. 같은 위시를 다시 골라도 옮기도록 `id`가 매번 바뀐다
    struct CameraFocus: Equatable {
        let id: Int
        let wishId: String
    }

    enum Route: Equatable {
        case wishDetail(id: String, isFinished: Bool)
    }

    struct Config {
        /// 처음 열 때 이 핀을 골라 카메라를 옮긴다. 상세 "가는 김에"의 "지도에서 보기" (GH-134 R-6)
        var focusWishId: String?
        /// 처음 고를 필터. 도장첩 '지도로 보기'만 '다녀온 곳'이다 (GH-170 R-10, R-12)
        var filter: PlaceMapFilter = .want
    }

    struct Dependency {
        let wishRepository: WishRepository
        let logManager: LogManagerProtocol

        init(
            wishRepository: WishRepository = WishRepositoryImpl(),
            logManager: LogManagerProtocol = LogManager.shared
        ) {
            self.wishRepository = wishRepository
            self.logManager = logManager
        }
    }
}

/// 장소 지도 (GH-31 R-6~R-8, GH-64 TC-38·TC-1001~1002). '가고 싶은 곳'·'다녀온 곳' 필터 (GH-170 R-8 ~ R-13)
@Observable
final class PlaceMapScreenViewModel {
    let screenName: ScreenName = .placeMap
    private(set) var state = State()
    private(set) var route: Route?

    private let config: Config
    private let dependency: Dependency
    private var fitCount = 0
    private var focusCount = 0

    init(config: Config = Config(), dependency: Dependency = Dependency()) {
        self.config = config
        self.dependency = dependency
        state.filter = config.filter
    }

    /// 지도에 핀으로 보일 위시: 가고 싶어요 + 장소 있음 + 미완료 (R-6)
    static func pinnedWishes(_ wishes: [Wish]) -> [Wish] {
        wishes.filter { $0.category == .wantToGo && $0.place != nil && !$0.isSuccess }
    }

    func send(_ action: Action) {
        switch action {
        case .onAppear:
            load()
        case .selectPin(let wishId):
            select(wishId: wishId)
        case .tapCard:
            pushSelectedWishDetail()
        case .selectListWish(let wishId):
            focus(wishId: wishId)
        case .selectFilter(let filter):
            selectFilter(filter)
        case .routeHandled:
            route = nil
        }
    }

    private func fetchWishes(filter: PlaceMapFilter) -> [Wish] {
        switch filter {
        case .want:
            return Self.pinnedWishes(dependency.wishRepository.fetchWishes(
                category: .wantToGo,
                sort: .deadlineOrder,
                isOnlyFinished: false
            ))
        case .visited:
            return VisitedStampBook.stampWishes(dependency.wishRepository.fetchAllFinishedWishes())
        }
    }

    private func load() {
        let wishes = fetchWishes(filter: state.filter)
        state.wishes = wishes

        // 상세에서 장소를 지우거나 완료했으면 선택도 푼다
        if let selectedWishId = state.selectedWishId, !wishes.contains(where: { $0.id == selectedWishId }) {
            state.selectedWishId = nil
        }

        if fitCount == 0 {
            fitCount += 1
            // 맞출 핀이 있으면 전체 영역 대신 그 핀으로 연다 (GH-134 R-6)
            if let focusWishId = config.focusWishId, focus(wishId: focusWishId) {
                return
            }
            state.cameraFit = CameraFit(id: fitCount, wishIds: wishes.map(\.id))
        }
    }

    /// 필터를 바꾸면 고른 핀·카드를 풀고 새 핀이 다 들어오게 카메라를 맞춘다 (GH-170 R-8, R-13, TC-13)
    private func selectFilter(_ filter: PlaceMapFilter) {
        // 이미 고른 쪽을 다시 누르면 아무 일도 없고 로그도 보내지 않는다 (TC-19)
        guard filter != state.filter else { return }
        dependency.logManager.sendEvent(event: ClickEvent(
            screen: screenName,
            objectType: .tab,
            objectId: .placeMapFilter,
            extraParameters: [.type: filter.rawValue]
        ))
        state.filter = filter
        state.selectedWishId = nil
        state.wishes = fetchWishes(filter: filter)
        fitCount += 1
        state.cameraFit = CameraFit(id: fitCount, wishIds: state.wishes.map(\.id))
    }

    /// 핀을 골라 카메라를 그 핀으로 옮긴다. 지도에 없는 위시면 false
    @discardableResult
    private func focus(wishId: String) -> Bool {
        guard state.wishes.contains(where: { $0.id == wishId }) else { return false }
        state.selectedWishId = wishId
        focusCount += 1
        state.cameraFocus = CameraFocus(id: focusCount, wishId: wishId)
        return true
    }

    private func select(wishId: String?) {
        guard let wishId else {
            state.selectedWishId = nil
            return
        }
        guard state.wishes.contains(where: { $0.id == wishId }) else { return }
        state.selectedWishId = wishId
    }

    private func pushSelectedWishDetail() {
        guard let wish = state.selectedWish else { return }
        dependency.logManager.sendEvent(event: ClickEvent(
            screen: screenName,
            objectType: .card,
            objectId: .placeMapWish,
            extraParameters: [.type: state.filter.rawValue]
        ))
        route = .wishDetail(id: wish.id, isFinished: state.filter == .visited)
    }
}
