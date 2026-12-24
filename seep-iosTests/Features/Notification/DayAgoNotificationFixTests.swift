import UserNotifications
import XCTest

@testable import seep_ios

/// 1일 전·2일 전 알림이 기한 뒤로 예약되던 버그와, 이미 잘못 걸린 예약을 한 번 고치는 일 (GH-211).
/// 실제 `NotificationManager`에 가짜 스케줄러를 넣어 예약 요청의 날짜를 본다
final class DayAgoNotificationFixTests: XCTestCase {
    private var scheduler: MockLocalNotificationScheduling!
    private var manager: NotificationManager!
    private var repository: WishRepositoryImpl!
    private var preference: Preference!
    private var now = Date()

    override func setUpWithError() throws {
        try super.setUpWithError()
        now = date(2026, 12, 23, 9, 0)
        scheduler = MockLocalNotificationScheduling()
        manager = NotificationManager(
            scheduler: scheduler,
            nearbyAlertScheduler: MockNearbyAlertScheduler(),
            onThisDay: MockOnThisDayNotificationRefreshing(),
            now: { [unowned self] in self.now }
        )
        repository = WishRepositoryImpl(database: try AppDatabase.makeInMemory())
        preference = Preference(name: "DayAgoNotificationFixTests")
    }

    override func tearDown() {
        scheduler = nil
        manager = nil
        repository = nil
        preference = nil
        super.tearDown()
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
        let components = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)
        return Calendar.current.date(from: components) ?? .distantPast
    }

    private func makeWish(
        id: String = "wish",
        deadline: Date?,
        types: [SeepNotification.NotificationType],
        isSuccess: Bool = false,
        letGo: WishLetGo? = nil
    ) -> Wish {
        Wish(
            id: id,
            title: "제주도",
            endDate: deadline,
            notifications: types.map {
                SeepNotification(id: Self.notificationId(id, $0), type: $0, time: date(2026, 1, 1, 11, 0))
            },
            isSuccess: isSuccess,
            letGo: letGo
        )
    }

    /// 앱처럼 UUID 인 알림 id. 위시·종류마다 늘 같다
    private static func notificationId(_ wishId: String, _ type: SeepNotification.NotificationType) -> String {
        let hex = "\(wishId)-\(type.rawValue)".utf8.reduce(UInt64(5381)) { ($0 &* 33) ^ UInt64($1) }
        return String(format: "00000000-0000-4000-8000-%012llX", hex & 0xFFFF_FFFF_FFFF)
    }

    private func trigger(_ id: String) -> UNCalendarNotificationTrigger? {
        scheduler.pending[id]?.trigger as? UNCalendarNotificationTrigger
    }

    private func assertFires(
        _ id: String,
        at expected: Date,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let trigger = try XCTUnwrap(trigger(id), file: file, line: line)
        XCTAssertFalse(trigger.repeats, file: file, line: line)
        XCTAssertEqual(Calendar.current.date(from: trigger.dateComponents), expected, file: file, line: line)
    }

    /// v2.13.0이 걸어 둔 예약
    private func seedPending(_ id: String, at fireDate: Date) {
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fireDate)
        scheduler.add(request: UNNotificationRequest(
            identifier: id,
            content: UNMutableNotificationContent(),
            trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        ))
    }

    @MainActor
    private func runFix(repository: WishRepository? = nil, hasImportError: Bool = false) async -> Int {
        await DayAgoNotificationFix(dependency: .init(
            wishRepository: repository ?? self.repository,
            notificationManager: manager,
            preference: preference,
            hasImportError: { hasImportError }
        )).run()
    }

    // MARK: GH-211 TC1

    func test_GH211_TC1_1일전알림은_기한하루전에예약된다() throws {
        // Given: 평범한 날, 월 경계, 윤년 2월, 연 경계
        let cases = [
            (date(2027, 1, 20, 0, 0), date(2027, 1, 19, 11, 0)),
            (date(2027, 3, 1, 0, 0), date(2027, 2, 28, 11, 0)),
            (date(2028, 3, 1, 0, 0), date(2028, 2, 29, 11, 0)),
            (date(2027, 1, 1, 0, 0), date(2026, 12, 31, 11, 0))
        ]
        for (deadline, expected) in cases {
            // When
            manager.reserveNotifications(wish: makeWish(deadline: deadline, types: [.dayAgo]))

            // Then
            try assertFires(Self.notificationId("wish", .dayAgo), at: expected)
        }
    }

    // MARK: GH-211 TC2

    func test_GH211_TC2_2일전알림은_기한이틀전에예약된다() throws {
        // Given
        let cases = [
            (date(2027, 1, 20, 0, 0), date(2027, 1, 18, 11, 0)),
            (date(2027, 3, 1, 0, 0), date(2027, 2, 27, 11, 0)),
            (date(2027, 1, 1, 0, 0), date(2026, 12, 30, 11, 0))
        ]
        for (deadline, expected) in cases {
            // When
            manager.reserveNotifications(wish: makeWish(deadline: deadline, types: [.twoDayAgo]))

            // Then
            try assertFires(Self.notificationId("wish", .twoDayAgo), at: expected)
        }
    }

    // MARK: GH-211 TC3

    func test_GH211_TC3_당일_일주일전_매일알림은_그대로예약된다() throws {
        // Given
        let wish = makeWish(deadline: date(2027, 1, 3, 0, 0), types: [.targetDay, .weekAgo, .everyDay])

        // When
        manager.reserveNotifications(wish: wish)

        // Then
        try assertFires(Self.notificationId("wish", .targetDay), at: date(2027, 1, 3, 11, 0))
        try assertFires(Self.notificationId("wish", .weekAgo), at: date(2026, 12, 27, 11, 0))
        let everyDay = try XCTUnwrap(trigger(Self.notificationId("wish", .everyDay)))
        XCTAssertTrue(everyDay.repeats)
        XCTAssertEqual(everyDay.dateComponents.hour, 11)
        XCTAssertEqual(everyDay.dateComponents.minute, 0)
        XCTAssertNil(everyDay.dateComponents.day)
    }

    func test_GH211_TC3_기한이지나도_매일알림은남는다() {
        // Given
        let wish = makeWish(deadline: date(2026, 12, 1, 0, 0), types: [.targetDay, .everyDay])

        // When
        manager.reserveNotifications(wish: wish)

        // Then
        XCTAssertEqual(Array(scheduler.pending.keys), [Self.notificationId("wish", .everyDay)])
    }

    // MARK: GH-211 TC4

    func test_GH211_TC4_업데이트뒤첫실행에_잘못걸린예약이맞는날짜로바뀐다() async throws {
        // Given: v2.13.0은 기한 하루 뒤·이틀 뒤로 걸어 뒀다
        _ = repository.addWish(makeWish(deadline: date(2027, 1, 20, 0, 0), types: [.dayAgo, .twoDayAgo, .targetDay]))
        seedPending(Self.notificationId("wish", .dayAgo), at: date(2027, 1, 21, 11, 0))
        seedPending(Self.notificationId("wish", .twoDayAgo), at: date(2027, 1, 22, 11, 0))
        seedPending(Self.notificationId("wish", .targetDay), at: date(2027, 1, 20, 11, 0))

        // When
        let count = await runFix()

        // Then
        XCTAssertEqual(count, 1)
        XCTAssertEqual(scheduler.pending.count, 3)
        try assertFires(Self.notificationId("wish", .dayAgo), at: date(2027, 1, 19, 11, 0))
        try assertFires(Self.notificationId("wish", .twoDayAgo), at: date(2027, 1, 18, 11, 0))
        try assertFires(Self.notificationId("wish", .targetDay), at: date(2027, 1, 20, 11, 0))
    }

    func test_GH211_TC4_이룬싶과보내준싶은_다시예약하지않는다() async {
        // Given
        let deadline = date(2027, 1, 20, 0, 0)
        _ = repository.addWish(makeWish(id: "finished", deadline: deadline, types: [.dayAgo], isSuccess: true))
        _ = repository.addWish(makeWish(
            id: "letGo", deadline: deadline, types: [.dayAgo], letGo: WishLetGo(at: now, storedReason: "", note: "")
        ))
        seedPending(Self.notificationId("finished", .dayAgo), at: date(2027, 1, 21, 11, 0))

        // When
        let count = await runFix()

        // Then
        XCTAssertEqual(count, 0)
        XCTAssertTrue(scheduler.pending.isEmpty)
    }

    // MARK: GH-211 TC5

    func test_GH211_TC5_다시예약은_한번만돈다() async {
        // Given
        _ = repository.addWish(makeWish(deadline: date(2027, 1, 20, 0, 0), types: [.dayAgo]))
        let first = await runFix()
        XCTAssertEqual(first, 1)
        scheduler.removePendingRequests(identifiers: [Self.notificationId("wish", .dayAgo)])

        // When
        let second = await runFix()

        // Then
        XCTAssertEqual(second, 0)
        XCTAssertTrue(scheduler.pending.isEmpty)
    }

    // MARK: GH-211 TC6

    func test_GH211_TC6_새날짜가이미지났으면_넣지않고예전예약도지운다() async {
        // Given: 기한이 오늘이라 맞는 날짜(어제·그저께)는 지났고, 예전 예약은 내일·모레로 남아 있다
        _ = repository.addWish(makeWish(deadline: date(2026, 12, 23, 0, 0), types: [.dayAgo, .twoDayAgo]))
        seedPending(Self.notificationId("wish", .dayAgo), at: date(2026, 12, 24, 11, 0))
        seedPending(Self.notificationId("wish", .twoDayAgo), at: date(2026, 12, 25, 11, 0))

        // When
        _ = await runFix()

        // Then
        XCTAssertTrue(scheduler.pending.isEmpty)
    }

    func test_GH211_TC6_주인없는예전예약은지우고_다른알림은남긴다() async {
        // Given: 예전 버전이 싶을 수정·삭제하면서 남긴 예약(UUID)과 적금·근처·기념일 알림
        let orphan = UUID().uuidString
        let others = ["savingPlan-wish", "nearby-\(UUID().uuidString)", "onThisDay-0"]
        ([orphan] + others).forEach { seedPending($0, at: date(2027, 1, 21, 11, 0)) }

        // When
        _ = await runFix()

        // Then
        XCTAssertEqual(Set(scheduler.pending.keys), Set(others))
    }

    func test_GH211_TC5_위시를못읽거나이전에실패했으면_예약을두고다음실행에서다시한다() async {
        // Given
        _ = repository.addWish(makeWish(deadline: date(2027, 1, 20, 0, 0), types: [.dayAgo]))
        seedPending(Self.notificationId("wish", .dayAgo), at: date(2027, 1, 21, 11, 0))
        let broken = MockWishRepository()
        broken.fetchUnfinishedWishesResult = nil

        // When
        let unreadable = await runFix(repository: broken)
        let importFailed = await runFix(hasImportError: true)

        // Then
        XCTAssertEqual([unreadable, importFailed], [0, 0])
        XCTAssertEqual(scheduler.pending.count, 1)
        XCTAssertFalse(preference.isDayAgoNotificationFixed)
        let retried = await runFix()
        XCTAssertEqual(retried, 1)
    }
}
