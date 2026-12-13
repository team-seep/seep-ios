import XCTest

@testable import seep_ios

/// 예산 항목 저장소 (GH-181 R-3, R-6, R-7, R-11, 마이그레이션 v22). 메모리 DB 로 실제 구현을 돌리고 `snapshot()`으로 삭제 표시까지 본다
final class WishBudgetRepositoryTests: XCTestCase {
    private var database: AppDatabase!
    private var clock = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private var sut: WishRepositoryImpl!

    override func setUpWithError() throws {
        try super.setUpWithError()
        database = try AppDatabase.makeInMemory()
        sut = WishRepositoryImpl(database: database, now: { [unowned self] in self.clock })
    }

    override func tearDown() {
        database = nil
        sut = nil
        super.tearDown()
    }

    private var jejuItems: [WishBudgetItem] {
        [
            WishBudgetItem(id: "b1", title: "항공권", amount: 320_000, order: 0),
            WishBudgetItem(id: "b2", title: "숙소", amount: 900_000, order: 1),
            WishBudgetItem(id: "b3", title: "렌터카", amount: 450_000, order: 2)
        ]
    }

    @discardableResult
    private func addJeju(category: seep_ios.Category = .wantToGo) throws -> Wish {
        clock = clock.addingTimeInterval(1)
        return try sut.addWish(Wish(id: "w1", category: category, title: "제주도 한 달 살기", targetAmount: 1_670_000, budgetItems: jejuItems)).get()
    }

    @discardableResult
    private func update(_ wish: Wish) throws -> Wish {
        clock = clock.addingTimeInterval(1)
        return try sut.updateWish(wish).get()
    }

    // MARK: TC-2 · TC-11

    func test_GH181_TC2_TC11_로그인없이_항목세개를저장하면_적은순서대로읽히고_합계가목표금액이다() throws {
        // When: 저장소는 네트워크·계정과 무관하게 로컬 DB 에만 쓴다 (TC-11)
        try addJeju()

        // Then
        let wish = try XCTUnwrap(sut.fetchWish(id: "w1"))
        XCTAssertEqual(wish.budgetItems.map(\.title), ["항공권", "숙소", "렌터카"])
        XCTAssertEqual(wish.budgetTotal, 1_670_000)
        XCTAssertEqual(wish.targetAmount, 1_670_000)
        XCTAssertEqual(try database.snapshot().budgetItems.count, 3)
    }

    // MARK: TC-6

    func test_GH181_TC6_금액을바꾸고한항목을지우면_남은줄은id를지키고_지운줄은삭제표시가남는다() throws {
        // Given
        var wish = try addJeju()

        // When
        wish.budgetItems = [jejuItems[0], WishBudgetItem(id: "b2", title: "숙소", amount: 700_000, order: 1)]
        wish.targetAmount = 1_020_000
        let saved = try update(wish)

        // Then
        XCTAssertEqual(saved.budgetItems.map(\.id), ["b1", "b2"])
        XCTAssertEqual(saved.budgetItems.map(\.amount), [320_000, 700_000])
        XCTAssertEqual(saved.targetAmount, 1_020_000)
        let records = try database.snapshot().budgetItems
        XCTAssertEqual(records.count, 3)
        XCTAssertNotNil(records.first { $0.id == "b3" }?.deletedAt)
        XCTAssertEqual(records.first { $0.id == "b2" }?.updatedAt, clock)
        // 바뀌지 않은 줄은 다시 쓰지 않는다(다른 기기로 다시 올라가지 않게)
        XCTAssertNotEqual(records.first { $0.id == "b1" }?.updatedAt, clock)
    }

    func test_GH181_TC6_통화를바꿔저장하면_통화도저장된다() throws {
        // Given: 수정 문서에서 고른 통화가 저장되지 않던 문제를 같이 고친다 (항목 금액의 뜻이 통화를 따른다)
        var wish = try addJeju()

        // When
        wish.currency = "USD"
        let saved = try update(wish)

        // Then
        XCTAssertEqual(saved.currency, "USD")
    }

    // MARK: TC-9

    func test_GH181_TC9_갖고싶어요로바꿔저장해도_항목은남고_다시가고싶어요로바꾸면그대로읽힌다() throws {
        // Given
        var wish = try addJeju()

        // When
        wish.category = .wantToGet
        try update(wish)

        // Then
        let asGet = try XCTUnwrap(sut.fetchWish(id: "w1"))
        XCTAssertEqual(asGet.targetAmount, 1_670_000)
        XCTAssertEqual(asGet.budgetItems.map(\.id), ["b1", "b2", "b3"])
        XCTAssertNil(try database.snapshot().budgetItems.first { $0.deletedAt != nil })

        // When
        var back = asGet
        back.category = .wantToGo
        try update(back)

        // Then
        XCTAssertEqual(sut.fetchWish(id: "w1")?.budgetItems.map(\.title), ["항공권", "숙소", "렌터카"])
    }

    // MARK: TC-10

    func test_GH181_TC10_위시를삭제하면_예산항목에도삭제표시가남는다() throws {
        // Given
        try addJeju()

        // When
        clock = clock.addingTimeInterval(1)
        sut.deleteWish(id: "w1")

        // Then
        let records = try database.snapshot().budgetItems
        XCTAssertEqual(records.count, 3)
        XCTAssertTrue(records.allSatisfy { $0.deletedAt == clock })
    }

    func test_GH181_TC10_이기기에서지우기는_예산항목줄도지운다() throws {
        // Given
        try addJeju()

        // When
        _ = try sut.eraseAllLocalWishes().get()

        // Then
        XCTAssertTrue(try database.snapshot().budgetItems.isEmpty)
    }

    // MARK: TC-13

    func test_GH181_TC13_목표금액이0으로덮인가고싶은곳을맞추면_항목합계가되고_updatedAt은그대로다() throws {
        // Given: 구버전 앱이 고쳐 목표 금액이 0 이 됐다
        var wish = try addJeju()
        wish.targetAmount = 0
        try update(wish)
        let updatedAt = try XCTUnwrap(database.snapshot().wishes.first?.updatedAt)

        // When
        clock = clock.addingTimeInterval(1)
        let aligned = try sut.alignBudgetTarget(wishId: "w1").get()

        // Then
        XCTAssertEqual(aligned.targetAmount, 1_670_000)
        XCTAssertEqual(try database.snapshot().wishes.first?.updatedAt, updatedAt)
    }

    func test_GH181_TC13_상세에서맞춘목표금액은_이기기에서만바꾸고_서버로올리지않는다() throws {
        // Given: 구버전 앱이 고친 위시를 받아 두었다(아웃박스는 비었다)
        var wish = try addJeju()
        wish.targetAmount = 0
        try update(wish)
        let store = SyncStore(database: database)
        store.clearOutbox()

        // When
        _ = try sut.alignBudgetTarget(wishId: "w1").get()

        // Then
        XCTAssertEqual(sut.fetchWish(id: "w1")?.targetAmount, 1_670_000)
        XCTAssertEqual(store.pendingDocuments(limit: 100)?.documents.map(\.collection) ?? [], [])
    }

    func test_GH181_TC13_목표금액이0이아니면_합계와달라도_맞추지않는다() throws {
        // Given: 위시와 항목이 다른 배치로 도착한 사이처럼 목표 금액이 합계와 다르다
        var wish = try addJeju()
        wish.targetAmount = 2_000_000
        try update(wish)

        // When
        let result = try sut.alignBudgetTarget(wishId: "w1").get()

        // Then
        XCTAssertEqual(result.targetAmount, 2_000_000)
        XCTAssertFalse(wish.needsBudgetTargetAlignment)
    }

    func test_GH181_TC13_갖고싶어요는_숨긴항목이있어도_목표금액을맞추지않는다() throws {
        // Given
        var wish = try addJeju(category: .wantToGet)
        wish.targetAmount = 500_000
        try update(wish)

        // When
        let result = try sut.alignBudgetTarget(wishId: "w1").get()

        // Then
        XCTAssertEqual(result.targetAmount, 500_000)
    }

    // MARK: TC-15

    func test_GH181_TC15_v21기기를올리면_v22가돌고_기존위시는그대로이며_항목줄이아웃박스에쌓인다() throws {
        // Given: 지난 출시(v21까지) DB
        let database = try AppDatabase.makeInMemory(migratedUpTo: "v21", seedSQL: [
            "INSERT INTO wish (id, category, title, targetAmount, createdAt, updatedAt) VALUES ('A', 'category_want_to_get', '에어팟', 359000, 100, 10)"
        ])

        // When
        try database.migrateToLatest()
        let repository = WishRepositoryImpl(database: database)

        // Then: 기존 위시는 그대로
        let old = try XCTUnwrap(repository.fetchWish(id: "A"))
        XCTAssertEqual(old.targetAmount, 359_000)
        XCTAssertEqual(old.budgetItems, [])
        XCTAssertEqual(try database.snapshot().wishes.first?.updatedAt, Date(timeIntervalSinceReferenceDate: 10))

        // When
        _ = try repository.addWish(Wish(id: "w1", category: .wantToGo, title: "제주", targetAmount: 320_000, budgetItems: [jejuItems[0]])).get()

        // Then
        let queued = SyncStore(database: database).pendingDocuments(limit: 100)?.documents.map(\.collection) ?? []
        XCTAssertTrue(queued.contains(.wishBudgetItem))
        XCTAssertEqual(SyncCollection.wishBudgetItem.collectionName, "wishBudgetItems")
    }
    func test_GH181_TC6_예산을지워저장하면_아웃박스가항목삭제를위시보다먼저올린다() throws {
        // Given
        var wish = try addJeju()
        let store = SyncStore(database: database)
        store.clearOutbox()

        // When: 블록 지우기 — 목표 금액 0, 항목 없음
        wish.targetAmount = 0
        wish.budgetItems = []
        try update(wish)

        // Then: 올리기가 끊겨도 "목표 0 + 살아 있는 항목"이 서버에 먼저 남지 않게 항목이 앞선다
        let order = store.pendingDocuments(limit: 100)?.documents.map(\.collection) ?? []
        let firstWish = try XCTUnwrap(order.firstIndex(of: .wish))
        let lastItem = try XCTUnwrap(order.lastIndex(of: .wishBudgetItem))
        XCTAssertLessThan(lastItem, firstWish)
    }
}
