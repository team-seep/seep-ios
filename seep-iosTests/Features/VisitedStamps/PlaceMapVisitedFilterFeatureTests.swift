import XCTest

@testable import seep_ios

/// 장소 지도 '다녀온 곳' 필터 (GH-170 R-8 ~ R-13)
final class PlaceMapVisitedFilterFeatureTests: ViewModelTestCase {
    private typealias F = StampFixture
    private var wishRepository: MockWishRepository!

    override func setUp() {
        super.setUp()
        wishRepository = MockWishRepository()
    }

    override func tearDown() {
        wishRepository = nil
        super.tearDown()
    }

    private func makeSUT(filter: PlaceMapFilter = .want, focusWishId: String? = nil) -> PlaceMapScreenViewModel {
        PlaceMapScreenViewModel(
            config: .init(focusWishId: focusWishId, filter: filter),
            dependency: .init(wishRepository: wishRepository, logManager: logManager)
        )
    }

    private func openWish(id: String, latitude: Double = 37.5) -> Wish {
        F.stamp(id: id, latitude: latitude, isSuccess: false)
    }

    /// 미완료 장소 위시 2개, 도장 위시 3개, 장소가 붙은 이룬 하고 싶어요 1개 (TC-13)
    private func seedTC13() {
        wishRepository.fetchWishesResult = [openWish(id: "o1", latitude: 37.5), openWish(id: "o2", latitude: 37.6)]
        wishRepository.fetchAllFinishedWishesResult = [
            F.stamp(id: "s1", finished: F.date(2026, 1, 1), latitude: 33.1),
            F.stamp(id: "s2", finished: F.date(2026, 3, 1), latitude: 33.2),
            F.stamp(id: "s3", finished: F.date(2026, 2, 1), latitude: 35.6),
            F.stamp(id: "do", category: .wantToDo)
        ]
    }

    private func filterClicks() -> [[ParameterName: Any]] {
        clickEvents(objectId: .placeMapFilter).compactMap(\.extraParameters)
    }

    // MARK: GH-170 TC13

    func test_GH170_TC13_가고싶은곳에서다녀온곳으로바꾸면_핀2개가도장3개로바뀌고_카메라가3개를담고_선택이풀린다() {
        // Given
        seedTC13()
        let sut = makeSUT()
        sut.send(.onAppear)
        XCTAssertEqual(sut.state.filter, .want)
        XCTAssertEqual(sut.state.wishes.map(\.id), ["o1", "o2"])
        sut.send(.selectPin(wishId: "o1"))
        let firstFit = sut.state.cameraFit

        // When
        sut.send(.selectFilter(.visited))

        // Then — 최근 이룬 순
        XCTAssertEqual(sut.state.filter, .visited)
        XCTAssertEqual(sut.state.wishes.map(\.id), ["s2", "s3", "s1"])
        XCTAssertEqual(sut.state.count, 3)
        XCTAssertEqual(Strings.PlaceMap.visitedCountFormat(3), "다녀온 곳 3곳")
        XCTAssertNil(sut.state.selectedWishId)
        XCTAssertNotEqual(sut.state.cameraFit, firstFit)
        XCTAssertEqual(sut.state.cameraFit?.wishIds, ["s2", "s3", "s1"])
    }

    // MARK: GH-170 TC14

    func test_GH170_TC14_가고싶은곳핀을상세에서이루고돌아오면_다녀온곳에도장으로보이고_가고싶은곳에서빠진다() {
        // Given
        wishRepository.fetchWishesResult = [openWish(id: "w1")]
        let sut = makeSUT()
        sut.send(.onAppear)
        sut.send(.selectPin(wishId: "w1"))

        // When — 상세에서 이룸 처리 후 돌아옴
        wishRepository.fetchWishesResult = [F.stamp(id: "w1")]
        wishRepository.fetchAllFinishedWishesResult = [F.stamp(id: "w1")]
        sut.send(.onAppear)

        // Then
        XCTAssertEqual(sut.state.wishes, [])
        XCTAssertNil(sut.state.selectedWishId)
        sut.send(.selectFilter(.visited))
        XCTAssertEqual(sut.state.wishes.map(\.id), ["w1"])
    }

    func test_GH170_TC14_다녀온곳도장을상세에서완료취소하고돌아오면_다녀온곳에서빠지고_가고싶은곳에일반핀으로보인다() {
        // Given
        wishRepository.fetchAllFinishedWishesResult = [F.stamp(id: "w1")]
        let sut = makeSUT(filter: .visited)
        sut.send(.onAppear)
        sut.send(.selectPin(wishId: "w1"))
        let fit = sut.state.cameraFit

        // When — 상세에서 완료 취소 후 돌아옴
        wishRepository.fetchAllFinishedWishesResult = []
        wishRepository.fetchWishesResult = [openWish(id: "w1")]
        sut.send(.onAppear)

        // Then — 돌아올 때는 보던 영역을 유지한다 (R-13)
        XCTAssertEqual(sut.state.wishes, [])
        XCTAssertNil(sut.state.selectedWishId)
        XCTAssertEqual(sut.state.cameraFit, fit)
        sut.send(.selectFilter(.want))
        XCTAssertEqual(sut.state.wishes.map(\.id), ["w1"])
    }

    // MARK: GH-170 TC15

    func test_GH170_TC15_지도로보기로열면_다녀온곳으로열리고_기본은가고싶은곳이다() {
        // Given
        seedTC13()

        // When
        let visited = makeSUT(filter: .visited)
        visited.send(.onAppear)
        let plain = makeSUT()
        plain.send(.onAppear)

        // Then
        XCTAssertEqual(visited.state.filter, .visited)
        XCTAssertEqual(visited.state.cameraFit?.wishIds, ["s2", "s3", "s1"])
        XCTAssertEqual(plain.state.filter, .want)
        XCTAssertEqual(plain.state.wishes.map(\.id), ["o1", "o2"])
        XCTAssertEqual(AppDestination.placeMap(), .placeMap(focusWishId: nil, filter: .want))
    }

    func test_GH170_TC15_도장첩에서지도로보기를누르면_아이폰은다녀온곳지도를쌓고_뒤로간뒤직접열면가고싶은곳이다() {
        // Given
        let router = AppRouter(dependency: .init(wishRepository: MockWishRepository(), deepLinkStore: StubStampDeepLinkStore()))
        router.mainDidAppear()
        router.selectedTab = .finished
        router.push(.visitedStamps)

        // When
        router.push(.placeMap(filter: .visited))

        // Then
        XCTAssertEqual(router.finishedPath, [.visitedStamps, .placeMap(focusWishId: nil, filter: .visited)])

        // When — 뒤로 가서 싶 탭에서 지도를 직접 연다
        router.finishedPath = []
        router.selectedTab = .wish
        router.push(.placeMap())

        // Then
        XCTAssertEqual(router.wishPath, [.placeMap(focusWishId: nil, filter: .want)])
    }

    // MARK: GH-170 TC16

    func test_GH170_TC16_다녀온곳도장핀을고르면_카드에그위시가보이고_카드탭은이룬위시상세로간다() {
        // Given
        seedTC13()
        let sut = makeSUT(filter: .visited)
        sut.send(.onAppear)

        // When
        sut.send(.selectPin(wishId: "s3"))

        // Then
        XCTAssertEqual(sut.state.selectedWish?.id, "s3")
        XCTAssertEqual(Strings.PlaceMap.visitedDateFormat("26.11.23"), "26.11.23 이룸")

        // When
        sut.send(.tapCard)

        // Then
        XCTAssertEqual(sut.route, .wishDetail(id: "s3", isFinished: true))
    }

    // MARK: GH-170 TC17

    func test_GH170_TC17_도장이0개면_다녀온곳이비어있다() {
        // Given
        wishRepository.fetchWishesResult = [openWish(id: "o1")]
        let sut = makeSUT()
        sut.send(.onAppear)

        // When
        sut.send(.selectFilter(.visited))

        // Then
        XCTAssertTrue(sut.state.isEmpty)
        XCTAssertEqual(Strings.PlaceMap.visitedEmpty, "아직 다녀온 곳이 없어요.\n장소를 붙인 가고 싶은 곳을 이루면 여기 도장이 찍혀요.")
    }

    // MARK: GH-170 TC18

    func test_GH170_TC18_아이패드에서지도로보기를누르면_지도항목이다녀온곳으로열리고_사이드바에서다시고르면가고싶은곳이다() {
        // Given
        let router = AppRouter(dependency: .init(wishRepository: MockWishRepository(), deepLinkStore: StubStampDeepLinkStore()))
        router.mainDidAppear()
        router.setRegularLayout(true)
        router.selectPadSection(.finished)
        router.push(.visitedStamps)
        XCTAssertEqual(router.finishedPath, [.visitedStamps])

        // When
        router.push(.placeMap(filter: .visited))

        // Then
        XCTAssertEqual(router.padSection, .placeMap)
        XCTAssertEqual(router.padPlaceMapFilter, .visited)
        XCTAssertEqual(router.finishedPath, [])

        // When
        router.selectPadSection(.placeMap)

        // Then
        XCTAssertEqual(router.padPlaceMapFilter, .want)
    }

    func test_GH170_TC18_좁은화면에서연다녀온곳지도는_넓은화면으로바뀌어도다녀온곳이고_다시좁히면그대로다() {
        // Given
        let router = AppRouter(dependency: .init(wishRepository: MockWishRepository(), deepLinkStore: StubStampDeepLinkStore()))
        router.mainDidAppear()
        router.selectedTab = .finished
        router.push(.visitedStamps)
        router.push(.placeMap(filter: .visited))

        // When
        router.setRegularLayout(true)

        // Then
        XCTAssertEqual(router.padSection, .placeMap)
        XCTAssertEqual(router.padPlaceMapFilter, .visited)
        XCTAssertEqual(router.finishedPath, [])

        // When
        router.setRegularLayout(false)

        // Then
        XCTAssertEqual(router.wishPath, [.placeMap(focusWishId: nil, filter: .visited)])
    }

    func test_GH170_TC18_다녀온곳목록에서고르면_그도장핀이선택되고_지도가옮긴다() {
        // Given
        seedTC13()
        let sut = makeSUT(filter: .visited)
        sut.send(.onAppear)

        // When
        sut.send(.selectListWish(wishId: "s1"))

        // Then
        XCTAssertEqual(sut.state.selectedWishId, "s1")
        XCTAssertEqual(sut.state.cameraFocus?.wishId, "s1")
    }

    // MARK: GH-170 TC19

    func test_GH170_TC19_필터탭은place_map_filter클릭1건이고_이미고른쪽을다시누르면보내지않는다() {
        // Given
        seedTC13()
        let sut = makeSUT()
        sut.send(.onAppear)

        // When
        sut.send(.selectFilter(.want))
        sut.send(.selectFilter(.visited))
        sut.send(.selectFilter(.visited))
        sut.send(.selectFilter(.want))

        // Then
        let clicks = filterClicks()
        XCTAssertEqual(clicks.count, 2)
        XCTAssertEqual(clicks.map { $0[.type] as? String }, ["visited", "want"])
        XCTAssertEqual(clicks.first?[.objectType] as? LogObjectType, .tab)
        XCTAssertEqual(clickEvents(objectId: .placeMapFilter).first?.screen, .placeMap)
        XCTAssertEqual(LogObjectId.placeMapFilter.rawValue, "place_map_filter")
    }

    func test_GH170_TC19_지도카드탭place_map_wish에_지금필터type이붙는다() {
        // Given
        seedTC13()
        let sut = makeSUT()
        sut.send(.onAppear)

        // When
        sut.send(.selectPin(wishId: "o1"))
        sut.send(.tapCard)
        sut.send(.routeHandled)
        sut.send(.selectFilter(.visited))
        sut.send(.selectPin(wishId: "s1"))
        sut.send(.tapCard)

        // Then
        let types = clickEvents(objectId: .placeMapWish).map { $0.extraParameters?[.type] as? String }
        XCTAssertEqual(types, ["want", "visited"])
    }
}
