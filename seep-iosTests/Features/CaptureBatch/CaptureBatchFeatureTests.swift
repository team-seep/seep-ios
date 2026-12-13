import XCTest

@testable import seep_ios

/// 캡처 여러 장으로 한 번에 담기 확인 시트 (GH-183)
final class CaptureBatchFeatureTests: ViewModelTestCase {
    private var wishRepository: MockWishRepository!
    private var photoStorage: MockWishPhotoStorage!
    private var photoTextRecognizer: MockPhotoTextRecognizer!
    private let now = Date(timeIntervalSince1970: 1_796_342_400) // 2026-12-04

    private let images = [Data([0x01]), Data([0x02]), Data([0x03])]
    private let chairLines = [
        RecognizedTextLine(text: "접이식 캠핑 체어 L", height: 15),
        RecognizedTextLine(text: "89,000원", height: 18),
        RecognizedTextLine(text: "장바구니", height: 12)
    ]
    private let kyotoLines = [RecognizedTextLine(text: "교토 아라시야마", height: 16)]
    private let tableLines = [
        RecognizedTextLine(text: "원목 사이드 테이블", height: 15),
        RecognizedTextLine(text: "129,000원", height: 18)
    ]

    override func setUp() {
        super.setUp()
        wishRepository = MockWishRepository()
        photoStorage = MockWishPhotoStorage()
        photoStorage.savePhotoResultForWishId = { .success("\($0)-photo.jpg") }
        photoTextRecognizer = MockPhotoTextRecognizer()
        photoTextRecognizer.isDeferred = true
    }

    override func tearDown() {
        wishRepository = nil
        photoStorage = nil
        photoTextRecognizer = nil
        super.tearDown()
    }

    private func makeSheet(images: [Data]? = nil, category: seep_ios.Category = .wantToGet) -> CaptureBatchViewModel {
        let sheet = CaptureBatchViewModel(
            config: .init(images: images ?? self.images, category: category, currency: "KRW"),
            dependency: .init(
                wishRepository: wishRepository,
                photoStorage: photoStorage,
                photoTextRecognizer: photoTextRecognizer,
                photoWishRecognizer: MockPhotoWishRecognizer(),
                logManager: logManager,
                randomEmoji: { "🎲" },
                now: { [unowned self] in self.now }
            )
        )
        sheet.send(.onAppear)
        return sheet
    }

    /// 1·2번은 제목을 찾고 3번은 글자가 없다
    private func makeRecognizedSheet(category: seep_ios.Category = .wantToGet) -> CaptureBatchViewModel {
        let sheet = makeSheet(category: category)
        photoTextRecognizer.complete(at: 0, with: chairLines)
        photoTextRecognizer.complete(at: 1, with: tableLines)
        photoTextRecognizer.complete(at: 2, with: [])
        return sheet
    }

    private var savedWishes: [Wish] { wishRepository.addWishesCalls.first ?? [] }

    // MARK: GH-183 TC2

    func test_GH183_TC2_고른사진마다글자를읽고_찾은줄은켜고못찾은줄은끈다() {
        // Given
        let sheet = makeSheet()

        // Then — 읽는 중에는 자리표시
        XCTAssertEqual(photoTextRecognizer.recognizedImages, images)
        XCTAssertEqual(sheet.state.rows.count, 3)
        XCTAssertTrue(sheet.state.rows.allSatisfy(\.isRecognizing))
        XCTAssertEqual(sheet.state.checkedCount, 0)

        // When — 장마다 끝나는 대로 채운다
        photoTextRecognizer.complete(at: 1, with: tableLines)
        XCTAssertEqual(sheet.state.rows[1].title, "원목 사이드 테이블")
        XCTAssertTrue(sheet.state.rows[0].isRecognizing)
        photoTextRecognizer.complete(at: 0, with: chairLines)
        photoTextRecognizer.complete(at: 2, with: [])

        // Then
        XCTAssertEqual(sheet.state.rows.map(\.title), ["접이식 캠핑 체어 L", "원목 사이드 테이블", ""])
        XCTAssertEqual(sheet.state.rows.map(\.isChecked), [true, true, false])
        XCTAssertEqual(sheet.state.rows.map(\.isNoTextVisible), [false, false, true])
        XCTAssertEqual(sheet.state.checkedCount, 2)
        XCTAssertEqual(sheet.state.photoCount, 3)
    }

    func test_GH183_TC2_고친제목은늦게온인식결과가덮지않는다() {
        // Given
        let sheet = makeSheet()
        sheet.send(.inputTitle(rowId: 0, "내가 적은 제목"))

        // When
        photoTextRecognizer.complete(at: 0, with: chairLines)

        // Then
        XCTAssertEqual(sheet.state.rows[0].title, "내가 적은 제목")
        XCTAssertEqual(sheet.state.rows[0].amount, PhotoTextAmount(amount: 89_000, currency: "KRW"))
    }

    func test_GH183_TC2_열한장을넘겨도_열장까지만줄이된다() {
        // When
        let sheet = makeSheet(images: (0..<11).map { Data([UInt8($0)]) })

        // Then
        XCTAssertEqual(sheet.state.rows.count, CaptureBatchViewModel.maxPhotoCount)
    }

    // MARK: GH-183 TC3

    func test_GH183_TC3_갖고싶어요에서금액을찾으면_금액칩이있고카테고리를바꾸면사라진다() {
        // Given
        let sheet = makeRecognizedSheet(category: .wantToGet)
        XCTAssertEqual(sheet.state.rows[0].amountChip, PhotoTextAmount(amount: 89_000, currency: "KRW"))

        // When
        sheet.send(.selectCategory(rowId: 0, .wantToGo))
        sheet.send(.tapSave)

        // Then
        XCTAssertNil(sheet.state.rows[0].amountChip)
        XCTAssertEqual(savedWishes.first?.category, .wantToGo)
        XCTAssertEqual(savedWishes.first?.targetAmount, 0)
        XCTAssertEqual(savedWishes[1].targetAmount, 129_000)
    }

    func test_GH183_TC3_금액칩을누르면_빼고저장한다() {
        // Given
        let sheet = makeRecognizedSheet(category: .wantToGet)

        // When
        sheet.send(.removeAmount(rowId: 0))
        sheet.send(.tapSave)

        // Then
        XCTAssertNil(sheet.state.rows[0].amountChip)
        XCTAssertEqual(savedWishes.first?.targetAmount, 0)
    }

    func test_GH183_TC3_하고싶어요로시작하면_금액칩이없다() {
        // When
        let sheet = makeRecognizedSheet(category: .wantToDo)

        // Then
        XCTAssertNil(sheet.state.rows[0].amountChip)
    }

    // MARK: GH-183 TC4

    func test_GH183_TC4_제목이빈줄은켤수없고_제목을적으면켤수있다() {
        // Given
        let sheet = makeRecognizedSheet()

        // When
        sheet.send(.toggleCheck(rowId: 2))

        // Then
        XCTAssertFalse(sheet.state.rows[2].isChecked)

        // When
        sheet.send(.inputTitle(rowId: 2, "필름 카메라"))
        sheet.send(.toggleCheck(rowId: 2))

        // Then
        XCTAssertTrue(sheet.state.rows[2].isChecked)
        XCTAssertEqual(sheet.state.checkedCount, 3)
    }

    func test_GH183_TC4_제목은18자까지만들어가고_비우면체크가꺼진다() {
        // Given
        let sheet = makeRecognizedSheet()

        // When
        sheet.send(.inputTitle(rowId: 0, "가나다라마바사아자차카타파하가나다라마바"))

        // Then
        XCTAssertEqual(sheet.state.rows[0].title.count, 18)

        // When
        sheet.send(.inputTitle(rowId: 0, ""))

        // Then
        XCTAssertFalse(sheet.state.rows[0].isChecked)
        XCTAssertEqual(sheet.state.checkedCount, 1)
    }

    func test_GH183_TC4_켜진줄이없으면_담기가꺼져있고눌러도저장하지않는다() {
        // Given
        let sheet = makeRecognizedSheet()
        sheet.send(.toggleCheck(rowId: 0))
        sheet.send(.toggleCheck(rowId: 1))

        // When
        sheet.send(.tapSave)

        // Then
        XCTAssertFalse(sheet.state.isSaveEnabled)
        XCTAssertTrue(photoStorage.savePhotoCalls.isEmpty)
        XCTAssertTrue(wishRepository.addWishesCalls.isEmpty)
    }

    // MARK: GH-183 TC5

    func test_GH183_TC5_켜진줄을한번에저장하고_사진카테고리이모지금액순서가맞다() {
        // Given — 갖고·가고·갖고
        let sheet = makeRecognizedSheet(category: .wantToGet)
        sheet.send(.inputTitle(rowId: 2, "필름 카메라"))
        sheet.send(.toggleCheck(rowId: 2))
        sheet.send(.selectCategory(rowId: 1, .wantToGo))

        // When
        sheet.send(.tapSave)

        // Then — 저장소는 한 번(한 트랜잭션)만 부른다
        XCTAssertEqual(wishRepository.addWishesCalls.count, 1)
        XCTAssertTrue(wishRepository.addedWishes.isEmpty)
        XCTAssertEqual(savedWishes.map(\.title), ["접이식 캠핑 체어 L", "원목 사이드 테이블", "필름 카메라"])
        XCTAssertEqual(savedWishes.map(\.category), [.wantToGet, .wantToGo, .wantToGet])
        XCTAssertEqual(savedWishes.map(\.emoji), ["🎲", "🎲", "🎲"])
        XCTAssertEqual(savedWishes.map(\.targetAmount), [89_000, 0, 0])
        XCTAssertEqual(savedWishes.map(\.photoFileName), savedWishes.map { "\($0.id)-photo.jpg" })
        XCTAssertEqual(photoStorage.savePhotoCalls.map(\.imageData), images)
        XCTAssertEqual(photoStorage.savePhotoCalls.map(\.wishId), savedWishes.map(\.id))
        // 날짜·알림·메모·태그는 비운다
        XCTAssertTrue(savedWishes.allSatisfy { $0.endDate == nil && $0.notifications.isEmpty && $0.memo.isEmpty && $0.tags.isEmpty })
        // 최근 생성순에서도 고른 순서대로 위부터 — 첫 장이 가장 늦다
        XCTAssertEqual(savedWishes.map(\.createdAt), [now, now.addingTimeInterval(-1), now.addingTimeInterval(-2)])
        XCTAssertEqual(sheet.route, .saved(savedWishes))
        XCTAssertTrue(photoStorage.deletedFileNames.isEmpty)
    }

    func test_GH183_TC5_꺼진줄은저장하지않는다() {
        // Given
        let sheet = makeRecognizedSheet()
        sheet.send(.toggleCheck(rowId: 1))

        // When
        sheet.send(.tapSave)

        // Then
        XCTAssertEqual(savedWishes.map(\.title), ["접이식 캠핑 체어 L"])
        XCTAssertEqual(photoStorage.savePhotoCalls.count, 1)
    }

    // MARK: GH-183 TC6

    func test_GH183_TC6_저장소가실패하면_아무것도저장되지않고쓴사진도지운다() {
        // Given
        let sheet = makeRecognizedSheet()
        wishRepository.addWishesResult = .failure(.writeFailed)

        // When
        sheet.send(.tapSave)

        // Then
        XCTAssertTrue(wishRepository.createdWishes.isEmpty)
        XCTAssertEqual(Set(photoStorage.deletedFileNames), Set(photoStorage.savePhotoCalls.map { "\($0.wishId)-photo.jpg" }))
        XCTAssertEqual(photoStorage.deletedFileNames.count, 2)
        XCTAssertEqual(sheet.route, .toast(Strings.Common.temporaryError))
        XCTAssertFalse(sheet.state.isSaving)
    }

    func test_GH183_TC6_사진을쓰는사이시트가사라지면_쓴사진을지운다() {
        // Given — 사진 쓰기가 비동기로 끝난다
        photoStorage.defersSavePhoto = true
        var sheet: CaptureBatchViewModel? = makeRecognizedSheet()
        weak var releasedSheet = sheet
        sheet?.send(.tapSave)

        // When
        sheet = nil
        photoStorage.finishPendingSaves()

        // Then
        XCTAssertNil(releasedSheet)
        XCTAssertEqual(photoStorage.deletedFileNames.count, 1)
        XCTAssertTrue(wishRepository.addWishesCalls.isEmpty)
        XCTAssertTrue(photoStorage.existingFileNames.isEmpty)
    }

    func test_GH183_TC6_저장하는사이고친줄은_받지않는다() {
        // Given
        photoStorage.defersSavePhoto = true
        let sheet = makeRecognizedSheet()
        sheet.send(.tapSave)

        // When
        sheet.send(.inputTitle(rowId: 0, "바꾼 제목"))
        sheet.send(.selectCategory(rowId: 1, .wantToGo))

        // Then
        XCTAssertEqual(sheet.state.rows[0].title, "접이식 캠핑 체어 L")
        XCTAssertEqual(sheet.state.rows[1].category, .wantToGet)
    }

    func test_GH183_TC6_저장하는사이늦게온인식결과는_줄을켜지않는다() {
        // Given — 셋째 줄은 아직 읽는 중
        photoStorage.defersSavePhoto = true
        let sheet = makeSheet()
        photoTextRecognizer.complete(at: 0, with: chairLines)
        photoTextRecognizer.complete(at: 1, with: tableLines)
        sheet.send(.tapSave)

        // When
        photoTextRecognizer.complete(at: 2, with: tableLines)

        // Then
        XCTAssertFalse(sheet.state.rows[2].isChecked)
        XCTAssertEqual(sheet.state.rows[2].title, "")
        XCTAssertEqual(sheet.state.checkedCount, 2)
    }

    func test_GH183_TC6_두번째사진을못쓰면_위시를저장하지않고첫사진도지운다() {
        // Given
        let sheet = makeRecognizedSheet()
        var count = 0
        photoStorage.savePhotoResultForWishId = { wishId in
            count += 1
            return count == 2 ? .failure(.writeFailed) : .success("\(wishId)-photo.jpg")
        }

        // When
        sheet.send(.tapSave)

        // Then
        XCTAssertTrue(wishRepository.addWishesCalls.isEmpty)
        XCTAssertEqual(photoStorage.deletedFileNames, ["\(photoStorage.savePhotoCalls[0].wishId)-photo.jpg"])
        XCTAssertEqual(sheet.route, .toast(WishPhotoStorageError.writeFailed.localizedDescription))
    }

    // MARK: GH-183 TC7

    func test_GH183_TC7_제목을고친뒤닫으면_버릴지묻고버리면아무것도남지않는다() {
        // Given
        let sheet = makeRecognizedSheet()
        sheet.send(.inputTitle(rowId: 0, "캠핑 의자"))
        XCTAssertTrue(sheet.state.hasEdits)

        // When
        sheet.send(.tapLater)

        // Then
        XCTAssertEqual(sheet.route, .confirmDiscard)

        // When
        sheet.send(.routeHandled)
        sheet.send(.confirmDiscard)

        // Then
        XCTAssertEqual(sheet.route, .close)
        XCTAssertTrue(wishRepository.addWishesCalls.isEmpty)
        XCTAssertTrue(photoStorage.savePhotoCalls.isEmpty)
        XCTAssertTrue(photoStorage.existingFileNames.isEmpty)
    }

    func test_GH183_TC7_고친게없으면_묻지않고닫는다() {
        // Given
        let sheet = makeRecognizedSheet()

        // When
        sheet.send(.tapLater)

        // Then
        XCTAssertFalse(sheet.state.hasEdits)
        XCTAssertEqual(sheet.route, .close)
        XCTAssertTrue(photoStorage.savePhotoCalls.isEmpty)
    }

    func test_GH183_TC7_카테고리만바꿔도_닫을때버릴지묻는다() {
        // Given
        let sheet = makeRecognizedSheet()
        sheet.send(.selectCategory(rowId: 1, .wantToGo))

        // When
        sheet.send(.tapLater)

        // Then
        XCTAssertTrue(sheet.state.hasEdits)
        XCTAssertEqual(sheet.route, .confirmDiscard)
    }

    // MARK: GH-183 TC8

    func test_GH183_TC8_갖고둘가고하나를담으면_토스트에다른카테고리수를보인다() {
        // Given
        let saved = [
            Wish(id: "a", category: .wantToGet, title: "a"),
            Wish(id: "b", category: .wantToGo, title: "b"),
            Wish(id: "c", category: .wantToGet, title: "c")
        ]

        // When
        let summary = CaptureBatchSummary(saved: saved, writeCategory: .wantToGet)

        // Then
        XCTAssertEqual(summary?.message, "👏 싶 3개를 담았어요")
        XCTAssertEqual(summary?.otherCategoryText, "1개는 가고 싶어요에")
        XCTAssertEqual(summary?.otherCategory, .wantToGo)
        XCTAssertEqual(summary?.representative.id, "a")
    }

    func test_GH183_TC8_다른카테고리가여럿이면_다른카테고리에로묶는다() {
        // Given
        let saved = [
            Wish(id: "a", category: .wantToGet, title: "a"),
            Wish(id: "b", category: .wantToGo, title: "b"),
            Wish(id: "c", category: .wantToDo, title: "c")
        ]

        // When
        let summary = CaptureBatchSummary(saved: saved, writeCategory: .wantToGet)

        // Then
        XCTAssertEqual(summary?.otherCategoryText, "2개는 다른 카테고리에")
        XCTAssertEqual(summary?.otherCategory, .wantToGo)
    }

    func test_GH183_TC8_적기카테고리에하나도없으면_첫위시카테고리로가고나머지를센다() {
        // Given
        let saved = [
            Wish(id: "a", category: .wantToGo, title: "a"),
            Wish(id: "b", category: .wantToGo, title: "b")
        ]

        // When
        let summary = CaptureBatchSummary(saved: saved, writeCategory: .wantToGet)

        // Then
        XCTAssertEqual(summary?.representative.category, .wantToGo)
        XCTAssertNil(summary?.otherCategoryText)
        XCTAssertEqual(summary?.message, "👏 싶 2개를 담았어요")
    }

    // MARK: GH-183 TC11

    func test_GH183_TC11_담기를누르면_저장클릭로그가장수와함께1건간다() {
        // Given — 3장 중 글자로 제목을 채운 2개 + 직접 적은 1개
        let sheet = makeRecognizedSheet()
        sheet.send(.inputTitle(rowId: 2, "필름 카메라"))
        sheet.send(.toggleCheck(rowId: 2))

        // When
        sheet.send(.tapSave)

        // Then
        let clicks = logManager.sentEvents.compactMap { $0 as? ClickEvent }
            .filter { ($0.extraParameters?[.objectId] as? LogObjectId) == .saveCaptureBatch }
        XCTAssertEqual(clicks.count, 1)
        XCTAssertEqual(clicks.first?.screen, .captureBatchBottomSheet)
        XCTAssertEqual(clicks.first?.extraParameters?[.objectType] as? LogObjectType, .button)
        XCTAssertEqual(clicks.first?.extraParameters?[.photoCount] as? Int, 3)
        XCTAssertEqual(clicks.first?.extraParameters?[.wishCount] as? Int, 3)
        XCTAssertEqual(clicks.first?.extraParameters?[.titleCount] as? Int, 2)
    }

    func test_GH183_TC11_글자로채운제목을고치면_titleCount에서뺀다() {
        // Given — 글자로 채운 2개 중 1개를 고쳐 씀
        let sheet = makeRecognizedSheet()
        sheet.send(.inputTitle(rowId: 0, "캠핑 의자"))

        // When
        sheet.send(.tapSave)

        // Then
        let clicks = logManager.sentEvents.compactMap { $0 as? ClickEvent }
            .filter { ($0.extraParameters?[.objectId] as? LogObjectId) == .saveCaptureBatch }
        XCTAssertEqual(clicks.first?.extraParameters?[.wishCount] as? Int, 2)
        XCTAssertEqual(clicks.first?.extraParameters?[.titleCount] as? Int, 1)
    }

    func test_GH183_TC11_저장에실패하면_저장로그를보내지않는다() {
        // Given
        let sheet = makeRecognizedSheet()
        wishRepository.addWishesResult = .failure(.writeFailed)

        // When
        sheet.send(.tapSave)

        // Then
        XCTAssertTrue(logManager.sentEvents.isEmpty)
    }
}
