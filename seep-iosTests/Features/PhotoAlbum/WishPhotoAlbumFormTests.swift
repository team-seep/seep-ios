import ImageIO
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

    func test_GH206_TC1_고른사진을읽는중에저장하면_저장하지않고안내하고_다읽은뒤에는사진과함께저장된다() {
        // Given
        let form = makeWrite(category: .wantToGo)
        photoStorage.savePhotoResult = .success("a.jpg")
        form.send(.loadingPhotos(true))

        // When
        form.send(.tapSave)

        // Then
        XCTAssertEqual(form.route, .toast(Strings.PhotoAlbum.loading))
        XCTAssertTrue(wishRepository.addedWishes.isEmpty)

        // When
        form.send(.loadingPhotos(false))
        form.send(.pickPhotos([image(1)]))
        form.send(.tapSave)

        // Then
        XCTAssertEqual(wishRepository.addedWishes.first?.photoFileNames, ["a.jpg"])
    }

    func test_GH206_TC1_아주큰원본은_줄여서들고있고_작은원본은그대로둔다() async throws {
        // Given: 압축되지 않는 노이즈 사진 (긴 변 3200)
        let large = try noisePNG(width: 3200, height: 1600)
        XCTAssertGreaterThan(large.count, WishPhotoDecoder.maxOriginalBytes)

        // When
        let reduced = await WishPhotoDecoder.reduced(large)
        let small = await WishPhotoDecoder.reduced(image(1))

        // Then
        XCTAssertLessThan(reduced.count, large.count)
        XCTAssertEqual(DetailImageDecoder.cgImage(data: reduced, maxPixelSize: 5000)?.width, WishPhotoDecoder.reducedPixelSize)
        XCTAssertEqual(small, image(1))
    }

    func test_GH206_TC1_세로로긴큰캡처는_글자를읽을만큼짧은변을남긴다() async throws {
        // Given
        let capture = try noisePNG(width: 1100, height: 6000)
        XCTAssertGreaterThan(capture.count, WishPhotoDecoder.maxOriginalBytes)

        // When
        let reduced = await WishPhotoDecoder.reduced(capture)

        // Then
        let image = try XCTUnwrap(DetailImageDecoder.cgImage(data: reduced, maxPixelSize: 10000))
        XCTAssertGreaterThanOrEqual(image.width, 1079)
    }

    private func noisePNG(width: Int, height: Int) throws -> Data {
        var generator = SystemRandomNumberGenerator()
        var pixels = Data(count: width * height * 4)
        pixels.withUnsafeMutableBytes { buffer in
            let words = buffer.bindMemory(to: UInt64.self)
            for index in words.indices { words[index] = generator.next() }
        }
        let provider = try XCTUnwrap(CGDataProvider(data: pixels as CFData))
        let image = try XCTUnwrap(CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        ))
        let output = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(output, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return output as Data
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

    func test_GH206_TC2_파일없이이름만10개면_사진칩이줄을꺼내고_지우고새로붙일수있다() {
        // Given
        let wish = albumWish(count: 10)
        photoStorage.existingFileNames = []
        let form = makeEdit(wish)
        XCTAssertTrue(form.chips.contains(.photo))

        // When
        form.send(.tapChip(.photo))

        // Then
        XCTAssertNil(form.route)
        XCTAssertEqual(form.photoTrayItems.filter { $0.source == .pending }.count, 10)
        XCTAssertFalse(form.hasChanges)

        // When
        form.send(.removePhoto(id: "wish-1-1.jpg"))
        form.send(.tapAddPhoto)

        // Then
        XCTAssertEqual(form.route, .photoPicker)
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

    func test_GH206_TC12_사진을더하는사이다른기기사진이들어오면_둘다남는다() {
        // Given
        let form = makeEdit(albumWish(count: 1))
        wishRepository.fetchWishResult = [albumWish(count: 2)]
        photoStorage.savePhotoResult = .success("new.jpg")

        // When
        form.send(.pickPhotos([image(1)]))
        form.send(.tapSave)

        // Then
        XCTAssertEqual(wishRepository.updatedWishes.first?.photoFileNames, ["wish-1-1.jpg", "new.jpg", "wish-1-2.jpg"])
        XCTAssertTrue(photoStorage.deletedFileNames.isEmpty)
    }

    func test_GH206_TC12_다른기기에서지운사진은_되살아나지않고_내가지운사진도남지않는다() {
        // Given / When
        let merged = WishPhotoMerge.merge(edited: ["c", "a", "new"], initial: ["a", "b", "c"], latest: ["b", "c", "remote"])

        // Then: a 는 다른 기기가, b 는 내가 지웠다
        XCTAssertEqual(merged, ["c", "new", "remote"])
        XCTAssertEqual(WishPhotoMerge.merge(edited: ["b"], initial: ["a"], latest: nil), ["b"])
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

    func test_GH206_TC18_사진을쓰는사이제목을지우면_저장하지않고새파일을지운다() {
        // Given
        let form = makeWrite(category: .wantToGo)
        photoStorage.savePhotoResult = .success("a.jpg")
        photoStorage.defersSavePhoto = true
        form.send(.pickPhotos([image(1)]))
        form.send(.tapSave)

        // When
        form.send(.inputTitle(""))
        photoStorage.completePendingSave()

        // Then
        XCTAssertTrue(wishRepository.addedWishes.isEmpty)
        XCTAssertEqual(form.state.titleError, Strings.writeErrorTitleEmpty)
        XCTAssertEqual(photoStorage.deletedFileNames, ["a.jpg"])
    }
}
