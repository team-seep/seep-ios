import Foundation
import Observation

extension VisitedStampsViewModel {
    enum Action: Equatable {
        /// 처음 열 때·상세에서 돌아올 때 다시 읽는다. 지역이 빈 도장은 이때 역지오코딩한다 (R-6)
        case onAppear
        /// 도장 → 이룬 위시 상세 (R-4, TC-8)
        case tapStamp(wishId: String)
        /// 헤더 '지도로 보기' → 장소 지도 '다녀온 곳' (R-10)
        case tapMap
        case routeHandled
    }

    struct State: Equatable {
        var totalCount = 0
        var regions: [VisitedStampRegion] = []
    }

    enum Route: Equatable {
        case wishDetail(id: String)
        case visitedMap
    }

    struct Dependency {
        let wishRepository: WishRepository
        let regionResolver: PlaceRegionResolving
        let retryStore: PlaceRegionRetryStoring
        let logManager: LogManagerProtocol
        let now: () -> Date

        init(
            wishRepository: WishRepository = WishRepositoryImpl(),
            regionResolver: PlaceRegionResolving = PlaceRegionResolver(),
            retryStore: PlaceRegionRetryStoring = PlaceRegionRetryStore.shared,
            logManager: LogManagerProtocol = LogManager.shared,
            now: @escaping () -> Date = Date.init
        ) {
            self.wishRepository = wishRepository
            self.regionResolver = regionResolver
            self.retryStore = retryStore
            self.logManager = logManager
            self.now = now
        }
    }
}

/// 다녀온 곳 도장첩 (GH-170 R-4 ~ R-6, R-10)
@Observable
final class VisitedStampsViewModel {
    /// 한 번 열 때 역지오코딩하는 최대 개수 (R-6)
    static let geocodeLimit = 10

    let screenName: ScreenName = .visitedStamps
    private(set) var state = State()
    private(set) var route: Route?

    private let dependency: Dependency
    /// 이 화면에서 이미 시도한 위시. 실패한 위시는 '어딘가'에 두고 다음에 화면을 새로 열 때 다시 시도한다 (TC-7)
    private var attemptedWishIds: Set<String> = []
    private var geocodeTask: Task<Void, Never>?

    init(dependency: Dependency = Dependency()) {
        self.dependency = dependency
    }

    deinit {
        geocodeTask?.cancel()
    }

    func send(_ action: Action) {
        switch action {
        case .onAppear:
            let stamps = reload()
            fillMissingRegions(stamps)
        case .tapStamp(let wishId):
            guard state.regions.contains(where: { $0.stamps.contains { $0.wishId == wishId } }) else { return }
            sendClickLog(objectId: .visitedStamp)
            route = .wishDetail(id: wishId)
        case .tapMap:
            sendClickLog(objectId: .visitedMap)
            route = .visitedMap
        case .routeHandled:
            route = nil
        }
    }

    @discardableResult
    private func reload() -> [VisitedStamp] {
        let stamps = VisitedStampBook.stamps(from: dependency.wishRepository.fetchAllFinishedWishes())
        state.totalCount = stamps.count
        state.regions = VisitedStampBook.regions(stamps)
        return stamps
    }

    /// 지역이 빈 도장을 최대 10개, 하나씩 차례로 역지오코딩해 저장하고 다시 읽는다 (R-6, TC-6, TC-7).
    /// 아직 시도하지 않은 도장(최근 이룬 순)을 먼저, 실패했던 도장은 오래전에 실패한 것부터 고른다
    private func fillMissingRegions(_ stamps: [VisitedStamp]) {
        guard geocodeTask == nil else { return }
        let retryStore = dependency.retryStore
        let targets = stamps
            .filter { $0.region.isEmpty && !attemptedWishIds.contains($0.wishId) }
            .map { (stamp: $0, failedAt: retryStore.failedAt(wishId: $0.wishId)) }
            .enumerated()
            .sorted { lhs, rhs in
                switch (lhs.element.failedAt, rhs.element.failedAt) {
                case (nil, nil): return lhs.offset < rhs.offset
                case (nil, _): return true
                case (_, nil): return false
                case let (left?, right?): return left == right ? lhs.offset < rhs.offset : left < right
                }
            }
            .prefix(Self.geocodeLimit)
            .map(\.element.stamp)
        guard !targets.isEmpty else { return }
        attemptedWishIds.formUnion(targets.map(\.wishId))

        let resolver = dependency.regionResolver
        geocodeTask = Task { @MainActor [weak self] in
            var updates: [PlaceRegionUpdate] = []
            var failedIds: [String] = []
            for stamp in targets {
                guard !Task.isCancelled else { return }
                if let region = await resolver.region(latitude: stamp.latitude, longitude: stamp.longitude) {
                    updates.append(PlaceRegionUpdate(wishId: stamp.wishId, latitude: stamp.latitude, longitude: stamp.longitude, region: region))
                } else {
                    failedIds.append(stamp.wishId)
                }
            }
            guard let self, !Task.isCancelled else { return }
            geocodeTask = nil
            dependency.retryStore.markFailed(wishIds: failedIds, at: dependency.now())
            guard !updates.isEmpty, case .success = dependency.wishRepository.updatePlaceRegions(updates) else { return }
            dependency.retryStore.clear(wishIds: updates.map(\.wishId))
            reload()
        }
    }

    private func sendClickLog(objectId: LogObjectId) {
        dependency.logManager.sendEvent(event: ClickEvent(screen: screenName, objectType: .button, objectId: objectId))
    }
}
