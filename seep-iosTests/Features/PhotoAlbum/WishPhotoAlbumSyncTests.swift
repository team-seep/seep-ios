import XCTest

@testable import seep_ios

/// 사진 여러 장의 저장 · 마이그레이션 · 동기화 (GH-206 R-3, R-9, R-10)
final class WishPhotoAlbumSyncTests: XCTestCase {
    private var server: FakeSyncServer!
    private var photoServer: FakePhotoServer!
    private var deviceA: SyncTestDevice!
    private var deviceB: SyncTestDevice!

    override func setUpWithError() throws {
        try super.setUpWithError()
        let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
        server = FakeSyncServer()
        photoServer = FakePhotoServer()
        deviceA = try SyncTestDevice(server: server, photoServer: photoServer, clock: start)
        deviceB = try SyncTestDevice(server: server, photoServer: photoServer, clock: start.addingTimeInterval(5))
    }

    override func tearDown() {
        server = nil
        photoServer = nil
        deviceA = nil
        deviceB = nil
        super.tearDown()
    }

    private func addAlbum(_ names: [String]) throws {
        deviceA.photoStorage.existingFileNames.formUnion(names)
        _ = try deviceA.repository.addWish(Wish(
            id: "w1", title: "성수 카페", photoFileName: names[0], morePhotoFileNames: Array(names.dropFirst())
        )).get()
    }

    private func signInBoth() async {
        _ = await deviceA.engine.startSession(uid: "uid-1") { _, _ in }
        _ = await deviceB.engine.startSession(uid: "uid-1") { _, _ in }
    }

    // MARK: GH-206 TC8

    func test_GH206_TC8_v22위시를마이그레이션하면_대표는그대로이고나머지는빈값이다() throws {
        // Given
        let database = try AppDatabase.makeInMemory(migratedUpTo: "v22", seedSQL: [
            "INSERT INTO wish (id, category, title, photoFileName, createdAt, updatedAt) VALUES ('A', 'category_want_to_go', '카페', 'a.jpg', 100, 10)"
        ])

        // When
        try database.migrateToLatest()

        // Then
        let record = try XCTUnwrap(database.snapshot().wishes.first)
        XCTAssertEqual(record.photoFileName, "a.jpg")
        XCTAssertEqual(record.morePhotoFileNames, "")
        XCTAssertEqual(record.updatedAt, Date(timeIntervalSinceReferenceDate: 10))
        XCTAssertEqual(WishRepositoryImpl(database: database).fetchWish(id: "A")?.photoFileNames, ["a.jpg"])
    }

    // MARK: GH-206 TC9

    func test_GH206_TC9_사진3장을동기화하면_다른기기에서같은순서로보인다() async throws {
        // Given
        await signInBoth()
        try addAlbum(["w1-a.jpg", "w1-b.jpg", "w1-c.jpg"])
        XCTAssertEqual(Set(deviceA.store.pendingPhotoFileNames(limit: 10)), ["w1-a.jpg", "w1-b.jpg", "w1-c.jpg"])

        // When
        let uploaded = await deviceA.engine.sync(trigger: .manual)
        let downloaded = await deviceB.engine.sync(trigger: .manual)

        // Then
        XCTAssertEqual(uploaded.photosUploaded, 3)
        XCTAssertEqual(downloaded.photosDownloaded, 3)
        XCTAssertEqual(deviceB.repository.fetchWish(id: "w1")?.photoFileNames, ["w1-a.jpg", "w1-b.jpg", "w1-c.jpg"])
        XCTAssertEqual(deviceB.photoStorage.existingFileNames, ["w1-a.jpg", "w1-b.jpg", "w1-c.jpg"])
        XCTAssertEqual(deviceB.store.pendingPhotoCount(), 0)
    }

    func test_GH206_TC9_목록을고치면_새로생긴이름만업로드큐에들어간다() async throws {
        // Given
        await signInBoth()
        try addAlbum(["w1-a.jpg", "w1-b.jpg", "w1-c.jpg"])
        await deviceA.engine.sync(trigger: .manual)
        XCTAssertEqual(deviceA.store.pendingPhotoCount(), 0)

        // When
        deviceA.tick()
        _ = try deviceA.repository.updatePhotos(wishId: "w1", fileNames: ["w1-a.jpg", "w1-c.jpg", "w1-b.jpg", "w1-d.jpg"]).get()

        // Then
        XCTAssertFalse(deviceA.store.pendingPhotoFileNames(limit: 10).contains("w1-b.jpg"))
        XCTAssertFalse(deviceA.store.pendingPhotoFileNames(limit: 10).contains("w1-c.jpg"))
        XCTAssertTrue(deviceA.store.pendingPhotoFileNames(limit: 10).contains("w1-d.jpg"))
    }

    func test_GH206_TC9_처음로그인하면_이미있던사진도모두올라간다() async throws {
        // Given: 비회원일 때 붙인 사진
        try addAlbum(["w1-a.jpg", "w1-b.jpg", "w1-c.jpg"])

        // When
        _ = await deviceA.engine.startSession(uid: "uid-1") { _, _ in }

        // Then
        XCTAssertEqual(Set(photoServer.files.keys), [
            "wishPhotos/uid-1/w1-a.jpg", "wishPhotos/uid-1/w1-b.jpg", "wishPhotos/uid-1/w1-c.jpg"
        ])
        XCTAssertEqual(deviceA.store.pendingPhotoCount(), 0)
    }

    func test_GH206_TC9_서버에없는사진이앞에많아도_뒤의사진을받는다() async throws {
        // Given: 앞의 위시 11개(110장)는 서버에 파일이 없다
        await signInBoth()
        try addAlbum(["w1-a.jpg", "w1-b.jpg"])
        await deviceA.engine.sync(trigger: .manual)
        deviceA.tick()
        for index in 0..<11 {
            let names = (0..<10).map { "x\(index)-\($0).jpg" }
            _ = try deviceA.repository.addWish(Wish(
                id: "x\(index)", title: "사진 없음", photoFileName: names[0], morePhotoFileNames: Array(names.dropFirst())
            )).get()
        }
        await deviceA.engine.sync(trigger: .manual)

        // When
        await deviceB.engine.sync(trigger: .manual)

        // Then
        XCTAssertEqual(deviceB.photoStorage.existingFileNames, ["w1-a.jpg", "w1-b.jpg"])
    }

    // MARK: GH-206 TC12

    func test_GH206_TC12_B가사진을받기전에제목을고쳐도_A의목록이남는다() async throws {
        // Given: A 의 사진이 아직 업로드 큐에 있어 B 는 위시만 받았다
        await signInBoth()
        try addAlbum(["w1-a.jpg", "w1-b.jpg"])
        photoServer.failUpload = true
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)
        XCTAssertTrue(deviceB.photoStorage.existingFileNames.isEmpty)

        // When
        deviceB.tick()
        var wish = try XCTUnwrap(deviceB.repository.fetchWish(id: "w1"))
        wish.title = "성수 새 카페"
        _ = try deviceB.repository.updateWish(wish).get()
        await deviceB.engine.sync(trigger: .manual)
        deviceA.tick(120)
        await deviceA.engine.sync(trigger: .manual)

        // Then
        XCTAssertEqual(deviceA.repository.fetchWish(id: "w1")?.title, "성수 새 카페")
        XCTAssertEqual(deviceA.repository.fetchWish(id: "w1")?.photoFileNames, ["w1-a.jpg", "w1-b.jpg"])
        XCTAssertEqual(Set(deviceA.store.pendingPhotoFileNames(limit: 10)), ["w1-a.jpg", "w1-b.jpg"])
    }

    // MARK: GH-206 TC4

    func test_GH206_TC4_구버전이대표만지워목록만남으면_첫사진을대표로본다() throws {
        // Given
        let record = WishRecord(wish: Wish(id: "w1", title: "카페", photoFileName: "", morePhotoFileNames: ["b.jpg", "c.jpg"]), updatedAt: Date())

        // When
        let wish = Wish(record: record, steps: [], savings: [], notifications: [])

        // Then
        XCTAssertEqual(wish.photoFileName, "b.jpg")
        XCTAssertEqual(wish.morePhotoFileNames, ["c.jpg"])
    }
}
