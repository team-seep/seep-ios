import XCTest

@testable import seep_ios

/// 이룬 날 사진 저장소·마이그레이션 (GH-153 R-1, R-9, R-10). 메모리 DB 로 실제 구현을 돌린다
final class FinishPhotoRepositoryTests: XCTestCase {
    private var database: AppDatabase!
    private var clock = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private var sut: WishRepositoryImpl!
    private var syncStore: SyncStore!

    override func setUpWithError() throws {
        try super.setUpWithError()
        database = try AppDatabase.makeInMemory()
        sut = WishRepositoryImpl(database: database, now: { [unowned self] in self.clock })
        syncStore = SyncStore(database: database)
    }

    override func tearDown() {
        database = nil
        sut = nil
        syncStore = nil
        super.tearDown()
    }

    private func tick(_ seconds: TimeInterval = 60) {
        clock = clock.addingTimeInterval(seconds)
    }

    // MARK: TC-1

    func test_GH153_TC1_v12까지돈DB를올리면_모든위시의이룬날사진이빈값이고_다른컬럼은그대로다() throws {
        // Given: v12 스키마의 진행 중·이룬(위시 사진 있음)·지운 위시
        let database = try AppDatabase.makeInMemory(migratedUpTo: "v12", seedSQL: [
            "INSERT INTO wish (id, category, title, createdAt, updatedAt) VALUES ('A', 'category_want_to_do', '서핑', 100, 10)",
            "INSERT INTO wish (id, category, title, isSuccess, finishDate, photoFileName, createdAt, updatedAt) "
                + "VALUES ('B', 'category_want_to_go', '제주', 1, 300, 'B-a.jpg', 200, 20)",
            "INSERT INTO wish (id, category, title, createdAt, updatedAt, deletedAt) VALUES ('C', 'category_want_to_get', '에어팟', 300, 30, 40)"
        ])

        // When: 앱 업데이트 — 남은 마이그레이션(v13)이 돈 뒤 읽는다
        let wishes = try database.snapshot().wishes.sorted { $0.id < $1.id }

        // Then
        XCTAssertEqual(wishes.map(\.finishPhotoFileName), ["", "", ""])
        XCTAssertEqual(wishes.map(\.photoFileName), ["", "B-a.jpg", ""])
        XCTAssertEqual(wishes.map(\.updatedAt), [10, 20, 30].map(Date.init(timeIntervalSinceReferenceDate:)))
        // 마이그레이션은 사진 큐에 새로 쌓지 않는다(시드 때 v8 트리거가 넣은 위시 사진만 있다)
        XCTAssertEqual(SyncStore(database: database).pendingPhotoFileNames(limit: 10), ["B-a.jpg"])
    }

    // MARK: TC-2

    func test_GH153_TC2_이룬날사진이름을넣으면_사진업로드큐에1줄들어가고_빈값이면들어가지않는다() throws {
        // Given
        _ = try sut.addWish(Wish(id: "w1", title: "제주", isSuccess: true)).get()
        XCTAssertEqual(syncStore.pendingPhotoCount(), 0)

        // When
        tick()
        _ = try sut.updateFinishPhoto(wishId: "w1", fileName: "w1-a.jpg").get()

        // Then
        XCTAssertEqual(syncStore.pendingPhotoFileNames(limit: 10), ["w1-a.jpg"])

        // When: 지우기(빈 값)
        syncStore.removePendingPhoto("w1-a.jpg")
        tick()
        _ = try sut.updateFinishPhoto(wishId: "w1", fileName: "").get()

        // Then
        XCTAssertEqual(syncStore.pendingPhotoCount(), 0)
    }

    func test_GH153_TC2_이룬날사진을저장하면_위시사진은그대로고_updatedAt이갱신된다() throws {
        // Given
        _ = try sut.addWish(Wish(id: "w1", title: "제주", isSuccess: true, photoFileName: "w1-p.jpg")).get()
        tick()

        // When
        let saved = try sut.updateFinishPhoto(wishId: "w1", fileName: "w1-a.jpg").get()

        // Then
        XCTAssertEqual(saved.finishPhotoFileName, "w1-a.jpg")
        XCTAssertEqual(saved.photoFileName, "w1-p.jpg")
        let record = try XCTUnwrap(database.snapshot().wishes.first)
        XCTAssertEqual(record.finishPhotoFileName, "w1-a.jpg")
        XCTAssertEqual(record.updatedAt, clock)
    }

    // MARK: TC-8 (저장소)

    func test_GH153_TC8_완료를취소하면_이룬날사진이름도지운다() throws {
        // Given
        let wish = try sut.addWish(Wish(id: "w1", title: "제주")).get()
        _ = try sut.finishWish(wish: wish).get()
        _ = try sut.updateFinishPhoto(wishId: "w1", fileName: "w1-a.jpg").get()

        // When
        let restored = try sut.cancelFinish(wishId: "w1").get()

        // Then
        XCTAssertEqual(restored.finishPhotoFileName, "")
        XCTAssertFalse(restored.isSuccess)
    }

    func test_GH153_TC8_지난완료의이룬날사진이름이남은싶을_다시완료하면_이름을지운다() throws {
        // Given: 구버전 기기의 완료 취소가 이름을 남긴 안 이룬 싶
        _ = try sut.addWish(Wish(id: "w1", title: "제주", finishPhotoFileName: "w1-old.jpg")).get()
        let wish = try XCTUnwrap(sut.fetchWish(id: "w1"))

        // When
        let finished = try sut.finishWish(wish: wish).get()

        // Then
        XCTAssertEqual(finished.finishPhotoFileName, "")
        XCTAssertEqual(try database.snapshot().wishes.first?.finishPhotoFileName, "")
    }

    // MARK: TC-18

    func test_GH153_TC18_수정문서로고쳐저장해도_이룬날사진이름을지우지않는다() throws {
        // Given: 다른 기기에서 받은 이름(파일은 아직 없음)이 있는 이룬 싶
        _ = try sut.addWish(Wish(id: "w1", title: "제주", isSuccess: true)).get()
        _ = try sut.updateFinishPhoto(wishId: "w1", fileName: "w1-remote.jpg").get()
        var edited = try XCTUnwrap(sut.fetchWish(id: "w1"))
        edited.title = "제주 한 달 살기"
        edited.finishPhotoFileName = ""
        tick()

        // When
        let saved = try sut.updateWish(edited).get()

        // Then
        XCTAssertEqual(saved.title, "제주 한 달 살기")
        XCTAssertEqual(saved.finishPhotoFileName, "w1-remote.jpg")
    }
}
