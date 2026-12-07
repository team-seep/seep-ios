import XCTest

@testable import seep_ios

/// 도장첩 지역 저장 (GH-170 R-2, R-6, TC-3·TC-5·TC-6). 메모리 DB 로 실제 구현·마이그레이션·동기화 큐를 돌린다
final class VisitedStampsRepositoryTests: XCTestCase {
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

    private func addStamp(_ id: String, region: String = "") throws -> Wish {
        let place = WishPlace(name: "성산일출봉", address: "제주 서귀포시", latitude: 33.458, longitude: 126.942, region: region)
        let wish = try sut.addWish(Wish(id: id, emoji: "🌅", category: .wantToGo, title: "일출", place: place)).get()
        return try sut.finishWish(wish: wish).get()
    }

    private func update(_ id: String, _ region: String, latitude: Double = 33.458, longitude: Double = 126.942) -> PlaceRegionUpdate {
        PlaceRegionUpdate(wishId: id, latitude: latitude, longitude: longitude, region: region)
    }

    private func stampIds() -> [String] {
        VisitedStampBook.stamps(from: sut.fetchAllFinishedWishes()).map(\.wishId)
    }

    // MARK: GH-170 TC5

    func test_GH170_TC5_장소를붙이면지역이저장되고_바꾸면새지역_지우면빈값이다() throws {
        // Given
        let wish = try sut.addWish(Wish(id: "w1", category: .wantToGo, title: "여행")).get()

        // When / Then
        let jeju = WishPlace(name: "성산일출봉", address: "제주", latitude: 33.4, longitude: 126.9, region: "제주")
        XCTAssertEqual(try sut.updatePlace(wishId: wish.id, place: jeju).get().place?.region, "제주")
        let tokyo = WishPlace(name: "도쿄타워", address: "도쿄", latitude: 35.6, longitude: 139.7, region: "일본")
        XCTAssertEqual(try sut.updatePlace(wishId: wish.id, place: tokyo).get().place?.region, "일본")
        _ = try sut.updatePlace(wishId: wish.id, place: nil).get()
        XCTAssertNil(sut.fetchWish(id: "w1")?.place)
        XCTAssertEqual(try XCTUnwrap(database.snapshot().wishes.first { $0.id == "w1" }).placeRegion, "")
    }

    func test_GH170_TC5_장소를붙여새로적은위시는_지역도같이저장된다() throws {
        // When
        _ = try addStamp("w1", region: "제주")

        // Then
        XCTAssertEqual(sut.fetchWish(id: "w1")?.place?.region, "제주")
    }

    // MARK: GH-170 TC3

    func test_GH170_TC3_완료취소_장소지우기_위시삭제면_도장에서빠진다() throws {
        // Given
        _ = try addStamp("cancel")
        _ = try addStamp("unplace")
        _ = try addStamp("delete")
        XCTAssertEqual(Set(stampIds()), ["cancel", "unplace", "delete"])

        // When
        _ = try sut.cancelFinish(wishId: "cancel").get()
        _ = try sut.updatePlace(wishId: "unplace", place: nil).get()
        sut.deleteWish(id: "delete")

        // Then
        XCTAssertEqual(stampIds(), [])
    }

    // MARK: GH-170 TC6

    func test_GH170_TC6_v19까지돈DB의장소붙은위시는_지역이빈값이다() throws {
        // Given
        let database = try AppDatabase.makeInMemory(migratedUpTo: "v19", seedSQL: [
            """
            INSERT INTO wish (id, category, title, isSuccess, finishDate, placeName, latitude, longitude, createdAt, updatedAt)
            VALUES ('A', 'category_want_to_go', '일출', 1, 200, '성산일출봉', 33.458, 126.942, 100, 10)
            """
        ])

        // When
        let record = try XCTUnwrap(database.snapshot().wishes.first)

        // Then
        XCTAssertEqual(record.placeRegion, "")
        XCTAssertEqual(record.updatedAt, Date(timeIntervalSinceReferenceDate: 10))
        let stamps = VisitedStampBook.stamps(from: WishRepositoryImpl(database: database).fetchAllFinishedWishes())
        XCTAssertEqual(stamps.map(\.wishId), ["A"])
        XCTAssertEqual(stamps.first?.region, "")
    }

    func test_GH170_TC6_역지오코딩지역을저장하면_updatedAt이갱신되고_서버로보낼위시문서에placeRegion이실린다() throws {
        // Given
        _ = try addStamp("w1")
        let syncStore = SyncStore(database: database)
        let lastSeq = try XCTUnwrap(syncStore.pendingDocuments(limit: 100)).lastSeq
        syncStore.removeOutbox(upTo: lastSeq)

        // When
        clock = clock.addingTimeInterval(60)
        _ = try sut.updatePlaceRegions([update("w1", "제주")]).get()

        // Then
        XCTAssertEqual(sut.fetchWish(id: "w1")?.place?.region, "제주")
        let document = try XCTUnwrap(syncStore.pendingDocuments(limit: 100)?.documents.first { $0.collection == .wish && $0.id == "w1" })
        XCTAssertEqual(document.fields["placeRegion"], .text("제주"))
        XCTAssertEqual(document.updatedAt, clock.timeIntervalSinceReferenceDate)
    }

    func test_GH170_TC6_기다리는사이지워졌거나_장소가빠졌거나_이미지역이생긴위시는_건너뛴다() throws {
        // Given
        _ = try addStamp("deleted")
        _ = try addStamp("unplaced")
        _ = try addStamp("filled", region: "서울")
        _ = try addStamp("ok")
        sut.deleteWish(id: "deleted")
        _ = try sut.updatePlace(wishId: "unplaced", place: nil).get()

        // When
        _ = try sut.updatePlaceRegions(["deleted", "unplaced", "filled", "ok", "missing"].map { update($0, "제주") }).get()

        // Then
        XCTAssertEqual(sut.fetchWish(id: "filled")?.place?.region, "서울")
        XCTAssertEqual(sut.fetchWish(id: "ok")?.place?.region, "제주")
        let unplaced = try XCTUnwrap(database.snapshot().wishes.first { $0.id == "unplaced" })
        XCTAssertEqual(unplaced.placeRegion, "")
    }

    func test_GH170_TC6_지오코딩한사이장소가다른곳으로바뀌었으면_옛좌표의지역을저장하지않는다() throws {
        // Given — 성산일출봉 좌표로 지오코딩하는 사이 장소를 지역 모르는 곳으로 바꿈
        _ = try addStamp("w1")
        let moved = WishPlace(name: "바다 위", address: "", latitude: 34.0, longitude: 128.0)
        _ = try sut.updatePlace(wishId: "w1", place: moved).get()

        // When
        _ = try sut.updatePlaceRegions([update("w1", "제주")]).get()

        // Then
        XCTAssertEqual(sut.fetchWish(id: "w1")?.place?.region, "")
    }
}
