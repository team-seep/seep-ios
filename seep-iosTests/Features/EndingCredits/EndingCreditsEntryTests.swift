import XCTest

@testable import seep_ios

/// 이룬 싶 상세 "엔딩 크레딧 보기" 줄 (GH-212 R-1)
final class EndingCreditsDetailEntryTests: ViewModelTestCase {
    private func makeViewModel(wish: Wish, mode: DetailMode = .fromFinish) -> WishDetailViewModel {
        let repository = MockWishRepository()
        repository.fetchWishResult = [wish]
        return WishDetailViewModel(config: .init(wishId: wish.id, mode: mode), dependency: .init(
            wishRepository: repository,
            notificationManager: MockNotificationManager(),
            logManager: logManager,
            preference: Preference(name: "test.ending-credits"),
            photoStorage: MockWishPhotoStorage(),
            linkMetadataProvider: MockLinkMetadataProvider(),
            linkPreviewCache: MockLinkPreviewCache(),
            calendarManager: MockCalendarManager(),
            nearbyAlertScheduler: MockNearbyAlertScheduler(),
            togetherManager: MockTogetherManager(),
            calendar: EndingCreditsFixture.calendar
        ))
    }

    // MARK: GH-212 TC1

    func test_GH212_TC1_이룬싶이면_담은날부터이룬날까지일수가보인다() {
        let cases: [(wish: Wish, caption: String?)] = [
            (EndingCreditsFixture.bareWish(), "담은 날부터 이룬 날까지, 247일"),
            (EndingCreditsFixture.bareWish(createdAt: EndingCreditsFixture.date(2026, 12, 19, hour: 1)), "하루 만에 이뤘어요"),
            (Wish(id: "old", title: "이룬 날 없는 옛 싶", isSuccess: true), nil)
        ]
        for (wish, caption) in cases {
            // Given / When
            let viewModel = makeViewModel(wish: wish)

            // Then
            XCTAssertEqual(viewModel.state.endingCredits, .init(caption: caption), wish.title)
        }
    }

    func test_GH212_TC1_이루지않은싶과보내준싶에는_줄이없다() {
        // Given
        let active = Wish(id: "a", title: "아직")
        let letGo = Wish(id: "b", title: "보냄", letGo: WishLetGo(at: Date(), reason: nil, note: ""))

        for wish in [active, letGo] {
            // When
            let viewModel = makeViewModel(wish: wish, mode: .fromHome)
            viewModel.send(.tapEndingCredits)

            // Then
            XCTAssertNil(viewModel.state.endingCredits, wish.title)
            XCTAssertNil(viewModel.route, wish.title)
        }
        XCTAssertTrue(clickEvents(objectId: .openEndingCredits).isEmpty)
    }

    // MARK: GH-212 TC18

    func test_GH212_TC18_상세줄을누르면_크레딧이열리고_로그가한번간다() {
        // Given
        let wish = EndingCreditsFixture.fullWish()
        let viewModel = makeViewModel(wish: wish)

        // When
        viewModel.send(.tapEndingCredits)

        // Then
        XCTAssertEqual(viewModel.route, .endingCredits(wish))
        let events = clickEvents(objectId: .openEndingCredits)
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.parameters["screen"] as? String, "wish_detail")
        XCTAssertEqual(events.first.map { Set($0.parameters.keys) }, ["screen", "object_type", "object_id"])
    }
}

/// 홈 소감 저장 뒤 토스트 (GH-212 R-2)
final class EndingCreditsHomeToastTests: HomeFeatureTestCase {
    private let wish = Wish(id: "wish-1", title: "한라산")
    private var finished: Wish {
        Wish(id: "wish-1", title: "한라산", finishDate: Date(), isSuccess: true)
    }

    /// 배지 축하가 끼지 않게 이미 축하한 것으로 둔다
    private func finishWish(badgesCelebrated: Bool = true) throws -> (HomeViewModel, FinishNoteViewModel) {
        repository.finishWishResult = .success(finished)
        repository.fetchWishResult = [finished]
        router = AppRouter(dependency: .init(wishRepository: repository, deepLinkStore: preference))
        repository.updateFinishNoteResult = .success(finished)
        repository.fetchAllFinishedWishesResult = [finished]
        preference.isBadgeInitialized = true
        preference.celebratedBadgeIds = badgesCelebrated
            ? Set(BadgeCalculator.calculate(finishedWishes: [finished]).map(\.type.rawValue))
            : []
        let sut = makeSut()
        load(sut, wishes: [wish])
        sut.send(.tapFinish(wish))
        return (sut, try XCTUnwrap(finishNoteViewModel(of: sut)))
    }

    // MARK: GH-212 TC9

    func test_GH212_TC9_저장할게요를누르면_버튼토스트가뜨고_보기로크레딧이열린다() throws {
        // Given
        let (sut, note) = try finishWish()
        note.send(.inputNote("좋았다"))

        // When
        note.send(.tapSave)
        XCTAssertNil(sut.state.toast)
        sut.send(.sheetDismissed)

        // Then
        XCTAssertEqual(sut.state.toast?.message, "엔딩 크레딧이 준비됐어요")
        XCTAssertEqual(sut.state.toast?.endingCreditsWishId, "wish-1")
        XCTAssertEqual(sut.state.toast?.followUp, "👏 이룬 싶에 담았어요")
        XCTAssertNil(router.endingCredits)

        // When
        sut.send(.openEndingCredits(wishId: "wish-1"))

        // Then
        XCTAssertEqual(router.endingCredits?.wish.id, "wish-1")
        XCTAssertEqual(events(objectId: "open_ending_credits").count, 1)
        XCTAssertEqual(events(objectId: "open_ending_credits").first?.parameters["screen"] as? String, "home")
    }

    func test_GH212_TC9_건너뛰기와끌어내려닫기에서는_버튼토스트가없다() throws {
        for skips in [true, false] {
            // Given
            let (sut, note) = try finishWish()
            note.send(.inputNote("쓰다 만 글"))

            // When
            if skips { note.send(.tapSkip) }
            sut.send(.sheetDismissed)

            // Then
            XCTAssertEqual(sut.state.toast?.message, "👏 이룬 싶에 담았어요")
            XCTAssertNil(sut.state.toast?.endingCreditsWishId)
        }
    }

    func test_GH212_TC9_이어서적기에서는_버튼토스트가없다() throws {
        // Given
        let (sut, note) = try finishWish()
        note.send(.inputNote("좋았다"))

        // When
        note.send(.tapChainNext)
        sut.send(.sheetDismissed)

        // Then
        XCTAssertNil(sut.state.toast?.endingCreditsWishId)
    }

    func test_GH212_TC9_배지축하가있으면_축하시트가닫힌뒤에뜬다() throws {
        // Given
        let (sut, note) = try finishWish(badgesCelebrated: false)
        note.send(.inputNote("좋았다"))
        note.send(.tapSave)

        // When
        sut.send(.sheetDismissed)

        // Then
        XCTAssertNotNil(celebrationViewModel(of: sut))
        XCTAssertNil(sut.state.toast)
        sut.send(.sheetDismissed)
        XCTAssertEqual(sut.state.toast?.endingCreditsWishId, "wish-1")
    }

    func test_GH212_TC9_다른시트가떠있을때누르면_닫힌뒤에열린다() throws {
        // Given
        let (sut, _) = try finishWish()
        router.modalDidAppear()

        // When
        sut.send(.openEndingCredits(wishId: "wish-1"))

        // Then
        XCTAssertNil(router.endingCredits)
        router.modalDidDisappear()
        XCTAssertNotNil(router.endingCredits)
    }

    func test_GH212_TC9_다른탭이나쌓인화면에서눌러도_루트에서바로열린다() throws {
        // Given: 토스트가 떠 있는 사이 이룬 싶 탭으로 옮겨 상세를 열었다
        let (sut, _) = try finishWish()
        router.select(.finished)
        router.finishedPath = [.wishDetail(id: "other", isFinished: true)]

        // When
        sut.send(.openEndingCredits(wishId: "wish-1"))

        // Then
        XCTAssertEqual(router.endingCredits?.wish.id, "wish-1")
        XCTAssertEqual(router.selectedTab, .finished)
        XCTAssertEqual(router.finishedPath.count, 1)
    }

    func test_GH212_TC9_다른시트가닫히기전에완료를취소했으면_열지않는다() throws {
        // Given
        let (sut, _) = try finishWish()
        router.modalDidAppear()
        sut.send(.openEndingCredits(wishId: "wish-1"))
        repository.fetchWishResult = [wish]

        // When
        router.modalDidDisappear()

        // Then
        XCTAssertNil(router.endingCredits)
        XCTAssertNil(router.waitingEndingCreditsWishId)
    }

    func test_GH212_TC9_그사이완료를취소했으면_열지않는다() throws {
        // Given
        let (sut, _) = try finishWish()
        repository.fetchWishResult = [wish]

        // When
        sut.send(.openEndingCredits(wishId: "wish-1"))

        // Then
        XCTAssertNil(router.endingCredits)
        XCTAssertTrue(events(objectId: "open_ending_credits").isEmpty)
    }
}
