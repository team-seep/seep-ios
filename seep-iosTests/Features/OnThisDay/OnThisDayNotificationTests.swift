import XCTest
import UserNotifications

@testable import seep_ios

/// 기념일 로컬 알림 "n년 전 오늘" (GH-131 R-6 ~ R-8, TC-6 ~ TC-8, TC-13 ~ TC-16)
final class OnThisDayNotificationTests: ViewModelTestCase {
    private var wishRepository: MockWishRepository!
    private var scheduling: MockLocalNotificationScheduling!
    private var preference: Preference!
    private var authorization: NotificationAuthorization = .authorized
    private var now = Date()
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul") ?? .current
        return calendar
    }()

    override func setUp() {
        super.setUp()
        wishRepository = MockWishRepository()
        scheduling = MockLocalNotificationScheduling()
        preference = Preference(name: "test-gh131-on-this-day")
        authorization = .authorized
        now = date(2026, 11, 9, hour: 9)
    }

    override func tearDown() {
        wishRepository = nil
        scheduling = nil
        preference = nil
        super.tearDown()
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)) ?? Date()
    }

    private func finishedWish(id: String, emoji: String = "🌌", title: String = "위시", finishDate: Date, note: String = "") -> Wish {
        Wish(id: id, emoji: emoji, title: title, finishDate: finishDate, isSuccess: true, finishNote: note)
    }

    private func makeScheduler() -> OnThisDayNotificationScheduler {
        let calendar = calendar
        return OnThisDayNotificationScheduler(dependency: .init(
            wishRepository: wishRepository,
            scheduler: scheduling,
            preference: preference,
            authorizationStatus: { [unowned self] in authorization },
            now: { [unowned self] in now },
            calendar: { calendar },
            debounceInterval: .milliseconds(50)
        ))
    }

    /// 예약된 기념일 알림을 울리는 날짜 순으로
    private var onThisDayRequests: [UNNotificationRequest] {
        scheduling.pending.values
            .filter { $0.identifier.hasPrefix("onThisDay-") }
            .sorted { $0.identifier < $1.identifier }
    }

    private func fireComponents(_ request: UNNotificationRequest) -> DateComponents? {
        (request.trigger as? UNCalendarNotificationTrigger)?.dateComponents
    }

    private func wishIds(in request: UNNotificationRequest) -> String? {
        (request.content.userInfo[SavingPlanNotification.deepLinkKey] as? String)
            .flatMap(WidgetDeepLink.init(string:))
            .flatMap { link in
                if case .wish(let id, _) = link { return id }
                return nil
            }
    }

    // MARK: TC-6

    @MainActor
    func test_GH131_TC6_기념일이다른이룬싶5개면_다가오는날짜3개만오전10시로예약된다() async {
        // Given: 오늘 2026-11-09 09시
        wishRepository.fetchAllFinishedWishesResult = [
            finishedWish(id: "yesterday", finishDate: date(2025, 11, 8)), // 다음은 2027-11-08
            finishedWish(id: "jan", finishDate: date(2024, 1, 15)),       // 2027-01-15
            finishedWish(id: "today", finishDate: date(2025, 11, 9)),     // 오늘 10시 (아직 안 지남)
            finishedWish(id: "march", finishDate: date(2023, 3, 3)),      // 2027-03-03
            finishedWish(id: "dec", finishDate: date(2025, 12, 1))        // 2026-12-01
        ]

        // When
        await makeScheduler().refresh()

        // Then
        let requests = onThisDayRequests
        XCTAssertEqual(requests.count, 3)
        XCTAssertEqual(requests.map(wishIds), ["today", "dec", "jan"])
        XCTAssertEqual(requests.compactMap(fireComponents), [
            DateComponents(year: 2026, month: 11, day: 9, hour: 10, minute: 0),
            DateComponents(year: 2026, month: 12, day: 1, hour: 10, minute: 0),
            DateComponents(year: 2027, month: 1, day: 15, hour: 10, minute: 0)
        ])
        XCTAssertTrue(requests.allSatisfy { ($0.trigger as? UNCalendarNotificationTrigger)?.repeats == false })
    }

    @MainActor
    func test_GH131_TC6_오늘10시가지났으면_오늘기념일은내년으로넘어간다() async {
        // Given: 오늘 11시, 오늘이 기념일
        now = date(2026, 11, 9, hour: 11)
        wishRepository.fetchAllFinishedWishesResult = [finishedWish(id: "today", finishDate: date(2025, 11, 9))]

        // When
        await makeScheduler().refresh()

        // Then
        XCTAssertEqual(onThisDayRequests.compactMap(fireComponents), [
            DateComponents(year: 2027, month: 11, day: 9, hour: 10, minute: 0)
        ])
    }

    @MainActor
    func test_GH131_TC6_2월29일에이룬싶은_윤년이아닌해2월28일에예약된다() async {
        // Given
        now = date(2026, 1, 1)
        wishRepository.fetchAllFinishedWishesResult = [finishedWish(id: "leap", finishDate: date(2024, 2, 29))]

        // When
        await makeScheduler().refresh()

        // Then
        XCTAssertEqual(onThisDayRequests.compactMap(fireComponents), [
            DateComponents(year: 2026, month: 2, day: 28, hour: 10, minute: 0)
        ])
    }

    // MARK: TC-7

    @MainActor
    func test_GH131_TC7_완료를취소하거나삭제하면_그위시의기념일알림이빠진다() {
        // Given: 두 위시의 기념일 알림이 예약돼 있다
        let scheduler = makeScheduler()
        let manager = NotificationManager(
            scheduler: scheduling,
            nearbyAlertScheduler: MockNearbyAlertScheduler(),
            onThisDay: scheduler
        )
        let undone = finishedWish(id: "undone", finishDate: date(2025, 11, 20))
        let deleted = finishedWish(id: "deleted", finishDate: date(2025, 12, 1))
        let kept = finishedWish(id: "kept", finishDate: date(2025, 12, 24))
        wishRepository.fetchAllFinishedWishesResult = [undone, deleted, kept]
        scheduler.requestRefresh()
        waitUntil { self.onThisDayRequests.map(self.wishIds) == ["undone", "deleted", "kept"] }

        // When: 완료 취소(다시 예약) — 저장소에서는 더 이상 이룬 싶이 아니다
        wishRepository.fetchAllFinishedWishesResult = [deleted, kept]
        var restored = undone
        restored.isSuccess = false
        manager.reserveNotifications(wish: restored)

        // Then
        waitUntil { self.onThisDayRequests.map(self.wishIds) == ["deleted", "kept"] }

        // When: 삭제
        wishRepository.fetchAllFinishedWishesResult = [kept]
        manager.cancelNotifications(wish: deleted)

        // Then
        waitUntil { self.onThisDayRequests.map(self.wishIds) == ["kept"] }
    }

    func test_GH131_TC7_위시알림을예약하거나지우면_기념일알림다시맞추기를요청한다() {
        // Given
        let refresher = MockOnThisDayNotificationRefreshing()
        let manager = NotificationManager(
            scheduler: scheduling,
            nearbyAlertScheduler: MockNearbyAlertScheduler(),
            onThisDay: refresher
        )
        let wish = finishedWish(id: "wish", finishDate: date(2025, 11, 9))

        // When
        manager.cancelNotifications(wish: wish)
        manager.reserveNotifications(wish: wish)

        // Then
        XCTAssertEqual(refresher.requestRefreshCallCount, 2)
    }

    @MainActor
    func test_GH131_TC7_요청이한꺼번에몰리면_다시맞추기는한번만돈다() {
        // Given: 동기화·선택 삭제처럼 위시마다 요청이 온다
        wishRepository.fetchAllFinishedWishesResult = [finishedWish(id: "a", finishDate: date(2025, 11, 20))]
        let scheduler = makeScheduler()

        // When
        for _ in 0..<20 { scheduler.requestRefresh() }

        // Then
        waitUntil { self.onThisDayRequests.count == 1 }
        RunLoop.current.run(until: Date().addingTimeInterval(0.15))
        XCTAssertEqual(scheduling.removedIdentifiers.count, 1)
    }

    // MARK: TC-8

    @MainActor
    func test_GH131_TC8_그날의싶알림을끄면_예약0개이고기존기념일알림이모두취소된다() async {
        // Given: 켜진 채로 예약돼 있다
        wishRepository.fetchAllFinishedWishesResult = [
            finishedWish(id: "a", finishDate: date(2025, 11, 20)),
            finishedWish(id: "b", finishDate: date(2025, 12, 1))
        ]
        let scheduler = makeScheduler()
        await scheduler.refresh()
        XCTAssertEqual(onThisDayRequests.count, 2)

        // When
        preference.isOnThisDayNotificationOn = false
        let requests = await scheduler.refresh()

        // Then
        XCTAssertTrue(requests.isEmpty)
        XCTAssertTrue(onThisDayRequests.isEmpty)
        XCTAssertEqual(scheduling.removedIdentifiers.last, ["onThisDay-0", "onThisDay-1", "onThisDay-2"])
    }

    func test_GH131_TC8_그날의싶알림은_기본으로켜져있다() {
        XCTAssertTrue(Preference(name: "test-gh131-default").isOnThisDayNotificationOn)
    }

    // MARK: TC-14

    func test_GH131_TC14_하나면_n년전오늘이모지와_소감유무에따른본문이고_그위시상세로연다() {
        // Given
        let withNote = OnThisDayEntry(
            wish: finishedWish(id: "aurora", emoji: "🌌", title: "오로라 보러 가기", finishDate: date(2025, 11, 9), note: "초록색"),
            yearsAgo: 1,
            finishDay: date(2025, 11, 9)
        )
        let withoutNote = OnThisDayEntry(
            wish: finishedWish(id: "guitar", emoji: "🎸", title: "기타 치기", finishDate: date(2023, 11, 9)),
            yearsAgo: 3,
            finishDay: date(2023, 11, 9)
        )

        // When
        let noteContent = OnThisDayNotification.makeContent(entries: [withNote])
        let plainContent = OnThisDayNotification.makeContent(entries: [withoutNote])

        // Then
        XCTAssertEqual(noteContent?.title, "1년 전 오늘 🌌")
        XCTAssertEqual(noteContent?.body, "'오로라 보러 가기' 이룬 날이에요. 그날 남긴 한 줄을 다시 볼까요?")
        XCTAssertEqual(
            noteContent?.userInfo[SavingPlanNotification.deepLinkKey] as? String,
            WidgetDeepLink.wish(id: "aurora", source: .onThisDayNotification).url?.absoluteString
        )
        XCTAssertEqual(plainContent?.title, "3년 전 오늘 🎸")
        XCTAssertEqual(plainContent?.body, "'기타 치기' 이룬 날이에요. 그날을 다시 볼까요?")
    }

    @MainActor
    func test_GH131_TC14_같은날여러개면_최근해위시외n개로묶은알림하나다() async {
        // Given: 2026-11-20에 기념일인 싶 3개
        wishRepository.fetchAllFinishedWishesResult = [
            finishedWish(id: "old", title: "마라톤", finishDate: date(2021, 11, 20)),
            finishedWish(id: "recent", emoji: "🌌", title: "오로라 보러 가기", finishDate: date(2025, 11, 20)),
            finishedWish(id: "mid", title: "기타", finishDate: date(2023, 11, 20))
        ]

        // When
        await makeScheduler().refresh()

        // Then
        let requests = onThisDayRequests
        XCTAssertEqual(requests.count, 1)
        XCTAssertEqual(requests.first?.content.title, "1년 전 오늘 🌌")
        XCTAssertEqual(requests.first?.content.body, "'오로라 보러 가기' 외 2개를 이룬 날이에요. 그날을 다시 볼까요?")
        XCTAssertEqual(requests.first.flatMap(wishIds), "recent")
    }

    // MARK: TC-15

    @MainActor
    func test_GH131_TC15_기념일알림으로상세가열리면_on_this_day_notification클릭로그가1건간다() throws {
        // Given: 실행 중, 이룬 싶의 기념일 알림
        let wish = finishedWish(id: "aurora", finishDate: date(2025, 11, 9))
        let repository = MockWishRepository()
        repository.fetchWishResult = [wish]
        let deepLinkStore = Preference(name: "test-gh131-router-\(UUID().uuidString)")
        let router = AppRouter(dependency: .init(wishRepository: repository, deepLinkStore: deepLinkStore))
        router.mainDidAppear()
        let entry = OnThisDayEntry(wish: wish, yearsAgo: 1, finishDay: date(2025, 11, 9))
        let userInfo = try XCTUnwrap(OnThisDayNotification.makeContent(entries: [entry])?.userInfo)

        // When
        let opened = NotificationDeepLinkOpener(router: router, logManager: logManager).open(userInfo: userInfo)

        // Then: 이룬 싶 탭의 상세가 열린다 (TC-11 자동화와 같은 경로)
        XCTAssertEqual(opened, .wish(id: "aurora", source: .onThisDayNotification))
        XCTAssertEqual(router.selectedTab, .finished)
        XCTAssertEqual(router.finishedPath, [.wishDetail(id: "aurora", isFinished: true)])
        let events = clickEvents(objectId: .onThisDayNotification)
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.screen, .wishDetail)
        XCTAssertEqual(events.first?.extraParameters?[.objectType] as? LogObjectType, .notification)
    }

    // MARK: TC-16

    @MainActor
    func test_GH131_TC16_알림권한이없으면_기념일알림을예약하지않는다() async {
        // Given
        authorization = .denied
        wishRepository.fetchAllFinishedWishesResult = [finishedWish(id: "a", finishDate: date(2025, 11, 20))]

        // When
        let requests = await makeScheduler().refresh()

        // Then
        XCTAssertTrue(requests.isEmpty)
        XCTAssertTrue(onThisDayRequests.isEmpty)
    }
}
