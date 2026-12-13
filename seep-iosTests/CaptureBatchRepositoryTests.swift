import XCTest

@testable import seep_ios

/// 캡처 여러 장으로 한 번에 담기 — 여러 위시를 한 트랜잭션으로 저장 (GH-183 R-5). 메모리 DB로 실제 구현을 돌린다
final class CaptureBatchRepositoryTests: XCTestCase {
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

    /// 확인 시트가 만드는 모양: 고른 순서대로 1초씩 이른 createdAt, 사진 파일 이름
    private func batch(_ items: [(id: String, category: seep_ios.Category)]) -> [Wish] {
        items.enumerated().map { order, item in
            Wish(
                id: item.id,
                emoji: "🎲",
                category: item.category,
                title: item.id,
                photoFileName: "\(item.id)-photo.jpg",
                createdAt: clock.addingTimeInterval(-Double(order))
            )
        }
    }

    private func ids(_ category: seep_ios.Category, sort: HomeSortOrder) -> [String] {
        sut.fetchWishes(category: category, sort: sort, isOnlyFinished: false).map(\.id)
    }

    // MARK: GH-183 TC5

    func test_GH183_TC5_여러위시를한번에저장하면_고른순서대로홈맨위부터놓인다() throws {
        // Given — 전에 적은 위시
        _ = try sut.addWish(Wish(id: "old", category: .wantToGet, title: "old", createdAt: clock.addingTimeInterval(-3_600))).get()
        clock = clock.addingTimeInterval(60)

        // When
        let saved = try sut.addWishes(batch([("a", .wantToGet), ("b", .wantToGo), ("c", .wantToGet)])).get()

        // Then — 넘긴 순서대로 돌려준다
        XCTAssertEqual(saved.map(\.id), ["a", "b", "c"])
        XCTAssertEqual(saved.map(\.photoFileName), ["a-photo.jpg", "b-photo.jpg", "c-photo.jpg"])
        // 내가 정한 순서·최근 생성순 모두 고른 순서대로 맨 위부터
        XCTAssertEqual(ids(.wantToGet, sort: .manualOrder), ["a", "c", "old"])
        XCTAssertEqual(ids(.wantToGet, sort: .latestOrder), ["a", "c", "old"])
        XCTAssertEqual(ids(.wantToGo, sort: .manualOrder), ["b"])
    }

    // MARK: GH-183 TC6

    func test_GH183_TC6_중간위시에서실패하면_아무위시도저장되지않는다() throws {
        // Given — 두 번째 위시가 이미 있는 id 라 넣다가 실패한다
        _ = try sut.addWish(Wish(id: "dup", category: .wantToGet, title: "dup")).get()
        let pendingBefore = SyncStore(database: database).pendingCount()

        // When
        let result = sut.addWishes(batch([("a", .wantToGet), ("dup", .wantToGet), ("c", .wantToGet)]))

        // Then
        guard case .failure = result else { return XCTFail("실패해야 한다") }
        XCTAssertEqual(ids(.wantToGet, sort: .manualOrder), ["dup"])
        XCTAssertNil(sut.fetchWish(id: "a"))
        XCTAssertNil(sut.fetchWish(id: "c"))
        XCTAssertEqual(SyncStore(database: database).pendingCount(), pendingBefore)
        XCTAssertTrue(SyncStore(database: database).pendingPhotoFileNames(limit: 20).isEmpty)
    }

    // MARK: GH-183 TC10

    func test_GH183_TC10_로그인과상관없이로컬에저장되고_기존아웃박스규칙대로쌓인다() throws {
        // Given — 로그인하지 않았다(동기화 엔진 없음). 아웃박스는 트리거가 쌓고 로그인해야 올라간다
        let store = SyncStore(database: database)
        XCTAssertEqual(store.pendingCount(), 0)

        // When
        _ = try sut.addWishes(batch([("a", .wantToGet), ("b", .wantToGo), ("c", .wantToDo)])).get()

        // Then
        XCTAssertEqual(sut.fetchWish(id: "a")?.title, "a")
        XCTAssertEqual(sut.fetchWish(id: "b")?.category, .wantToGo)
        XCTAssertEqual(sut.fetchWish(id: "c")?.category, .wantToDo)
        XCTAssertEqual(store.pendingCount(), 3)
        XCTAssertEqual(Set(store.pendingPhotoFileNames(limit: 20)), ["a-photo.jpg", "b-photo.jpg", "c-photo.jpg"])
    }
}
