import XCTest

@testable import seep_ios

/// 새해 챌린지 소속 저장 (GH-178 R-11, TC-38). 메모리 DB 로 실제 구현·마이그레이션·동기화 큐를 돌린다
final class ChallengeMembershipRepositoryTests: XCTestCase {
    private var database: AppDatabase!
    private var clock = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private var sut: WishRepositoryImpl!

    private let from = Date(timeIntervalSinceReferenceDate: 790_000_000)
    private var to: Date { from.addingTimeInterval(20 * 86_400) }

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

    private func add(_ id: String, createdAt: Date) throws {
        _ = try sut.addWish(Wish(id: id, title: id, createdAt: createdAt)).get()
    }

    // MARK: GH-178 TC38

    func test_GH178_TC38_기간안위시는기본포함_가져온위시는추가_뺀위시는제외되고_가져온시각순이다() throws {
        // Given
        try add("before", createdAt: from.addingTimeInterval(-86_400))
        try add("in-1", createdAt: from.addingTimeInterval(3_600))
        try add("in-2", createdAt: from.addingTimeInterval(7_200))
        XCTAssertEqual(sut.fetchChallengeWishes(challengeId: "c1", from: from, to: to).map(\.id), ["in-1", "in-2"])

        // When
        clock = from.addingTimeInterval(86_400)
        _ = try sut.updateChallengeMembership(wishIds: ["before"], challengeId: "c1", state: .added).get()
        _ = try sut.updateChallengeMembership(wishIds: ["in-1"], challengeId: "c1", state: .removed).get()

        // Then
        XCTAssertEqual(sut.fetchChallengeWishes(challengeId: "c1", from: from, to: to).map(\.id), ["in-2", "before"])
        let stored = try XCTUnwrap(sut.fetchWish(id: "before")?.challengeMembership)
        XCTAssertEqual(stored, WishChallengeMembership(challengeId: "c1", state: .added, changedAt: clock))
        // 뺀 위시도 위시는 남는다
        XCTAssertNotNil(sut.fetchWish(id: "in-1"))
    }

    func test_GH178_TC38_다른챌린지id의기록은무시하고_기간으로만센다() throws {
        // Given
        try add("before", createdAt: from.addingTimeInterval(-86_400))
        try add("in", createdAt: from.addingTimeInterval(3_600))

        // When — 지난해 챌린지에서 넣고 뺀 기록
        _ = try sut.updateChallengeMembership(wishIds: ["before"], challengeId: "last-year", state: .added).get()
        _ = try sut.updateChallengeMembership(wishIds: ["in"], challengeId: "last-year", state: .removed).get()

        // Then
        XCTAssertEqual(sut.fetchChallengeWishes(challengeId: "c1", from: from, to: to).map(\.id), ["in"])
    }

    func test_GH178_TC38_소속을바꾸면_updatedAt이갱신되고_서버로보낼위시문서에필드가실린다() throws {
        // Given
        try add("w1", createdAt: from.addingTimeInterval(-86_400))
        let syncStore = SyncStore(database: database)
        let lastSeq = try XCTUnwrap(syncStore.pendingDocuments(limit: 100)).lastSeq
        syncStore.removeOutbox(upTo: lastSeq)
        XCTAssertEqual(syncStore.pendingCount(), 0)

        // When
        clock = clock.addingTimeInterval(60)
        _ = try sut.updateChallengeMembership(wishIds: ["w1"], challengeId: "c1", state: .added).get()

        // Then
        let document = try XCTUnwrap(syncStore.pendingDocuments(limit: 100)?.documents.first { $0.collection == .wish && $0.id == "w1" })
        XCTAssertEqual(document.fields["challengeId"], .text("c1"))
        XCTAssertEqual(document.fields["challengeState"], .text("added"))
        XCTAssertEqual(document.fields["challengeChangedAt"], .double(clock.timeIntervalSinceReferenceDate))
        XCTAssertEqual(document.updatedAt, clock.timeIntervalSinceReferenceDate)
    }

    func test_GH178_TC38_다른기기에서받은소속기록이_로컬위시에반영된다() throws {
        // Given
        try add("w1", createdAt: from.addingTimeInterval(-86_400))
        let syncStore = SyncStore(database: database)
        var remote = try XCTUnwrap(syncStore.pendingDocuments(limit: 100)?.documents.first { $0.id == "w1" })
        remote.fields["challengeId"] = .text("c1")
        remote.fields["challengeState"] = .text("added")
        remote.fields["challengeChangedAt"] = .double(from.addingTimeInterval(3_600).timeIntervalSinceReferenceDate)
        remote.fields["updatedAt"] = .double(clock.addingTimeInterval(600).timeIntervalSinceReferenceDate)

        // When
        _ = syncStore.apply([remote])

        // Then
        XCTAssertEqual(sut.fetchChallengeWishes(challengeId: "c1", from: from, to: to).map(\.id), ["w1"])
    }

    func test_GH178_TC38_v18까지돈DB를올리면_기존위시는소속기록이없다() throws {
        // Given
        let database = try AppDatabase.makeInMemory(migratedUpTo: "v18", seedSQL: [
            "INSERT INTO wish (id, category, title, createdAt, updatedAt) VALUES ('A', 'category_want_to_do', '서핑', 100, 10)"
        ])

        // When
        let record = try XCTUnwrap(database.snapshot().wishes.first)

        // Then
        XCTAssertEqual(record.challengeId, "")
        XCTAssertEqual(record.challengeState, "")
        XCTAssertNil(record.challengeChangedAt)
        XCTAssertEqual(record.updatedAt, Date(timeIntervalSinceReferenceDate: 10))
        XCTAssertNil(WishRepositoryImpl(database: database).fetchWish(id: "A")?.challengeMembership)
    }
}
