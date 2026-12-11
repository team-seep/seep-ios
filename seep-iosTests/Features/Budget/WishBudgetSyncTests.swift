import XCTest

@testable import seep_ios

/// 예산 항목 서버 저장 (GH-181, 설계 §4.1·§6.4). 기기 두 대 = 메모리 DB 두 개 + 메모리 서버 하나
final class WishBudgetSyncTests: XCTestCase {
    private var server: FakeSyncServer!
    private var deviceA: SyncTestDevice!
    private var deviceB: SyncTestDevice!
    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    override func setUpWithError() throws {
        try super.setUpWithError()
        server = FakeSyncServer()
        let photoServer = FakePhotoServer()
        deviceA = try SyncTestDevice(server: server, photoServer: photoServer, clock: start)
        deviceB = try SyncTestDevice(server: server, photoServer: photoServer, clock: start.addingTimeInterval(5))
    }

    override func tearDown() {
        server = nil
        deviceA = nil
        deviceB = nil
        super.tearDown()
    }

    private func signInBoth() async {
        _ = await deviceA.engine.startSession(uid: "uid-1") { _, _ in }
        _ = await deviceB.engine.startSession(uid: "uid-1") { _, _ in }
    }

    private var jeju: Wish {
        Wish(
            id: "w1",
            category: .wantToGo,
            title: "제주도 한 달 살기",
            targetAmount: 1_670_000,
            budgetItems: [
                WishBudgetItem(id: "b1", title: "항공권", amount: 320_000, order: 0),
                WishBudgetItem(id: "b2", title: "숙소", amount: 900_000, order: 1),
                WishBudgetItem(id: "b3", title: "렌터카", amount: 450_000, order: 2)
            ]
        )
    }

    // MARK: TC-12

    func test_GH181_TC12_A에서적은예산항목이_B에같이보이고_A에서고치면_B도바뀐다() async throws {
        // Given
        await signInBoth()
        var wish = try deviceA.repository.addWish(jeju).get()

        // When
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)

        // Then
        let onB = try XCTUnwrap(deviceB.repository.fetchWish(id: "w1"))
        XCTAssertEqual(onB.budgetItems.map(\.title), ["항공권", "숙소", "렌터카"])
        XCTAssertEqual(onB.targetAmount, 1_670_000)
        XCTAssertEqual(server.documents[.wishBudgetItem]?.count, 3)

        // When: A에서 숙소를 700,000 으로 바꾸고 렌터카를 지운다
        deviceA.tick(60)
        wish.budgetItems = [wish.budgetItems[0], WishBudgetItem(id: "b2", title: "숙소", amount: 700_000, order: 1)]
        wish.targetAmount = 1_020_000
        _ = try deviceA.repository.updateWish(wish).get()
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)

        // Then
        let updated = try XCTUnwrap(deviceB.repository.fetchWish(id: "w1"))
        XCTAssertEqual(updated.budgetItems.map(\.amount), [320_000, 700_000])
        XCTAssertEqual(updated.targetAmount, 1_020_000)
        XCTAssertNotNil(try deviceB.database.snapshot().budgetItems.first { $0.id == "b3" }?.deletedAt)
    }

    // MARK: TC-10

    func test_GH181_TC10_A에서위시를지우면_B에서도항목에삭제표시가남는다() async throws {
        // Given
        await signInBoth()
        _ = try deviceA.repository.addWish(jeju).get()
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)

        // When
        deviceA.tick(60)
        deviceA.repository.deleteWish(id: "w1")
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)

        // Then
        XCTAssertNil(deviceB.repository.fetchWish(id: "w1"))
        XCTAssertTrue(try deviceB.database.snapshot().budgetItems.allSatisfy { $0.deletedAt != nil })
    }

    // MARK: TC-13

    func test_GH181_TC13_구버전앱이목표금액을0으로덮으면_받은기기가항목합계로맞추고_다시올린다() async throws {
        // Given
        await signInBoth()
        _ = try deviceA.repository.addWish(jeju).get()
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)

        // When: 구버전 앱(예산을 모름)이 위시를 고쳐 목표 금액 0 으로 올린다
        var fields = try XCTUnwrap(server.documents[.wish]?["w1"]?.fields)
        fields["targetAmount"] = .integer(0)
        fields["title"] = .text("제주 한 달")
        fields["updatedAt"] = .double(900_000_000)
        server.put(.wish, id: "w1", fields: fields)
        await deviceB.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)

        // Then: 받은 기기는 합계로 맞추고(제목은 받은 값), 서버에도 맞춘 값을 다시 올린다. updatedAt 은 받은 그대로
        let onB = try XCTUnwrap(deviceB.repository.fetchWish(id: "w1"))
        XCTAssertEqual(onB.title, "제주 한 달")
        XCTAssertEqual(onB.targetAmount, 1_670_000)
        XCTAssertEqual(server.documents[.wish]?["w1"]?.fields["targetAmount"]?.doubleValue, 1_670_000)
        XCTAssertEqual(server.documents[.wish]?["w1"]?.fields["updatedAt"], .double(900_000_000))
    }

    func test_GH181_TC13_목표금액이맞으면_받아도다시올리지않는다() async throws {
        // Given
        await signInBoth()
        _ = try deviceA.repository.addWish(jeju).get()
        await deviceA.engine.sync(trigger: .manual)

        // When
        await deviceB.engine.sync(trigger: .manual)

        // Then
        XCTAssertTrue(deviceB.outboxTables().isEmpty)
    }
    func test_GH181_TC13_항목만먼저받으면_옛항목쪽으로맞추지도_위시를다시올리지도않는다() async throws {
        // Given: 두 기기가 같은 위시를 가졌다
        await signInBoth()
        _ = try deviceA.repository.addWish(jeju).get()
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)
        let wishOnServer = try XCTUnwrap(server.documents[.wish]?["w1"]?.fields)

        // When: 위시 문서 없이 항목 문서만 새로 받는다(위시 문서는 다음 배치로 온다)
        var item = try XCTUnwrap(server.documents[.wishBudgetItem]?["b2"]?.fields)
        item["amount"] = .integer(700_000)
        item["updatedAt"] = .double(900_000_000)
        server.put(.wishBudgetItem, id: "b2", fields: item)
        await deviceB.engine.sync(trigger: .manual)

        // Then: 목표 금액이 0 이 아니라 구버전 덮어쓰기가 아니다. 그대로 두고, 옛 위시로 서버 위시를 덮지 않는다
        XCTAssertEqual(deviceB.repository.fetchWish(id: "w1")?.targetAmount, 1_670_000)
        XCTAssertEqual(server.documents[.wish]?["w1"]?.fields, wishOnServer)
        XCTAssertFalse(deviceB.outboxTables().contains("wish"))
    }
}
