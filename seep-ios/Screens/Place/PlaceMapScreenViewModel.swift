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
        case routeHandled
    }

    struct State: Equatable {
        /// 핀으로 보일 위시 (장소 있음 + 미완료 + 가고 싶어요)
        var wishes: [Wish] = []
        var selectedWishId: String?
        /// 처음 불러왔을 때만 모든 핀이 들어오게 영역을 맞춘다 (R-6). 돌아올 때는 보던 영역을 유지한다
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
        case wishDetail(id: String)
    }

    struct Config {
        /// 처음 열 때 이 핀을 골라 카메라를 옮긴다. 상세 "가는 김에"의 "지도에서 보기" (GH-134 R-6)
        var focusWishId: String?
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

/// "가고 싶은 곳 지도" (GH-31 R-6~R-8, GH-64 TC-38·TC-1001~1002)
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
        case .routeHandled:
            route = nil
        }
    }

    private func load() {
        let wishes = Self.pinnedWishes(dependency.wishRepository.fetchWishes(
            category: .wantToGo,
            sort: .deadlineOrder,
            isOnlyFinished: false
        ))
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
            objectId: .placeMapWish
        ))
        route = .wishDetail(id: wish.id)
    }
}
