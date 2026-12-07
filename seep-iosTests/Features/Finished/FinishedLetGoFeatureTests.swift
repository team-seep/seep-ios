import XCTest

@testable import seep_ios

/// 이룬 싶 탭 [이룬 싶 | 보내준 싶] 전환·보내준 싶 목록 (GH-132 R-6, R-7)
final class FinishedLetGoFeatureTests: ViewModelTestCase {
    private var repository: MockWishRepository!
    private var notificationManager: MockNotificationManager!
    private var calendar = Calendar(identifier: .gregorian)

    override func setUp() {
        super.setUp()
        repository = MockWishRepository()
        notificationManager = MockNotificationManager()
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul") ?? .current
    }

    override func tearDown() {
        repository = nil
        notificationManager = nil
        super.tearDown()
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? Date()
    }

    private func letGoWish(
        id: String,
        emoji: String = "🎸",
        title: String = "위시",
        at: Date,
        reason: LetGoReason? = nil,
        note: String = "",
        category: seep_ios.Category = .wantToDo
    ) -> Wish {
        Wish(id: id, emoji: emoji, category: category, title: title, letGo: WishLetGo(at: at, reason: reason, note: note))
    }

    private func makeSut() -> FinishedViewModel {
        let now = date(2026, 11, 20)
        return FinishedViewModel(dependency: .init(
            wishRepository: repository,
            remoteConfigRepository: StubRemoteConfigRepository(period: nil),
            logManager: logManager,
            notificationManager: notificationManager,
            preference: Preference(name: "test-gh132-finished-\(UUID().uuidString)"),
            linkPreviewCache: MockLinkPreviewCache(),
            photoStorage: MockWishPhotoStorage(),
            now: { now },
            calendar: calendar
        ))
    }

    private func load(letGo wishes: [Wish], finished: [Wish] = []) -> FinishedViewModel {
        repository.fetchLetGoWishesResult = wishes
        repository.fetchWishResult = wishes
        repository.fetchAllFinishedWishesResult = finished
        let sut = makeSut()
        sut.send(.onAppear)
        return sut
    }

    // MARK: TC-7

    func test_GH132_TC7_보낸위시가0개면_전환이없고_보내준싶을골라도무시한다() {
        // Given
        let sut = load(letGo: [])

        // When
        sut.send(.selectList(.letGo))

        // Then
        XCTAssertFalse(sut.state.isListSwitchVisible)
        XCTAssertEqual(sut.state.list, .finished)
        XCTAssertTrue(clickEvents(objectId: .letGoList).isEmpty)
    }

    func test_GH132_TC7_보낸위시가1개이상이면_전환이보이고_개수가맞다() {
        // Given / When
        let sut = load(
            letGo: [letGoWish(id: "a", at: date(2026, 11, 2))],
            finished: [Wish(id: "f1", finishDate: date(2026, 10, 1), isSuccess: true), Wish(id: "f2", finishDate: date(2026, 10, 2), isSuccess: true)]
        )

        // Then
        XCTAssertTrue(sut.state.isListSwitchVisible)
        XCTAssertEqual(sut.state.letGoCount, 1)
        XCTAssertEqual(sut.state.totalCount, 2)
        XCTAssertEqual(Strings.Finished.Switch.finishedFormat(sut.state.totalCount), "이룬 싶 2")
        XCTAssertEqual(Strings.Finished.Switch.letGoFormat(sut.state.letGoCount), "보내준 싶 1")
    }

    func test_GH132_TC7_마지막보내준싶을꺼내면_전환이사라지고_이룬싶으로돌아간다() {
        // Given
        let sut = load(letGo: [letGoWish(id: "a", at: date(2026, 11, 2))])
        sut.send(.selectList(.letGo))
        XCTAssertEqual(sut.state.list, .letGo)

        // When
        sut.send(.restoreLetGoWish(id: "a"))

        // Then
        XCTAssertFalse(sut.state.isListSwitchVisible)
        XCTAssertEqual(sut.state.list, .finished)
        XCTAssertEqual(sut.route, .restored(toast: "다시 꺼냈어요", category: .wantToDo))
        XCTAssertEqual(notificationManager.reservedWishes.map(\.id), ["a"])
    }

    // MARK: TC-8

    func test_GH132_TC8_11월2개9월1개면_월별2묶음_최근순이고_줄문구가R6대로다() {
        // Given
        let sut = load(letGo: [
            letGoWish(id: "sep", emoji: "🏄", title: "서핑", at: date(2026, 9, 14)),
            letGoWish(id: "nov-early", emoji: "🎸", title: "기타", at: date(2026, 11, 2), reason: .changedMind, note: "다른 게 더 좋아"),
            letGoWish(id: "nov-late", emoji: "✈️", title: "제주", at: date(2026, 11, 18), reason: .notNow)
        ])

        // When
        let sections = sut.state.letGoSections

        // Then
        XCTAssertEqual(sections.map(\.id), ["2026-11", "2026-09"])
        XCTAssertEqual(sections.map(\.title), [
            DisplayDate.yearMonth(year: 2026, month: 11, calendar: calendar),
            DisplayDate.yearMonth(year: 2026, month: 9, calendar: calendar)
        ])
        XCTAssertEqual(sections.first?.rows.map(\.id), ["nov-late", "nov-early"])
        XCTAssertEqual(sections.last?.rows.map(\.id), ["sep"])
        let early = sections.first?.rows.last
        XCTAssertEqual(early?.emoji, "🎸")
        XCTAssertEqual(early?.title, "기타")
        XCTAssertEqual(early?.subtitle, "2일 보냄 · 마음이 바뀌었어요")
        XCTAssertEqual(early?.note, "“다른 게 더 좋아”")
        XCTAssertEqual(sections.first?.rows.first?.subtitle, "18일 보냄 · 지금은 때가 아니에요")
        XCTAssertNil(sections.first?.rows.first?.note)
        XCTAssertEqual(sections.last?.rows.first?.subtitle, "14일 보냄", "칩이 없으면 날짜만")
    }

    func test_GH132_TC8_머리말은_보내준개수를말한다() {
        XCTAssertEqual(Strings.Finished.LetGo.headlineFormat(3), "그동안 보내준 싶\n3개예요")
        XCTAssertEqual(Strings.Finished.LetGo.headlineCountFormat(3), "3개")
    }

    func test_GH132_TC8_줄을누르면_이룬싶상세로연다() {
        // Given
        let sut = load(letGo: [letGoWish(id: "a", at: date(2026, 11, 2))])

        // When
        sut.send(.tapLetGoWish(id: "a"))

        // Then
        XCTAssertEqual(sut.route, .push(.wishDetail(id: "a", isFinished: true)))
    }

    func test_GH132_TC8_완전히지우기는_확인뒤에지우고_알림을한번더지운다() {
        // Given
        let sut = load(letGo: [letGoWish(id: "a", at: date(2026, 11, 2)), letGoWish(id: "b", at: date(2026, 11, 3))])

        // When
        sut.send(.tapDeleteLetGoWish(id: "a"))

        // Then
        XCTAssertEqual(sut.state.deleteLetGoWish?.id, "a")
        XCTAssertTrue(repository.deleteWishCalledIds.isEmpty)

        // When
        sut.send(.confirmDeleteLetGoWish)

        // Then
        XCTAssertNil(sut.state.deleteLetGoWish)
        XCTAssertEqual(repository.deleteWishCalledIds, ["a"])
        XCTAssertEqual(notificationManager.cancelledWishes.map(\.id), ["a"])
        XCTAssertEqual(sut.state.letGoCount, 1)
        XCTAssertEqual(sut.route, .deleted(wishId: "a"), "아이패드 상세 열에 떠 있으면 닫게 알린다")
    }

    // MARK: TC-10

    func test_GH132_TC10_보내준싶전환을누르면_let_go_list탭로그가1건전송된다() {
        // Given
        let sut = load(letGo: [letGoWish(id: "a", at: date(2026, 11, 2))])

        // When: 이미 고른 쪽을 다시 누르면 보내지 않는다
        sut.send(.selectList(.letGo))
        sut.send(.selectList(.letGo))
        sut.send(.selectList(.finished))

        // Then
        let clicks = clickEvents(objectId: .letGoList)
        XCTAssertEqual(clicks.count, 1)
        XCTAssertEqual(clicks.first?.screen, .finished)
        XCTAssertEqual(clicks.first?.extraParameters?[.objectType] as? LogObjectType, .tab)
    }

    func test_GH132_TC10_이룬싶탭에서다시꺼내면_restore_let_go_wish가finished로1건전송된다() {
        // Given
        let sut = load(letGo: [letGoWish(id: "a", at: date(2026, 11, 2))])

        // When
        sut.send(.restoreLetGoWish(id: "a"))

        // Then
        let clicks = clickEvents(objectId: .restoreLetGoWish)
        XCTAssertEqual(clicks.count, 1)
        XCTAssertEqual(clicks.first?.screen, .finished)
    }
}
