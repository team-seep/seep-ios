import XCTest

@testable import seep_ios

/// 싶 달력에서 정한 날짜 동기화 (GH-207)
extension SyncEngineTests {
    // MARK: GH-207 TC13

    func test_GH207_TC13_A의달력에서날짜를정하면_동기화후B의달력에도보인다() async throws {
        // Given
        await signInBoth()
        _ = try deviceA.repository.addWish(Wish(id: "picnic", emoji: "🧺", title: "피크닉")).get()
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)
        deviceA.tick(60)
        let calendarA = WishMonthViewModel(dependency: .init(
            wishRepository: deviceA.repository, notificationManager: deviceA.notifications, logManager: deviceA.logManager,
            preference: Preference(name: "test.wish.month.sync"), photoStorage: deviceA.photoStorage
        ))
        calendarA.send(.onAppear)
        calendarA.send(.tapAdd)
        guard case .pick(let pick) = calendarA.state.sheet else { return XCTFail("고르기 시트가 떠야 한다") }

        // When
        pick.send(.selectWish(id: "picnic"))
        pick.send(.tapConfirm)
        await deviceA.engine.sync(trigger: .localChange)
        await deviceB.engine.sync(trigger: .manual)

        // Then
        let calendarB = WishMonthViewModel(dependency: .init(
            wishRepository: deviceB.repository, notificationManager: deviceB.notifications, logManager: deviceB.logManager,
            preference: Preference(name: "test.wish.month.sync"), photoStorage: deviceB.photoStorage
        ))
        calendarB.send(.onAppear)
        XCTAssertEqual(calendarB.state.dayWishes.map(\.id), ["picnic"])
        XCTAssertEqual(calendarB.state.month.days.first(where: \.isToday)?.emoji, "🧺")
    }
}
