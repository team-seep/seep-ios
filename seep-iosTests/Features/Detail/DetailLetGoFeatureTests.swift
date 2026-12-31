import XCTest

@testable import seep_ios

/// 상세 ⋯ 보내주기·보내준 싶 상세 (GH-132 R-7, R-9, TC-13, TC-14)
final class DetailLetGoFeatureTests: ViewModelTestCase {
    private var repository: MockWishRepository!
    private var notificationManager: MockNotificationManager!
    private var calendar: Calendar!
    private var now: Date!

    override func setUp() {
        super.setUp()
        repository = MockWishRepository()
        notificationManager = MockNotificationManager()
        calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul") ?? .current
        now = calendar.date(from: DateComponents(year: 2026, month: 11, day: 20, hour: 15))
    }

    override func tearDown() {
        repository = nil
        notificationManager = nil
        calendar = nil
        now = nil
        super.tearDown()
    }

    private var sentAt: Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: 5, hour: 10)) ?? Date()
    }

    private func makeWish(isSuccess: Bool = false, letGo: WishLetGo? = nil) -> Wish {
        Wish(
            id: "wish-1",
            emoji: "🎧",
            category: .wantToGet,
            title: "에어팟 프로 3",
            endDate: now.addingTimeInterval(86_400 * 10),
            isSuccess: isSuccess,
            letGo: letGo
        )
    }

    private func makeViewModel(wish: Wish, mode: DetailMode) -> WishDetailViewModel {
        repository.fetchWishResult = [wish]
        let now = self.now ?? Date()
        let viewModel = WishDetailViewModel(
            config: .init(wishId: wish.id, mode: mode),
            dependency: .init(
                wishRepository: repository,
                notificationManager: notificationManager,
                logManager: logManager,
                preference: Preference(name: "test-gh132-detail-\(UUID().uuidString)"),
                photoStorage: MockWishPhotoStorage(),
                linkMetadataProvider: MockLinkMetadataProvider(),
                linkPreviewCache: MockLinkPreviewCache(),
                calendarManager: MockCalendarManager(),
                nearbyAlertScheduler: MockNearbyAlertScheduler(),
                togetherManager: MockTogetherManager(),
                cheerManager: MockCheerManager(),
                now: { now },
                calendar: calendar
            )
        )
        viewModel.send(.onAppear)
        return viewModel
    }

    private func menuItems(_ viewModel: WishDetailViewModel) -> [DetailMoreMenu.Item]? {
        viewModel.send(.tapMore)
        guard case .moreMenu(let items) = viewModel.route else { return nil }
        viewModel.send(.routeHandled)
        return items
    }

    private func letGoSheet(_ viewModel: WishDetailViewModel) -> LetGoSheetViewModel? {
        guard case .letGoSheet(let presentation) = viewModel.route else { return nil }
        return presentation.viewModel
    }

    // MARK: TC-13

    func test_GH132_TC13_홈에서연미완료위시의메뉴에는_삭제하기앞에보내주기가있다() {
        // Given
        let viewModel = makeViewModel(wish: makeWish(), mode: .fromHome)

        // When
        let items = menuItems(viewModel)

        // Then
        XCTAssertEqual(items.map { Array($0.suffix(2)) }, [.letGo, .delete])
        XCTAssertFalse(DetailMoreMenu.Item.letGo.isDestructive)
    }

    func test_GH132_TC13_이룬위시나이미보낸위시의메뉴에는_보내주기가없다() {
        let cases: [(String, Wish, DetailMode)] = [
            ("이룬 위시(이룬 싶 탭)", makeWish(isSuccess: true), .fromFinish),
            ("이룬 위시(홈 모드)", makeWish(isSuccess: true), .fromHome),
            ("보낸 위시", makeWish(letGo: WishLetGo(at: sentAt, reason: nil, note: "")), .fromFinish)
        ]
        for (name, wish, mode) in cases {
            // Given
            let viewModel = makeViewModel(wish: wish, mode: mode)

            // When
            let items = menuItems(viewModel)

            // Then
            XCTAssertNotNil(items, name)
            XCTAssertFalse(items?.contains(.letGo) ?? true, name)
        }
    }

    func test_GH132_TC13_보내주기를고르면_시트가뜨고_보내고닫히면_되돌리기토스트와함께상세가닫힌다() throws {
        // Given
        let viewModel = makeViewModel(wish: makeWish(), mode: .fromHome)

        // When
        viewModel.send(.selectMoreItem(.letGo))
        let sheet = try XCTUnwrap(letGoSheet(viewModel))
        viewModel.send(.routeHandled)
        sheet.send(.tapLetGo)
        viewModel.send(.letGoSheetDismissed)

        // Then
        XCTAssertEqual(viewModel.route, .letGoClose(toast: "보내줬어요. 이룬 싶 탭에 남겨 둘게요"))
        XCTAssertEqual(notificationManager.cancelledWishes.map(\.id), ["wish-1"])
        XCTAssertEqual(clickEvents(objectId: .letGoWish).first?.screen, .wishDetail)
    }

    func test_GH132_TC13_시트에서그냥지울게요를누르면_닫힌뒤기존삭제확인이뜬다() throws {
        // Given
        let viewModel = makeViewModel(wish: makeWish(), mode: .fromHome)
        viewModel.send(.selectMoreItem(.letGo))
        let sheet = try XCTUnwrap(letGoSheet(viewModel))
        viewModel.send(.routeHandled)

        // When
        sheet.send(.tapDelete)
        viewModel.send(.letGoSheetDismissed)

        // Then
        XCTAssertEqual(viewModel.route, .confirmDelete)
        XCTAssertTrue(repository.deleteWishCalledIds.isEmpty)
    }

    func test_GH132_TC13_시트를그냥닫으면_아무Route도없다() throws {
        // Given
        let viewModel = makeViewModel(wish: makeWish(), mode: .fromHome)
        viewModel.send(.selectMoreItem(.letGo))
        viewModel.send(.routeHandled)

        // When
        viewModel.send(.letGoSheetDismissed)

        // Then
        XCTAssertNil(viewModel.route)
        XCTAssertTrue(repository.letGoWishCalls.isEmpty)
    }

    // MARK: TC-14

    func test_GH132_TC14_보낸위시상세는_수정버튼이없고_DDay줄이보낸날이며_메뉴는다시꺼내기와완전히지우기다() throws {
        // Given
        let letGo = WishLetGo(at: sentAt, reason: .notNow, note: "")
        let viewModel = makeViewModel(wish: makeWish(letGo: letGo), mode: .fromFinish)

        // When
        let items = menuItems(viewModel)

        // Then
        XCTAssertFalse(viewModel.isEditVisible)
        let line = try XCTUnwrap(viewModel.state.summary?.ddayLine)
        XCTAssertEqual(line.text, Strings.LetGo.Detail.sentFormat(DisplayDate.yearMonthDay(sentAt, calendar: calendar)))
        XCTAssertTrue(line.text.hasSuffix("에 보냈어요"))
        XCTAssertEqual(line.tone, .letGo)
        XCTAssertNil(line.dateText)
        XCTAssertEqual(items, [.restoreLetGo, .deleteForever])
        XCTAssertEqual(items?.map(\.title), ["다시 꺼내기", "완전히 지우기"])
        XCTAssertEqual(items?.filter(\.isDestructive), [.deleteForever])
    }

    func test_GH132_TC14_다시꺼내기를고르면_보낸기록을비우고_알림을다시걸고_그카테고리로돌아간다() {
        // Given
        let viewModel = makeViewModel(wish: makeWish(letGo: WishLetGo(at: sentAt, reason: nil, note: "")), mode: .fromFinish)

        // When
        viewModel.send(.selectMoreItem(.restoreLetGo))

        // Then
        XCTAssertEqual(repository.restoreLetGoWishCalledIds, ["wish-1"])
        XCTAssertEqual(notificationManager.reservedWishes.map(\.id), ["wish-1"])
        XCTAssertEqual(viewModel.route, .restoredClose(toast: "다시 꺼냈어요", category: .wantToGet))
        let clicks = clickEvents(objectId: .restoreLetGoWish)
        XCTAssertEqual(clicks.count, 1)
        XCTAssertEqual(clicks.first?.screen, .wishDetail)
    }

    func test_GH132_TC14_완전히지우기를고르면_확인뒤에지운다() {
        // Given
        let viewModel = makeViewModel(wish: makeWish(letGo: WishLetGo(at: sentAt, reason: nil, note: "")), mode: .fromFinish)

        // When
        viewModel.send(.selectMoreItem(.deleteForever))

        // Then
        XCTAssertEqual(viewModel.route, .confirmDeleteForever)
        XCTAssertTrue(repository.deleteWishCalledIds.isEmpty)

        // When
        viewModel.send(.routeHandled)
        viewModel.send(.confirmDelete)

        // Then
        XCTAssertEqual(repository.deleteWishCalledIds, ["wish-1"])
        XCTAssertEqual(viewModel.route, .close)
    }
}
