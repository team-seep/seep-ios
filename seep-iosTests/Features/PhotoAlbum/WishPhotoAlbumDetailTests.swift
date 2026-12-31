import XCTest

@testable import seep_ios

/// 상세 사진 넘겨 보기 · 전체 화면 보기 · 편집 시트 (GH-206 R-5~R-7)
final class WishPhotoAlbumDetailTests: ViewModelTestCase {
    private var repository: MockWishRepository!
    private var storage: MockWishPhotoStorage!
    private var library: MockPhotoLibrary!
    private var updates: [[String]] = []

    override func setUp() {
        super.setUp()
        repository = MockWishRepository()
        storage = MockWishPhotoStorage()
        library = MockPhotoLibrary()
        updates = []
    }

    override func tearDown() {
        repository = nil
        storage = nil
        library = nil
        super.tearDown()
    }

    private func makePhoto(count: Int, isEditable: Bool = true) -> WishPhotoViewModel {
        let names = (1...count).map { "\($0).jpg" }
        storage.existingFileNames = Set(names)
        let wish = Wish(id: "wish-1", title: "성수 카페", photoFileName: names[0], morePhotoFileNames: Array(names.dropFirst()))
        let viewModel = WishPhotoViewModel(
            config: .init(wish: wish, isEditable: isEditable),
            dependency: .init(wishRepository: repository, photoStorage: storage, logManager: logManager)
        )
        viewModel.onUpdate = { [unowned self] in updates.append($0) }
        return viewModel
    }

    private func editSheet(_ viewModel: WishPhotoViewModel) throws -> WishPhotoEditViewModel {
        viewModel.send(.tapEdit)
        var sheet: WishPhotoEditViewModel?
        if case .edit(let presented) = viewModel.route { sheet = presented }
        return try XCTUnwrap(sheet)
    }

    private func viewer(_ viewModel: WishPhotoViewModel) throws -> WishPhotoViewerViewModel {
        viewModel.send(.tapPhoto)
        var viewer: WishPhotoViewerViewModel?
        if case .viewer(let presented) = viewModel.route { viewer = presented }
        return try XCTUnwrap(viewer)
    }

    private func makeViewer(readData: @escaping (URL) -> Data? = { _ in Data([0x01]) }) -> WishPhotoViewerViewModel {
        WishPhotoViewerViewModel(
            config: .init(photos: [WishPhotoItem(fileName: "1.jpg", url: URL(fileURLWithPath: "/tmp/1.jpg"))]),
            dependency: .init(photoLibrary: library, readData: readData)
        )
    }

    // MARK: GH-206 TC6

    func test_GH206_TC6_2번째로넘기고누르면_전체화면이2번째사진으로열린다() throws {
        // Given
        let photo = makePhoto(count: 4)
        XCTAssertEqual(photo.state.selectedIndex, 0)

        // When
        photo.send(.selectPage(index: 1))
        let viewer = try viewer(photo)

        // Then
        XCTAssertEqual(viewer.state.index, 1)
        XCTAssertEqual(viewer.state.positionText, "2 / 4")

        // When: 썸네일로 4번째로 간다
        viewer.send(.select(index: 3))

        // Then
        XCTAssertEqual(viewer.state.positionText, "4 / 4")
    }

    func test_GH206_TC6_이룬날사진으로다시읽어도_보던사진자리를지킨다() {
        // Given
        let photo = makePhoto(count: 3)
        photo.send(.selectPage(index: 2))

        // When
        photo.send(.reload(Wish(id: "wish-1", photoFileName: "1.jpg", morePhotoFileNames: ["2.jpg", "3.jpg"])))

        // Then
        XCTAssertEqual(photo.state.selectedIndex, 2)
    }

    func test_GH206_TC6_대표만못받았어도_담을때칸에서받은사진을연다() throws {
        // Given
        let photo = makePhoto(count: 2)
        storage.existingFileNames = ["2.jpg"]
        photo.send(.reload(Wish(id: "wish-1", photoFileName: "1.jpg", morePhotoFileNames: ["2.jpg"])))

        // When / Then
        XCTAssertTrue(photo.isAlbumViewable)
        XCTAssertEqual(try viewer(photo).state.photos.map(\.fileName), ["2.jpg"])
    }

    // MARK: GH-206 TC7

    func test_GH206_TC7_저장을누르면_권한을묻고_허용하면사진을넣고토스트를띄운다() {
        // Given
        library.status = .notDetermined
        library.statusAfterRequest = .authorized
        let viewer = makeViewer()

        // When
        viewer.send(.tapSave)

        // Then
        waitUntil { viewer.route != nil }
        XCTAssertEqual(library.requestCount, 1)
        XCTAssertEqual(library.savedData, [Data([0x01])])
        XCTAssertEqual(viewer.route, .toast(Strings.PhotoAlbum.savedToast))
    }

    func test_GH206_TC7_권한을거절하면_저장하지않고설정안내를띄운다() {
        // Given
        library.status = .denied
        let viewer = makeViewer()

        // When
        viewer.send(.tapSave)

        // Then
        waitUntil { viewer.route != nil }
        XCTAssertEqual(viewer.route, .permissionDeniedAlert)
        XCTAssertTrue(library.savedData.isEmpty)
    }

    func test_GH206_TC7_저장이실패하면_실패토스트를띄운다() {
        // Given
        library.saveError = PhotoLibraryError.saveFailed
        let viewer = makeViewer()

        // When
        viewer.send(.tapSave)

        // Then
        waitUntil { viewer.route != nil }
        XCTAssertEqual(viewer.route, .toast(Strings.SharePhoto.saveFailed))
    }

    // MARK: GH-206 TC14

    func test_GH206_TC14_상세사진을누르면_open_photo_viewer가사진수와함께1건전송된다() {
        // Given
        let photo = makePhoto(count: 4, isEditable: false)

        // When
        photo.send(.tapPhoto)

        // Then
        let events = clickEvents(objectId: .openPhotoViewer)
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.screen, .wishDetail)
        XCTAssertEqual(events.first?.extraParameters?[.count] as? Int, 4)
    }

    // MARK: GH-206 TC15

    func test_GH206_TC15_사진2장이상상세를열면_photo_album노출이한번만전송된다() {
        // Given
        let album = makePhoto(count: 2)
        let single = makePhoto(count: 1)

        // When
        single.send(.onAppear)
        XCTAssertTrue(logManager.sentEvents.isEmpty)
        album.send(.onAppear)
        album.send(.onAppear)

        // Then
        XCTAssertEqual(logManager.sentEvents.count, 1)
        let event = logManager.sentEvents.first
        XCTAssertEqual(event?.name, .impression)
        XCTAssertEqual(event?.screen, .wishDetail)
        XCTAssertEqual(event?.extraParameters?[.objectId] as? LogObjectId, .photoAlbum)
    }

    // MARK: GH-206 TC17

    func test_GH206_TC17_편집에서더하고지우고순서를바꿔확인하면_저장되고상세에보인다() throws {
        // Given
        let photo = makePhoto(count: 3)
        storage.savePhotoResult = .success("new.jpg")
        let sheet = try editSheet(photo)

        // When
        sheet.send(.tapAdd)
        XCTAssertEqual(sheet.route, .photoPicker)
        sheet.send(.pickPhotos([Data([0x01])]))
        sheet.send(.remove(id: "1.jpg"))
        sheet.send(.move(id: "3.jpg", to: "2.jpg"))
        XCTAssertTrue(repository.updatePhotosCalls.isEmpty)
        sheet.send(.tapDone)

        // Then
        XCTAssertEqual(repository.updatePhotosCalls.map(\.fileNames), [["3.jpg", "2.jpg", "new.jpg"]])
        XCTAssertEqual(photo.state.photos.map(\.fileName), ["3.jpg", "2.jpg", "new.jpg"])
        XCTAssertEqual(updates, [["3.jpg", "2.jpg", "new.jpg"]])
        XCTAssertEqual(storage.deletedFileNames, ["1.jpg"])
        XCTAssertEqual(sheet.route, .dismiss)
    }

    func test_GH206_TC17_확인전에닫으면_아무것도바뀌지않는다() throws {
        // Given
        let photo = makePhoto(count: 3)
        let sheet = try editSheet(photo)

        // When
        sheet.send(.remove(id: "1.jpg"))
        sheet.send(.pickPhotos([Data([0x01])]))

        // Then: 시트가 그냥 닫혔다
        XCTAssertTrue(repository.updatePhotosCalls.isEmpty)
        XCTAssertTrue(storage.savePhotoCalls.isEmpty)
        XCTAssertTrue(storage.deletedFileNames.isEmpty)
        XCTAssertEqual(photo.state.photos.count, 3)
    }

    func test_GH206_TC17_더보기의사진지우기는_한장일때만있다() {
        // Given / When / Then
        XCTAssertTrue(makePhoto(count: 1).isDeletable)
        XCTAssertFalse(makePhoto(count: 2).isDeletable)
    }

    func test_GH206_TC17_이룬날사진이있어사진섹션이없으면_더보기의사진편집으로연다() {
        // Given
        let names = ["1.jpg", "2.jpg"]
        storage.existingFileNames = Set(names + ["finish.jpg"])
        var wish = Wish(id: "wish-1", title: "성수 카페", isSuccess: true, photoFileName: names[0], morePhotoFileNames: [names[1]])
        XCTAssertFalse(moreMenuItems(wish).contains(.editPhotos), "사진 섹션에 편집이 있다")

        // When
        wish.finishPhotoFileName = "finish.jpg"
        let detail = makeDetail(wish)
        detail.send(.tapMore)
        detail.send(.routeHandled)
        detail.send(.selectMoreItem(.editPhotos))

        // Then
        let items = moreMenuItems(wish)
        XCTAssertTrue(items.contains(.editPhotos))
        XCTAssertFalse(items.contains(.deletePhoto))
        guard case .edit = detail.photo?.route else { return XCTFail("편집 시트가 열리지 않았다") }
    }

    private func moreMenuItems(_ wish: Wish) -> [DetailMoreMenu.Item] {
        let detail = makeDetail(wish)
        detail.send(.tapMore)
        guard case .moreMenu(let items) = detail.route else { return [] }
        return items
    }

    private func makeDetail(_ wish: Wish) -> WishDetailViewModel {
        repository.fetchWishResult = [wish]
        let detail = WishDetailViewModel(
            config: .init(wishId: wish.id, mode: .fromFinish),
            dependency: .init(
                wishRepository: repository,
                notificationManager: MockNotificationManager(),
                logManager: logManager,
                preference: Preference(name: "test-gh206-\(UUID().uuidString)"),
                photoStorage: storage,
                linkMetadataProvider: MockLinkMetadataProvider(),
                linkPreviewCache: MockLinkPreviewCache(),
                calendarManager: MockCalendarManager(),
                nearbyAlertScheduler: MockNearbyAlertScheduler(),
                togetherManager: MockTogetherManager(),
                cheerManager: MockCheerManager()
            )
        )
        detail.send(.onAppear)
        return detail
    }

    func test_GH206_TC17_고른사진을읽는중에확인하면_닫지않고안내한다() throws {
        // Given
        let sheet = try editSheet(makePhoto(count: 1))

        // When
        sheet.send(.loadingPhotos(true))
        sheet.send(.tapDone)

        // Then
        XCTAssertEqual(sheet.route, .toast(Strings.PhotoAlbum.loading))

        // When
        sheet.send(.loadingPhotos(false))
        sheet.send(.pickPhotos([Data([0x01])]))
        sheet.send(.tapDone)

        // Then
        XCTAssertEqual(repository.updatePhotosCalls.count, 1)
        XCTAssertEqual(sheet.route, .dismiss)
    }

    func test_GH206_TC17_편집하는사이다른기기사진이들어오면_지우지않고뒤에남긴다() throws {
        // Given
        let photo = makePhoto(count: 1)
        storage.savePhotoResult = .success("new.jpg")
        let sheet = try editSheet(photo)
        repository.fetchWishResult = [Wish(id: "wish-1", photoFileName: "1.jpg", morePhotoFileNames: ["remote.jpg"])]

        // When
        sheet.send(.pickPhotos([Data([0x01])]))
        sheet.send(.tapDone)

        // Then
        XCTAssertEqual(repository.updatePhotosCalls.map(\.fileNames), [["1.jpg", "new.jpg", "remote.jpg"]])
        XCTAssertTrue(storage.deletedFileNames.isEmpty)
    }

    func test_GH206_TC17_빈자리에서고른사진을읽거나쓰는중이면_사진고르기를또열지않는다() {
        // Given
        let photo = WishPhotoViewModel(
            config: .init(wish: Wish(id: "wish-1"), isEditable: true),
            dependency: .init(wishRepository: repository, photoStorage: storage, logManager: logManager)
        )
        storage.defersSavePhoto = true

        // When / Then: 읽는 중
        photo.send(.loadingPhotos(true))
        photo.send(.tapAdd)
        XCTAssertNil(photo.route)

        // When / Then: 쓰는 중
        photo.send(.loadingPhotos(false))
        photo.send(.pickPhotos([Data([0x01])]))
        XCTAssertTrue(photo.state.isBusy)
        photo.send(.tapAdd)
        XCTAssertNil(photo.route)

        // When / Then: 끝났다
        storage.completePendingSave()
        XCTAssertFalse(photo.state.isBusy)
        XCTAssertEqual(photo.state.photos.count, 1)
    }

    func test_GH206_TC17_파일없이이름만10개면_붙이기가편집시트를연다() {
        // Given
        let photo = makePhoto(count: 10)
        storage.existingFileNames = []
        photo.send(.reload(Wish(id: "wish-1", photoFileName: "1.jpg", morePhotoFileNames: (2...10).map { "\($0).jpg" })))

        // When
        photo.send(.tapAdd)

        // Then
        guard case .edit = photo.route else { return XCTFail("편집 시트가 열리지 않았다") }
    }

    // MARK: GH-206 TC18

    func test_GH206_TC18_편집저장이실패하면_새파일을지우고시트를열어둔다() throws {
        // Given
        let photo = makePhoto(count: 1)
        storage.savePhotoResultQueue = [.success("a.jpg"), .success("b.jpg")]
        repository.updatePhotosResult = .failure(.writeFailed)
        let sheet = try editSheet(photo)

        // When
        sheet.send(.pickPhotos([Data([0x01]), Data([0x02])]))
        sheet.send(.tapDone)

        // Then
        XCTAssertEqual(storage.deletedFileNames, ["a.jpg", "b.jpg"])
        XCTAssertEqual(sheet.route, .toast(RepositoryError.writeFailed.localizedDescription))
        XCTAssertFalse(sheet.state.isSaving)
        XCTAssertTrue(updates.isEmpty)
    }
}
