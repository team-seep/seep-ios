import XCTest

@testable import seep_ios

/// 보내주기 기기 두 대 동기화 (GH-132 R-10, TC-12)
extension SyncEngineTests {
    // MARK: GH-132 TC-12

    func test_GH132_TC12_A에서이유와함께보내면_B홈에서빠지고보내준싶에보이며알림이취소되고_다시꺼내면돌아온다() async throws {
        // Given
        await signInBoth()
        let notification = SeepNotification(type: .targetDay, time: start)
        _ = try deviceA.repository.addWish(Wish(id: "w1", title: "제주", endDate: start.addingTimeInterval(86_400 * 10), notifications: [notification])).get()
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)
        XCTAssertEqual(deviceB.notifications.reservedWishes.map(\.id), ["w1"])

        // When: A 에서 이유·한 줄과 함께 보내고 동기화
        deviceA.tick(60)
        _ = try deviceA.repository.letGoWish(wishId: "w1", reason: .notNow, note: "내년에").get()
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)

        // Then
        XCTAssertTrue(deviceB.repository.fetchWishes(category: .wantToDo, sort: .deadlineOrder, isOnlyFinished: false).isEmpty)
        let received = try XCTUnwrap(deviceB.repository.fetchLetGoWishes().first)
        XCTAssertEqual(received.id, "w1")
        XCTAssertEqual(received.letGo?.reason, .notNow)
        XCTAssertEqual(received.letGo?.note, "내년에")
        XCTAssertEqual(deviceB.notifications.cancelledWishes.map(\.id), ["w1"])
        XCTAssertEqual(deviceB.notifications.reservedWishes.count, 1, "보낸 싶은 다시 예약하지 않는다")

        // When: A 에서 다시 꺼내고 동기화
        deviceA.tick(60)
        _ = try deviceA.repository.restoreLetGoWish(wishId: "w1").get()
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)

        // Then
        XCTAssertEqual(deviceB.repository.fetchWishes(category: .wantToDo, sort: .deadlineOrder, isOnlyFinished: false).map(\.id), ["w1"])
        XCTAssertTrue(deviceB.repository.fetchLetGoWishes().isEmpty)
        XCTAssertEqual(deviceB.notifications.reservedWishes.map(\.id), ["w1", "w1"])
    }
}
