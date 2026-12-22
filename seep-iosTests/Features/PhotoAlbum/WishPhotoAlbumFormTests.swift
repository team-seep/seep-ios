import XCTest

@testable import seep_ios

/// 작성·수정 문서의 "사진 n/10" 줄 (GH-206 R-1~R-4)
final class WishPhotoAlbumFormTests: WishFormFeatureTestCase {
    private func image(_ byte: UInt8) -> Data { Data([byte]) }

    private func names(_ count: Int) -> [String] { (1...count).map { "wish-1-\($0).jpg" } }

    /// 사진 파일이 모두 이 기기에 있는 위시
    private func albumWish(count: Int) -> Wish {
        photoStorage.existingFileNames = Set(names(count))
        return Wish(id: "wish-1", title: "성수 카페", photoFileName: names(count)[0], morePhotoFileNames: Array(names(count).dropFirst()))
    }

    // MARK: GH-206 TC1

    func test_GH206_TC1_새싶에사진3장을골라저장하면_첫장이대표이고나머지는순서대로저장된다() {
        // Given
        let form = makeWrite(category: .wantToGo)
        photoStorage.savePhotoResultQueue = [.success("a.jpg"), .success("b.jpg"), .success("c.jpg")]

        // When
        form.send(.tapChip(.photo))
        form.send(.pickPhotos([image(1), image(2), image(3)]))
        form.send(.tapSave)

        // Then
        let added = wishRepository.addedWishes.first
        XCTAssertEqual(photoStorage.savePhotoCalls.map(\.imageData), [image(1), image(2), image(3)])
        XCTAssertEqual(added?.photoFileName, "a.jpg")
        XCTAssertEqual(added?.morePhotoFileNames, ["b.jpg", "c.jpg"])
        XCTAssertEqual(logManager.sentEvents.filter { $0.name == .savePhoto }.count, 1)
    }

    // MARK: GH-206 TC2

    func test_GH206_TC2_사진9장에3장을고르면_1장만붙고10장안내토스트가뜬다() {
        // Given
        let form = makeEdit(albumWish(count: 9))

        // When
        form.send(.tapAddPhoto)
        form.send(.routeHandled)
        form.send(.pickPhotos([image(1), image(2), image(3)]))

        // Then
        XCTAssertEqual(form.state.photos.photos.count, 10)
        XCTAssertEqual(form.state.photos.remainingCount, 0)
        XCTAssertEqual(form.route, .toast(Strings.PhotoAlbum.limitFormat(10)))
    }

    func test_GH206_TC2_사진이10장이면_사진더하기는사진고르기대신토스트를띄운다() {
        // Given
        let form = makeEdit(albumWish(count: 10))

        // When
        form.send(.tapAddPhoto)

        // Then
        XCTAssertEqual(form.route, .toast(Strings.PhotoAlbum.limitFormat(10)))
    }

    // MARK: GH-206 TC3

    func test_GH206_TC3_3번째사진을맨앞으로옮겨저장하면_그사진이대표가된다() {
        // Given
        let form = makeEdit(albumWish(count: 4))

        // When
        form.send(.movePhoto(id: "wish-1-3.jpg", to: "wish-1-1.jpg"))
        form.send(.tapSave)

        // Then
        let updated = wishRepository.updatedWishes.first
        XCTAssertEqual(updated?.photoFileNames, ["wish-1-3.jpg", "wish-1-1.jpg", "wish-1-2.jpg", "wish-1-4.jpg"])
        XCTAssertEqual(updated?.photoFileName, "wish-1-3.jpg")
        XCTAssertTrue(photoStorage.savePhotoCalls.isEmpty)
        XCTAssertTrue(photoStorage.deletedFileNames.isEmpty)
    }

    func test_GH206_TC3_앞사진을뒤로끌면_끈자리로들어간다() {
        // Given
        let form = makeEdit(albumWish(count: 4))

        // When
        form.send(.movePhoto(id: "wish-1-1.jpg", to: "wish-1-3.jpg"))

        // Then
        XCTAssertEqual(form.state.photos.photos.map(\.id), ["wish-1-2.jpg", "wish-1-3.jpg", "wish-1-1.jpg", "wish-1-4.jpg"])
        XCTAssertTrue(form.hasChanges)
    }

    // MARK: GH-206 TC4

    func test_GH206_TC4_대표를지우고저장하면_2번째가대표가되고지운파일만사라진다() {
        // Given
        let form = makeEdit(albumWish(count: 4))

        // When
        form.send(.removePhoto(id: "wish-1-1.jpg"))
        XCTAssertTrue(photoStorage.deletedFileNames.isEmpty)
        form.send(.tapSave)

        // Then
        XCTAssertEqual(wishRepository.updatedWishes.first?.photoFileNames, ["wish-1-2.jpg", "wish-1-3.jpg", "wish-1-4.jpg"])
        XCTAssertEqual(photoStorage.deletedFileNames, ["wish-1-1.jpg"])
    }

    func test_GH206_TC4_마지막사진까지지우면_사진블록이칩으로돌아간다() {
        // Given
        let form = makeEdit(albumWish(count: 1))

        // When
        form.send(.removePhoto(id: "wish-1-1.jpg"))

        // Then
        XCTAssertFalse(form.visibleBlocks.contains(.photo))
        XCTAssertTrue(form.chips.contains(.photo))
    }

    // MARK: GH-206 TC12

    func test_GH206_TC12_사진을받기전에제목만고쳐저장하면_사진이름이모두남는다() {
        // Given
        let wish = albumWish(count: 3)
        photoStorage.existingFileNames = []
        let form = makeEdit(wish)

        // When
        form.send(.inputTitle("성수 새 카페"))
        form.send(.tapSave)

        // Then
        XCTAssertFalse(form.visibleBlocks.contains(.photo))
        XCTAssertEqual(wishRepository.updatedWishes.first?.photoFileNames, names(3))
        XCTAssertTrue(photoStorage.deletedFileNames.isEmpty)
    }

    func test_GH206_TC12_고치는사이다른기기사진이들어오면_그이름도남는다() {
        // Given
        let form = makeEdit(albumWish(count: 1))
        wishRepository.fetchWishResult = [albumWish(count: 3)]

        // When
        form.send(.inputTitle("성수 새 카페"))
        form.send(.tapSave)

        // Then
        XCTAssertEqual(wishRepository.updatedWishes.first?.photoFileNames, names(3))
        XCTAssertTrue(photoStorage.deletedFileNames.isEmpty)
    }

    func test_GH206_TC12_일부만받은싶에사진을더해저장해도_받지못한이름이남는다() {
        // Given
        let wish = albumWish(count: 3)
        photoStorage.existingFileNames = ["wish-1-1.jpg"]
        photoStorage.savePhotoResult = .success("new.jpg")
        let form = makeEdit(wish)

        // When
        form.send(.tapAddPhoto)
        form.send(.pickPhotos([image(1)]))
        form.send(.tapSave)

        // Then
        XCTAssertEqual(form.photoTrayItems.filter { $0.source == .pending }.count, 2)
        XCTAssertEqual(wishRepository.updatedWishes.first?.photoFileNames, names(3) + ["new.jpg"])
        XCTAssertTrue(photoStorage.deletedFileNames.isEmpty)
    }

    // MARK: GH-206 TC13

    func test_GH206_TC13_사진더하기로붙이면_붙은장수와함께add_more_photos가1건전송된다() {
        // Given
        let form = makeEdit(albumWish(count: 9))

        // When
        form.send(.tapAddPhoto)
        XCTAssertTrue(clickEvents(objectId: .addMorePhotos).isEmpty)
        form.send(.pickPhotos([image(1), image(2)]))

        // Then
        let events = clickEvents(objectId: .addMorePhotos)
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.screen, .wishEdit)
        XCTAssertEqual(events.first?.extraParameters?[.count] as? Int, 1)
    }

    func test_GH206_TC13_칩으로처음붙이면_add_block만보내고add_more_photos는없다() {
        // Given
        let form = makeWrite(category: .wantToGo)

        // When
        form.send(.tapChip(.photo))
        form.send(.pickPhotos([image(1), image(2)]))

        // Then
        XCTAssertEqual(clickEvents(objectId: .addBlock).count, 1)
        XCTAssertTrue(clickEvents(objectId: .addMorePhotos).isEmpty)
    }

    // MARK: GH-206 TC18

    func test_GH206_TC18_사진하나를쓰다실패하면_이번에쓴파일을모두지우고안내한다() {
        // Given
        let form = makeWrite(category: .wantToGo)
        photoStorage.savePhotoResultQueue = [.success("a.jpg"), .success("b.jpg"), .failure(.writeFailed)]

        // When
        form.send(.pickPhotos([image(1), image(2), image(3)]))
        form.send(.tapSave)

        // Then
        XCTAssertTrue(wishRepository.addedWishes.isEmpty)
        XCTAssertEqual(photoStorage.deletedFileNames, ["a.jpg", "b.jpg"])
        XCTAssertEqual(form.route, .toast(WishPhotoStorageError.writeFailed.localizedDescription))
        XCTAssertEqual(form.state.photos.photos.count, 3)
    }

    func test_GH206_TC18_위시저장이실패하면_새파일만지우고기존파일은남긴다() {
        // Given
        let form = makeEdit(albumWish(count: 2))
        photoStorage.savePhotoResultQueue = [.success("a.jpg"), .success("b.jpg")]
        wishRepository.updateWishResult = .failure(.writeFailed)

        // When
        form.send(.removePhoto(id: "wish-1-1.jpg"))
        form.send(.pickPhotos([image(1), image(2)]))
        form.send(.tapSave)

        // Then
        XCTAssertEqual(photoStorage.deletedFileNames, ["a.jpg", "b.jpg"])
        guard case .toast = form.route else { return XCTFail("에러 토스트가 없다") }
    }
}
