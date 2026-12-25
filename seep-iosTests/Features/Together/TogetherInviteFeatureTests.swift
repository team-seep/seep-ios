import XCTest

@testable import seep_ios

/// 초대 링크·수락 화면·초대 시트 (GH-201)
final class TogetherInviteFeatureTests: ViewModelTestCase {
    private var manager: MockTogetherManager!
    private var store: StubTogetherNameStore!
    private let token = "abcdefghijklmnopqrstuv"
    private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    override func setUp() {
        super.setUp()
        manager = MockTogetherManager()
        store = StubTogetherNameStore()
    }

    override func tearDown() {
        manager = nil
        store = nil
        super.tearDown()
    }

    private func makeInvite(expiresIn: TimeInterval = 86_400, isUsed: Bool = false) -> TogetherInvite {
        TogetherInvite(
            token: token,
            sharedWishId: "shared-1",
            inviterUid: "minjun",
            inviterName: "민준",
            title: "제주에서 한 달 살기",
            emoji: "🌴",
            category: .wantToGo,
            endDate: nil,
            deadlineKind: .date,
            stepCount: 4,
            expiresAt: now.addingTimeInterval(expiresIn),
            isUsed: isUsed
        )
    }

    private func makeSut() -> TogetherInviteViewModel {
        let now = self.now
        return TogetherInviteViewModel(
            config: .init(token: token),
            dependency: .init(
                togetherManager: manager,
                tokenStore: store,
                logManager: logManager,
                contactEmail: "help@example.com",
                now: { now }
            )
        )
    }

    private func makeSheet() -> InviteTogetherSheetViewModel {
        InviteTogetherSheetViewModel(
            config: .init(wishId: "w1"),
            dependency: .init(togetherManager: manager, logManager: logManager)
        )
    }

    private func makeRouter(wishes: [Wish] = []) -> AppRouter {
        let repository = MockWishRepository()
        repository.fetchWishResult = wishes
        return AppRouter(dependency: .init(wishRepository: repository, deepLinkStore: store))
    }

    // MARK: TC-4 · TC-18

    func test_GH201_TC4_수락하면_그싶의상세로간다() {
        // Given
        manager.inviteResult = .success(makeInvite())
        let sut = makeSut()
        sut.send(.onAppear)
        waitUntil { sut.state.phase == .invite(self.makeInvite()) }

        // When
        sut.send(.inputName("지은"))
        sut.send(.tapAccept)

        // Then
        waitUntil { sut.route == .showWish(id: "wish-new") }
        XCTAssertEqual(manager.calls, ["accept:\(token):지은"])
    }

    func test_GH201_TC18_같이할래요를탭하면_클릭로그가1건간다() {
        // Given
        manager.inviteResult = .success(makeInvite())
        let sut = makeSut()
        sut.send(.onAppear)
        waitUntil { sut.state.phase != .loading }

        // When: 연달아 두 번 눌러도 한 번이다
        sut.send(.tapAccept)
        sut.send(.tapAccept)

        // Then
        let clicks = clickEvents(objectId: .acceptTogether)
        XCTAssertEqual(clicks.count, 1)
        XCTAssertEqual(clicks.first?.screen, .togetherInvite)
        XCTAssertEqual(clicks.first?.extraParameters?[.objectType] as? LogObjectType, .button)
    }

    func test_GH201_TC4_이미내목록에있는싶이면_바로상세로간다() {
        // Given
        manager.inviteResult = .success(makeInvite(isUsed: true))
        manager.linkedWishId = "w1"
        let sut = makeSut()

        // When
        sut.send(.onAppear)

        // Then
        waitUntil { sut.route == .showWish(id: "w1") }
    }

    // MARK: TC-5

    func test_GH201_TC5_로그인하지않았으면_안내를보이고_링크를기억한다() {
        // Given
        manager.isSignedIn = false
        manager.inviteResult = .success(makeInvite())
        let sut = makeSut()

        // When
        sut.send(.onAppear)

        // Then
        waitUntil { sut.state.phase == .signedOut(self.makeInvite()) }
        XCTAssertEqual(store.pendingTogetherToken, token)
        sut.send(.tapGoToMy)
        XCTAssertEqual(sut.route, .goToMy)
    }

    func test_GH201_TC5_로그인을마치면_수락화면이한번다시뜬다() {
        // Given
        store.pendingTogetherToken = token
        let router = makeRouter()

        // When
        router.resumeTogetherInvite()

        // Then
        XCTAssertEqual(router.togetherInvite?.token, token)
        XCTAssertEqual(store.pendingTogetherToken, "")
        router.togetherInvite = nil
        router.resumeTogetherInvite()
        XCTAssertNil(router.togetherInvite)
    }

    func test_GH201_TC5_작성화면이떠있으면_닫힌뒤에수락화면이뜬다() {
        // Given
        let router = makeRouter()
        router.writeCategory = .wantToDo

        // When
        router.openTogetherInvite(token: token)

        // Then
        XCTAssertNil(router.togetherInvite)
        router.writeCategory = nil
        router.presentWaitingTogetherInvite()
        XCTAssertEqual(router.togetherInvite?.token, token)
    }

    func test_GH201_TC5_상세에서고치는중이면_끝난뒤에수락화면이뜨고_소식으로화면을옮기지않는다() {
        // Given
        let router = makeRouter()
        router.isEditingDetail = true

        // When
        router.openTogetherInvite(token: token)
        router.openWishDetail(id: "w1")

        // Then
        XCTAssertNil(router.togetherInvite)
        XCTAssertTrue(router.wishPath.isEmpty)
        router.isEditingDetail = false
        XCTAssertEqual(router.togetherInvite?.token, token)
    }

    func test_GH201_TC5_초대링크만_수락화면으로읽는다() {
        let host = TogetherLink.host
        XCTAssertEqual(TogetherLink.url(token: token).flatMap { WidgetDeepLink(string: $0.absoluteString) }, .together(token: token))
        XCTAssertEqual(WidgetDeepLink(string: "seep-dev://together?token=\(token)"), .together(token: token))
        for link in [
            "https://\(host)/t/short", "https://\(host)/x/\(token)", "https://example.com/t/\(token)",
            "https://\(host)/t/abcdefghijklmnopqrst-_", "seep://together", "seep://together?token=../../etc"
        ] {
            XCTAssertNil(WidgetDeepLink(string: link), link)
        }
    }

    func test_GH201_TC5_로그인하지않고연초대를닫으면_나중에다시뜨지않는다() {
        // Given
        manager.isSignedIn = false
        manager.inviteResult = .success(makeInvite())
        let sut = makeSut()
        sut.send(.onAppear)
        waitUntil { self.store.pendingTogetherToken == self.token }

        // When
        sut.send(.tapClose)

        // Then
        XCTAssertEqual(store.pendingTogetherToken, "")
        XCTAssertEqual(sut.route, .close)
    }

    func test_GH201_TC4_이미쓴초대라도_내가수락한것이면_그싶으로간다() {
        // Given
        manager.inviteResult = .success(makeInvite(isUsed: true))
        manager.recoverResult = .success("w9")
        let sut = makeSut()

        // When
        sut.send(.onAppear)

        // Then
        waitUntil { sut.route == .showWish(id: "w9") }
    }

    // MARK: TC-11

    func test_GH201_TC11_만료되거나다른사람이들어간초대는_안내만보인다() {
        let cases: [(Result<TogetherInvite, TogetherError>, TogetherInviteViewModel.Phase)] = [
            (.success(makeInvite(expiresIn: -1)), .invalid),
            (.success(makeInvite(isUsed: true)), .full),
            (.failure(.notFound), .invalid),
            (.failure(.offline), .loadFailed)
        ]
        for (result, phase) in cases {
            manager.inviteResult = result
            let sut = makeSut()
            sut.send(.onAppear)
            waitUntil { sut.state.phase == phase }
            sut.send(.tapAccept)
            XCTAssertTrue(manager.calls.isEmpty)
        }
    }

    func test_GH201_TC11_수락하는사이다른사람이들어갔으면_안내로바뀐다() {
        // Given
        manager.inviteResult = .success(makeInvite())
        manager.acceptResult = .failure(.full)
        let sut = makeSut()
        sut.send(.onAppear)
        waitUntil { sut.state.phase != .loading }

        // When
        sut.send(.tapAccept)

        // Then
        waitUntil { sut.state.phase == .full }
    }

    // MARK: TC-1 · TC-17

    func test_GH201_TC1_초대시트는_저번이름이들어있고_링크를만들면닫힌다() {
        // Given
        let sheet = makeSheet()
        var invited: [URL] = []
        sheet.onInvited = { invited.append($0) }
        XCTAssertEqual(sheet.state.name, "민준")

        // When
        sheet.send(.inputName("가나다라마바사아자차카타"))
        sheet.send(.tapSend)

        // Then: 이름은 10자까지
        waitUntil { sheet.route == .dismiss }
        XCTAssertEqual(manager.calls, ["invite:w1:가나다라마바사아자차"])
        XCTAssertEqual(invited.count, 1)
    }

    func test_GH201_TC17_초대링크보내기를탭하면_클릭로그가1건간다() {
        // Given
        let sheet = makeSheet()

        // When
        sheet.send(.tapSend)
        sheet.send(.tapSend)

        // Then
        let clicks = clickEvents(objectId: .inviteTogether)
        XCTAssertEqual(clicks.count, 1)
        XCTAssertEqual(clicks.first?.screen, .wishDetail)
        XCTAssertEqual(clicks.first?.extraParameters?[.objectType] as? LogObjectType, .button)
    }

    // MARK: TC-16

    func test_GH201_TC16_금칙어이름이면_서버에보내지않고_고칠말을보인다() {
        // Given
        let sheet = makeSheet()

        // When
        sheet.send(.inputName("병신"))
        sheet.send(.tapSend)

        // Then
        XCTAssertEqual(sheet.state.errorMessage, Strings.Together.Error.forbiddenName)
        XCTAssertTrue(manager.calls.isEmpty)
        // 고치면 안내가 사라진다
        sheet.send(.inputName("지은"))
        XCTAssertNil(sheet.state.errorMessage)
        sheet.send(.inputName("   "))
        XCTAssertFalse(sheet.state.canSend)
    }

    func test_GH201_TC16_멀쩡한단계는_금칙어로보지않는다() {
        for text in ["도시 발견하기", "질병 신고", "건강 간식 사기", "시발점 찾기", "Scunthorpe 가기", "grape 농장"] {
            XCTAssertFalse(TogetherText.hasForbiddenWord(text), text)
        }
        for text in ["시발", "이 병신아", "FUCK you", "존나 멋진 여행"] {
            XCTAssertTrue(TogetherText.hasForbiddenWord(text), text)
        }
    }
}
