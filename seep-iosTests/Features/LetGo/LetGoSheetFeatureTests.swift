import XCTest

@testable import seep_ios

/// 보내주기 시트·다시 꺼내기 (GH-132 R-2, R-4, R-7, 트래킹)
final class LetGoSheetFeatureTests: ViewModelTestCase {
    private var repository: MockWishRepository!
    private var notificationManager: MockNotificationManager!
    private let wish = Wish(id: "w1", emoji: "🏄", title: "서핑 배우기")

    override func setUp() {
        super.setUp()
        repository = MockWishRepository()
        repository.fetchWishResult = [wish]
        notificationManager = MockNotificationManager()
    }

    override func tearDown() {
        repository = nil
        notificationManager = nil
        super.tearDown()
    }

    private func makeSut(screen: ScreenName = .home) -> LetGoSheetViewModel {
        LetGoSheetViewModel(
            config: .init(wish: wish, screenName: screen),
            dependency: .init(wishRepository: repository, notificationManager: notificationManager, logManager: logManager)
        )
    }

    private func makeRestorer() -> LetGoRestorer {
        LetGoRestorer(wishRepository: repository, notificationManager: notificationManager, logManager: logManager)
    }

    // MARK: TC-1

    func test_GH132_TC1_칩을고르고보내주기를누르면_이유와한줄로저장하고_결과를넘기고_닫힌다() {
        // Given
        let sut = makeSut()
        var received: Wish?
        sut.onLetGo = { received = $0 }

        // When
        sut.send(.selectReason(.changedMind))
        sut.send(.inputNote("  다른 게 더 좋아졌어  "))
        sut.send(.tapLetGo)

        // Then
        XCTAssertEqual(repository.letGoWishCalls.count, 1)
        XCTAssertEqual(repository.letGoWishCalls.first?.reason, .changedMind)
        XCTAssertEqual(repository.letGoWishCalls.first?.note, "다른 게 더 좋아졌어")
        XCTAssertEqual(received?.id, "w1")
        XCTAssertEqual(received?.isLetGo, true)
        XCTAssertEqual(sut.route, .dismiss)
    }

    func test_GH132_TC1_두번눌러도_한번만보낸다() {
        // Given
        let sut = makeSut()

        // When
        sut.send(.tapLetGo)
        sut.send(.tapLetGo)

        // Then
        XCTAssertEqual(repository.letGoWishCalls.count, 1)
        XCTAssertEqual(clickEvents(objectId: .letGoWish).count, 1)
    }

    func test_GH132_TC1_저장에실패하면_에러를띄우고_닫지않는다() {
        // Given
        repository.letGoWishResult = .failure(.targetNotFound)
        let sut = makeSut()
        var received: Wish?
        sut.onLetGo = { received = $0 }

        // When
        sut.send(.tapLetGo)

        // Then
        XCTAssertNil(received)
        XCTAssertTrue(notificationManager.cancelledWishes.isEmpty)
        guard case .errorAlert = sut.route else { return XCTFail("에러 알럿이 떠야 한다") }
    }

    func test_GH132_TC13_시트를연사이다른기기에서먼저보냈으면_다시쓰지않고_로그와되돌리기없이닫힌다() {
        // Given
        let sut = makeSut()
        var letGo: Wish?
        var already: Wish?
        sut.onLetGo = { letGo = $0 }
        sut.onAlreadyLetGo = { already = $0 }
        var synced = wish
        synced.letGo = WishLetGo(at: Date(), reason: .replaced, note: "다른 기기")
        repository.fetchWishResult = [synced]

        // When
        sut.send(.tapLetGo)

        // Then
        XCTAssertTrue(repository.letGoWishCalls.isEmpty)
        XCTAssertNil(letGo)
        XCTAssertEqual(already?.letGo?.note, "다른 기기")
        XCTAssertTrue(clickEvents(objectId: .letGoWish).isEmpty)
        XCTAssertEqual(sut.route, .dismiss)
    }

    // MARK: TC-3

    func test_GH132_TC3_시트를연뒤붙은알림까지_저장소에서다시읽은위시로지운다() {
        // Given: 시트를 연 뒤 동기화로 D-day 알림이 붙었다
        let sut = makeSut()
        var synced = wish
        synced.notifications = [SeepNotification(type: .targetDay)]
        repository.fetchWishResult = [synced]

        // When
        sut.send(.tapLetGo)

        // Then
        XCTAssertEqual(notificationManager.cancelledWishes.first?.notifications.count, 1)
    }

    func test_GH132_TC3_보내면_예약한알림을모두지운다() {
        // Given
        let sut = makeSut()

        // When
        sut.send(.tapLetGo)

        // Then
        XCTAssertEqual(notificationManager.cancelledWishes.map(\.id), ["w1"])
        XCTAssertTrue(notificationManager.reservedWishes.isEmpty)
    }

    // MARK: TC-5

    func test_GH132_TC5_그냥지울게요를누르면_보내지않고_삭제를넘기고_닫힌다() {
        // Given
        let sut = makeSut()
        var deleted: Wish?
        sut.onDelete = { deleted = $0 }

        // When
        sut.send(.tapDelete)

        // Then
        XCTAssertEqual(deleted?.id, "w1")
        XCTAssertTrue(repository.letGoWishCalls.isEmpty)
        XCTAssertTrue(repository.deleteWishCalledIds.isEmpty, "삭제는 띄운 화면의 확인 뒤에 한다")
        XCTAssertEqual(sut.route, .dismiss)
        XCTAssertTrue(clickEvents(objectId: .letGoWish).isEmpty)
    }

    // MARK: TC-10

    func test_GH132_TC10_보내면_let_go_wish클릭로그가_띄운화면과이유키한줄여부로1건전송된다() {
        // Given
        let sut = makeSut(screen: .wishDetail)

        // When
        sut.send(.selectReason(.notNow))
        sut.send(.inputNote("내년에"))
        sut.send(.tapLetGo)

        // Then
        let clicks = clickEvents(objectId: .letGoWish)
        XCTAssertEqual(clicks.count, 1)
        XCTAssertEqual(clicks.first?.screen, .wishDetail)
        XCTAssertEqual(clicks.first?.extraParameters?[.objectType] as? LogObjectType, .button)
        XCTAssertEqual(clicks.first?.extraParameters?[.reason] as? String, "not_now")
        XCTAssertEqual(clicks.first?.extraParameters?[.hasNote] as? Bool, true)
    }

    func test_GH132_TC10_칩과한줄없이보내면_reason은none_has_note는false다() {
        // Given
        let sut = makeSut()

        // When
        sut.send(.inputNote("   "))
        sut.send(.tapLetGo)

        // Then
        let click = clickEvents(objectId: .letGoWish).first
        XCTAssertEqual(click?.screen, .home)
        XCTAssertEqual(click?.extraParameters?[.reason] as? String, "none")
        XCTAssertEqual(click?.extraParameters?[.hasNote] as? Bool, false)
    }

    func test_GH132_TC10_다시꺼내면_restore_let_go_wish클릭로그가1건전송되고_이미꺼낸위시는보내지않는다() {
        // Given
        var letGoWish = wish
        letGoWish.letGo = WishLetGo(at: Date(), reason: nil, note: "")
        repository.fetchWishResult = [letGoWish]
        let restorer = makeRestorer()

        // When
        _ = restorer.restore(wishId: "w1", screen: .finished)
        let second = restorer.restore(wishId: "w1", screen: .finished)

        // Then
        let clicks = clickEvents(objectId: .restoreLetGoWish)
        XCTAssertEqual(clicks.count, 1)
        XCTAssertEqual(clicks.first?.screen, .finished)
        XCTAssertThrowsError(try second.get())
    }

    // MARK: TC-6

    func test_GH132_TC6_다시꺼내면_보낸기록을비우고_알림을다시예약한다() throws {
        // Given
        var letGoWish = wish
        letGoWish.letGo = WishLetGo(at: Date(), reason: .replaced, note: "")
        repository.fetchWishResult = [letGoWish]

        // When
        let restored = try makeRestorer().restore(wishId: "w1", screen: .home).get()

        // Then
        XCTAssertNil(restored.letGo)
        XCTAssertEqual(repository.restoreLetGoWishCalledIds, ["w1"])
        XCTAssertEqual(notificationManager.reservedWishes.map(\.id), ["w1"])
    }

    // MARK: TC-15

    func test_GH132_TC15_한줄에50자넘게입력하면_50자로잘리고_줄바꿈은빈칸이된다() {
        // Given
        let sut = makeSut()

        // When
        sut.send(.inputNote(String(repeating: "가", count: 60)))

        // Then
        XCTAssertEqual(sut.state.noteText.count, 50)

        // When
        sut.send(.inputNote("한 줄\n두 줄"))

        // Then
        XCTAssertEqual(sut.state.noteText, "한 줄 두 줄")

        // When: 붙여 넣은 CRLF·줄 구분자
        sut.send(.inputNote("가\r\n나\u{2028}다"))

        // Then
        XCTAssertFalse(sut.state.noteText.contains { $0.isNewline })
        XCTAssertEqual(WishLetGo.cleanedNote(" 가\r\n나 "), "가  나")
    }

    func test_GH132_TC15_고른칩을다시누르면_선택이풀리고_다른칩을누르면바뀐다() {
        // Given
        let sut = makeSut()

        // When / Then
        sut.send(.selectReason(.replaced))
        XCTAssertEqual(sut.state.selectedReason, .replaced)
        sut.send(.selectReason(.unrealistic))
        XCTAssertEqual(sut.state.selectedReason, .unrealistic)
        sut.send(.selectReason(.unrealistic))
        XCTAssertNil(sut.state.selectedReason)
    }
}
