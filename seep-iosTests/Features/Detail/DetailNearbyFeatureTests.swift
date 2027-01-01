import XCTest

@testable import seep_ios

private final class StubNearbyDeepLinkStore: ReservedDeepLinkStoring {
    var reservedDeepLink = ""
}

/// 상세 "가는 김에" — 가고 싶은 곳 근처의 다른 싶 (GH-134)
final class DetailNearbyFeatureTests: ViewModelTestCase {
    private var mockRepository: MockWishRepository!
    private var mockStorage: MockWishPhotoStorage!
    private let koLocale = Locale(identifier: "ko_KR")

    /// 성수동 라멘집 (기준 위시 A의 장소)
    private let origin = WishPlace(name: "라멘 하루 성수점", address: "서울 성동구 성수동2가", latitude: 37.5445, longitude: 127.0560)
    /// 위도 1도 ≈ 111,195m (지구 반지름 6,371km)
    private let metersPerLatitudeDegree = 6_371_000 * Double.pi / 180

    override func setUp() {
        super.setUp()
        mockRepository = MockWishRepository()
        mockStorage = MockWishPhotoStorage()
    }

    override func tearDown() {
        mockRepository = nil
        mockStorage = nil
        super.tearDown()
    }

    // MARK: Helpers

    /// 기준 장소에서 북쪽으로 `meters` 떨어진 장소
    private func place(northOf meters: Double, name: String = "근처") -> WishPlace {
        WishPlace(
            name: name,
            address: "서울 성동구",
            latitude: origin.latitude + meters / metersPerLatitudeDegree,
            longitude: origin.longitude
        )
    }

    private func wish(
        id: String,
        category: seep_ios.Category = .wantToGo,
        place: WishPlace?,
        isSuccess: Bool = false,
        photoFileName: String = ""
    ) -> Wish {
        Wish(
            id: id,
            emoji: "📍",
            category: category,
            title: "위시 \(id)",
            isSuccess: isSuccess,
            place: place,
            photoFileName: photoFileName
        )
    }

    private var wishA: Wish { wish(id: "A", place: origin) }

    private func makeViewModel(wish: Wish, locale: Locale? = nil) -> DetailNearbyViewModel {
        let locale = locale ?? koLocale
        return DetailNearbyViewModel(
            config: .init(wish: wish),
            dependency: .init(
                wishRepository: mockRepository,
                photoStorage: mockStorage,
                logManager: logManager,
                locale: { locale }
            )
        )
    }

    private func makeDetailViewModel(wish: Wish) -> WishDetailViewModel {
        mockRepository.fetchWishResult = [wish]
        return WishDetailViewModel(
            config: .init(wishId: wish.id, mode: .fromHome),
            dependency: .init(
                wishRepository: mockRepository,
                notificationManager: MockNotificationManager(),
                logManager: logManager,
                preference: Preference(name: "test-gh134-\(UUID().uuidString)"),
                photoStorage: mockStorage,
                linkMetadataProvider: MockLinkMetadataProvider(),
                linkPreviewCache: MockLinkPreviewCache(),
                calendarManager: MockCalendarManager(),
                nearbyAlertScheduler: MockNearbyAlertScheduler(),
                togetherManager: MockTogetherManager(),
                cheerManager: MockCheerManager()
            )
        )
    }

    private func impressionEvents() -> [any LogEventType] {
        logManager.sentEvents.filter { event in
            event.name == .impression && (event.extraParameters?[.objectId] as? LogObjectId) == .nearbyWishes
        }
    }

    private func scrollEvents() -> [any LogEventType] {
        logManager.sentEvents.filter { $0.name == .nearbyWishesScroll }
    }

    // MARK: GH-134 TC1

    func test_GH134_TC1_250m_600m_1500m위시가있으면_가까운순으로_1km안의2개만보인다() {
        // Given
        mockRepository.fetchWishesResult = [
            wish(id: "D", place: place(northOf: 1500)),
            wish(id: "C", place: place(northOf: 600)),
            wishA,
            wish(id: "B", place: place(northOf: 250))
        ]

        // When
        let sut = makeViewModel(wish: wishA)
        sut.send(.appear(wishA))

        // Then
        XCTAssertTrue(sut.state.isVisible)
        XCTAssertEqual(sut.state.totalCount, 2)
        XCTAssertEqual(sut.state.items.map(\.id), ["B", "C"])
        XCTAssertEqual(sut.state.items.map { sut.distanceLabel($0) }, ["여기서 250m", "여기서 600m"])
        XCTAssertEqual(sut.caption, "1km 안에 있는 다른 가고 싶은 곳이에요.")
    }

    func test_GH134_TC1_상세섹션은_장소바로아래에_가는김에가있다() {
        // Given
        mockRepository.fetchWishesResult = [wishA, wish(id: "B", place: place(northOf: 250))]

        // When
        let sut = makeDetailViewModel(wish: wishA)
        sut.send(.onAppear)

        // Then
        let sections = sut.state.sections
        XCTAssertEqual(sut.nearby?.state.items.map(\.id), ["B"])
        guard let placeIndex = sections.firstIndex(of: .place) else {
            return XCTFail("장소 섹션이 없다")
        }
        XCTAssertEqual(sections[placeIndex + 1], .nearby)
    }

    // MARK: GH-134 TC2

    func test_GH134_TC2_1km안에12개면_가까운10개만보이고_숫자는12다() {
        // Given — 900m 부터 50m 씩 가까워진다
        let nearbyWishes = (0..<12).map { index in
            wish(id: "W\(index)", place: place(northOf: 900 - Double(index) * 50))
        }
        mockRepository.fetchWishesResult = [wishA] + nearbyWishes

        // When
        let sut = makeViewModel(wish: wishA)

        // Then
        XCTAssertEqual(sut.state.totalCount, 12)
        XCTAssertEqual(sut.state.items.count, 10)
        XCTAssertEqual(sut.state.items.map(\.id), (2..<12).reversed().map { "W\($0)" })
    }

    // MARK: GH-134 TC3

    func test_GH134_TC3_완료됐거나_다른카테고리거나_장소가없으면_대상에서빠진다() {
        // Given
        mockRepository.fetchWishesResult = [
            wishA,
            wish(id: "finished", place: place(northOf: 100), isSuccess: true),
            wish(id: "toDo", category: .wantToDo, place: place(northOf: 100)),
            wish(id: "noPlace", place: nil),
            wish(id: "B", place: place(northOf: 300))
        ]

        // When
        let sut = makeViewModel(wish: wishA)

        // Then
        XCTAssertEqual(sut.state.items.map(\.id), ["B"])
        XCTAssertEqual(sut.state.totalCount, 1)
    }

    // MARK: GH-134 TC4

    func test_GH134_TC4_근처대상이0개면_섹션이없다() {
        // Given
        mockRepository.fetchWishesResult = [wishA, wish(id: "far", place: place(northOf: 1200))]

        // When
        let sut = makeDetailViewModel(wish: wishA)
        sut.send(.onAppear)

        // Then
        XCTAssertEqual(sut.nearby?.state.isVisible, false)
        XCTAssertFalse(sut.state.sections.contains(.nearby))
        XCTAssertTrue(sut.state.sections.contains(.place))
    }

    // MARK: GH-134 TC5

    func test_GH134_TC5_장소없는위시_하고싶어요_갖고싶어요_이룬위시면_섹션이없다() {
        // Given
        mockRepository.fetchWishesResult = [wish(id: "B", place: place(northOf: 100))]
        let targets = [
            wish(id: "A", place: nil),
            wish(id: "A", category: .wantToDo, place: origin),
            wish(id: "A", category: .wantToGet, place: origin),
            wish(id: "A", place: origin, isSuccess: true)
        ]

        // When
        let visibilities = targets.map { makeViewModel(wish: $0).state.isVisible }
        let sectionVisibilities = targets.map {
            DetailSectionBuilder.sections(for: $0, hasNearby: true).contains(.nearby)
        }

        // Then
        XCTAssertEqual(visibilities, [false, false, false, false])
        XCTAssertEqual(sectionVisibilities, [false, false, false, false])
    }

    // MARK: GH-134 TC6

    func test_GH134_TC6_거리문구는_50m단위반올림_최소50m_1km_같은곳이다() {
        // Given
        let distances: [Double] = [249, 30, 1000, 0]

        // When
        let labels = distances.map { NearbyDistance.label(meters: $0, locale: koLocale) }

        // Then
        XCTAssertEqual(labels, ["여기서 250m", "여기서 50m", "여기서 1km", "같은 곳이에요"])
    }

    func test_GH134_TC6_같은좌표면_0m로계산되어_같은곳이에요가보인다() {
        // Given
        mockRepository.fetchWishesResult = [wishA, wish(id: "B", place: origin)]

        // When
        let sut = makeViewModel(wish: wishA)

        // Then
        XCTAssertEqual(sut.state.items.first?.meters, 0)
        XCTAssertEqual(sut.state.items.first.map { sut.distanceLabel($0) }, "같은 곳이에요")
    }

    // MARK: GH-134 TC7

    func test_GH134_TC7_카드를누르면_그위시상세로가고_클릭로그가1건전송된다() {
        // Given
        mockRepository.fetchWishesResult = [wishA, wish(id: "B", place: place(northOf: 250))]
        let sut = makeViewModel(wish: wishA)

        mockRepository.fetchWishResult = [wish(id: "B", place: place(northOf: 250))]

        // When
        sut.send(.tapCard(id: "B"))

        // Then
        XCTAssertEqual(sut.route, .wishDetail(id: "B", isFinished: false))
        let events = clickEvents(objectId: .nearbyWishCard)
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.screen, .wishDetail)
        XCTAssertEqual(events.first?.extraParameters?[.objectType] as? LogObjectType, .card)
    }

    func test_GH134_TC7_카드가오래돼그사이지워졌으면_열지않고다시계산한다() {
        // Given
        mockRepository.fetchWishesResult = [wishA, wish(id: "B", place: place(northOf: 250))]
        let sut = makeViewModel(wish: wishA)
        mockRepository.fetchWishesResult = [wishA]
        mockRepository.fetchWishResult = []

        // When
        sut.send(.tapCard(id: "B"))

        // Then
        XCTAssertNil(sut.route)
        XCTAssertFalse(sut.state.isVisible)
        XCTAssertTrue(clickEvents(objectId: .nearbyWishCard).isEmpty)
    }

    // MARK: GH-134 TC8

    func test_GH134_TC8_지도에서보기를누르면_지금위시핀으로지도를열고_클릭로그가1건전송된다() {
        // Given
        mockRepository.fetchWishesResult = [wishA, wish(id: "B", place: place(northOf: 250))]
        let sut = makeViewModel(wish: wishA)

        // When
        sut.send(.tapMap)

        // Then
        XCTAssertEqual(sut.route, .placeMap(focusWishId: "A"))
        let events = clickEvents(objectId: .nearbyWishMap)
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.screen, .wishDetail)
        XCTAssertEqual(events.first?.extraParameters?[.objectType] as? LogObjectType, .button)
    }

    func test_GH134_TC8_지도를핀에맞춰열면_그핀을고르고_카메라를그핀으로옮긴다() {
        // Given
        mockRepository.fetchWishesResult = [wishA, wish(id: "B", place: place(northOf: 250))]
        let sut = PlaceMapScreenViewModel(
            config: .init(focusWishId: "A"),
            dependency: .init(wishRepository: mockRepository, logManager: logManager)
        )

        // When
        sut.send(.onAppear)

        // Then
        XCTAssertEqual(sut.state.selectedWishId, "A")
        XCTAssertEqual(sut.state.cameraFocus?.wishId, "A")
        XCTAssertNil(sut.state.cameraFit)
    }

    func test_GH134_TC8_맞출핀이지도에없으면_전체핀영역으로연다() {
        // Given
        mockRepository.fetchWishesResult = [wish(id: "B", place: place(northOf: 250))]
        let sut = PlaceMapScreenViewModel(
            config: .init(focusWishId: "gone"),
            dependency: .init(wishRepository: mockRepository, logManager: logManager)
        )

        // When
        sut.send(.onAppear)

        // Then
        XCTAssertNil(sut.state.selectedWishId)
        XCTAssertNil(sut.state.cameraFocus)
        XCTAssertEqual(sut.state.cameraFit?.wishIds, ["B"])
    }

    func test_GH134_TC8_아이폰은지도를쌓고_아이패드는지도항목을그핀에맞춰연다() {
        // Given
        let router = AppRouter(dependency: .init(wishRepository: MockWishRepository(), deepLinkStore: StubNearbyDeepLinkStore()))
        router.mainDidAppear()
        router.push(.wishDetail(id: "A", isFinished: false))

        // When — 아이폰
        router.push(.placeMap(focusWishId: "A"))

        // Then
        XCTAssertEqual(router.wishPath, [.wishDetail(id: "A", isFinished: false), .placeMap(focusWishId: "A")])

        // When — 아이패드
        router.setRegularLayout(true)
        router.selectPadSection(.category(.wantToGo))
        router.push(.wishDetail(id: "A", isFinished: false))
        router.push(.placeMap(focusWishId: "A"))

        // Then
        XCTAssertEqual(router.padSection, .placeMap)
        XCTAssertEqual(router.padPlaceMapFocusWishId, "A")

        // When — 사이드바에서 지도를 다시 고르면 맞춘 핀을 비운다
        router.selectPadSection(.placeMap)

        // Then
        XCTAssertNil(router.padPlaceMapFocusWishId)
    }

    func test_GH134_TC8_같은핀으로다시열어도_아이패드지도를새로열어그핀으로옮긴다() {
        // Given
        let router = AppRouter(dependency: .init(wishRepository: MockWishRepository(), deepLinkStore: StubNearbyDeepLinkStore()))
        router.mainDidAppear()
        router.setRegularLayout(true)
        router.push(.placeMap(focusWishId: "A"))
        let firstRequest = router.padPlaceMapRequestId

        // When — 지도에서 A 상세로 갔다가 다시 "지도에서 보기"
        router.push(.wishDetail(id: "A", isFinished: false))
        router.push(.placeMap(focusWishId: "A"))

        // Then
        XCTAssertEqual(router.padPlaceMapFocusWishId, "A")
        XCTAssertNotEqual(router.padPlaceMapRequestId, firstRequest)
        XCTAssertEqual(router.padSectionPath, [])
    }

    func test_GH134_TC8_상세위에연지도는_넓은화면으로바뀌면_지도항목으로옮긴다() {
        // Given — 좁은 화면: 상세 위에 지도
        let router = AppRouter(dependency: .init(wishRepository: MockWishRepository(), deepLinkStore: StubNearbyDeepLinkStore()))
        router.mainDidAppear()
        router.push(.wishDetail(id: "A", isFinished: false))
        router.push(.placeMap(focusWishId: "A"))

        // When
        router.setRegularLayout(true)

        // Then
        XCTAssertEqual(router.padSection, .placeMap)
        XCTAssertEqual(router.padPlaceMapFocusWishId, "A")
        XCTAssertEqual(router.padSectionPath, [])
        XCTAssertEqual(router.wishPath, [])
    }

    // MARK: GH-134 TC9

    func test_GH134_TC9_장소를지우면_가는김에섹션이사라진다() {
        // Given
        mockRepository.fetchWishesResult = [wishA, wish(id: "B", place: place(northOf: 250))]
        let sut = makeDetailViewModel(wish: wishA)
        sut.send(.onAppear)
        XCTAssertTrue(sut.state.sections.contains(.nearby))

        // When
        sut.place?.send(.tapDelete)

        // Then
        XCTAssertFalse(sut.state.sections.contains(.nearby))
        XCTAssertEqual(sut.nearby?.state.isVisible, false)
    }

    func test_GH134_TC9_장소를다른곳으로바꾸면_새좌표기준으로다시계산된다() {
        // Given — B 는 A 근처, C 는 1.5km 떨어진 새 장소 근처
        let newPlace = place(northOf: 1500, name: "서울숲")
        mockRepository.fetchWishesResult = [
            wishA,
            wish(id: "B", place: place(northOf: 250)),
            wish(id: "C", place: place(northOf: 1700))
        ]
        let sut = makeDetailViewModel(wish: wishA)
        sut.send(.onAppear)
        XCTAssertEqual(sut.nearby?.state.items.map(\.id), ["B"])

        // When
        sut.place?.send(.selectPlace(newPlace))

        // Then
        XCTAssertEqual(sut.nearby?.state.items.map(\.id), ["C"])
        XCTAssertTrue(sut.state.sections.contains(.nearby))
    }

    func test_GH134_TC9_근처위시를완료하고상세로돌아오면_대상에서빠진다() {
        // Given
        mockRepository.fetchWishesResult = [wishA, wish(id: "B", place: place(northOf: 250))]
        let sut = makeDetailViewModel(wish: wishA)
        sut.send(.onAppear)
        XCTAssertTrue(sut.state.sections.contains(.nearby))

        // When — B 상세에서 완료하고 돌아왔다
        mockRepository.fetchWishesResult = [wishA, wish(id: "B", place: place(northOf: 250), isSuccess: true)]
        sut.send(.onAppear)

        // Then
        XCTAssertFalse(sut.state.sections.contains(.nearby))
    }

    func test_GH134_TC9_아이패드목록열에서근처위시를완료하면_상세가나타나지않아도_대상에서빠진다() {
        // Given
        mockRepository.fetchWishesResult = [wishA, wish(id: "B", place: place(northOf: 250))]
        let sut = makeDetailViewModel(wish: wishA)
        sut.send(.onAppear)
        XCTAssertTrue(sut.state.sections.contains(.nearby))

        // When — 목록 열에서 B 를 완료해 라우터가 위시 변경을 알린다
        mockRepository.fetchWishesResult = [wishA, wish(id: "B", place: place(northOf: 250), isSuccess: true)]
        sut.send(.wishesChanged)

        // Then
        XCTAssertFalse(sut.state.sections.contains(.nearby))
    }

    // MARK: GH-134 TC10

    func test_GH134_TC10_대상이있으면_상세가처음나타날때_노출로그가1건전송된다() {
        // Given
        mockRepository.fetchWishesResult = [
            wishA,
            wish(id: "B", place: place(northOf: 250)),
            wish(id: "C", place: place(northOf: 600))
        ]
        let sut = makeDetailViewModel(wish: wishA)
        XCTAssertTrue(impressionEvents().isEmpty)

        // When — 나타났다가, 다른 상세에 다녀와 다시 나타난다
        sut.send(.onAppear)
        sut.send(.onAppear)

        // Then
        let events = impressionEvents()
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.screen, .wishDetail)
        XCTAssertEqual(events.first?.extraParameters?[.objectType] as? LogObjectType, .card)
        XCTAssertEqual(events.first?.extraParameters?[.count] as? Int, 2)
    }

    func test_GH134_TC10_대상이0개면_노출로그가전송되지않는다() {
        // Given
        mockRepository.fetchWishesResult = [wishA, wish(id: "far", place: place(northOf: 1200))]
        let sut = makeDetailViewModel(wish: wishA)

        // When
        sut.send(.onAppear)

        // Then
        XCTAssertTrue(impressionEvents().isEmpty)
    }

    // MARK: GH-134 TC11

    func test_GH134_TC11_사진있는위시는사진썸네일_없는위시는이모지배경이다() {
        // Given
        mockStorage.existingFileNames = ["B-photo.jpg"]
        mockStorage.thumbnailResult = CGImage.testImage()
        mockRepository.fetchWishesResult = [
            wishA,
            wish(id: "B", place: place(northOf: 250), photoFileName: "B-photo.jpg"),
            wish(id: "C", place: place(northOf: 600)),
            // 이름만 남고 파일이 없으면 이모지 배경 (GH-36 R-7)
            wish(id: "D", place: place(northOf: 700), photoFileName: "D-missing.jpg")
        ]
        let sut = makeViewModel(wish: wishA)

        // When — 사진 카드가 그릴 크기로 썸네일을 요청한다
        sut.send(.loadThumbnail(wishId: "B", maxPixelSize: 444))
        sut.send(.loadThumbnail(wishId: "C", maxPixelSize: 444))

        // Then
        XCTAssertEqual(sut.state.items.map(\.photoFileName), ["B-photo.jpg", nil, nil])
        XCTAssertNotNil(sut.thumbnails["B"])
        XCTAssertNil(sut.thumbnails["C"])
        XCTAssertEqual(mockStorage.loadThumbnailCalls.map(\.fileName), ["B-photo.jpg"])
    }

    // MARK: GH-134 TC12

    func test_GH134_TC12_캐러셀을넘기면_상세가나타날때마다_처음한번만스크롤로그가전송된다() {
        // Given
        mockRepository.fetchWishesResult = [wishA, wish(id: "B", place: place(northOf: 250))]
        let sut = makeViewModel(wish: wishA)
        sut.send(.appear(wishA))

        // When
        sut.send(.scroll)
        sut.send(.scroll)

        // Then
        XCTAssertEqual(scrollEvents().count, 1)
        XCTAssertEqual(scrollEvents().first?.screen, .wishDetail)

        // When — 다른 상세에 다녀와 다시 나타났다
        sut.send(.appear(wishA))
        sut.send(.scroll)
        sut.send(.scroll)

        // Then
        XCTAssertEqual(scrollEvents().count, 2)
    }

    // MARK: GH-134 TC13

    func test_GH134_TC13_마일지역이면_피트와마일로보인다() {
        // Given
        let usLocale = Locale(identifier: "en_US")

        // When
        let texts = [250.0, 600, 1000].map { NearbyDistance.formatted(meters: $0, locale: usLocale) }

        // Then
        XCTAssertEqual(texts, ["800 ft", "0.4 mi", "0.6 mi"])
    }
}

private extension CGImage {
    /// 1×1 테스트 이미지
    static func testImage() -> CGImage? {
        let context = CGContext(
            data: nil,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
        return context?.makeImage()
    }
}
