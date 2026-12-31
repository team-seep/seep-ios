import XCTest

@testable import seep_ios

/// 상세의 같이 이루기 (GH-201)
final class DetailTogetherFeatureTests: ViewModelTestCase {
    private var manager: MockTogetherManager!
    private var repository: MockWishRepository!

    override func setUp() {
        super.setUp()
        manager = MockTogetherManager()
        repository = MockWishRepository()
    }

    override func tearDown() {
        manager = nil
        repository = nil
        super.tearDown()
    }

    private func makeWish(
        category: seep_ios.Category = .wantToGo,
        isSuccess: Bool = false,
        letGo: WishLetGo? = nil,
        status: WishTogether.Status? = nil,
        isFinishedByPartner: Bool = false
    ) -> Wish {
        var wish = Wish(
            id: "w1",
            category: category,
            title: "제주에서 한 달 살기",
            steps: [WishStep(id: "s1", title: "항공권 예약하기", order: 0)],
            isSuccess: isSuccess,
            letGo: letGo
        )
        wish.together = status.map {
            WishTogether(sharedWishId: "shared-1", status: $0, isFinishedByPartner: isFinishedByPartner)
        }
        return wish
    }

    private func makeDetail(_ wish: Wish, mode: DetailMode = .fromHome) -> WishDetailViewModel {
        repository.fetchWishResult = [wish]
        let viewModel = WishDetailViewModel(
            config: .init(wishId: wish.id, mode: mode),
            dependency: .init(
                wishRepository: repository,
                notificationManager: MockNotificationManager(),
                logManager: logManager,
                preference: Preference(name: "test-gh201-detail-\(UUID().uuidString)"),
                photoStorage: MockWishPhotoStorage(),
                linkMetadataProvider: MockLinkMetadataProvider(),
                linkPreviewCache: MockLinkPreviewCache(),
                calendarManager: MockCalendarManager(),
                nearbyAlertScheduler: MockNearbyAlertScheduler(),
                togetherManager: manager,
                cheerManager: MockCheerManager()
            )
        )
        viewModel.send(.onAppear)
        return viewModel
    }

    private func menuItems(_ detail: WishDetailViewModel) -> [DetailMoreMenu.Item] {
        detail.send(.tapMore)
        defer { detail.send(.routeHandled) }
        guard case .moreMenu(let items) = detail.route else { return [] }
        return items
    }

    // MARK: TC-1

    func test_GH201_TC1_초대시트가닫힌뒤_공유시트에링크가들어가고_같이하는단계가된다() throws {
        // Given
        let detail = makeDetail(makeWish())
        let together = try XCTUnwrap(detail.together)
        XCTAssertEqual(together.state.row, .invite)
        together.send(.tapInvite)
        guard case .inviteSheet(let presentation) = together.route else { return XCTFail("초대 시트가 떠야 한다") }
        together.send(.routeHandled)

        // When
        repository.fetchWishResult = [makeWish(status: .inviting)]
        presentation.viewModel.send(.tapSend)
        waitUntil { presentation.viewModel.route == .dismiss }
        XCTAssertNil(together.route)
        together.send(.inviteSheetDismissed)

        // Then
        XCTAssertEqual(together.route, try .share(manager.urlResult.get()))
        XCTAssertEqual(together.state.row, .inviting)
        XCTAssertTrue(together.state.isSharing)
        // 닫기만 했으면 다시 뜨지 않는다
        together.send(.routeHandled)
        together.send(.inviteSheetDismissed)
        XCTAssertNil(together.route)
    }

    // MARK: TC-2

    func test_GH201_TC2_비회원이면_안내한줄만있고_눌러도시트가뜨지않는다() {
        // Given
        manager.isSignedIn = false
        let detail = makeDetail(makeWish())

        // When
        detail.together?.send(.tapInvite)

        // Then
        XCTAssertEqual(detail.together?.state.row, .signIn)
        XCTAssertNil(detail.together?.route)
        XCTAssertNil(detail.route)
    }

    // MARK: TC-3

    func test_GH201_TC3_갖고싶어요와이룬싶과보내준싶에는_초대줄이없다() {
        let letGo = WishLetGo(at: Date(), reason: nil, note: "")
        let cases: [(String, Wish, DetailMode)] = [
            ("갖고 싶어요", makeWish(category: .wantToGet), .fromHome),
            ("이룬 싶", makeWish(isSuccess: true), .fromFinish),
            ("보내준 싶", makeWish(letGo: letGo), .fromFinish)
        ]
        for (name, wish, mode) in cases {
            let detail = makeDetail(wish, mode: mode)
            XCTAssertNotNil(detail.together, name)
            XCTAssertNil(detail.together?.state.row, name)
        }
        // 동기화가 꺼져 있어도 없다
        manager.isAvailable = false
        XCTAssertNil(makeDetail(makeWish()).together?.state.row)
    }

    // MARK: TC-7

    func test_GH201_TC7_상대이름은_칩과체크옆에_조사를맞춰보인다() {
        AppLanguage.shared.select(nil)
        let detail = makeDetail(makeWish(status: .together(partnerName: "지은")))
        XCTAssertEqual(detail.together?.state.partnerName, "지은")
        XCTAssertNil(detail.together?.state.row)
        XCTAssertEqual(TogetherName.chip("지은"), "지은과 같이 이루는 중")
        XCTAssertEqual(TogetherName.chip("민수"), "민수와 같이 이루는 중")
    }

    // MARK: TC-9

    func test_GH201_TC9_나도이뤘어요를누르면_홈에서평소이루기흐름을연다() {
        // Given
        let wish = makeWish(status: .together(partnerName: "지은"), isFinishedByPartner: true)
        let detail = makeDetail(wish)
        XCTAssertEqual(detail.together?.state.isPartnerFinished, true)

        // When
        detail.send(.tapFinishToo)

        // Then
        XCTAssertEqual(detail.route, .requestFinish(wish))
        XCTAssertTrue(repository.finishWishCalls.isEmpty)

        // When
        let router = AppRouter(dependency: .init(wishRepository: repository, deepLinkStore: StubTogetherNameStore()))
        router.wishPath = [.wishDetail(id: "w1", isFinished: false)]
        router.requestFinish(wish)

        // Then
        XCTAssertTrue(router.wishPath.isEmpty)
        XCTAssertEqual(router.homeCategory, .wantToGo)
        XCTAssertEqual(router.takePendingFinish(), "w1")
        XCTAssertNil(router.takePendingFinish())
    }

    // MARK: TC-10 · TC-20

    func test_GH201_TC10_그만같이하기를확인하면_나가고_로그가1건간다() throws {
        // Given
        let detail = makeDetail(makeWish(status: .together(partnerName: "지은")))
        let together = try XCTUnwrap(detail.together)
        XCTAssertTrue(menuItems(detail).contains(.leaveTogether))
        XCTAssertTrue(menuItems(detail).contains(.reportTogether))
        detail.send(.selectMoreItem(.leaveTogether))
        XCTAssertNotNil(together.state.leaveSheet)
        XCTAssertTrue(clickEvents(objectId: .leaveTogether).isEmpty)

        // When
        repository.fetchWishResult = [makeWish()]
        together.send(.toggleBlocksPartner)
        together.send(.confirmLeave)

        // Then
        waitUntil { together.route == .toast(Strings.Together.Toast.left) }
        XCTAssertEqual(manager.calls, ["leave:shared-1:true"])
        XCTAssertNil(together.state.leaveSheet)
        XCTAssertEqual(together.state.row, .invite)
        XCTAssertFalse(menuItems(detail).contains(.leaveTogether))
        let clicks = clickEvents(objectId: .leaveTogether)
        XCTAssertEqual(clicks.count, 1)
        XCTAssertEqual(clicks.first?.screen, .wishDetail)
        XCTAssertEqual(clicks.first?.extraParameters?[.objectType] as? LogObjectType, .button)
    }

    func test_GH201_TC20_그만같이하기를닫기만하면_로그도요청도없다() {
        // Given
        let detail = makeDetail(makeWish(status: .together(partnerName: "지은")))
        detail.together?.send(.tapLeave)

        // When
        detail.together?.send(.dismissLeaveSheet)

        // Then
        XCTAssertNil(detail.together?.state.leaveSheet)
        XCTAssertTrue(manager.calls.isEmpty)
        XCTAssertTrue(clickEvents(objectId: .leaveTogether).isEmpty)
    }

    func test_GH201_TC10_오프라인이면_시트에이유를보이고_나가지않는다() {
        // Given
        manager.voidResult = .failure(.offline)
        let detail = makeDetail(makeWish(status: .together(partnerName: "지은")))
        detail.together?.send(.tapLeave)

        // When
        detail.together?.send(.confirmLeave)

        // Then
        waitUntil { detail.together?.state.leaveSheet?.errorMessage == Strings.Together.Error.offline }
        XCTAssertEqual(detail.together?.state.partnerName, "지은")
    }

    func test_GH201_TC10_상대가나갔으면_다시초대로링크를보낸다() throws {
        // Given
        let detail = makeDetail(makeWish(status: .partnerLeft(name: "지은")))
        XCTAssertEqual(detail.together?.state.row, .partnerLeft(name: "지은"))

        // When
        detail.together?.send(.tapResend)

        // Then
        let url = try manager.urlResult.get()
        waitUntil { detail.together?.route == .share(url) }
        XCTAssertEqual(manager.calls, ["resend:shared-1"])
    }

    // MARK: TC-19

    func test_GH201_TC19_같이하는단계를체크할때만_로그가1건간다() {
        func checkedEvents() -> Int { logManager.sentEvents.filter { $0.name == .togetherStepChecked }.count }
        // Given / When: 혼자 싶
        let alone = makeDetail(makeWish())
        repository.toggleStepResult = .success([WishStep(id: "s1", title: "항공권 예약하기", isDone: true, order: 0)])
        alone.steps?.send(.tapStep(0))
        XCTAssertEqual(checkedEvents(), 0)

        // When: 같이 하는 단계를 체크
        let detail = makeDetail(makeWish(status: .together(partnerName: "지은")))
        var checked = WishStep(id: "s1", title: "항공권 예약하기", isDone: true, order: 0)
        checked.checker = .me
        repository.toggleStepResult = .success([checked])
        detail.steps?.send(.tapStep(0))

        // Then
        XCTAssertEqual(checkedEvents(), 1)
        XCTAssertEqual(logManager.sentEvents.last { $0.name == .togetherStepChecked }?.screen, .wishDetail)

        // When: 체크를 푼다
        repository.toggleStepResult = .success([WishStep(id: "s1", title: "항공권 예약하기", order: 0)])
        detail.steps?.send(.tapStep(0))

        // Then
        XCTAssertEqual(checkedEvents(), 1)
    }

    // MARK: TC-24

    func test_GH201_TC24_초대를취소하면_혼자싶으로돌아온다() {
        // Given
        let detail = makeDetail(makeWish(status: .inviting))
        XCTAssertEqual(detail.together?.state.row, .inviting)
        XCTAssertFalse(menuItems(detail).contains(.leaveTogether))

        // When
        repository.fetchWishResult = [makeWish()]
        detail.together?.send(.tapCancelInvite)

        // Then
        waitUntil { detail.together?.route == .toast(Strings.Together.Toast.canceled) }
        XCTAssertEqual(detail.together?.state.row, .invite)
        XCTAssertEqual(manager.calls, ["cancel:shared-1"])
    }

    func test_GH201_TC24_취소하려는데상대가들어와있으면_같이이루는중으로바뀐다() {
        // Given
        manager.voidResult = .failure(.full)
        let detail = makeDetail(makeWish(status: .inviting))

        // When
        repository.fetchWishResult = [makeWish(status: .together(partnerName: "지은"))]
        detail.together?.send(.tapCancelInvite)

        // Then
        waitUntil { detail.together?.route == .toast(Strings.Together.Error.joined) }
        XCTAssertEqual(detail.together?.state.partnerName, "지은")
    }
}
