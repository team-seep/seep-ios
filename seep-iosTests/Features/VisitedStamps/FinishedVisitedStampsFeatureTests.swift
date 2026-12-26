import XCTest

@testable import seep_ios

/// 연말 회고를 끈 Remote Config 대역
private struct VisitedStubRemoteConfig: RemoteConfigRepository {
    func fetchForceUpdateVersion() async -> Result<String, Error> { .success("") }
    func fetchAndActivate() async {}
    func fetchYearReviewPeriod() -> YearReviewPeriod? { nil }
    func fetchNewYearChallenge() -> NewYearChallenge? { nil }
    func fetchLegacyRealmReimportToken() -> String { "" }
    func fetchSyncEnabled() -> Bool { false }
}

/// 이룬 싶 탭 '다녀온 곳' 카드 (GH-170 R-3)
final class FinishedVisitedStampsFeatureTests: ViewModelTestCase {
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

    private func makeSUT() -> FinishedViewModel {
        FinishedViewModel(dependency: .init(
            wishRepository: wishRepository,
            remoteConfigRepository: VisitedStubRemoteConfig(),
            logManager: logManager,
            notificationManager: MockNotificationManager(),
            linkPreviewCache: MockLinkPreviewCache(),
            photoStorage: MockWishPhotoStorage(),
            now: { F.date(2026, 12, 6) },
            calendar: F.calendar
        ))
    }

    // MARK: GH-170 TC1

    func test_GH170_TC1_장소붙은가고싶은곳을이루면_카드맨앞에그도장이고_1곳1개지역이다() {
        // Given
        wishRepository.fetchAllFinishedWishesResult = [F.stamp(id: "old", region: "서울", finished: F.date(2026, 1, 1))]
        let sut = makeSUT()
        sut.send(.onAppear)

        // When — 새로 이룸
        wishRepository.fetchAllFinishedWishesResult.append(F.stamp(id: "new", place: "성산일출봉", region: "제주", finished: F.date(2026, 12, 5)))
        sut.send(.onAppear)

        // Then
        let summary = try? XCTUnwrap(sut.state.visibleVisitedStamps)
        XCTAssertEqual(summary?.recentStamps.first?.wishId, "new")
        XCTAssertEqual(summary?.recentStamps.first?.placeName, "성산일출봉")
        XCTAssertEqual(summary?.count, 2)
        XCTAssertEqual(summary?.regionCount, 2)
    }

    func test_GH170_TC1_도장이하나면_1곳1개지역이고_최근4개까지만보인다() {
        // Given
        wishRepository.fetchAllFinishedWishesResult = [F.stamp(id: "w1", region: "제주")]
        let sut = makeSUT()

        // When
        sut.send(.onAppear)

        // Then
        XCTAssertEqual(sut.state.visibleVisitedStamps?.count, 1)
        XCTAssertEqual(sut.state.visibleVisitedStamps?.regionCount, 1)
        XCTAssertEqual(Strings.Finished.VisitedCard.titleFormat(1, 1), "다녀온 곳 1곳 · 1개 지역")

        // When — 6개
        wishRepository.fetchAllFinishedWishesResult = (0..<6).map { F.stamp(id: "w\($0)", region: "제주", finished: F.date(2026, 1, $0 + 1)) }
        sut.send(.onAppear)

        // Then
        XCTAssertEqual(sut.state.visibleVisitedStamps?.recentStamps.map(\.wishId), ["w5", "w4", "w3", "w2"])
    }

    // MARK: GH-170 TC2

    func test_GH170_TC2_장소없는가고싶어요와장소붙은하고싶어요만이루면_카드가없다() {
        // Given
        wishRepository.fetchAllFinishedWishesResult = [
            Wish(id: "no-place", category: .wantToGo, finishDate: F.date(2026, 11, 1), isSuccess: true),
            F.stamp(id: "do", category: .wantToDo)
        ]
        let sut = makeSUT()

        // When
        sut.send(.onAppear)

        // Then
        XCTAssertNil(sut.state.visitedStamps)
        XCTAssertNil(sut.state.visibleVisitedStamps)
    }

    // MARK: GH-170 TC3

    func test_GH170_TC3_완료를취소하거나장소를지우면_다시읽을때카드에서빠진다() {
        // Given
        wishRepository.fetchAllFinishedWishesResult = [F.stamp(id: "a", region: "제주"), F.stamp(id: "b", region: "제주")]
        let sut = makeSUT()
        sut.send(.onAppear)
        XCTAssertEqual(sut.state.visibleVisitedStamps?.count, 2)

        // When — a 완료 취소(이룬 목록에서 빠짐), b 장소 지움
        var unplaced = F.stamp(id: "b", region: "제주")
        unplaced.place = nil
        wishRepository.fetchAllFinishedWishesResult = [unplaced]
        sut.send(.onAppear)

        // Then
        XCTAssertNil(sut.state.visibleVisitedStamps)
    }

    // MARK: GH-170 TC9

    func test_GH170_TC9_필터가하고싶어요나갖고싶어요면_카드가숨고_가고싶어요와전체에서는보인다() {
        // Given
        wishRepository.fetchAllFinishedWishesResult = [F.stamp(id: "w1", region: "제주")]
        let sut = makeSUT()
        sut.send(.onAppear)

        // When / Then
        sut.send(.selectFilter(.wantToGet))
        XCTAssertNil(sut.state.visibleVisitedStamps)
        sut.send(.selectFilter(.wantToDo))
        XCTAssertNil(sut.state.visibleVisitedStamps)
        sut.send(.selectFilter(.wantToGo))
        XCTAssertNotNil(sut.state.visibleVisitedStamps)
        sut.send(.selectFilter(nil))
        XCTAssertNotNil(sut.state.visibleVisitedStamps)
    }

    // MARK: GH-170 TC12

    func test_GH170_TC12_다녀온곳카드를탭하면_finished화면visited_stamps클릭1건과_도장첩으로간다() {
        // Given
        wishRepository.fetchAllFinishedWishesResult = [F.stamp(id: "w1", region: "제주")]
        let sut = makeSUT()
        sut.send(.onAppear)

        // When
        sut.send(.tapVisitedStamps)

        // Then
        XCTAssertEqual(sut.route, .push(.visitedStamps))
        let events = clickEvents(objectId: .visitedStamps)
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.screen, .finished)
        XCTAssertEqual(events.first?.extraParameters?[.objectType] as? LogObjectType, .card)
        XCTAssertEqual(LogObjectId.visitedStamps.rawValue, "visited_stamps")
    }
}
