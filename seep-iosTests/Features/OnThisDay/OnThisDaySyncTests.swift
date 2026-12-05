import XCTest

@testable import seep_ios

/// 동기화로 받은 이룬 싶도 기념일 알림에 들어간다 (GH-131 R-7, TC-18)
final class OnThisDaySyncTests: XCTestCase {
    private var server: FakeSyncServer!
    private var deviceA: SyncTestDevice!
    private var deviceB: SyncTestDevice!
    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    override func setUpWithError() throws {
        try super.setUpWithError()
        server = FakeSyncServer()
        deviceA = try SyncTestDevice(server: server, clock: start)
        deviceB = try SyncTestDevice(server: server, clock: start.addingTimeInterval(5))
    }

    override func tearDown() {
        server = nil
        deviceA = nil
        deviceB = nil
        super.tearDown()
    }

    func test_GH131_TC18_다른기기에서이룬싶을받으면_기념일알림다시맞추기를요청한다() async throws {
        // Given: A에서 이룬 싶을 올렸다
        _ = await deviceA.engine.startSession(uid: "uid-1") { _, _ in }
        _ = await deviceB.engine.startSession(uid: "uid-1") { _, _ in }
        let wish = try deviceA.repository.addWish(Wish(id: "w1", title: "오로라 보러 가기")).get()
        _ = try deviceA.repository.finishWish(wish: wish).get()
        await deviceA.engine.sync(trigger: .manual)
        let before = deviceB.onThisDay.requestRefreshCallCount

        // When: B가 받는다 — 이룬 싶이라 D-day 예약 경로는 지나지 않는다
        await deviceB.engine.sync(trigger: .manual)

        // Then
        XCTAssertEqual(deviceB.repository.fetchWish(id: "w1")?.isSuccess, true)
        XCTAssertGreaterThan(deviceB.onThisDay.requestRefreshCallCount, before)
    }

    func test_GH131_TC18_받은것이없으면_다시맞추기를요청하지않는다() async {
        // Given
        _ = await deviceB.engine.startSession(uid: "uid-1") { _, _ in }
        let before = deviceB.onThisDay.requestRefreshCallCount

        // When
        await deviceB.engine.sync(trigger: .manual)

        // Then
        XCTAssertEqual(deviceB.onThisDay.requestRefreshCallCount, before)
    }
}
