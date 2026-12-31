import XCTest

@testable import seep_ios

/// 둘의 한마디 화면 (GH-223): 소감 시트의 스위치, 이룬 싶 상세, ⋯ 메뉴, 로그
final class TogetherNoteFeatureTests: ViewModelTestCase {
    private var repository: MockWishRepository!
    private var noteRepository: MockTogetherNoteRepository!
    private var preference: Preference!

    override func setUp() {
        super.setUp()
        repository = MockWishRepository()
        noteRepository = MockTogetherNoteRepository()
        preference = Preference(name: "test-gh223-\(UUID().uuidString)")
    }

    override func tearDown() {
        repository = nil
        noteRepository = nil
        preference = nil
        super.tearDown()
    }

    private func makeWish(
        status: WishTogether.Status? = .together(partnerName: "민준"),
        notes: TogetherNotes = TogetherNotes(),
        finishNote: String = "",
        isSuccess: Bool = true
    ) -> Wish {
        var wish = Wish(id: "w1", category: .wantToGo, title: "제주에서 한 달 살기", isSuccess: isSuccess)
        wish.finishNote = finishNote
        wish.together = status.map { WishTogether(sharedWishId: "shared-1", status: $0, notes: notes) }
        repository.fetchWishResult = [wish]
        return wish
    }

    private func makeSheet(_ wish: Wish) -> FinishNoteViewModel {
        FinishNoteViewModel(config: .init(wish: wish), dependency: .init(
            wishRepository: repository,
            photoStorage: MockWishPhotoStorage(),
            logManager: logManager,
            noteRepository: noteRepository
        ))
    }

    private func makeDetail(_ wish: Wish, mode: DetailMode = .fromFinish) -> WishDetailViewModel {
        let viewModel = WishDetailViewModel(config: .init(wishId: wish.id, mode: mode), dependency: .init(
            wishRepository: repository,
            notificationManager: MockNotificationManager(),
            logManager: logManager,
            preference: preference,
            photoStorage: MockWishPhotoStorage(),
            linkMetadataProvider: MockLinkMetadataProvider(),
            linkPreviewCache: MockLinkPreviewCache(),
            calendarManager: MockCalendarManager(),
            nearbyAlertScheduler: MockNearbyAlertScheduler(),
            togetherManager: MockTogetherManager(),
            noteRepository: noteRepository
        ))
        viewModel.send(.onAppear)
        return viewModel
    }

    private func menuItems(_ detail: WishDetailViewModel) -> [DetailMoreMenu.Item] {
        detail.send(.tapMore)
        defer { detail.send(.routeHandled) }
        guard case .moreMenu(let items) = detail.route else { return [] }
        return items
    }

    private var openedEvents: [any LogEventType] {
        logManager.sentEvents.filter { $0.name == .togetherNoteOpened }
    }

    // MARK: TC-1

    func test_GH223_TC1_같이이루는싶을이루면_꺼진스위치가있고_상대가남겼는지알려준다() {
        // Given / When
        let first = makeSheet(makeWish())
        let second = makeSheet(makeWish(notes: TogetherNotes(partner: .locked)))

        // Then
        XCTAssertEqual(first.state.exchange, .init(partnerName: "민준", hasPartnerLeft: false))
        XCTAssertEqual(first.state.exchange?.isOn, false)
        XCTAssertEqual(second.state.exchange?.hasPartnerLeft, true)
    }

    func test_GH223_TC1_스위치가있으면_Return은저장하지않는다() {
        // Given
        let sheet = makeSheet(makeWish())
        sheet.send(.inputNote("좋았어요"))

        // When
        sheet.send(.submitNote)

        // Then
        XCTAssertTrue(repository.updateFinishNoteCalls.isEmpty)
        XCTAssertNil(sheet.route)
    }

    // MARK: TC-2 · TC-19

    func test_GH223_TC2_TC19_혼자싶과초대중과상대가나간싶에는_스위치가없다() {
        // 비회원도 together 가 nil 이라 혼자 싶과 같다
        for status in [nil, .inviting, .partnerLeft(name: "민준")] as [WishTogether.Status?] {
            let sheet = makeSheet(makeWish(status: status))
            XCTAssertNil(sheet.state.exchange, "\(String(describing: status))")
            sheet.send(.inputNote("좋았어요"))
            sheet.send(.toggleExchange(true))
            sheet.send(.submitNote)
            XCTAssertEqual(sheet.route, .dismiss)
        }
        XCTAssertEqual(repository.updateFinishNoteCalls.count, 3)
        XCTAssertTrue(noteRepository.calls.isEmpty)
    }

    // MARK: TC-3

    func test_GH223_TC3_소감이비면켤수없고_켠뒤지우면꺼진다() {
        // Given
        let sheet = makeSheet(makeWish())

        // When / Then
        sheet.send(.toggleExchange(true))
        XCTAssertEqual(sheet.state.exchange?.isOn, false)
        sheet.send(.inputNote("  "))
        XCTAssertEqual(sheet.state.exchange?.canTurnOn, false)

        sheet.send(.inputNote("좋았어요"))
        sheet.send(.toggleExchange(true))
        XCTAssertEqual(sheet.state.exchange?.isOn, true)

        sheet.send(.inputNote(""))
        XCTAssertEqual(sheet.state.exchange?.isOn, false)
        XCTAssertEqual(sheet.state.exchange?.canTurnOn, false)
    }

    // MARK: TC-4 · TC-5

    func test_GH223_TC4_끈채저장하면_한마디를남기지않는다() {
        // Given
        let sheet = makeSheet(makeWish())
        sheet.send(.inputNote("좋았어요"))

        // When
        sheet.send(.tapSave)

        // Then
        XCTAssertEqual(repository.updateFinishNoteCalls.count, 1)
        XCTAssertTrue(noteRepository.calls.isEmpty)
        XCTAssertTrue(clickEvents(objectId: .sendTogetherNote).isEmpty)
    }

    func test_GH223_TC5_켜고저장하거나이어서적으면_다듬은글로남긴다() {
        for action in [FinishNoteViewModel.Action.tapSave, .tapChainNext] {
            // Given
            let sheet = makeSheet(makeWish())
            sheet.send(.inputNote(" 좋았어요 "))
            sheet.send(.toggleExchange(true))

            // When
            sheet.send(action)

            // Then
            XCTAssertEqual(sheet.route, .dismiss)
            XCTAssertEqual(noteRepository.calls.last, "leave:w1:좋았어요")
        }
        XCTAssertEqual(noteRepository.calls.count, 2)
    }

    // MARK: TC-6

    func test_GH223_TC6_금칙어가있으면_저장하지않고안내하며_끄면저장된다() {
        // Given
        let sheet = makeSheet(makeWish())
        sheet.send(.inputNote("존나 좋았어"))
        sheet.send(.toggleExchange(true))

        // When
        sheet.send(.tapSave)

        // Then
        XCTAssertNil(sheet.route)
        XCTAssertEqual(sheet.state.exchange?.hasForbiddenWord, true)
        XCTAssertTrue(repository.updateFinishNoteCalls.isEmpty)
        sheet.send(.tapChainNext)
        XCTAssertNil(sheet.route)

        // When
        sheet.send(.toggleExchange(false))
        XCTAssertEqual(sheet.state.exchange?.hasForbiddenWord, false)
        sheet.send(.tapSave)

        // Then
        XCTAssertEqual(sheet.route, .dismiss)
        XCTAssertEqual(repository.updateFinishNoteCalls.count, 1)
        XCTAssertTrue(noteRepository.calls.isEmpty)
    }

    func test_GH223_TC6_상세의남기기시트도_금칙어를막는다() throws {
        // Given
        let detail = makeDetail(makeWish(finishNote: "좋았어요"))
        detail.together?.send(.tapLeaveNote)
        guard case .leaveNoteSheet(let presentation) = detail.together?.route else { return XCTFail("시트가 떠야 한다") }
        let sheet = presentation.viewModel
        XCTAssertEqual(sheet.state.noteText, "좋았어요")

        // When
        sheet.send(.inputNote("존나 좋았어"))
        sheet.send(.tapLeave)

        // Then
        XCTAssertEqual(sheet.state.errorMessage, Strings.Together.Note.sheetForbidden)
        XCTAssertNil(sheet.route)
        XCTAssertTrue(noteRepository.calls.isEmpty)
        sheet.send(.inputNote(String(repeating: "가", count: 41)))
        XCTAssertEqual(sheet.state.noteText.count, 40)
        XCTAssertNil(sheet.state.errorMessage)
    }

    // MARK: TC-7 · TC-8 · TC-10 · TC-11 (상세에 보이는 것)

    func test_GH223_TC7_상태마다_둘의한마디가다르게보인다() {
        let cases: [(TogetherNotes, DetailTogetherViewModel.NoteSection)] = [
            (TogetherNotes(), .empty),
            (TogetherNotes(partner: .locked), .partnerOnly),
            (TogetherNotes(mine: "나"), .mineOnly("나")),
            (TogetherNotes(mine: "나", partner: .locked), .opening(mine: "나")),
            (TogetherNotes(mine: "나", partner: .opened("너")), .opened(mine: "나", partner: "너"))
        ]
        for (notes, expected) in cases {
            let together = makeDetail(makeWish(notes: notes)).together
            XCTAssertEqual(together?.state.note, expected)
            XCTAssertEqual(together?.state.isFinished, true)
        }
        XCTAssertEqual(TogetherName.chip("민준", isFinished: true), "민준과 같이 이룬 싶")
        XCTAssertEqual(TogetherName.chip("민수", isFinished: true), "민수와 같이 이룬 싶")
    }

    func test_GH223_TC7_이루기전이나_상대가없으면_둘의한마디가없다() {
        XCTAssertNil(makeDetail(makeWish(isSuccess: false), mode: .fromHome).together?.state.note)
        XCTAssertNil(makeDetail(makeWish(status: .partnerLeft(name: "민준"))).together?.state.note)
        XCTAssertNil(makeDetail(makeWish(status: nil)).together?.state.note)
    }

    func test_GH223_TC8_상세에서남기면_시트가닫히고_상세가다시읽는다() {
        // Given
        let detail = makeDetail(makeWish(notes: TogetherNotes(partner: .locked)))
        detail.together?.send(.tapLeaveNote)
        guard case .leaveNoteSheet(let presentation) = detail.together?.route else { return XCTFail("시트가 떠야 한다") }
        noteRepository.onLeave = { [unowned self] text in
            _ = makeWish(notes: TogetherNotes(mine: text, partner: .locked), finishNote: text)
        }
        presentation.viewModel.send(.inputNote("좋았어요"))

        // When
        presentation.viewModel.send(.tapLeave)

        // Then
        XCTAssertEqual(presentation.viewModel.route, .dismiss)
        XCTAssertEqual(detail.together?.state.note, .opening(mine: "좋았어요"))
        // 이미 남겼으면 시트가 다시 뜨지 않는다
        detail.together?.send(.routeHandled)
        detail.together?.send(.tapLeaveNote)
        XCTAssertNil(detail.together?.route)
    }

    // MARK: TC-12

    func test_GH223_TC12_한마디가있을때만_완료취소확인에_거둔다고적는다() {
        // Given
        let withNote = makeDetail(makeWish(notes: TogetherNotes(mine: "나")))
        withNote.send(.selectMoreItem(.cancelFinish))
        XCTAssertEqual(withNote.route, .confirmCancelFinish(deletesFinishPhoto: false, withdrawsNote: true))

        let withoutNote = makeDetail(makeWish(notes: TogetherNotes(partner: .locked)))
        withoutNote.send(.selectMoreItem(.cancelFinish))
        XCTAssertEqual(withoutNote.route, .confirmCancelFinish(deletesFinishPhoto: false, withdrawsNote: false))
    }

    // MARK: TC-17

    func test_GH223_TC17_같이이룬싶의메뉴에만_그만같이하기와신고하기가있다() {
        let opened = TogetherNotes(mine: "나", partner: .opened("너"))
        for mode in [DetailMode.fromFinish, .fromHome] {
            let items = menuItems(makeDetail(makeWish(), mode: mode))
            XCTAssertTrue(items.contains(.leaveTogether))
            XCTAssertTrue(items.contains(.reportTogether))
            XCTAssertFalse(items.contains(.withdrawNote))
            XCTAssertTrue(menuItems(makeDetail(makeWish(notes: opened), mode: mode)).contains(.withdrawNote))
            for status in [nil, .partnerLeft(name: "민준")] as [WishTogether.Status?] {
                let solo = menuItems(makeDetail(makeWish(status: status), mode: mode))
                XCTAssertTrue(Set(solo.map(\.title)).isDisjoint(with: [Strings.Together.Menu.leave, Strings.Together.Menu.report]))
            }
        }
        // 이룬 싶 상세에서도 실제로 동작한다
        let detail = makeDetail(makeWish())
        detail.send(.selectMoreItem(.leaveTogether))
        XCTAssertNotNil(detail.together?.state.leaveSheet)
    }

    // MARK: TC-21

    func test_GH223_TC21_남기기와거두기와열림로그에_글과이름이없다() {
        // Given: 소감 시트에서 남긴다
        let finishSheet = makeSheet(makeWish())
        finishSheet.send(.inputNote("비밀 소감"))
        finishSheet.send(.toggleExchange(true))
        finishSheet.send(.tapSave)
        // 상세에서 남긴다
        let detail = makeDetail(makeWish())
        detail.together?.send(.tapLeaveNote)
        guard case .leaveNoteSheet(let presentation) = detail.together?.route else { return XCTFail("시트가 떠야 한다") }
        presentation.viewModel.send(.inputNote("비밀 소감"))
        presentation.viewModel.send(.tapLeave)

        // When: 열리고, 다시 열어 보고, 거둔다
        XCTAssertTrue(openedEvents.isEmpty)
        let opened = makeDetail(makeWish(notes: TogetherNotes(mine: "비밀 소감", partner: .opened("상대 비밀"))))
        opened.send(.onAppear)
        _ = makeDetail(makeWish(notes: TogetherNotes(mine: "비밀 소감", partner: .opened("상대 비밀"))))
        opened.send(.selectMoreItem(.withdrawNote))

        // Then
        let sent = clickEvents(objectId: .sendTogetherNote)
        XCTAssertEqual(sent.map(\.screen), [.finishNoteBottomSheet, .wishDetail])
        XCTAssertEqual(openedEvents.map(\.screen), [.wishDetail])
        XCTAssertEqual(clickEvents(objectId: .withdrawTogetherNote).map(\.screen), [.wishDetail])
        XCTAssertEqual(noteRepository.calls.last, "withdraw:w1")
        XCTAssertEqual(opened.together?.route, .toast("내 한마디를 거뒀어요"))
        for event in logManager.sentEvents {
            let text = "\(event.parameters)"
            for secret in ["비밀", "민준"] { XCTAssertFalse(text.contains(secret), text) }
        }
    }
}
