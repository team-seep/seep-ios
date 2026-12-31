import XCTest

@testable import seep_ios

/// 상세의 응원 섹션·시트·메뉴와 새 응원 토스트 (GH-196)
final class DetailCheerFeatureTests: ViewModelTestCase {
    private var manager: MockCheerManager!
    private var repository: MockWishRepository!
    private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private let linkId = "abcdefghijklmnopqrstuv"

    override func setUp() {
        super.setUp()
        manager = MockCheerManager()
        repository = MockWishRepository()
    }

    override func tearDown() {
        manager = nil
        repository = nil
        super.tearDown()
    }

    private func makeWish(linkId: String? = nil, isSuccess: Bool = false, letGo: WishLetGo? = nil) -> Wish {
        var wish = Wish(id: "w1", title: "한라산 백록담 올라가기", isSuccess: isSuccess, letGo: letGo)
        wish.cheerLinkId = linkId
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
                preference: Preference(name: "test-gh196-detail-\(UUID().uuidString)"),
                photoStorage: MockWishPhotoStorage(),
                linkMetadataProvider: MockLinkMetadataProvider(),
                linkPreviewCache: MockLinkPreviewCache(),
                calendarManager: MockCalendarManager(),
                nearbyAlertScheduler: MockNearbyAlertScheduler(),
                togetherManager: MockTogetherManager(),
                cheerManager: manager,
                now: { self.now }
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

    private func openSheet(_ detail: WishDetailViewModel) throws -> CheerLinkSheetViewModel {
        detail.send(.selectMoreItem(.startCheer))
        let cheer = try XCTUnwrap(detail.cheer)
        var opened: CheerLinkSheetViewModel?
        if case .linkSheet(let presentation) = cheer.route { opened = presentation.viewModel }
        cheer.send(.routeHandled)
        return try XCTUnwrap(opened, "시트가 떠야 한다")
    }

    // MARK: TC-1

    func test_GH196_TC1_링크를만들면_시트가닫힌뒤공유시트에링크가들어가고_섹션이생긴다() throws {
        // Given
        let detail = makeDetail(makeWish())
        let cheer = try XCTUnwrap(detail.cheer)
        XCTAssertTrue(menuItems(detail).contains(.startCheer))
        XCTAssertNil(cheer.state.section)
        let sheet = try openSheet(detail)

        // When
        repository.fetchWishResult = [makeWish(linkId: linkId)]
        sheet.send(.tapSend)
        waitUntil { sheet.route == .dismiss }

        // Then: 시트 위에 바로 띄우지 않는다
        XCTAssertNil(cheer.route)
        cheer.send(.sheetDismissed)
        XCTAssertEqual(cheer.route, try .share(manager.createResult.get()))
        XCTAssertEqual(manager.createdWishIds, ["w1"])
        XCTAssertEqual(cheer.state.section?.total, 0)
        XCTAssertEqual(cheer.state.section?.caption, Strings.Cheer.Section.empty)
        XCTAssertTrue(menuItems(detail).contains(.stopCheer))
        XCTAssertFalse(menuItems(detail).contains(.startCheer))
    }

    func test_GH196_TC1_시트를그냥닫으면_공유시트가뜨지않는다() throws {
        // Given
        let detail = makeDetail(makeWish())
        let sheet = try openSheet(detail)

        // When
        sheet.send(.tapLater)
        detail.cheer?.send(.sheetDismissed)

        // Then
        XCTAssertEqual(sheet.route, .dismiss)
        XCTAssertNil(detail.cheer?.route)
        XCTAssertEqual(manager.createdWishIds, [])
    }

    func test_GH196_TC1_이룬싶탭에도있고_보내준싶과동기화가꺼진앱에는없다() {
        XCTAssertTrue(menuItems(makeDetail(makeWish(isSuccess: true), mode: .fromFinish)).contains(.startCheer))

        let letGo = WishLetGo(at: now, storedReason: "", note: "")
        XCTAssertEqual(menuItems(makeDetail(makeWish(letGo: letGo))), [.restoreLetGo, .deleteForever])

        manager.isAvailable = false
        XCTAssertFalse(menuItems(makeDetail(makeWish())).contains(.startCheer))
    }

    // MARK: TC-2

    func test_GH196_TC2_비회원은_로그인안내만있고_보내기를눌러도요청하지않는다() throws {
        // Given
        manager.isSignedIn = false
        let detail = makeDetail(makeWish())
        let sheet = try openSheet(detail)

        // When
        sheet.send(.tapSend)

        // Then
        XCTAssertFalse(sheet.state.isSignedIn)
        XCTAssertFalse(sheet.state.isWorking)
        XCTAssertEqual(manager.createdWishIds, [])
        XCTAssertEqual(manager.refreshCount, 0)
        XCTAssertTrue(logManager.sentEvents.filter { $0.name == .click }.allSatisfy {
            ($0.extraParameters?[.objectId] as? LogObjectId) != .cheerLinkCreate
        })
    }

    // MARK: TC-4

    func test_GH196_TC4_상세를열면_종류별수와마지막시각이보이고_본것으로한다() throws {
        // Given
        manager.refreshResult = .success(CheerSummary(counts: ["cheer": 8, "cando": 4], lastCheerAt: now.addingTimeInterval(-7_200)))

        // When
        let detail = makeDetail(makeWish(linkId: linkId))
        waitUntil { detail.cheer?.state.section?.total == 12 }

        // Then
        let section = try XCTUnwrap(detail.cheer?.state.section)
        XCTAssertEqual(section.counts, [.init(title: "힘내요", count: 8), .init(title: "할 수 있어요", count: 4)])
        XCTAssertEqual(section.caption, "링크를 가진 사람만 봐요 · 마지막 응원 2시간 전")
        XCTAssertEqual(manager.seenLinkIds, [linkId])
    }

    func test_GH196_TC4_읽지못하면_마지막으로읽은수를보인다() {
        // Given
        manager.cached = CheerSummary(counts: ["congrats": 3])
        manager.refreshResult = .failure(.offline)

        // When
        let detail = makeDetail(makeWish(linkId: linkId, isSuccess: true))
        waitUntil { self.manager.refreshCount > 0 }

        // Then
        XCTAssertEqual(detail.cheer?.state.section?.counts, [.init(title: "축하해요", count: 3)])
        XCTAssertEqual(manager.seenLinkIds, [])
    }

    // MARK: TC-6

    func test_GH196_TC6_응원그만받기를누르면_확인없이꺼지고_섹션이사라진다() {
        // Given
        let detail = makeDetail(makeWish(linkId: linkId))
        XCTAssertNotNil(detail.cheer?.state.section)

        // When
        repository.fetchWishResult = [makeWish()]
        detail.send(.selectMoreItem(.stopCheer))

        // Then
        XCTAssertEqual(manager.stoppedWishIds, ["w1"])
        XCTAssertNil(detail.cheer?.state.section)
        XCTAssertEqual(detail.cheer?.route, .toast(Strings.Cheer.Toast.stopped))
    }

    // MARK: TC-10

    func test_GH196_TC10_시트의보내기와_섹션의보내기로그를남긴다() throws {
        // Given
        let sheet = try openSheet(makeDetail(makeWish()))

        // When
        sheet.send(.tapSend)

        // Then
        XCTAssertEqual(clickEvents(objectId: .cheerLinkCreate).map(\.screen), [.wishDetail])

        // When
        let detail = makeDetail(makeWish(linkId: linkId))
        detail.cheer?.send(.tapShare)

        // Then
        XCTAssertEqual(clickEvents(objectId: .cheerLinkShare).map(\.screen), [.wishDetail])
        XCTAssertEqual(detail.cheer?.route, .share(URL(string: "https://seep-dev.web.app/c/\(linkId)")!))
    }

    func test_GH196_TC10_새응원토스트는_문구와수를남기고_본것으로한다() async throws {
        // Given
        manager.news = CheerNews(count: 3, linkIds: [linkId])
        let notifier = CheerNewsNotifier(cheerManager: manager, logManager: logManager)

        // When
        let checked = await notifier.check()
        let news = try XCTUnwrap(checked)
        XCTAssertEqual(logManager.sentEvents.count, 0)
        notifier.didShow(news)

        // Then
        XCTAssertEqual(news.message, "👏 새 응원 3개가 왔어요")
        let event = try XCTUnwrap(logManager.sentEvents.first)
        XCTAssertEqual(event.name, .impression)
        XCTAssertEqual(event.screen, .wishDetail)
        XCTAssertEqual(event.extraParameters?[.objectId] as? LogObjectId, .cheerNewToast)
        XCTAssertEqual(event.extraParameters?[.count] as? Int, 3)
        XCTAssertEqual(manager.seenLinkIds, [linkId])
    }

    func test_GH196_TC10_새응원이없으면_알리지않는다() async {
        let notifier = CheerNewsNotifier(cheerManager: manager, logManager: logManager)
        let news = await notifier.check()
        XCTAssertNil(news)
    }

    // MARK: TC-12

    func test_GH196_TC12_만들지못하면_시트에안내하고_닫지않는다() throws {
        // Given
        let sheet = try openSheet(makeDetail(makeWish()))
        manager.createResult = .failure(.offline)

        // When
        sheet.send(.tapSend)
        waitUntil { sheet.state.errorMessage != nil }

        // Then
        XCTAssertEqual(sheet.state.errorMessage, Strings.Cheer.Error.offline)
        XCTAssertFalse(sheet.state.isWorking)
        XCTAssertNil(sheet.route)

        // When
        manager.createResult = .failure(.failed)
        sheet.send(.tapSend)
        waitUntil { sheet.state.errorMessage == Strings.Cheer.Error.failed }
    }

    // MARK: TC-13

    func test_GH196_TC13_상세를열었는데서버에서꺼진링크면_섹션이사라지고_다시읽기를되풀이하지않는다() {
        // Given: 매니저가 떼지 못해 위시에 링크가 남은 경우까지
        manager.refreshResult = .success(nil)

        // When
        let detail = makeDetail(makeWish(linkId: linkId))
        waitUntil { self.manager.refreshCount == 1 }
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))

        // Then
        XCTAssertEqual(manager.refreshCount, 1)

        // When
        repository.fetchWishResult = [makeWish()]
        detail.send(.onAppear)

        // Then
        XCTAssertNil(detail.cheer?.state.section)
    }
}
