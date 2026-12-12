import XCTest

@testable import seep_ios

/// 적기 문서의 "캡처 여러 장으로 한 번에 담기" 진입 줄과 확인 시트 연결 (GH-183)
final class WishFormCaptureBatchFeatureTests: WishFormFeatureTestCase {
    private let images = [Data([0x01]), Data([0x02]), Data([0x03])]

    private func makeForm(
        mode: WishFormMode = .add(.wantToGet),
        previousWishId: String? = nil,
        companions: [WishCompanion] = []
    ) -> WishFormViewModel {
        WishFormViewModel(
            config: .init(mode: mode, previousWishId: previousWishId, companions: companions),
            dependency: .init(
                wishRepository: wishRepository,
                notificationManager: notificationManager,
                logManager: logManager,
                userDefaults: userDefaults,
                linkMetadataProvider: linkMetadataProvider,
                linkPreviewCache: linkPreviewCache,
                photoStorage: photoStorage,
                photoTextRecognizer: photoTextRecognizer,
                photoWishRecognizer: photoWishRecognizer,
                linkPreviewDelay: nil,
                randomEmoji: { "🎲" },
                now: { [unowned self] in self.now },
                defaultCurrency: { "KRW" }
            )
        )
    }

    private func captureBatchSheet(_ form: WishFormViewModel) -> CaptureBatchViewModel? {
        guard case .captureBatch(let sheet) = form.state.sheet else { return nil }
        return sheet
    }

    // MARK: GH-183 TC1

    func test_GH183_TC1_새로적기에서제목이비어있으면_진입줄이보이고한글자적으면사라진다() {
        // Given
        let form = makeForm()

        // Then
        XCTAssertTrue(form.isCaptureBatchEntryVisible)

        // When
        form.send(.inputTitle("캠"))

        // Then
        XCTAssertFalse(form.isCaptureBatchEntryVisible)

        // When
        form.send(.inputTitle(""))

        // Then
        XCTAssertTrue(form.isCaptureBatchEntryVisible)
    }

    func test_GH183_TC1_수정이어서적기사람별모아보기에서는_진입줄이없다() {
        XCTAssertFalse(makeForm(mode: .edit(Wish(id: "w", category: .wantToGet, title: ""))).isCaptureBatchEntryVisible)
        XCTAssertFalse(makeForm(previousWishId: "prev").isCaptureBatchEntryVisible)
        XCTAssertFalse(makeForm(companions: [WishCompanion(personId: "p", name: "민지")]).isCaptureBatchEntryVisible)
    }

    func test_GH183_TC1_제목에공백만있으면_진입줄이그대로있다() {
        let form = makeForm()
        form.send(.inputTitle(" "))
        XCTAssertTrue(form.isCaptureBatchEntryVisible)
    }

    func test_GH183_TC1_이모지를골랐으면_진입줄을숨긴다() {
        let form = makeForm()
        form.send(.selectEmoji("🎸"))
        XCTAssertFalse(form.isCaptureBatchEntryVisible)
    }

    func test_GH183_TC1_제목이비어도메모를적었으면_진입줄을숨긴다() {
        // Given
        let form = makeForm()
        form.send(.selectCategory(.wantToGo))

        // Then — 카테고리만 바꾼 건 적은 게 아니다
        XCTAssertTrue(form.isCaptureBatchEntryVisible)

        // When
        form.send(.inputMemo("주말에"))

        // Then
        XCTAssertFalse(form.isCaptureBatchEntryVisible)
    }

    // MARK: GH-183 TC11

    func test_GH183_TC11_진입줄을누르면_사진고르기를띄우고클릭로그가1건간다() {
        // Given
        let form = makeForm()

        // When
        form.send(.tapCaptureBatch)

        // Then
        XCTAssertEqual(form.route, .captureBatchPicker)
        let clicks = logManager.sentEvents.compactMap { $0 as? ClickEvent }
            .filter { ($0.extraParameters?[.objectId] as? LogObjectId) == .captureBatchEntry }
        XCTAssertEqual(clicks.count, 1)
        XCTAssertEqual(clicks.first?.screen, .write)
        XCTAssertEqual(clicks.first?.extraParameters?[.objectType] as? LogObjectType, .button)
    }

    // MARK: GH-183 TC2

    func test_GH183_TC2_고른사진을넘기면_적기카테고리로확인시트를연다() throws {
        // Given
        let form = makeForm(mode: .add(.wantToGo))

        // When
        form.send(.pickCaptureBatchPhotos(images))

        // Then
        let sheet = try XCTUnwrap(captureBatchSheet(form))
        XCTAssertEqual(sheet.state.rows.count, 3)
        XCTAssertTrue(sheet.state.rows.allSatisfy { $0.category == .wantToGo })
    }

    func test_GH183_TC2_한장도못읽으면_시트를열지않고안내한다() {
        // Given
        let form = makeForm()

        // When
        form.send(.pickCaptureBatchPhotos([]))

        // Then
        XCTAssertNil(form.state.sheet)
        XCTAssertEqual(form.route, .toast(WishPhotoStorageError.invalidImage.localizedDescription))
    }

    func test_GH183_TC2_사진을읽는사이제목을적었으면_늦게온사진은버린다() {
        // Given
        let form = makeForm()
        form.send(.tapCaptureBatch)
        form.send(.routeHandled)
        form.send(.inputTitle("캠"))

        // When
        form.send(.pickCaptureBatchPhotos(images))

        // Then
        XCTAssertNil(form.state.sheet)
    }

    func test_GH183_TC2_확인시트가떠있으면_늦게온사진이바꾸지않는다() throws {
        // Given
        let form = makeForm()
        form.send(.pickCaptureBatchPhotos(images))
        let first = try XCTUnwrap(captureBatchSheet(form))

        // When
        form.send(.pickCaptureBatchPhotos([Data([0x09])]))

        // Then
        let current = try XCTUnwrap(captureBatchSheet(form))
        XCTAssertTrue(current === first)
        XCTAssertEqual(current.state.rows.count, 3)
    }

    // MARK: GH-183 TC7

    func test_GH183_TC7_시트를닫으면_문서로돌아오고아무것도저장하지않는다() throws {
        // Given
        let form = makeForm()
        form.send(.pickCaptureBatchPhotos(images))
        let sheet = try XCTUnwrap(captureBatchSheet(form))

        // When — 다음에 할게요 → 시트가 닫기 route 를 처리했다
        sheet.send(.tapLater)
        sheet.send(.routeHandled)

        // Then
        XCTAssertNil(form.state.sheet)
        XCTAssertNil(form.route)
        XCTAssertTrue(wishRepository.createdWishes.isEmpty)
        XCTAssertTrue(photoStorage.savePhotoCalls.isEmpty)
    }

    // MARK: GH-183 TC8

    func test_GH183_TC8_담으면_토스트와함께적기카테고리홈으로닫는다() throws {
        // Given — 갖고 싶어요 문서에서 3장, 1장은 가고 싶어요로
        photoStorage.savePhotoResultForWishId = { .success("\($0).jpg") }
        photoTextRecognizer.result = [RecognizedTextLine(text: "원목 사이드 테이블", height: 15)]
        let form = makeForm(mode: .add(.wantToGet))
        form.send(.pickCaptureBatchPhotos(images))
        let sheet = try XCTUnwrap(captureBatchSheet(form))
        sheet.send(.onAppear)
        sheet.send(.selectCategory(rowId: 1, .wantToGo))

        // When
        sheet.send(.tapSave)
        guard case .saved = sheet.route else { return XCTFail("저장하지 않았다") }
        sheet.send(.routeHandled)

        // Then
        XCTAssertNil(form.state.sheet)
        guard case .finishCaptureBatch(let summary) = form.route else { return XCTFail("적기 화면을 닫지 않았다") }
        XCTAssertEqual(summary.message, "👏 싶 3개를 담았어요")
        XCTAssertEqual(summary.otherCategoryText, "1개는 가고 싶어요에")
        XCTAssertEqual(summary.representative.category, .wantToGet)

        // When — 끝난 뒤에는 저장·닫기를 받지 않는다
        form.send(.routeHandled)
        form.send(.tapClose)

        // Then
        XCTAssertNil(form.route)
    }
}
