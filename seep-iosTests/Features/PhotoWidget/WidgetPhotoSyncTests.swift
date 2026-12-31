import ImageIO
import XCTest

@testable import seep_ios

/// 사진 위젯용 사본 맞추기 (GH-216 R-11~R-13). 임시 폴더와 메모리 DB 로 실제 구현을 돌린다
final class WidgetPhotoSyncTests: ViewModelTestCase {
    private var root: URL!
    private var database: AppDatabase!
    private var wishes: WishRepositoryImpl!
    private var photoStorage: WishPhotoStorageImpl!
    private var store: WidgetPhotoStore!
    private var sut: WidgetPhotoSync!
    private var reloadCount = 0

    override func setUpWithError() throws {
        try super.setUpWithError()
        root = FileManager.default.temporaryDirectory.appendingPathComponent("gh216-sync-\(UUID().uuidString)")
        database = try AppDatabase.makeInMemory()
        wishes = WishRepositoryImpl(database: database)
        photoStorage = WishPhotoStorageImpl(directory: root.appendingPathComponent("originals"))
        store = WidgetPhotoStore(directory: root.appendingPathComponent("copies"))
        reloadCount = 0
        sut = makeSync(repository: WidgetWishRepositoryImpl(database: database))
    }

    override func tearDown() {
        sut = nil
        try? FileManager.default.removeItem(at: root)
        store = nil
        photoStorage = nil
        wishes = nil
        database = nil
        super.tearDown()
    }

    private func makeSync(repository: WidgetWishRepository) -> WidgetPhotoSync {
        let wishes = self.wishes
        return WidgetPhotoSync(dependency: .init(
            repository: repository,
            photoStorage: photoStorage,
            store: store,
            installedWidgets: StubInstalledPhotoWidgets(widgets: []),
            reloadWidget: { [weak self] in DispatchQueue.main.async { self?.reloadCount += 1 } },
            observeChanges: { wishes?.observeChanges($0) }
        ))
    }

    private func addWish(_ id: String, hasOriginal: Bool = true) throws {
        if hasOriginal { try photoStorage.importPhoto(data: PhotoWidgetTestImage.jpeg(), fileName: "\(id).jpg") }
        _ = try wishes.addWish(Wish(id: id, title: id, photoFileName: "\(id).jpg")).get()
    }

    private func finish(_ id: String) throws {
        _ = try wishes.finishWish(wish: XCTUnwrap(wishes.fetchWish(id: id))).get()
    }

    // MARK: GH-216 TC5

    func test_GH216_TC5_이룬싶의사본은_위젯에골라둔것만남는다() throws {
        // Given
        for id in ["chosen", "not-chosen"] { try addWish(id) }
        sut.sync(widgets: [])
        for id in ["chosen", "not-chosen"] { try finish(id) }

        // When
        sut.sync(widgets: [.init(choice: .wish(id: "chosen")), .init(choice: .automatic)])

        // Then
        XCTAssertEqual(store.fileNames, ["chosen.jpg"])
    }

    // MARK: GH-216 TC9

    func test_GH216_TC9_사진을바꾸면_옛사본이사라지고새사본이생기며_원본은그대로다() throws {
        // Given
        try addWish("a")
        sut.sync(widgets: [])
        try photoStorage.importPhoto(data: PhotoWidgetTestImage.jpeg(), fileName: "a-new.jpg")

        // When: 대표를 바꾸고 옛 사진은 뒤로 보냈다
        _ = try wishes.updatePhotos(wishId: "a", fileNames: ["a-new.jpg", "a.jpg"]).get()
        let report = sut.sync(widgets: [])

        // Then
        XCTAssertEqual(report, .init(created: ["a-new.jpg"], removed: ["a.jpg"]))
        XCTAssertNotNil(photoStorage.photoURL(fileName: "a.jpg"))
        XCTAssertNotNil(photoStorage.photoURL(fileName: "a-new.jpg"))

        // When: 사진을 모두 지웠다
        _ = try wishes.updatePhotos(wishId: "a", fileNames: []).get()
        sut.sync(widgets: [])

        // Then
        XCTAssertTrue(store.fileNames.isEmpty)
    }

    func test_GH216_TC9_앱이켜진동안DB가바뀌면_스스로맞추고위젯을다시그린다() throws {
        // Given
        sut.appDidBecomeActive()

        // When
        try addWish("a")

        // Then
        waitUntil { self.store.fileNames == ["a.jpg"] && self.reloadCount > 0 }

        // When: 보내준 싶은 위젯에서 빠진다
        _ = try wishes.letGoWish(wishId: "a", reason: nil, note: "").get()

        // Then
        waitUntil { self.store.fileNames.isEmpty }
    }

    // MARK: GH-216 TC10

    func test_GH216_TC10_예전사진3장의사본을만들고_다시켜도새로만들지않는다() throws {
        // Given
        for id in ["a", "b", "c"] { try addWish(id) }

        // When
        let first = sut.sync(widgets: [])
        let second = sut.sync(widgets: [])

        // Then
        XCTAssertEqual(first.created, ["a.jpg", "b.jpg", "c.jpg"])
        XCTAssertTrue(second.isEmpty)
        let image = try XCTUnwrap(store.image("a.jpg"))
        XCTAssertEqual(max(image.width, image.height), 800)
    }

    // MARK: GH-216 TC11

    func test_GH216_TC11_주인없는사본만지운다() throws {
        // Given
        try addWish("a")
        sut.sync(widgets: [])
        let original = try XCTUnwrap(photoStorage.photoURL(fileName: "a.jpg"))
        XCTAssertTrue(store.makeCopy(of: original, fileName: "orphan.jpg"))

        // When
        let report = sut.sync(widgets: [])

        // Then
        XCTAssertEqual(report, .init(created: [], removed: ["orphan.jpg"]))
        XCTAssertEqual(store.fileNames, ["a.jpg"])
    }

    // MARK: GH-216 TC12

    func test_GH216_TC12_동기화로사진을늦게받으면_받은뒤사본을만들고위젯을다시그린다() throws {
        // Given: 문서만 먼저 왔다
        try addWish("a", hasOriginal: false)
        sut.appDidBecomeActive()
        XCTAssertTrue(sut.sync(widgets: []).isEmpty)

        // When
        try photoStorage.importPhoto(data: PhotoWidgetTestImage.jpeg(), fileName: "a.jpg")
        NotificationCenter.default.post(name: .wishPhotosDidDownload, object: nil)

        // Then
        waitUntil { self.store.fileNames == ["a.jpg"] && self.reloadCount == 1 }
    }

    // MARK: GH-216 TC14

    func test_GH216_TC14_모두지우면_사본이하나도없고_위젯을다시그린다() throws {
        // Given
        for id in ["a", "b"] { try addWish(id) }
        sut.sync(widgets: [])

        // When
        sut.removeAll()

        // Then
        waitUntil { self.store.fileNames.isEmpty && self.reloadCount == 1 }
    }

    // MARK: GH-216 TC17

    @MainActor
    func test_GH216_TC17_위젯을둔기기에서켜면_하루1번_위젯수를보낸다() async throws {
        // Given
        let preference = Preference(name: "test-gh216-usage")
        var now = Date(timeIntervalSince1970: 1_790_000_000)
        func log(widgets: [InstalledPhotoWidget]?) -> PhotoWidgetUsageLog {
            PhotoWidgetUsageLog(
                installedWidgets: StubInstalledPhotoWidgets(widgets: widgets),
                preference: preference,
                logManager: logManager,
                now: { now }
            )
        }

        // When: 위젯이 없으면 보내지 않고, 두 번 켜도 하루 1번이다
        await log(widgets: nil).sendIfNeeded()
        await log(widgets: []).sendIfNeeded()
        XCTAssertTrue(logManager.sentEvents.isEmpty)
        let widgets = [InstalledPhotoWidget(choice: .automatic), InstalledPhotoWidget(choice: .wish(id: "a"))]
        await log(widgets: widgets).sendIfNeeded()
        await log(widgets: widgets).sendIfNeeded()

        // Then
        XCTAssertEqual(logManager.sentEvents.count, 1)
        let event = try XCTUnwrap(logManager.sentEvents.first)
        XCTAssertEqual(event.name.rawValue, "photo_widget_installed")
        XCTAssertEqual(event.screen.rawValue, "app_launch")
        XCTAssertEqual(event.extraParameters?.count, 1)
        XCTAssertEqual(event.extraParameters?[.count] as? Int, 2)

        // When: 다음 날
        now = now.addingTimeInterval(24 * 60 * 60)
        await log(widgets: widgets).sendIfNeeded()

        // Then
        XCTAssertEqual(logManager.sentEvents.count, 2)
    }

    func test_GH216_TC17_위젯을눌러열면_photo_widget클릭로그이고_싶제목은없다() throws {
        // Given
        let link = try XCTUnwrap(WidgetDeepLink.wish(id: "a", source: .photoWidget).url)

        // When
        let event = try XCTUnwrap(WidgetDeepLink(string: link.absoluteString)?.source?.clickEvent)

        // Then
        XCTAssertEqual(event.screen.rawValue, "photo_widget")
        XCTAssertEqual(event.extraParameters?[.objectType] as? LogObjectType, .widget)
        XCTAssertEqual((event.extraParameters?[.objectId] as? LogObjectId)?.rawValue, "photo_widget")
        XCTAssertEqual(event.extraParameters?.count, 2)
    }

    // MARK: GH-216 TC19

    func test_GH216_TC19_DB를못읽거나_둔위젯을모르면_사본을지우지않는다() throws {
        // Given
        for id in ["a", "done"] { try addWish(id) }
        sut.sync(widgets: [])

        // When / Then: DB 를 못 읽었다
        XCTAssertTrue(makeSync(repository: FailingWidgetWishRepository()).sync(widgets: []).isEmpty)
        XCTAssertEqual(store.fileNames, ["a.jpg", "done.jpg"])

        // When / Then: 어떤 싶을 골랐는지 모르면 이룬 싶의 사본을 남긴다
        try finish("done")
        XCTAssertTrue(sut.sync(widgets: nil).isEmpty)
        XCTAssertTrue(sut.sync(widgets: [.init(choice: nil)]).isEmpty)
        XCTAssertEqual(store.fileNames, ["a.jpg", "done.jpg"])
    }
}
