import XCTest

@testable import seep_ios

/// 캡처 여러 장 담기 시트를 기기 안 AI 로 알아보기 (GH-197 R-6 ~ R-8)
final class CaptureBatchAIFeatureTests: ViewModelTestCase {
    private var wishRepository: MockWishRepository!
    private var photoStorage: MockWishPhotoStorage!
    private var photoTextRecognizer: MockPhotoTextRecognizer!
    private var photoWishRecognizer: MockPhotoWishRecognizer!

    private let images = [Data([0x01]), Data([0x02]), Data([0x03])]
    private let chair = PhotoWishGuess(titles: ["접이식 캠핑 의자"], category: .wantToGet, priceText: "89,000원", recognized: true)
    private let shrine = PhotoWishGuess(titles: ["교토 후시미 이나리 신사"], category: .wantToGo, priceText: nil, recognized: true)
    private let table = PhotoWishGuess(titles: ["원목 사이드 테이블"], category: .wantToGet, priceText: nil, recognized: true)

    override func setUp() {
        super.setUp()
        wishRepository = MockWishRepository()
        photoStorage = MockWishPhotoStorage()
        photoStorage.savePhotoResultForWishId = { .success("\($0)-photo.jpg") }
        photoTextRecognizer = MockPhotoTextRecognizer()
        photoTextRecognizer.isDeferred = true
        photoWishRecognizer = MockPhotoWishRecognizer()
        photoWishRecognizer.isAvailable = true
    }

    override func tearDown() {
        wishRepository = nil
        photoStorage = nil
        photoTextRecognizer = nil
        photoWishRecognizer = nil
        super.tearDown()
    }

    private func makeSheet(
        images: [Data]? = nil,
        category: seep_ios.Category = .wantToGet,
        timeout: Duration = .seconds(20)
    ) -> CaptureBatchViewModel {
        let sheet = CaptureBatchViewModel(
            config: .init(images: images ?? self.images, category: category, currency: "KRW"),
            dependency: .init(
                wishRepository: wishRepository,
                photoStorage: photoStorage,
                photoTextRecognizer: photoTextRecognizer,
                photoWishRecognizer: photoWishRecognizer,
                photoAITimeout: timeout,
                logManager: logManager,
                randomEmoji: { "🎲" },
                now: { Date(timeIntervalSince1970: 1_796_342_400) }
            )
        )
        sheet.send(.onAppear)
        return sheet
    }

    /// index 번째 요청이 들어올 때까지 기다렸다가 끝낸다. 요청 순서와 줄이 다르면 rowId 를 준다
    private func complete(_ sheet: CaptureBatchViewModel, at index: Int, rowId: Int? = nil, with guess: PhotoWishGuess?) {
        waitUntil { self.photoWishRecognizer.callCount > index }
        photoWishRecognizer.complete(at: index, with: guess)
        waitUntil { !sheet.state.rows[rowId ?? index].isRecognizing }
    }

    private var analyzeEvents: [any LogEventType] {
        logManager.sentEvents.filter { $0.name == .photoAiAnalyze }
    }

    // MARK: TC-1

    func test_GH197_TC1_지원안되면_글자읽기가불리고모델은0회다() {
        // Given
        photoWishRecognizer.isAvailable = false

        // When
        let sheet = makeSheet()

        // Then
        XCTAssertFalse(sheet.state.isAIMode)
        XCTAssertEqual(photoTextRecognizer.recognizedImages, images)
        XCTAssertEqual(photoWishRecognizer.callCount, 0)
        XCTAssertEqual(photoWishRecognizer.prewarmCount, 0)
    }

    func test_GH197_TC2_지원되면_글자읽기는0회이고_미리올린뒤한장씩차례로부른다() {
        // When
        let sheet = makeSheet()

        // Then — 첫 장만 부르고 나머지는 기다린다
        waitUntil { self.photoWishRecognizer.callCount == 1 }
        XCTAssertTrue(sheet.state.isAIMode)
        XCTAssertEqual(photoTextRecognizer.recognizedImages, [])
        XCTAssertEqual(photoWishRecognizer.prewarmCount, 1)
        XCTAssertEqual(sheet.state.analyzingRowId, 0)

        // When — 첫 장이 끝나야 다음 장을 부른다
        complete(sheet, at: 0, with: chair)

        // Then
        waitUntil { self.photoWishRecognizer.callCount == 2 }
        XCTAssertEqual(photoWishRecognizer.recognizedImages, [images[0], images[1]])
        XCTAssertEqual(sheet.state.analyzingRowId, 1)
    }

    // MARK: TC-3

    func test_GH197_TC3_가격이보인줄만금액칩이있고_통화없는숫자는버린다() {
        // Given
        let sheet = makeSheet()

        // When
        complete(sheet, at: 0, with: chair)
        complete(sheet, at: 1, with: PhotoWishGuess(titles: ["캠핑 랜턴"], category: .wantToGet, priceText: nil, recognized: true))
        complete(sheet, at: 2, with: PhotoWishGuess(titles: ["캠핑 테이블"], category: .wantToGet, priceText: "89000", recognized: true))

        // Then
        XCTAssertEqual(sheet.state.rows[0].amountChip, PhotoTextAmount(amount: 89_000, currency: "KRW"))
        XCTAssertNil(sheet.state.rows[1].amountChip)
        XCTAssertNil(sheet.state.rows[2].amountChip)
    }

    // MARK: TC-4

    func test_GH197_TC4_끝난줄을고친뒤늦게온결과는덮지않고_도착순서대로채운다() {
        // Given
        let sheet = makeSheet()
        complete(sheet, at: 0, with: chair)
        XCTAssertEqual(sheet.state.rows[0].title, "접이식 캠핑 의자")
        XCTAssertFalse(sheet.state.isSaveEnabled)
        XCTAssertEqual(sheet.state.recognizedCount, 1)
        // 알아보는 중에는 담기를 눌러도 저장하지 않는다
        sheet.send(.tapSave)
        XCTAssertTrue(wishRepository.addWishesCalls.isEmpty)
        XCTAssertFalse(sheet.state.isSaving)

        // When — 끝난 1번 줄을 고치는 사이 2·3번이 온다
        sheet.send(.inputTitle(rowId: 0, "내 캠핑 의자"))
        complete(sheet, at: 1, with: shrine)

        // Then — 아직 3번이 남아 담지 못한다
        XCTAssertEqual(sheet.state.recognizedCount, 2)
        XCTAssertTrue(sheet.state.isAnalyzing)
        XCTAssertFalse(sheet.state.isSaveEnabled)
        XCTAssertTrue(sheet.state.rows[2].isRecognizing)

        // When
        complete(sheet, at: 2, with: table)

        // Then
        XCTAssertEqual(sheet.state.rows.map(\.title), ["내 캠핑 의자", "교토 후시미 이나리 신사", "원목 사이드 테이블"])
        XCTAssertEqual(sheet.state.recognizedCount, 3)
        XCTAssertFalse(sheet.state.isAnalyzing)
        XCTAssertTrue(sheet.state.isSaveEnabled)
        XCTAssertEqual(sheet.state.checkedCount, 3)
    }

    // MARK: TC-5

    func test_GH197_TC5_기다리지않고직접적기면_남은분석이취소되고빈줄이되며바로담을수있다() {
        // Given — 1번은 끝났고 2번을 알아보는 중
        let sheet = makeSheet()
        complete(sheet, at: 0, with: chair)
        waitUntil { self.photoWishRecognizer.callCount == 2 }

        // When
        sheet.send(.tapSkipWaiting)

        // Then
        waitUntil { self.photoWishRecognizer.cancelledIndices == [1] }
        XCTAssertFalse(sheet.state.isAnalyzing)
        XCTAssertNil(sheet.state.analyzingRowId)
        XCTAssertEqual(sheet.state.rows[1].title, "")
        XCTAssertFalse(sheet.state.rows[1].isChecked)
        XCTAssertEqual(sheet.state.rows[2].title, "")
        XCTAssertFalse(sheet.state.rows[2].isChecked)
        XCTAssertTrue(sheet.state.isSaveEnabled)
        // 3번은 부르지 않는다
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        XCTAssertEqual(photoWishRecognizer.callCount, 2)
    }

    // MARK: TC-6

    func test_GH197_TC6_모델이다른카테고리를고르면_줄카테고리가바뀌고표시가있으며금액칩은없다() {
        // Given
        let sheet = makeSheet(category: .wantToGet)

        // When
        complete(sheet, at: 0, with: PhotoWishGuess(
            titles: ["교토 후시미 이나리 신사"], category: .wantToGo, priceText: "500円", recognized: true
        ))

        // Then
        let row = sheet.state.rows[0]
        XCTAssertEqual(row.category, .wantToGo)
        XCTAssertTrue(row.isCategoryAutoChanged(writeCategory: .wantToGet))
        XCTAssertNil(row.amountChip)
        XCTAssertFalse(sheet.state.hasEdits)

        // When — 사람이 직접 고르면 표시가 사라진다
        sheet.send(.selectCategory(rowId: 0, .wantToDo))

        // Then
        XCTAssertFalse(sheet.state.rows[0].isCategoryAutoChanged(writeCategory: .wantToGet))
    }

    // MARK: TC-7

    func test_GH197_TC7_오류시간초과못알아봄은_그줄만알아보지못했어요이고다른줄은계속된다() {
        // Given
        let sheet = makeSheet(images: images + [Data([0x04])], timeout: .seconds(1))

        // When — 답 없음 / 오류 / 못 알아봄 / 시간 초과
        complete(sheet, at: 0, with: nil)
        waitUntil { self.photoWishRecognizer.callCount == 2 }
        photoWishRecognizer.fail(at: 1)
        waitUntil { !sheet.state.rows[1].isRecognizing }
        complete(sheet, at: 2, with: PhotoWishGuess(titles: [], category: nil, priceText: nil, recognized: false))
        // 4번째는 응답하지 않아 시간 초과
        waitUntil { self.photoWishRecognizer.callCount == 4 }
        waitUntil(timeout: 3) { !sheet.state.isAnalyzing }

        // Then
        for index in 0..<4 {
            XCTAssertTrue(sheet.state.rows[index].isNoTextVisible, "줄 \(index)")
            XCTAssertFalse(sheet.state.rows[index].isChecked)
        }
        XCTAssertNil(sheet.route)
        XCTAssertEqual(
            analyzeEvents.map { $0.extraParameters?[.result] as? String },
            ["unrecognized", "error", "unrecognized", "timeout"]
        )
    }

    // MARK: TC-10

    func test_GH197_TC10_분석중에시트를내리면_취소되고아무것도저장되지않는다() {
        // Given
        let sheet = makeSheet()
        waitUntil { self.photoWishRecognizer.callCount == 1 }

        // When
        sheet.send(.onDisappear)

        // Then
        waitUntil { self.photoWishRecognizer.cancelledIndices == [0] }
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        XCTAssertEqual(photoWishRecognizer.callCount, 1)
        XCTAssertTrue(wishRepository.addWishesCalls.isEmpty)
        XCTAssertEqual(photoStorage.savePhotoCalls.count, 0)
        XCTAssertEqual(analyzeEvents.last?.extraParameters?[.result] as? String, "cancelled")
    }

    func test_GH197_TC10_시트가잠깐사라졌다다시나타나면_남은장부터이어서알아본다() {
        // Given — 1번은 끝났고 2번을 알아보는 중에 시트가 잠깐 사라진다(시트 전환)
        let sheet = makeSheet()
        complete(sheet, at: 0, with: chair)
        waitUntil { self.photoWishRecognizer.callCount == 2 }
        sheet.send(.onDisappear)
        waitUntil { self.photoWishRecognizer.cancelledIndices == [1] }

        // When
        sheet.send(.onAppear)

        // Then — 2번부터 다시 부르고, 끝난 1번은 다시 부르지 않는다
        waitUntil { self.photoWishRecognizer.callCount == 3 }
        XCTAssertEqual(photoWishRecognizer.recognizedImages, [images[0], images[1], images[1]])
        XCTAssertEqual(sheet.state.analyzingRowId, 1)
        complete(sheet, at: 2, rowId: 1, with: shrine)
        complete(sheet, at: 3, rowId: 2, with: table)
        XCTAssertEqual(sheet.state.rows.map(\.title), ["접이식 캠핑 의자", "교토 후시미 이나리 신사", "원목 사이드 테이블"])
        XCTAssertFalse(sheet.state.isAnalyzing)
    }

    func test_GH197_TC7_모델이취소에응하지않아도_시간초과로넘어간다() async {
        // Given — 취소를 무시하고 오래 걸리는 인식기
        let stubborn = StubbornPhotoWishRecognizer()

        // When
        let outcome = await PhotoWishAnalysis.run(
            recognizer: stubborn,
            imageData: Data([0x01]),
            timeout: .milliseconds(100),
            fallbackCategory: .wantToGet,
            currency: "KRW",
            titleMaxLength: 18
        )

        // Then
        XCTAssertEqual(outcome.result, .timeout)
        XCTAssertLessThan(outcome.durationMs, 1_500)
    }

    // MARK: TC-11

    func test_GH197_TC11_장마다분석로그가가고_담기로그에AI제안수가붙는다() {
        // Given
        let sheet = makeSheet(category: .wantToGet)
        complete(sheet, at: 0, with: chair)
        complete(sheet, at: 1, with: shrine)
        complete(sheet, at: 2, with: table)

        // Then — 장마다 한 번
        XCTAssertEqual(analyzeEvents.count, 3)
        XCTAssertEqual(analyzeEvents.first?.screen, .captureBatchBottomSheet)
        XCTAssertEqual(analyzeEvents.map { $0.extraParameters?[.result] as? String }, ["success", "success", "success"])
        XCTAssertEqual(analyzeEvents.map { $0.extraParameters?[.hasPrice] as? Bool }, [true, false, false])
        XCTAssertNotNil(analyzeEvents.first?.extraParameters?[.durationMs] as? Int)

        // When — 1번 제목을 고치고, 2번 카테고리를 바꾸고, 담는다
        sheet.send(.inputTitle(rowId: 0, "내 캠핑 의자"))
        sheet.send(.selectCategory(rowId: 1, .wantToDo))
        sheet.send(.tapSave)

        // Then
        let saves = clickEvents(objectId: .saveCaptureBatch)
        XCTAssertEqual(saves.count, 1)
        let parameters = saves.first?.extraParameters
        XCTAssertEqual(parameters?[.aiSuggestedCount] as? Int, 3)
        XCTAssertEqual(parameters?[.aiKeptCount] as? Int, 2)
        XCTAssertEqual(parameters?[.aiEditedCount] as? Int, 1)
        XCTAssertEqual(parameters?[.aiCategoryChangedCount] as? Int, 1)
    }

    func test_GH197_TC11_글자읽기모드의담기로그에는_AI파라미터가없다() {
        // Given
        photoWishRecognizer.isAvailable = false
        let sheet = makeSheet()
        photoTextRecognizer.complete(at: 0, with: [RecognizedTextLine(text: "접이식 캠핑 체어", height: 15)])

        // When
        sheet.send(.tapSave)

        // Then
        let parameters = clickEvents(objectId: .saveCaptureBatch).first?.extraParameters
        XCTAssertNotNil(parameters)
        XCTAssertNil(parameters?[.aiSuggestedCount])
        XCTAssertTrue(analyzeEvents.isEmpty)
    }
}

/// 취소에 응하지 않고 2초 동안 붙잡는 인식기 — 실제 모델 호출이 늦게 응하는 경우
private final class StubbornPhotoWishRecognizer: PhotoWishRecognizing {
    var isAvailable: Bool { true }

    func prewarm() {}

    func recognize(imageData: Data) async throws -> PhotoWishGuess? {
        Thread.sleep(forTimeInterval: 2)
        return nil
    }
}
