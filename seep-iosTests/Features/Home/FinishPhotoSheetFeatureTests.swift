import XCTest

@testable import seep_ios

/// 완료 소감 시트의 이룬 날 사진 칸 (GH-153 R-3, R-4)
final class FinishPhotoSheetFeatureTests: ViewModelTestCase {
    private var repository: MockWishRepository!
    private var photoStorage: MockWishPhotoStorage!
    private let wish = Wish(id: "wish-1", emoji: "🏝️", category: .wantToGo, title: "제주도 한 달 살기", isSuccess: true)

    override func setUp() {
        super.setUp()
        repository = MockWishRepository()
        photoStorage = MockWishPhotoStorage()
        photoStorage.savePhotoResult = .success("wish-1-a.jpg")
    }

    override func tearDown() {
        repository = nil
        photoStorage = nil
        super.tearDown()
    }

    private func makeViewModel() -> FinishNoteViewModel {
        FinishNoteViewModel(
            config: .init(wish: wish),
            dependency: .init(wishRepository: repository, photoStorage: photoStorage, logManager: logManager)
        )
    }

    private func clickObjectIds() -> [String] {
        logManager.sentEvents
            .filter { $0.name == .click }
            .compactMap { $0.parameters[ParameterName.objectId.rawValue] as? String }
    }

    // MARK: TC-3

    func test_GH153_TC3_사진만고르고_저장하면_이룬날사진이저장되고_소감은비어있고_시트가닫힌다() {
        // Given
        let viewModel = makeViewModel()
        var savedWish: Wish?
        viewModel.onSave = { savedWish = $0 }

        // When
        viewModel.send(.pickPhoto(Data([0x01])))
        let isSaveEnabledAfterPick = viewModel.state.isSaveEnabled
        viewModel.send(.tapSave)

        // Then
        XCTAssertTrue(isSaveEnabledAfterPick)
        XCTAssertEqual(repository.updateFinishPhotoCalls.map(\.wishId), ["wish-1"])
        XCTAssertEqual(repository.updateFinishPhotoCalls.map(\.fileName), ["wish-1-a.jpg"])
        XCTAssertTrue(repository.updateFinishNoteCalls.isEmpty)
        XCTAssertEqual(savedWish?.finishPhotoFileName, "wish-1-a.jpg")
        XCTAssertEqual(savedWish?.finishNote, "")
        XCTAssertEqual(viewModel.route, .dismiss)
        XCTAssertTrue(photoStorage.deletedFileNames.isEmpty)
    }

    func test_GH153_TC3_사진과소감을함께저장하면_둘다저장된다() {
        // Given
        let viewModel = makeViewModel()

        // When
        viewModel.send(.pickPhoto(Data([0x01])))
        viewModel.send(.inputNote("바람이 많이 불었다"))
        viewModel.send(.tapSave)

        // Then
        XCTAssertEqual(repository.updateFinishPhotoCalls.map(\.fileName), ["wish-1-a.jpg"])
        XCTAssertEqual(repository.updateFinishNoteCalls.map(\.note), ["바람이 많이 불었다"])
        XCTAssertEqual(viewModel.route, .dismiss)
    }

    func test_GH153_TC3_사진을고르면_칸에사진이보이고_지우면_저장이다시꺼진다() {
        // Given
        let viewModel = makeViewModel()

        // When
        viewModel.send(.pickPhoto(Data([0x01])))
        let photoURL = viewModel.state.photoURL
        viewModel.send(.tapDeletePhoto)

        // Then
        XCTAssertNotNil(photoURL)
        XCTAssertNil(viewModel.state.photoURL)
        XCTAssertFalse(viewModel.state.isSaveEnabled)
        XCTAssertEqual(photoStorage.deletedFileNames, ["wish-1-a.jpg"])
    }

    func test_GH153_TC3_사진을바꾸면_아직붙이지않은앞사진파일은지운다() {
        // Given
        let viewModel = makeViewModel()
        viewModel.send(.pickPhoto(Data([0x01])))

        // When
        photoStorage.savePhotoResult = .success("wish-1-b.jpg")
        viewModel.send(.pickPhoto(Data([0x02])))
        viewModel.send(.tapSave)

        // Then
        XCTAssertEqual(photoStorage.deletedFileNames, ["wish-1-a.jpg"])
        XCTAssertEqual(repository.updateFinishPhotoCalls.map(\.fileName), ["wish-1-b.jpg"])
    }

    func test_GH153_TC3_이어서적기도_사진을저장한뒤넘어간다() {
        // Given
        let viewModel = makeViewModel()
        var previous: Wish?
        viewModel.onChainNext = { previous = $0 }

        // When
        viewModel.send(.pickPhoto(Data([0x01])))
        viewModel.send(.tapChainNext)

        // Then
        XCTAssertEqual(repository.updateFinishPhotoCalls.map(\.fileName), ["wish-1-a.jpg"])
        XCTAssertEqual(previous?.finishPhotoFileName, "wish-1-a.jpg")
        XCTAssertEqual(viewModel.route, .dismiss)
    }

    func test_GH153_TC3_사진저장이실패하면_오류를띄우고_시트는열린채다() {
        // Given
        repository.updateFinishPhotoResult = .failure(.noDatabase)
        let viewModel = makeViewModel()
        viewModel.send(.pickPhoto(Data([0x01])))

        // When
        viewModel.send(.tapSave)

        // Then
        guard case .errorAlert = viewModel.route else {
            return XCTFail("오류 알럿이 떠야 한다: \(String(describing: viewModel.route))")
        }
        XCTAssertFalse(clickObjectIds().contains(LogObjectId.saveFinishPhoto.rawValue))
    }

    // MARK: TC-4

    func test_GH153_TC4_사진을고른상태에서_다음에할게요를누르면_저장하지않고_고른파일을지운다() {
        // Given
        let viewModel = makeViewModel()
        viewModel.send(.pickPhoto(Data([0x01])))

        // When
        viewModel.send(.tapSkip)
        viewModel.send(.onDisappear)

        // Then
        XCTAssertTrue(repository.updateFinishPhotoCalls.isEmpty)
        XCTAssertTrue(repository.updateFinishNoteCalls.isEmpty)
        XCTAssertEqual(photoStorage.deletedFileNames, ["wish-1-a.jpg"])
        XCTAssertEqual(viewModel.route, .dismiss)
    }

    // MARK: TC-14

    func test_GH153_TC14_사진을붙여저장하면_save_finish_photo로그가1건전송된다() {
        // Given
        let viewModel = makeViewModel()

        // When
        viewModel.send(.pickPhoto(Data([0x01])))
        viewModel.send(.tapSave)

        // Then
        XCTAssertEqual(clickObjectIds().filter { $0 == "save_finish_photo" }.count, 1)
        XCTAssertFalse(clickObjectIds().contains("save_finish_note"))
        XCTAssertEqual(logManager.sentEvents.last?.screen, .finishNoteBottomSheet)
    }

    func test_GH153_TC14_사진칸을누르면_add_finish_photo로그와_사진고르기가열린다() {
        // Given
        let viewModel = makeViewModel()

        // When
        viewModel.send(.tapAddPhoto)

        // Then
        XCTAssertEqual(clickObjectIds(), ["add_finish_photo"])
        XCTAssertEqual(viewModel.route, .photoPicker)
    }

    func test_GH153_TC14_소감만저장하면_save_finish_photo로그가없다() {
        // Given
        let viewModel = makeViewModel()

        // When
        viewModel.send(.inputNote("좋았다"))
        viewModel.send(.tapSave)

        // Then
        XCTAssertEqual(clickObjectIds(), ["save_finish_note"])
        XCTAssertTrue(repository.updateFinishPhotoCalls.isEmpty)
    }

    // MARK: TC-16

    func test_GH153_TC16_저장하지않고_시트가닫히면_고른파일을지운다() {
        // Given
        let viewModel = makeViewModel()
        viewModel.send(.pickPhoto(Data([0x01])))

        // When
        viewModel.send(.onDisappear)

        // Then
        XCTAssertEqual(photoStorage.deletedFileNames, ["wish-1-a.jpg"])
        XCTAssertTrue(repository.updateFinishPhotoCalls.isEmpty)
    }

    func test_GH153_TC16_저장한뒤_시트가닫히면_파일을지우지않는다() {
        // Given
        let viewModel = makeViewModel()
        viewModel.send(.pickPhoto(Data([0x01])))

        // When
        viewModel.send(.tapSave)
        viewModel.send(.onDisappear)

        // Then
        XCTAssertTrue(photoStorage.deletedFileNames.isEmpty)
    }

    func test_GH153_TC16_소감저장만실패해_다시저장하면_사진을두번붙이지않는다() {
        // Given
        repository.updateFinishNoteResult = .failure(.noDatabase)
        let viewModel = makeViewModel()
        viewModel.send(.pickPhoto(Data([0x01])))
        viewModel.send(.inputNote("좋았다"))
        viewModel.send(.tapSave)

        // When
        repository.updateFinishNoteResult = nil
        viewModel.send(.tapSave)
        viewModel.send(.onDisappear)

        // Then
        XCTAssertEqual(repository.updateFinishPhotoCalls.count, 1)
        XCTAssertEqual(repository.updateFinishNoteCalls.count, 2)
        XCTAssertEqual(viewModel.route, .dismiss)
        XCTAssertTrue(photoStorage.deletedFileNames.isEmpty)
    }

    func test_GH153_TC16_사진저장이끝나기전에_시트가닫히면_끝난뒤파일을지운다() {
        // Given
        photoStorage.defersSaveCompletion = true
        let viewModel = makeViewModel()
        viewModel.send(.pickPhoto(Data([0x01])))

        // When
        viewModel.send(.tapSkip)
        viewModel.send(.onDisappear)
        photoStorage.finishPendingSaves()

        // Then
        XCTAssertEqual(photoStorage.deletedFileNames, ["wish-1-a.jpg"])
        XCTAssertNil(viewModel.state.photoURL)
    }

    func test_GH153_TC16_ViewModel이해제된뒤_사진저장이끝나도_파일을지운다() {
        // Given
        photoStorage.defersSaveCompletion = true
        var viewModel: FinishNoteViewModel? = makeViewModel()
        viewModel?.send(.pickPhoto(Data([0x01])))

        // When
        viewModel = nil
        photoStorage.finishPendingSaves()

        // Then
        XCTAssertNil(viewModel)
        XCTAssertEqual(photoStorage.deletedFileNames, ["wish-1-a.jpg"])
    }

    func test_GH153_TC3_사진은붙였고소감저장만실패한뒤_소감을비우고저장하면_닫힌다() {
        // Given
        repository.updateFinishNoteResult = .failure(.noDatabase)
        let viewModel = makeViewModel()
        var savedCount = 0
        viewModel.onSave = { _ in savedCount += 1 }
        viewModel.send(.pickPhoto(Data([0x01])))
        viewModel.send(.inputNote("좋았다"))
        viewModel.send(.tapSave)

        // When
        viewModel.send(.inputNote(""))
        viewModel.send(.tapSave)

        // Then: 붙인 순간 홈에 한 번, 닫을 때 한 번 알린다
        XCTAssertEqual(viewModel.route, .dismiss)
        XCTAssertEqual(repository.updateFinishPhotoCalls.count, 1)
        XCTAssertEqual(savedCount, 2)
    }

    func test_GH153_TC4_사진은붙였고소감저장만실패한뒤_다음에할게요를누르면_사진을떼고파일을지운다() {
        // Given
        repository.updateFinishNoteResult = .failure(.noDatabase)
        let viewModel = makeViewModel()
        viewModel.send(.pickPhoto(Data([0x01])))
        viewModel.send(.inputNote("좋았다"))
        viewModel.send(.tapSave)

        // When
        viewModel.send(.tapSkip)
        viewModel.send(.onDisappear)

        // Then
        XCTAssertEqual(repository.updateFinishPhotoCalls.map(\.fileName), ["wish-1-a.jpg", ""])
        XCTAssertEqual(photoStorage.deletedFileNames, ["wish-1-a.jpg"])
        XCTAssertEqual(viewModel.route, .dismiss)
    }

    func test_GH153_TC3_사진은붙였고소감저장만실패한뒤_사진을지우고저장하면_사진을뗀다() {
        // Given
        repository.updateFinishNoteResult = .failure(.noDatabase)
        let viewModel = makeViewModel()
        viewModel.send(.pickPhoto(Data([0x01])))
        viewModel.send(.inputNote("좋았다"))
        viewModel.send(.tapSave)

        // When
        repository.updateFinishNoteResult = nil
        viewModel.send(.inputNote(""))
        viewModel.send(.tapDeletePhoto)
        let isSaveEnabled = viewModel.state.isSaveEnabled
        viewModel.send(.tapSave)

        // Then
        XCTAssertTrue(isSaveEnabled)
        XCTAssertEqual(repository.updateFinishPhotoCalls.map(\.fileName), ["wish-1-a.jpg", ""])
        XCTAssertEqual(photoStorage.deletedFileNames, ["wish-1-a.jpg"])
        XCTAssertEqual(viewModel.route, .dismiss)
    }

    func test_GH153_TC14_이어서적기는_save_finish_note를보내지않는다() {
        // Given
        let viewModel = makeViewModel()

        // When
        viewModel.send(.pickPhoto(Data([0x01])))
        viewModel.send(.inputNote("좋았다"))
        viewModel.send(.tapChainNext)

        // Then: 사진 저장과 이어서 적기만 센다(소감 저장 로그는 "남기기" 전용)
        XCTAssertEqual(clickObjectIds(), ["save_finish_photo", "chain_next_wish"])
    }

    func test_GH153_TC3_사진을줄여저장하는동안에는_저장과이어서적기를막는다() {
        // Given
        photoStorage.defersSaveCompletion = true
        let viewModel = makeViewModel()
        viewModel.send(.inputNote("좋았다"))
        viewModel.send(.pickPhoto(Data([0x01])))

        // When: 저장 중에 누른다
        let isEnabledWhileSaving = viewModel.state.isSaveEnabled
        viewModel.send(.tapSave)
        viewModel.send(.tapChainNext)
        let routeWhileSaving = viewModel.route
        photoStorage.finishPendingSaves()
        viewModel.send(.tapSave)

        // Then: 끝난 뒤 저장하면 사진과 소감이 같이 들어간다
        XCTAssertFalse(isEnabledWhileSaving)
        XCTAssertNil(routeWhileSaving)
        XCTAssertEqual(repository.updateFinishPhotoCalls.map(\.fileName), ["wish-1-a.jpg"])
        XCTAssertEqual(repository.updateFinishNoteCalls.map(\.note), ["좋았다"])
        XCTAssertEqual(viewModel.route, .dismiss)
    }
}
