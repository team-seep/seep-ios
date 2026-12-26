import XCTest
import UserNotifications

@testable import seep_ios

/// 보내준 싶 알림 (GH-132 R-2, TC-3). 실제 `NotificationManager`에 가짜 스케줄러를 넣어 예약 요청을 본다
final class LetGoNotificationTests: XCTestCase {
    private var scheduler: MockLocalNotificationScheduling!
    private var manager: NotificationManager!

    override func setUp() {
        super.setUp()
        scheduler = MockLocalNotificationScheduling()
        manager = NotificationManager(
            scheduler: scheduler,
            nearbyAlertScheduler: MockNearbyAlertScheduler(),
            onThisDay: MockOnThisDayNotificationRefreshing()
        )
    }

    override func tearDown() {
        scheduler = nil
        manager = nil
        super.tearDown()
    }

    private func makeWish(letGo: WishLetGo? = nil) -> Wish {
        Wish(
            id: "wish-1",
            emoji: "🎧",
            category: .wantToGet,
            title: "에어팟 프로 3",
            endDate: Date().addingTimeInterval(86_400 * 30),
            notifications: [SeepNotification(type: .targetDay, time: Date())],
            targetAmount: 359_000,
            savingPlan: SavingPlan(cycle: .weekly, day: 6, amount: 30_000),
            letGo: letGo
        )
    }

    // MARK: TC-3

    func test_GH132_TC3_보내준싶은_reserveNotifications로불려도_DDay와적금알림을다시걸지않는다() {
        // Given: 보내기 전에는 D-day 1 + 적금 1
        var wish = makeWish()
        manager.reserveNotifications(wish: wish)
        XCTAssertEqual(scheduler.pending.count, 2)
        manager.cancelNotifications(wish: wish)
        XCTAssertTrue(scheduler.pending.isEmpty)

        // When: 동기화·언어 변경 등으로 보낸 위시가 다시 들어온다
        wish.letGo = WishLetGo(at: Date(), storedReason: "not_now", note: "")
        manager.reserveNotifications(wish: wish)

        // Then
        XCTAssertTrue(scheduler.pending.isEmpty)
    }

    func test_GH132_TC3_보내준싶은_적금계획알림도켜지지않는다() {
        // Given
        let letGo = WishLetGo(at: Date(), storedReason: "", note: "")

        // When
        manager.updateSavingPlanNotification(wish: makeWish(letGo: letGo))

        // Then
        XCTAssertTrue(scheduler.savingPlanRequests(wishId: "wish-1").isEmpty)
    }
}
