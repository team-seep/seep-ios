import XCTest

@testable import seep_ios

/// 다녀온 곳 도장첩 (GH-170 R-4 ~ R-6, R-10)
final class VisitedStampsFeatureTests: ViewModelTestCase {
    private typealias F = StampFixture
    private var wishRepository: MockWishRepository!
    private var resolver: MockPlaceRegionResolving!
    private var retryStore: MockPlaceRegionRetryStoring!

    override func setUp() {
        super.setUp()
        wishRepository = MockWishRepository()
        resolver = MockPlaceRegionResolving()
        retryStore = MockPlaceRegionRetryStoring()
    }

    override func tearDown() {
        wishRepository = nil
        resolver = nil
        retryStore = nil
        super.tearDown()
    }

    private func makeSUT() -> VisitedStampsViewModel {
        VisitedStampsViewModel(dependency: .init(
            wishRepository: wishRepository,
            regionResolver: resolver,
            retryStore: retryStore,
            logManager: logManager,
            now: { F.date(2026, 12, 6) }
        ))
    }

    private func clickParameters(_ objectId: LogObjectId) -> [[ParameterName: Any]] {
        clickEvents(objectId: objectId).compactMap(\.extraParameters)
    }

    // MARK: GH-170 TC4

    func test_GH170_TC4_도장첩을열면_전체개수와지역카드순서가보인다() {
        // Given
        wishRepository.fetchAllFinishedWishesResult = [
            F.stamp(id: "j1", region: "제주", finished: F.date(2026, 1, 1)),
            F.stamp(id: "j2", region: "제주", finished: F.date(2026, 2, 1)),
            F.stamp(id: "s1", region: "서울", finished: F.date(2026, 3, 1)),
            F.stamp(id: "do", category: .wantToDo)
        ]
        let sut = makeSUT()

        // When
        sut.send(.onAppear)

        // Then
        XCTAssertEqual(sut.state.totalCount, 3)
        XCTAssertEqual(sut.state.regions.map(\.name), ["제주", "서울"])
        XCTAssertTrue(resolver.calls.isEmpty)
    }

    // MARK: GH-170 TC6

    func test_GH170_TC6_지역이빈도장은_열때역지오코딩해저장하고_그지역카드에들어간다() {
        // Given — 마이그레이션 뒤 지역이 빈 이룬 위시
        wishRepository.fetchAllFinishedWishesResult = [
            F.stamp(id: "old", region: "", latitude: 33.4),
            F.stamp(id: "known", region: "서울", latitude: 37.5)
        ]
        resolver.regionsByLatitude = [33.4: "제주"]
        let sut = makeSUT()

        // When
        sut.send(.onAppear)

        // Then
        waitUntil { sut.state.regions.map(\.name).contains("제주") }
        XCTAssertEqual(wishRepository.updatePlaceRegionsCalls, [[PlaceRegionUpdate(wishId: "old", latitude: 33.4, longitude: 126.5, region: "제주")]])
        XCTAssertEqual(resolver.calls.map(\.latitude), [33.4])
        XCTAssertFalse(sut.state.regions.contains(where: \.isUnknown))
    }

    func test_GH170_TC6_한번에최대10개만_역지오코딩한다() {
        // Given
        wishRepository.fetchAllFinishedWishesResult = (0..<15).map { F.stamp(id: "w\($0)", region: "", latitude: Double($0)) }
        resolver.regionsByLatitude = Dictionary(uniqueKeysWithValues: (0..<15).map { (Double($0), "제주") })
        let sut = makeSUT()

        // When
        sut.send(.onAppear)

        // Then
        waitUntil { !self.wishRepository.updatePlaceRegionsCalls.isEmpty }
        XCTAssertEqual(resolver.calls.count, VisitedStampsViewModel.geocodeLimit)
        XCTAssertEqual(wishRepository.updatePlaceRegionsCalls.first?.count, 10)
    }

    // MARK: GH-170 TC7

    func test_GH170_TC7_역지오코딩이실패하면_어딘가카드에묶이고_다음에열때다시시도한다() {
        // Given — 오프라인
        wishRepository.fetchAllFinishedWishesResult = [F.stamp(id: "w1", region: "", latitude: 33.4)]
        let first = makeSUT()

        // When
        first.send(.onAppear)
        waitUntil { self.resolver.calls.count == 1 }
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))

        // Then
        XCTAssertEqual(first.state.regions.map(\.isUnknown), [true])
        XCTAssertEqual(wishRepository.updatePlaceRegionsCalls, [])
        XCTAssertEqual(retryStore.failures["w1"], F.date(2026, 12, 6))

        // When — 같은 화면에서 상세에 다녀오면 다시 시도하지 않는다
        first.send(.onAppear)
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        XCTAssertEqual(resolver.calls.count, 1)

        // When — 다음에 새로 열면 다시 시도하고, 이번에는 된다
        resolver.regionsByLatitude = [33.4: "제주"]
        let second = makeSUT()
        second.send(.onAppear)

        // Then
        waitUntil { second.state.regions.map(\.name) == ["제주"] }
        XCTAssertEqual(resolver.calls.count, 2)
        XCTAssertNil(retryStore.failures["w1"])
    }

    func test_GH170_TC7_늘실패하는도장이있어도_다음에열면아직시도하지않은도장부터고른다() {
        // Given — 지역이 빈 도장 12개. 최근 10개는 지난번에 실패했다
        wishRepository.fetchAllFinishedWishesResult = (0..<12).map {
            F.stamp(id: "w\($0)", region: "", finished: F.date(2026, 1, 12 - $0), latitude: Double($0))
        }
        for index in 0..<10 { retryStore.failures["w\(index)"] = F.date(2026, 12, 1) }
        let sut = makeSUT()

        // When
        sut.send(.onAppear)

        // Then — 시도 안 한 w10·w11 이 먼저, 그다음 실패했던 것 8개
        waitUntil { self.resolver.calls.count == VisitedStampsViewModel.geocodeLimit }
        XCTAssertEqual(Array(resolver.calls.prefix(2).map(\.latitude)), [10, 11])
    }

    // MARK: GH-170 TC8

    func test_GH170_TC8_도장을탭하면_그위시상세로간다() {
        // Given
        wishRepository.fetchAllFinishedWishesResult = [F.stamp(id: "w1", region: "제주")]
        let sut = makeSUT()
        sut.send(.onAppear)

        // When
        sut.send(.tapStamp(wishId: "w1"))

        // Then
        XCTAssertEqual(sut.route, .wishDetail(id: "w1"))
        sut.send(.routeHandled)
        XCTAssertNil(sut.route)
    }

    func test_GH170_TC8_도장첩에없는위시는_탭해도아무일이없다() {
        // Given
        let sut = makeSUT()
        sut.send(.onAppear)

        // When
        sut.send(.tapStamp(wishId: "ghost"))

        // Then
        XCTAssertNil(sut.route)
        XCTAssertTrue(clickEvents(objectId: .visitedStamp).isEmpty)
    }

    // MARK: GH-170 TC12

    func test_GH170_TC12_도장첩화면이름은visited_stamps이고_도장탭은visited_stamp클릭1건이다() {
        // Given
        wishRepository.fetchAllFinishedWishesResult = [F.stamp(id: "w1", region: "제주")]
        let sut = makeSUT()
        sut.send(.onAppear)

        // When
        sut.send(.tapStamp(wishId: "w1"))

        // Then
        XCTAssertEqual(sut.screenName, .visitedStamps)
        XCTAssertEqual(sut.screenName.rawValue, "visited_stamps")
        let events = clickEvents(objectId: .visitedStamp)
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.screen, .visitedStamps)
        XCTAssertEqual(events.first?.extraParameters?[.objectType] as? LogObjectType, .button)
        XCTAssertEqual(LogObjectId.visitedStamp.rawValue, "visited_stamp")
    }

    // MARK: GH-170 TC15·TC19

    func test_GH170_TC19_지도로보기를누르면_visited_map클릭1건과_다녀온곳지도로가는길이나온다() {
        // Given
        let sut = makeSUT()
        sut.send(.onAppear)

        // When
        sut.send(.tapMap)

        // Then
        XCTAssertEqual(sut.route, .visitedMap)
        let events = clickEvents(objectId: .visitedMap)
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.screen, .visitedStamps)
        XCTAssertEqual(LogObjectId.visitedMap.rawValue, "visited_map")
    }
}
