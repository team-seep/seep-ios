import XCTest

@testable import seep_ios

/// 지우지 않고 보내주기 저장 (GH-132 R-1, R-3, R-7, R-9, R-10). 메모리 DB 로 실제 구현·마이그레이션·동기화 큐를 돌린다
final class LetGoRepositoryTests: XCTestCase {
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

    private func add(_ id: String, title: String? = nil, category: seep_ios.Category = .wantToDo) throws {
        _ = try sut.addWish(Wish(id: id, category: category, title: title ?? id, createdAt: clock)).get()
    }

    // MARK: TC-1

    func test_GH132_TC1_이유칩을고르고보내면_보낸시각과이유키가저장되고_홈목록에서빠진다() throws {
        // Given
        try add("w1")
        try add("w2")
        _ = try sut.updatePin(wishId: "w1", isPinned: true).get()
        _ = try sut.updateNearbyAlert(wishId: "w1", isOn: true).get()

        // When
        clock = clock.addingTimeInterval(60)
        let saved = try sut.letGoWish(wishId: "w1", reason: .changedMind, note: "  지금은\n아니야  ").get()

        // Then
        XCTAssertEqual(saved.letGo, WishLetGo(at: clock, storedReason: "changed_mind", note: "지금은 아니야"))
        XCTAssertTrue(saved.isLetGo)
        XCTAssertNil(saved.pinnedAt)
        XCTAssertFalse(saved.nearbyAlertOn)
        let record = try XCTUnwrap(database.snapshot().wishes.first { $0.id == "w1" })
        XCTAssertEqual(record.letGoAt, clock)
        XCTAssertEqual(record.letGoReason, "changed_mind")
        XCTAssertEqual(record.letGoNote, "지금은 아니야")
        XCTAssertNil(record.deletedAt, "지우지 않는다")
        XCTAssertEqual(sut.fetchWishes(category: .wantToDo, sort: .deadlineOrder, isOnlyFinished: false).map(\.id), ["w2"])
    }

    func test_GH132_TC1_칩없이보내면_이유는비고_한줄은50자로잘린다() throws {
        // Given
        try add("w1")

        // When
        let saved = try sut.letGoWish(wishId: "w1", reason: nil, note: String(repeating: "가", count: 60)).get()

        // Then
        XCTAssertNil(saved.letGo?.reason)
        XCTAssertEqual(saved.letGo?.note.count, WishLetGo.maxNoteLength)
        XCTAssertEqual(try database.snapshot().wishes.first?.letGoReason, "")
    }

    func test_GH132_TC1_보내면_updatedAt이갱신되고_서버로보낼위시문서에보낸기록이실린다() throws {
        // Given
        try add("w1")
        let syncStore = SyncStore(database: database)
        let lastSeq = try XCTUnwrap(syncStore.pendingDocuments(limit: 100)).lastSeq
        syncStore.removeOutbox(upTo: lastSeq)

        // When
        clock = clock.addingTimeInterval(60)
        _ = try sut.letGoWish(wishId: "w1", reason: .notNow, note: "다음에").get()

        // Then
        let document = try XCTUnwrap(syncStore.pendingDocuments(limit: 100)?.documents.first { $0.collection == .wish && $0.id == "w1" })
        XCTAssertEqual(document.fields["letGoAt"], .double(clock.timeIntervalSinceReferenceDate))
        XCTAssertEqual(document.fields["letGoReason"], .text("not_now"))
        XCTAssertEqual(document.fields["letGoNote"], .text("다음에"))
        XCTAssertEqual(document.updatedAt, clock.timeIntervalSinceReferenceDate)
    }

    // MARK: TC-2

    func test_GH132_TC2_보낸위시는_홈목록남은개수검색위젯에없고_fetchWish와보내준목록에는있다() throws {
        // Given
        try add("gone", title: "제주 여행")
        try add("alive", title: "제주 맛집")
        _ = try sut.letGoWish(wishId: "gone", reason: .replaced, note: "").get()

        // When / Then
        XCTAssertEqual(sut.fetchWishes(category: .wantToDo, sort: .deadlineOrder, isOnlyFinished: false).map(\.id), ["alive"])
        XCTAssertEqual(sut.fetchNotFinishCount(category: .wantToDo), 1)
        XCTAssertEqual(sut.searchWishes(keyword: "제주").map(\.id), ["alive"])
        let widget = WidgetWishRepositoryImpl(database: database)
        XCTAssertEqual(widget.fetchUnfinishedWishes().map(\.id), ["alive"])
        XCTAssertEqual(widget.fetchUnfinishedCount(category: .wantToDo), 1)
        let suiteName = "test.letGo.widgetCheck"
        UserDefaults().removePersistentDomain(forName: suiteName)
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let check = WidgetCheckRepositoryImpl(
            database: database,
            store: WidgetCheckStore(userDefaults: UserDefaults(suiteName: suiteName)),
            now: { [unowned self] in self.clock }
        )
        XCTAssertEqual(check.fetchCheckWidgetWishes(limit: 10).map(\.id), ["alive"])
        XCTAssertEqual(sut.fetchWish(id: "gone")?.isLetGo, true)
        XCTAssertEqual(sut.fetchLetGoWishes().map(\.id), ["gone"])
    }

    func test_GH132_TC2_보내준목록은_최근에보낸순이고_지운위시는없다() throws {
        // Given
        try add("first")
        try add("second")
        try add("deleted")
        _ = try sut.letGoWish(wishId: "first", reason: nil, note: "").get()
        clock = clock.addingTimeInterval(60)
        _ = try sut.letGoWish(wishId: "second", reason: nil, note: "").get()
        _ = try sut.letGoWish(wishId: "deleted", reason: nil, note: "").get()

        // When
        sut.deleteWish(id: "deleted")

        // Then
        XCTAssertEqual(sut.fetchLetGoWishes().map(\.id), ["second", "first"])
    }

    // MARK: TC-6

    func test_GH132_TC6_다시꺼내면_보낸기록이비고_점검시각이지금이되며_홈목록에돌아온다() throws {
        // Given
        try add("w1")
        _ = try sut.letGoWish(wishId: "w1", reason: .unrealistic, note: "너무 멀어").get()

        // When
        clock = clock.addingTimeInterval(3_600)
        let restored = try sut.restoreLetGoWish(wishId: "w1").get()

        // Then
        XCTAssertNil(restored.letGo)
        XCTAssertFalse(restored.isLetGo)
        XCTAssertEqual(restored.lastCheckedAt, clock)
        let record = try XCTUnwrap(database.snapshot().wishes.first)
        XCTAssertNil(record.letGoAt)
        XCTAssertEqual(record.letGoReason, "")
        XCTAssertEqual(record.letGoNote, "")
        XCTAssertEqual(sut.fetchWishes(category: .wantToDo, sort: .deadlineOrder, isOnlyFinished: false).map(\.id), ["w1"])
        XCTAssertTrue(sut.fetchLetGoWishes().isEmpty)
    }

    func test_GH132_TC6_보낸위시가아니면_다시꺼내기가거절하고_점검시각을바꾸지않는다() throws {
        // Given
        try add("w1")
        let before = try XCTUnwrap(database.snapshot().wishes.first)

        // When
        clock = clock.addingTimeInterval(60)
        let result = sut.restoreLetGoWish(wishId: "w1")

        // Then
        XCTAssertThrowsError(try result.get())
        let after = try XCTUnwrap(database.snapshot().wishes.first)
        XCTAssertEqual(after.lastCheckedAt, before.lastCheckedAt)
        XCTAssertEqual(after.updatedAt, before.updatedAt)
    }

    // MARK: TC-9

    func test_GH132_TC9_v19까지돈DB를올리면_기존위시는보낸기록이없다() throws {
        // Given
        let database = try AppDatabase.makeInMemory(migratedUpTo: "v19", seedSQL: [
            "INSERT INTO wish (id, category, title, createdAt, updatedAt) VALUES ('A', 'category_want_to_do', '서핑', 100, 10)",
            "INSERT INTO wish (id, category, title, isSuccess, createdAt, updatedAt) VALUES ('B', 'category_want_to_go', '제주', 1, 100, 10)"
        ])

        // When
        let records = try database.snapshot().wishes

        // Then
        XCTAssertEqual(records.count, 2)
        for record in records {
            XCTAssertNil(record.letGoAt, record.id)
            XCTAssertEqual(record.letGoReason, "", record.id)
            XCTAssertEqual(record.letGoNote, "", record.id)
            XCTAssertEqual(record.updatedAt, Date(timeIntervalSinceReferenceDate: 10), "마이그레이션이 updatedAt 을 바꾸지 않는다")
        }
        let repository = WishRepositoryImpl(database: database)
        XCTAssertNil(repository.fetchWish(id: "A")?.letGo)
        XCTAssertEqual(repository.fetchWishes(category: .wantToDo, sort: .deadlineOrder, isOnlyFinished: false).map(\.id), ["A"])
    }

    // MARK: TC-13

    func test_GH132_TC13_이룬위시는_letGoWish가거절하고_보낸기록을남기지않는다() throws {
        // Given
        try add("w1")
        let wish = try XCTUnwrap(sut.fetchWish(id: "w1"))
        _ = try sut.finishWish(wish: wish).get()

        // When
        let result = sut.letGoWish(wishId: "w1", reason: .changedMind, note: "")

        // Then
        XCTAssertThrowsError(try result.get())
        XCTAssertNil(try database.snapshot().wishes.first?.letGoAt)
    }

    func test_GH132_TC13_이미보낸위시를다시보내면_처음보낸기록을바꾸지않는다() throws {
        // Given
        try add("w1")
        let first = try sut.letGoWish(wishId: "w1", reason: .notNow, note: "처음").get()

        // When
        clock = clock.addingTimeInterval(60)
        let second = try sut.letGoWish(wishId: "w1", reason: .replaced, note: "두 번째").get()

        // Then
        XCTAssertEqual(second.letGo, first.letGo)
    }

    func test_GH132_TC13_보낸기록과완료가함께있으면_이룬싶으로본다() throws {
        // Given: 다른 기기에서 각각 이룸·보냄이 동기화돼 둘 다 남은 경우
        try add("w1")
        _ = try sut.letGoWish(wishId: "w1", reason: nil, note: "").get()
        var record = try XCTUnwrap(database.snapshot().wishes.first)
        record.isSuccess = true
        try database.deleteRecord(record)
        try database.insertRecord(record)

        // When
        let wish = try XCTUnwrap(sut.fetchWish(id: "w1"))

        // Then
        XCTAssertFalse(wish.isLetGo)
        XCTAssertTrue(sut.fetchLetGoWishes().isEmpty)
        XCTAssertEqual(sut.fetchAllFinishedWishes().map(\.id), ["w1"])
    }

    func test_GH132_TC13_보낸기록과완료가함께있는위시를완료취소하면_보낸기록도비고_홈목록에돌아온다() throws {
        // Given: 다른 기기에서 각각 이룸·보냄이 동기화돼 둘 다 남은 경우
        try add("w1")
        _ = try sut.letGoWish(wishId: "w1", reason: .notNow, note: "다음에").get()
        var record = try XCTUnwrap(database.snapshot().wishes.first)
        record.isSuccess = true
        try database.deleteRecord(record)
        try database.insertRecord(record)

        // When
        let restored = try sut.cancelFinish(wishId: "w1").get()

        // Then
        XCTAssertNil(restored.letGo)
        XCTAssertFalse(restored.isLetGo)
        XCTAssertEqual(sut.fetchWishes(category: .wantToDo, sort: .deadlineOrder, isOnlyFinished: false).map(\.id), ["w1"])
        XCTAssertTrue(sut.fetchLetGoWishes().isEmpty)
    }

    func test_GH132_TC13_위젯에서완료취소해도_겹쳐남은보낸기록이빈다() throws {
        // Given
        try add("w1")
        _ = try sut.letGoWish(wishId: "w1", reason: nil, note: "").get()
        var record = try XCTUnwrap(database.snapshot().wishes.first)
        record.isSuccess = true
        try database.deleteRecord(record)
        try database.insertRecord(record)
        let suiteName = "test.letGo.widgetUnfinish"
        UserDefaults().removePersistentDomain(forName: suiteName)
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let widget = WidgetCheckRepositoryImpl(
            database: database,
            store: WidgetCheckStore(userDefaults: UserDefaults(suiteName: suiteName)),
            now: { [unowned self] in self.clock }
        )

        // When
        let restored = try widget.unfinishWish(wishId: "w1").get()

        // Then
        XCTAssertNil(restored.letGo)
        XCTAssertNil(try database.snapshot().wishes.first?.letGoAt)
    }
}
