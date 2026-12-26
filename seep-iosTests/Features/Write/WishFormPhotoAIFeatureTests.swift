import XCTest

@testable import seep_ios

/// 적기 화면 사진 한 장을 기기 안 AI 로 알아보기 (GH-197 R-9 ~ R-11)
final class WishFormPhotoAIFeatureTests: WishFormFeatureTestCase {
    private let imageData = Data([0xFF, 0xD8, 0xFF])
    private let otherImageData = Data([0x89, 0x50, 0x4E])
    private let headphones = PhotoWishGuess(titles: ["무선 헤드폰", "헤드폰"], category: .wantToGet, priceText: nil, recognized: true)

    override func setUp() {
        super.setUp()
        photoWishRecognizer.isAvailable = true
    }

    private func makeForm(category: seep_ios.Category = .wantToGet, title: String = "") -> WishFormViewModel {
        makeWrite(category: category, title: title)
    }

    /// 모델 요청이 들어오면 끝내고, 진행 표시가 사라질 때까지 기다린다
    private func complete(_ form: WishFormViewModel, at index: Int = 0, with guess: PhotoWishGuess?) {
        waitUntil { self.photoWishRecognizer.callCount > index }
        photoWishRecognizer.complete(at: index, with: guess)
        waitUntil { !form.state.isPhotoAIAnalyzing }
    }

    private var analyzeEvents: [any LogEventType] {
        logManager.sentEvents.filter { $0.name == .photoAiAnalyze }
    }

    // MARK: TC-1

    func test_GH197_TC1_지원안되면_사진을고를때글자읽기만불린다() {
        // Given
        photoWishRecognizer.isAvailable = false
        let form = makeForm()

        // When
        form.send(.pickPhotos([imageData]))

        // Then
        XCTAssertEqual(photoTextRecognizer.recognizedImages, [imageData])
        XCTAssertEqual(photoWishRecognizer.callCount, 0)
        XCTAssertFalse(form.state.isPhotoAIAnalyzing)
    }

    // MARK: TC-2

    func test_GH197_TC2_지원되면_글자읽기는0회이고모델이1회불리며진행표시가있다() {
        // Given
        let form = makeForm()

        // When
        form.send(.pickPhotos([imageData]))

        // Then
        XCTAssertTrue(form.state.isPhotoAIAnalyzing)
        waitUntil { self.photoWishRecognizer.callCount == 1 }
        XCTAssertEqual(photoWishRecognizer.recognizedImages, [imageData])
        XCTAssertEqual(photoTextRecognizer.recognizedImages, [])
    }

    // MARK: TC-3

    func test_GH197_TC3_가격이없으면금액칩이없고_원화가격이면칩이있고_통화없는숫자면없다() {
        // Given / When — 가격 없음
        let form = makeForm()
        form.send(.pickPhotos([imageData]))
        complete(form, with: headphones)

        // Then
        XCTAssertNil(form.state.photoTextAmountChip)
        XCTAssertEqual(form.state.targetAmount, 0)

        // When — "89,000원"
        form.send(.removeBlock(.photo))
        form.send(.pickPhotos([otherImageData]))
        complete(form, at: 1, with: PhotoWishGuess(titles: ["무선 헤드폰"], category: .wantToGet, priceText: "89,000원", recognized: true))

        // Then
        XCTAssertEqual(form.state.photoTextAmountChip, PhotoTextAmount(amount: 89_000, currency: "KRW"))

        // When — "89000"(통화 없음)
        form.send(.removeBlock(.photo))
        form.send(.pickPhotos([imageData]))
        complete(form, at: 2, with: PhotoWishGuess(titles: ["무선 헤드폰"], category: .wantToGet, priceText: "89000", recognized: true))

        // Then
        XCTAssertNil(form.state.photoTextAmountChip)
    }

    // MARK: TC-7

    func test_GH197_TC7_오류나못알아보면_진행표시만사라지고아무것도보이지않는다() {
        // Given
        let form = makeForm()
        form.send(.pickPhotos([imageData]))
        waitUntil { self.photoWishRecognizer.callCount == 1 }

        // When
        photoWishRecognizer.fail(at: 0)

        // Then
        waitUntil { !form.state.isPhotoAIAnalyzing }
        XCTAssertEqual(form.state.title, "")
        XCTAssertFalse(form.state.isPhotoTextSuggestionVisible)
        XCTAssertNil(form.route)
        XCTAssertEqual(analyzeEvents.first?.extraParameters?[.result] as? String, "error")
    }

    // MARK: TC-8

    func test_GH197_TC8_제목이비어있으면_1순위후보로채운다() {
        // Given
        let form = makeForm()

        // When
        form.send(.pickPhotos([imageData]))
        complete(form, with: headphones)

        // Then
        XCTAssertEqual(form.state.title, "무선 헤드폰")
        XCTAssertTrue(form.state.photoTextTitles.isEmpty)
        XCTAssertTrue(form.state.isPhotoAISuggestion)
    }

    func test_GH197_TC8_제목을적고있었으면_덮지않고칩만보인다() {
        // Given
        let form = makeForm()
        form.send(.pickPhotos([imageData]))
        form.send(.inputTitle("내 헤드폰"))

        // When
        complete(form, with: headphones)

        // Then
        XCTAssertEqual(form.state.title, "내 헤드폰")
        XCTAssertEqual(form.state.photoTextTitles, ["무선 헤드폰", "헤드폰"])
        XCTAssertTrue(form.state.isPhotoTextSuggestionVisible)

        // When — 칩을 누르면 채운다
        form.send(.tapPhotoTextTitle("무선 헤드폰"))

        // Then
        XCTAssertEqual(form.state.title, "무선 헤드폰")
    }

    func test_GH197_TC8_모델카테고리가다르면_바꾸기칩이있고누르면바뀐다() {
        // Given
        let form = makeForm(category: .wantToGet)
        form.send(.pickPhotos([imageData]))

        // When
        complete(form, with: PhotoWishGuess(titles: ["교토 후시미 이나리 신사"], category: .wantToGo, priceText: nil, recognized: true))

        // Then — 카테고리는 저절로 바뀌지 않는다
        XCTAssertEqual(form.state.category, .wantToGet)
        XCTAssertEqual(form.state.photoAICategoryChip, .wantToGo)

        // When
        form.send(.tapPhotoAICategory)

        // Then
        XCTAssertEqual(form.state.category, .wantToGo)
        XCTAssertNil(form.state.photoAICategoryChip)
    }

    // MARK: TC-9

    func test_GH197_TC9_알아보는중에사진을빼면_취소되고늦은결과는버린다() {
        // Given
        let form = makeForm()
        form.send(.pickPhotos([imageData]))
        waitUntil { self.photoWishRecognizer.callCount == 1 }

        // When
        form.send(.removeBlock(.photo))

        // Then
        waitUntil { self.photoWishRecognizer.cancelledIndices == [0] }
        XCTAssertFalse(form.state.isPhotoAIAnalyzing)
        photoWishRecognizer.complete(at: 0, with: headphones)
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        XCTAssertEqual(form.state.title, "")
        XCTAssertFalse(form.state.isPhotoTextSuggestionVisible)
    }

    func test_GH197_TC9_알아보는중에사진을바꾸면_앞분석을취소하고새사진으로다시부른다() {
        // Given
        let form = makeForm()
        form.send(.pickPhotos([imageData]))
        waitUntil { self.photoWishRecognizer.callCount == 1 }

        // When
        form.state.photos.photos.map(\.id).forEach { form.send(.removePhoto(id: $0)) }
        form.send(.pickPhotos([otherImageData]))

        // Then
        waitUntil { self.photoWishRecognizer.callCount == 2 }
        waitUntil { self.photoWishRecognizer.cancelledIndices == [0] }
        XCTAssertEqual(photoWishRecognizer.recognizedImages, [imageData, otherImageData])
        XCTAssertTrue(form.state.isPhotoAIAnalyzing)

        // When — 새 사진 결과
        complete(form, at: 1, with: headphones)

        // Then
        XCTAssertEqual(form.state.title, "무선 헤드폰")
    }

    func test_GH197_TC9_수정화면의저장된사진에는_돌리지않는다() {
        // Given
        let wish = Wish(id: "wish-1", emoji: "🎧", category: .wantToGet, title: "헤드폰", photoFileName: "wish-1.jpg")
        photoStorage.existingFileNames = ["wish-1.jpg"]

        // When
        _ = makeEdit(wish)

        // Then
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        XCTAssertEqual(photoWishRecognizer.callCount, 0)
    }

    // MARK: TC-11

    func test_GH197_TC11_분석이끝나면_write화면분석로그가1건간다() {
        // Given
        let form = makeForm()

        // When
        form.send(.pickPhotos([imageData]))
        complete(form, with: PhotoWishGuess(titles: ["무선 헤드폰"], category: .wantToGet, priceText: "₩89,000", recognized: true))

        // Then
        XCTAssertEqual(analyzeEvents.count, 1)
        XCTAssertEqual(analyzeEvents.first?.screen, .write)
        XCTAssertEqual(analyzeEvents.first?.extraParameters?[.result] as? String, "success")
        XCTAssertEqual(analyzeEvents.first?.extraParameters?[.hasPrice] as? Bool, true)
        XCTAssertNotNil(analyzeEvents.first?.extraParameters?[.durationMs] as? Int)
    }

    func test_GH197_TC11_AI제목을그대로저장하면_aiTitle은kept이고aiCategory는kept다() {
        // Given
        let form = makeForm(category: .wantToGet)
        form.send(.pickPhotos([imageData]))
        complete(form, with: headphones)

        // When
        form.send(.tapSave)

        // Then
        waitUntil { self.writeClickEvents.count == 1 }
        XCTAssertEqual(writeClickEvents.first?.extraParameters?[.aiTitle] as? String, "kept")
        XCTAssertEqual(writeClickEvents.first?.extraParameters?[.aiCategory] as? String, "kept")
    }

    func test_GH197_TC11_AI제목을고치고카테고리를바꾸면_edited와changed다() {
        // Given
        let form = makeForm(category: .wantToGet)
        form.send(.pickPhotos([imageData]))
        complete(form, with: headphones)

        // When
        form.send(.inputTitle("노이즈캔슬링 헤드폰"))
        form.send(.selectCategory(.wantToDo))
        form.send(.tapSave)

        // Then
        waitUntil { self.writeClickEvents.count == 1 }
        XCTAssertEqual(writeClickEvents.first?.extraParameters?[.aiTitle] as? String, "edited")
        XCTAssertEqual(writeClickEvents.first?.extraParameters?[.aiCategory] as? String, "changed")
    }

    func test_GH197_TC11_제목을먼저적어AI제목을쓰지않으면_aiTitle은none이다() {
        // Given
        let form = makeForm(category: .wantToGet)
        form.send(.pickPhotos([imageData]))
        form.send(.inputTitle("내 헤드폰"))
        complete(form, with: headphones)

        // When
        form.send(.tapSave)

        // Then
        waitUntil { self.writeClickEvents.count == 1 }
        XCTAssertEqual(writeClickEvents.first?.extraParameters?[.aiTitle] as? String, "none")
    }

    func test_GH197_TC11_AI제안을받은사진을빼면_저장로그에ai파라미터가없다() {
        // Given
        let form = makeForm(category: .wantToGet)
        form.send(.pickPhotos([imageData]))
        complete(form, with: headphones)

        // When
        form.send(.removeBlock(.photo))
        form.send(.tapSave)

        // Then — 채운 제목은 남지만 로그는 사진 AI 제안이 없던 것으로 본다
        waitUntil { self.writeClickEvents.count == 1 }
        XCTAssertEqual(form.state.title, "무선 헤드폰")
        XCTAssertNil(writeClickEvents.first?.extraParameters?[.aiTitle])
    }

    func test_GH197_TC11_AI제안이없었으면_저장로그에ai파라미터가없다() {
        // Given
        photoWishRecognizer.isAvailable = false
        let form = makeForm(category: .wantToGet, title: "헤드폰")

        // When
        form.send(.tapSave)

        // Then
        waitUntil { self.writeClickEvents.count == 1 }
        XCTAssertNil(writeClickEvents.first?.extraParameters?[.aiTitle])
        XCTAssertNil(writeClickEvents.first?.extraParameters?[.aiCategory])
    }
}
