import XCTest

@testable import seep_ios

/// 날짜 없는 싶의 "담은 지 n년" 뱃지·상세 보조 문구 (GH-133)
final class HomeWaitingSinceFeatureTests: HomeFeatureTestCase {
    private var calendar: Calendar!
    /// 2026-12-12 15:00 KST
    private var now: Date!
    private let korean = Locale(identifier: "ko_KR")

    override func setUp() {
        super.setUp()
        calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul") ?? .current
        now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 15))
    }

    override func tearDown() {
        calendar = nil
        now = nil
        super.tearDown()
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 9) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)) ?? now
    }

    /// 오늘 09:00 에서 days 일 전
    private func daysAgo(_ days: Int) -> Date {
        let today = date(2026, 12, 12)
        return calendar.date(byAdding: .day, value: -days, to: today) ?? today
    }

    private func noDateWish(_ id: String = "w", createdAt: Date) -> Wish {
        Wish(id: id, title: "기타로 노래 한 곡 치기", createdAt: createdAt)
    }

    private func item(_ wish: Wish) -> HomeWishItem {
        HomeWishItem(wish: wish, photoStorage: photoStorage, now: now, calendar: calendar)
    }

    private func badgeText(_ wish: Wish) -> String? {
        item(wish).waitingSince?.badgeText
    }

    private func detailDateText(_ wish: Wish) -> String? {
        WishDetailSummary(wish: wish, now: now, calendar: calendar, locale: korean).ddayLine.dateText
    }

    private func loadedSut(_ wishes: [Wish]) -> HomeViewModel {
        let now = self.now ?? Date()
        let sut = makeSut(now: { now }, calendar: calendar)
        load(sut, wishes: wishes)
        return sut
    }

    private func impressionEvents(objectId: LogObjectId) -> [any LogEventType] {
        logManager.sentEvents.filter { event in
            event.name == .impression && (event.extraParameters?[.objectId] as? LogObjectId) == objectId
        }
    }

    // MARK: GH-133 TC1~TC4

    func test_GH133_TC1_오늘담은날짜없는싶이면_오늘담음() {
        XCTAssertEqual(badgeText(noDateWish(createdAt: date(2026, 12, 12, hour: 0))), "오늘 담음")
        XCTAssertEqual(badgeText(noDateWish(createdAt: date(2026, 12, 12, hour: 14))), "오늘 담음")
    }

    func test_GH133_TC1_담은시각이미래여도_오늘담음() {
        XCTAssertEqual(badgeText(noDateWish(createdAt: date(2026, 12, 13))), "오늘 담음")
    }

    func test_GH133_TC2_12일전에담았으면_담은지12일() {
        XCTAssertEqual(badgeText(noDateWish(createdAt: daysAgo(12))), "담은 지 12일")
    }

    func test_GH133_TC2_어제밤에담았으면_담은지1일() {
        // 경과는 시각이 아니라 날짜로 센다
        XCTAssertEqual(badgeText(noDateWish(createdAt: date(2026, 12, 11, hour: 23))), "담은 지 1일")
    }

    func test_GH133_TC3_29일전은_담은지29일_30일전은_담은지1개월() {
        XCTAssertEqual(badgeText(noDateWish(createdAt: daysAgo(29))), "담은 지 29일")
        XCTAssertEqual(badgeText(noDateWish(createdAt: daysAgo(30))), "담은 지 1개월")
    }

    func test_GH133_TC3_30일이달력1개월이안돼도_담은지1개월() {
        // 1월 1일 → 1월 31일은 30일이지만 달력으로는 0개월이다
        let elapsed = WaitingSince(createdAt: date(2026, 1, 1), now: date(2026, 1, 31), calendar: calendar).elapsed
        XCTAssertEqual(elapsed, .months(1))
    }

    func test_GH133_TC4_364일전은_담은지11개월_2년3개월전은_담은지2년() {
        XCTAssertEqual(badgeText(noDateWish(createdAt: daysAgo(364))), "담은 지 11개월")
        XCTAssertEqual(badgeText(noDateWish(createdAt: date(2024, 9, 12))), "담은 지 2년")
    }

    func test_GH133_TC4_딱1년전이면_담은지1년() {
        XCTAssertEqual(badgeText(noDateWish(createdAt: date(2025, 12, 12))), "담은 지 1년")
    }

    // MARK: GH-133 TC5

    func test_GH133_TC5_날짜있는싶_먼훗날_기간기한은_경과문구가없다() {
        let created = daysAgo(400)
        let dated = Wish(id: "d", title: "D-23", endDate: date(2027, 1, 4), createdAt: created)
        let farFuture = Wish(id: "f", title: "먼훗날", endDate: date(2028, 6, 1), createdAt: created)
        let thisYear = Wish(id: "y", title: "올해 안", endDate: date(2026, 12, 31), deadlineKind: .year, createdAt: created)

        XCTAssertNil(item(dated).waitingSince)
        XCTAssertNil(item(farFuture).waitingSince)
        XCTAssertNil(item(thisYear).waitingSince)
        XCTAssertEqual(DdayBadgeStyle(wish: dated, today: now, calendar: calendar).kind, .relaxed(days: 23))
    }

    // MARK: GH-133 TC6

    func test_GH133_TC6_날짜없는이룬싶은_홈과상세에경과문구가없다() {
        let finished = Wish(id: "s", title: "이룸", isSuccess: true, createdAt: date(2024, 11, 5))

        XCTAssertNil(item(finished).waitingSince)
        XCTAssertNil(detailDateText(finished))
        XCTAssertEqual(WishDetailSummary(wish: finished, now: now, calendar: calendar, locale: korean).ddayLine.text, "일정없음")
    }

    // MARK: GH-133 TC7

    func test_GH133_TC7_2024년11월에담은날짜없는싶_상세에_담았어요2년째() {
        let summary = WishDetailSummary(wish: noDateWish(createdAt: date(2024, 11, 5)), now: now, calendar: calendar, locale: korean)

        XCTAssertEqual(summary.ddayLine.text, "일정없음")
        XCTAssertEqual(summary.ddayLine.tone, .later)
        XCTAssertTrue(summary.ddayLine.isWord)
        XCTAssertEqual(summary.ddayLine.dateText, "2024년 11월에 담았어요 · 2년째")
        // 단어 줄이라 상단 바에는 붙지 않는다 (GH-59 R-8)
        XCTAssertNil(summary.navigationDday)
    }

    // MARK: GH-133 TC8

    func test_GH133_TC8_수정에서날짜를정하면_홈뱃지가Dn으로바뀐다() {
        // Given
        let wish = noDateWish(createdAt: daysAgo(100))
        let sut = loadedSut([wish])
        XCTAssertEqual(sut.state.items.first?.waitingSince?.badgeText, "담은 지 3개월")

        // When
        var dated = wish
        dated.endDate = date(2027, 1, 4)
        repository.fetchWishesResult = [dated]
        sut.send(.wishesChanged)

        // Then
        XCTAssertNil(sut.state.items.first?.waitingSince)
        let style = sut.state.items.first.map { DdayBadgeStyle(wish: $0.wish, today: now, calendar: calendar) }
        XCTAssertEqual(style?.text(farFuture: "", noDate: ""), "D-23")
    }

    // MARK: GH-133 TC9, TC10

    func test_GH133_TC9_경과뱃지가보이는홈이나타나면_노출1건_count는경과뱃지수() {
        // When
        _ = loadedSut([
            noDateWish("a", createdAt: daysAgo(0)),
            noDateWish("b", createdAt: daysAgo(400)),
            Wish(id: "c", title: "D-23", endDate: date(2027, 1, 4)),
        ])

        // Then
        let events = impressionEvents(objectId: .waitingSinceBadge)
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.screen, .home)
        XCTAssertEqual(events.first?.extraParameters?[.objectType] as? LogObjectType, .card)
        XCTAssertEqual(events.first?.extraParameters?[.count] as? Int, 2)
    }

    func test_GH133_TC9_같은진입에서다시읽으면_안보내고_다시나타나면_또보낸다() {
        // Given
        let sut = loadedSut([noDateWish(createdAt: daysAgo(12))])

        // When
        sut.send(.wishesChanged)
        sut.send(.selectCategory(.wantToGet))

        // Then
        XCTAssertEqual(impressionEvents(objectId: .waitingSinceBadge).count, 1)

        // When
        sut.send(.onAppear)

        // Then
        XCTAssertEqual(impressionEvents(objectId: .waitingSinceBadge).count, 2)
    }

    func test_GH133_TC9_홈이숨은채다시읽어처음경과뱃지가생겨도_보내지않고_나타날때1건() {
        // Given
        let dated = Wish(id: "c", title: "D-23", endDate: date(2027, 1, 4))
        let sut = loadedSut([dated])

        // When: 상세에서 날짜를 지워 홈이 숨은 채 다시 읽는다
        var undated = dated
        undated.endDate = nil
        repository.fetchWishesResult = [undated]
        sut.send(.wishesChanged)

        // Then
        XCTAssertTrue(impressionEvents(objectId: .waitingSinceBadge).isEmpty)

        // When: 홈으로 돌아온다
        sut.send(.onAppear)

        // Then
        XCTAssertEqual(impressionEvents(objectId: .waitingSinceBadge).count, 1)
    }

    func test_GH133_TC10_경과뱃지가없는홈은_노출을보내지않는다() {
        // When
        _ = loadedSut([
            Wish(id: "c", title: "D-23", endDate: date(2027, 1, 4)),
            Wish(id: "s", title: "이룸", isSuccess: true, createdAt: daysAgo(30)),
        ])

        // Then
        XCTAssertTrue(impressionEvents(objectId: .waitingSinceBadge).isEmpty)
    }

    // MARK: GH-133 TC11

    func test_GH133_TC11_경과뱃지가달린싶만_누르면_클릭1건() {
        // Given
        let waiting = noDateWish("a", createdAt: daysAgo(12))
        let dated = Wish(id: "c", title: "D-23", endDate: date(2027, 1, 4))
        let sut = loadedSut([waiting, dated])

        // When
        sut.send(.tapWish(dated))

        // Then
        XCTAssertTrue(clickEvents(objectId: .waitingSinceWish).isEmpty)

        // When
        sut.send(.tapWish(waiting))

        // Then
        let events = clickEvents(objectId: .waitingSinceWish)
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.screen, .home)
        XCTAssertEqual(events.first?.extraParameters?[.objectType] as? LogObjectType, .card)
    }

    func test_GH133_TC11_선택모드에서누르면_클릭을보내지않는다() {
        // Given
        let waiting = noDateWish("a", createdAt: daysAgo(12))
        let sut = loadedSut([waiting])
        sut.send(.tapSelect)

        // When
        sut.send(.tapWish(waiting))

        // Then
        XCTAssertTrue(clickEvents(objectId: .waitingSinceWish).isEmpty)
    }

    // MARK: GH-133 TC12

    func test_GH133_TC12_상세보조문구_오늘_12일_5개월() {
        XCTAssertEqual(detailDateText(noDateWish(createdAt: daysAgo(0))), "오늘 담았어요")
        XCTAssertEqual(detailDateText(noDateWish(createdAt: daysAgo(12))), "2026년 11월에 담았어요 · 12일째")
        XCTAssertEqual(detailDateText(noDateWish(createdAt: date(2026, 7, 1))), "2026년 7월에 담았어요 · 5개월째")
    }

    // MARK: GH-133 TC13

    func test_GH133_TC13_보내준싶은_보낸날만보인다() {
        let letGo = WishLetGo(at: date(2026, 12, 1), reason: nil, note: "")
        let wish = Wish(id: "l", title: "보냄", letGo: letGo, createdAt: date(2024, 11, 5))
        let summary = WishDetailSummary(wish: wish, now: now, calendar: calendar, locale: korean)

        XCTAssertNil(item(wish).waitingSince)
        XCTAssertEqual(summary.ddayLine.tone, .letGo)
        XCTAssertNil(summary.ddayLine.dateText)
    }
}
