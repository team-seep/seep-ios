import Foundation
import Observation
import CoreGraphics

extension DetailNearbyViewModel {
    enum Action: Equatable {
        /// 상세가 나타날 때마다. 다른 위시가 바뀌었을 수 있어 다시 읽고, 스크롤 로그를 다시 한 번 보낼 수 있게 한다 (R-7, TC-12)
        case appear(Wish)
        /// 상세가 들고 있는 위시가 바뀌었다(장소 변경·지우기, 수정 저장). 기준 위시의 장소·카테고리·완료가 바뀌었을 때만 다시 계산한다 (R-7)
        case reload(Wish)
        /// 다른 곳(아이패드 목록 열 등)에서 위시가 바뀌었다. 상세가 다시 나타나지 않아도 근처 싶을 다시 읽는다 (R-7)
        case refresh
        /// 카드 탭 → 그 위시 상세 (R-5)
        case tapCard(id: String)
        /// "지도에서 보기" (R-6)
        case tapMap
        /// 사용자가 캐러셀을 옆으로 끌기 시작했다 (TC-12)
        case scroll
        /// 카드가 사진 썸네일을 그릴 크기(px)를 알려 준다 (R-4)
        case loadThumbnail(wishId: String, maxPixelSize: Int)
        case routeHandled
    }

    enum Route: Equatable {
        case wishDetail(id: String, isFinished: Bool)
        /// 가고 싶은 곳 지도를 이 위시 핀에 맞춰 연다
        case placeMap(focusWishId: String)
    }

    struct Config {
        let wish: Wish
    }

    struct State: Equatable {
        var items: [NearbyWishItem] = []
        /// 조건에 맞는 전체 개수 (R-2)
        var totalCount = 0

        /// 대상이 하나라도 있을 때만 섹션을 그린다 (R-3)
        var isVisible: Bool { !items.isEmpty }
    }

    struct Dependency {
        let wishRepository: WishRepository
        let photoStorage: WishPhotoStorage
        let logManager: LogManagerProtocol
        let locale: () -> Locale

        init(
            wishRepository: WishRepository = WishRepositoryImpl(),
            photoStorage: WishPhotoStorage = WishPhotoStorageImpl.shared,
            logManager: LogManagerProtocol = LogManager.shared,
            locale: @escaping () -> Locale = { AppLanguage.shared.locale }
        ) {
            self.wishRepository = wishRepository
            self.photoStorage = photoStorage
            self.logManager = logManager
            self.locale = locale
        }
    }

    /// 다시 계산할지 가르는 기준 위시의 값
    private struct Anchor: Equatable {
        let category: Category
        let place: WishPlace?
        let isSuccess: Bool

        init(_ wish: Wish) {
            category = wish.category
            place = wish.place
            isSuccess = wish.isSuccess
        }
    }
}

/// 상세 "가는 김에" 섹션 (GH-134). 이 위시 장소 1km 안의 다른 가고 싶은 곳을 가까운 순으로 보여 준다
@Observable
final class DetailNearbyViewModel {
    let screenName: ScreenName = .wishDetail
    private(set) var state = State()
    private(set) var route: Route?
    /// 카드 사진 썸네일 (위시 id → 이미지)
    private(set) var thumbnails: [String: CGImage] = [:]

    private let dependency: Dependency
    private var wish: Wish
    private var anchor: Anchor
    private var hasAppeared = false
    /// init 에서 막 계산했으면 첫 `.appear`는 다시 읽지 않는다
    private var isFreshFromInit = true
    /// 읽는 중인 썸네일 (위시 id). 카드가 다시 보여도 같은 파일을 또 읽지 않는다
    private var loadingThumbnailIds: Set<String> = []
    private var didSendImpression = false
    private var didSendScroll = false
    /// 썸네일을 읽은 사진 파일 이름 (위시 id → 파일 이름)
    private var thumbnailFileNames: [String: String] = [:]

    init(config: Config, dependency: Dependency = Dependency()) {
        self.wish = config.wish
        self.anchor = Anchor(config.wish)
        self.dependency = dependency
        recalculate()
    }

    /// 섹션 제목 줄 아래 안내: "{1km} 안에 있는 다른 가고 싶은 곳이에요."
    var caption: String {
        Strings.Detail.Nearby.captionFormat(
            NearbyDistance.formatted(meters: NearbyDistance.radiusMeters, locale: dependency.locale())
        )
    }

    /// 카드 거리 줄 ("여기서 250m" / "같은 곳이에요")
    func distanceLabel(_ item: NearbyWishItem) -> String {
        NearbyDistance.label(meters: item.meters, locale: dependency.locale())
    }

    func send(_ action: Action) {
        switch action {
        case .appear(let wish):
            hasAppeared = true
            didSendScroll = false
            let changed = Anchor(wish) != anchor
            update(wish: wish)
            if isFreshFromInit && !changed {
                sendImpressionIfNeeded()
            } else {
                recalculate()
            }
            isFreshFromInit = false
        case .reload(let wish):
            let changed = Anchor(wish) != anchor
            update(wish: wish)
            if changed { recalculate() }
        case .refresh:
            recalculate()
        case .tapCard(let id):
            openWish(id: id)
        case .tapMap:
            guard state.isVisible else { return }
            dependency.logManager.sendEvent(event: ClickEvent(
                screen: screenName,
                objectType: .button,
                objectId: .nearbyWishMap
            ))
            route = .placeMap(focusWishId: wish.id)
        case .scroll:
            guard state.isVisible, !didSendScroll else { return }
            didSendScroll = true
            dependency.logManager.sendEvent(event: CustomEvent(screen: screenName, name: .nearbyWishesScroll))
        case .loadThumbnail(let wishId, let maxPixelSize):
            loadThumbnail(wishId: wishId, maxPixelSize: maxPixelSize)
        case .routeHandled:
            route = nil
        }
    }

    /// 카드가 오래됐을 수 있어(그사이 완료·삭제) 저장소에서 다시 읽고 연다
    private func openWish(id: String) {
        guard state.items.contains(where: { $0.id == id }) else { return }
        guard let latest = dependency.wishRepository.fetchWish(id: id) else {
            recalculate()
            return
        }
        dependency.logManager.sendEvent(event: ClickEvent(
            screen: screenName,
            objectType: .card,
            objectId: .nearbyWishCard
        ))
        route = .wishDetail(id: id, isFinished: latest.isSuccess)
    }

    private func update(wish: Wish) {
        self.wish = wish
        anchor = Anchor(wish)
    }

    private func recalculate() {
        let result: NearbyWishFinder.Result
        if NearbyWishFinder.isEligible(wish) {
            let candidates = dependency.wishRepository.fetchWishes(category: .wantToGo, sort: .deadlineOrder, isOnlyFinished: false)
            result = NearbyWishFinder.find(for: wish, in: candidates) { [dependency] fileName in
                dependency.photoStorage.photoURL(fileName: fileName) != nil
            }
        } else {
            result = .empty
        }
        let next = State(items: result.items, totalCount: result.totalCount)
        if next != state {
            state = next
        }
        // 사진이 바뀌었거나 빠진 위시의 썸네일은 버린다(카드가 다시 요청한다)
        var currentPhotos: [String: String] = [:]
        for item in result.items {
            if let fileName = item.photoFileName { currentPhotos[item.id] = fileName }
        }
        thumbnailFileNames = thumbnailFileNames.filter { currentPhotos[$0.key] == $0.value }
        thumbnails = thumbnails.filter { thumbnailFileNames[$0.key] != nil }
        sendImpressionIfNeeded()
    }

    /// 상세 하나에 한 번, 섹션이 처음 보일 때 (R-11, TC-10)
    private func sendImpressionIfNeeded() {
        guard hasAppeared, !didSendImpression, state.isVisible else { return }
        didSendImpression = true
        dependency.logManager.sendEvent(event: ImpressionEvent(
            screen: screenName,
            objectType: .card,
            objectId: .nearbyWishes,
            extraParameters: [.count: state.totalCount]
        ))
    }

    private func loadThumbnail(wishId: String, maxPixelSize: Int) {
        guard maxPixelSize > 0,
              thumbnails[wishId] == nil,
              !loadingThumbnailIds.contains(wishId),
              let fileName = state.items.first(where: { $0.id == wishId })?.photoFileName else { return }
        loadingThumbnailIds.insert(wishId)
        dependency.photoStorage.loadThumbnail(fileName: fileName, maxPixelSize: maxPixelSize) { [weak self] image in
            self?.loadingThumbnailIds.remove(wishId)
            guard let self, let image,
                  state.items.first(where: { $0.id == wishId })?.photoFileName == fileName else { return }
            thumbnailFileNames[wishId] = fileName
            thumbnails[wishId] = image
        }
    }
}
