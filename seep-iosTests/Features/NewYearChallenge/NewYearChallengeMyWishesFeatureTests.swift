import XCTest

@testable import seep_ios

/// 새해 챌린지 화면 "내가 담은 위시" (GH-178, #166 검수 피드백)
final class NewYearChallengeMyWishesFeatureTests: ViewModelTestCase {
    private var repository: MockWishRepository!
    private var homeViewType: ViewType = .list

    override func setUp() {
        super.setUp()
        repository = MockWishRepository()
        homeViewType = .list
    }

    override func tearDown() {
        repository = nil
        super.tearDown()
    }

    private func makeSut(challenge: NewYearChallenge? = NewYearChallengeFixture.challenge) -> NewYearChallengeViewModel {
        NewYearChallengeViewModel(dependency: .init(
            wishRepository: repository,
            remoteConfigRepository: StubRemoteConfigRepository(period: nil, newYearChallenge: challenge),
            store: StubNewYearChallengeStore(),
            logManager: logManager,
            notificationManager: MockNotificationManager(),
            now: { NewYearChallengeFixture.inPeriod },
            calendar: NewYearChallengeFixture.calendar,
            viewType: { [unowned self] in self.homeViewType }
        ))
    }

    // MARK: GH-178 TC1

    func test_GH178_TC1_기간안에담은위시만_최근담은순으로보이고_개수가진행도와같다() {
        // Given
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(3) + [
            NewYearChallengeFixture.wish("before", createdAt: NewYearChallengeFixture.date(2026, 12, 1))
        ]
        let sut = makeSut()

        // When
        sut.send(.onAppear)

        // Then
        XCTAssertEqual(sut.state.myWishes.map(\.id), ["in-2", "in-1", "in-0"])
        XCTAssertEqual(sut.state.myWishes.count, sut.state.displayCount)
    }

    // MARK: GH-178 TC2

    func test_GH178_TC2_예시를담으면_내위시맨앞에바로나타나고_진행도가오른다() throws {
        // Given
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(2)
        let sut = makeSut()
        sut.send(.onAppear)
        sut.send(.selectCategory(.wantToGet))
        let row = try XCTUnwrap(sut.state.rows.first)

        // When
        sut.send(.tapAddTemplate(id: row.id))

        // Then
        let first = try XCTUnwrap(sut.state.myWishes.first)
        XCTAssertEqual(first.title, row.template.title)
        XCTAssertEqual(first.emoji, row.template.emoji)
        XCTAssertEqual(first.category, .wantToGet)
        XCTAssertEqual(sut.state.myWishes.count, 3)
        XCTAssertEqual(sut.state.displayCount, 3)
    }

    // MARK: GH-178 TC3

    func test_GH178_TC3_내위시를누르면_이룸여부와함께상세로간다() {
        // Given
        let created = NewYearChallengeFixture.date(2026, 12, 27)
        repository.createdWishes = [
            NewYearChallengeFixture.wish("open", createdAt: created),
            NewYearChallengeFixture.wish("done", createdAt: created.addingTimeInterval(60), isSuccess: true)
        ]
        let sut = makeSut()
        sut.send(.onAppear)

        // When / Then
        sut.send(.tapMyWish(id: "done"))
        XCTAssertEqual(sut.route, .wishDetail(id: "done", isFinished: true, category: .wantToDo))
        XCTAssertEqual(sut.state.myWishes.first?.isFinished, true)

        sut.send(.routeHandled)
        sut.send(.tapMyWish(id: "open"))
        XCTAssertEqual(sut.route, .wishDetail(id: "open", isFinished: false, category: .wantToDo))
    }

    // MARK: GH-178 TC4

    func test_GH178_TC4_기간안에담은위시가없으면_내위시가비어있다() {
        // Given
        repository.createdWishes = [NewYearChallengeFixture.wish("before", createdAt: NewYearChallengeFixture.date(2026, 12, 1))]
        let sut = makeSut()

        // When
        sut.send(.onAppear)

        // Then
        XCTAssertTrue(sut.state.myWishes.isEmpty)
        XCTAssertNotNil(sut.state.challenge)
    }

    func test_GH178_TC4_챌린지기간이아니면_내위시가비어있고_눌러도아무일없다() {
        // Given
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(2)
        let sut = makeSut(challenge: nil)

        // When
        sut.send(.onAppear)
        sut.send(.tapMyWish(id: "in-0"))

        // Then
        XCTAssertTrue(sut.state.myWishes.isEmpty)
        XCTAssertNil(sut.route)
        XCTAssertTrue(logManager.sentEvents.isEmpty)
    }

    // MARK: GH-178 TC5

    func test_GH178_TC5_목표보다많이담으면_내위시는전부보이고_진행도는목표에서멈춘다() {
        // Given
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(12)
        let sut = makeSut()

        // When
        sut.send(.onAppear)

        // Then
        XCTAssertEqual(sut.state.myWishes.count, 12)
        XCTAssertEqual(sut.state.displayCount, 10)
    }

    // MARK: GH-178 TC6

    func test_GH178_TC6_홈이그리드면_내위시도그리드_목록으로바꾸고돌아오면목록() {
        // Given
        homeViewType = .grid
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(2)
        let sut = makeSut()

        // When
        sut.send(.onAppear)

        // Then
        XCTAssertEqual(sut.state.viewType, .grid)
        XCTAssertEqual(sut.state.myWishes.count, 2)

        // When: 홈에서 목록으로 바꾸고 돌아온다
        homeViewType = .list
        sut.send(.onDisappear)
        sut.send(.onAppear)

        // Then
        XCTAssertEqual(sut.state.viewType, .list)
        XCTAssertEqual(sut.state.myWishes.count, 2)
    }

    // MARK: GH-178 TC7

    func test_GH178_TC7_내위시를누르면_challenge_my_wish클릭로그가카테고리와함께1건() {
        // Given
        repository.createdWishes = [
            NewYearChallengeFixture.wish("go", category: .wantToGo, createdAt: NewYearChallengeFixture.date(2026, 12, 27))
        ]
        let sut = makeSut()
        sut.send(.onAppear)

        // When
        sut.send(.tapMyWish(id: "go"))

        // Then
        let events = logManager.sentEvents.filter {
            $0.parameters[ParameterName.objectId.rawValue] as? String == "challenge_my_wish"
        }
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.name, .click)
        XCTAssertEqual(events.first?.screen, .newyearChallenge)
        XCTAssertEqual(events.first?.parameters["object_type"] as? String, "button")
        XCTAssertEqual(events.first?.parameters["category"] as? String, "category_want_to_go")
    }

    // MARK: GH-178 TC8

    func test_GH178_TC8_내위시문구2개가_5개언어로있다() throws {
        // Given
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("seep-ios/Resources/Localization.xcstrings")
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try XCTUnwrap(json["strings"] as? [String: [String: Any]])

        // Then
        for key in ["challenge.newyear.my_wishes_title", "challenge.newyear.my_wishes_empty"] {
            let localizations = strings[key]?["localizations"] as? [String: [String: Any]] ?? [:]
            for language in ["ko", "en", "ja", "zh-Hans", "zh-Hant"] {
                let value = (localizations[language]?["stringUnit"] as? [String: Any])?["value"] as? String
                XCTAssertFalse(value?.isEmpty ?? true, "\(language) \(key)")
            }
        }
    }
}

extension NewYearChallengeMyWishesFeatureTests {
    // MARK: GH-178 TC20

    func test_GH178_TC20_오늘하루보지않기문구가_5개언어로있고_예전닫기문구는없다() throws {
        // Given
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("seep-ios/Resources/Localization.xcstrings")
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try XCTUnwrap(json["strings"] as? [String: [String: Any]])

        // Then
        let localizations = strings["challenge.newyear.card.hide_today"]?["localizations"] as? [String: [String: Any]] ?? [:]
        for language in ["ko", "en", "ja", "zh-Hans", "zh-Hant"] {
            let value = (localizations[language]?["stringUnit"] as? [String: Any])?["value"] as? String
            XCTAssertFalse(value?.isEmpty ?? true, language)
        }
        XCTAssertEqual((localizations["ko"]?["stringUnit"] as? [String: Any])?["value"] as? String, "오늘 하루 보지 않기")
        XCTAssertNil(strings["challenge.newyear.card.close"])
    }
}

/// 챌린지에서 연 내 위시 상세 — 아이폰 탭 스택·아이패드 상세 열 (GH-178 TC-11)
final class NewYearChallengeMyWishRoutingTests: ViewModelTestCase {
    private var router: AppRouter!

    override func setUp() {
        super.setUp()
        router = AppRouter(dependency: .init(
            wishRepository: MockWishRepository(),
            deepLinkStore: Preference(name: "test.gh178.routing"),
            activeNewYearChallenge: { NewYearChallengeFixture.challenge }
        ))
    }

    override func tearDown() {
        router = nil
        super.tearDown()
    }

    // MARK: GH-178 TC11

    func test_GH178_TC11_아이폰에서는_챌린지위에상세가쌓인다() {
        // Given
        router.push(.newYearChallenge)

        // When
        router.openWishFromNewYearChallenge(id: "w1", isFinished: false, category: .wantToGo)

        // Then
        XCTAssertEqual(router.wishPath, [.newYearChallenge, .wishDetail(id: "w1", isFinished: false)])
    }

    func test_GH178_TC11_아이패드에서는_그위시의카테고리항목을고르고_상세열에연다() {
        // Given: 하고 싶어요 목록 옆 상세 열에 챌린지
        router.setRegularLayout(true)
        router.selectPadSection(.category(.wantToDo))
        router.push(.newYearChallenge)

        // When: 가고 싶어요 위시를 연다
        router.openWishFromNewYearChallenge(id: "w1", isFinished: false, category: .wantToGo)

        // Then
        XCTAssertEqual(router.padSection, .category(.wantToGo))
        XCTAssertEqual(router.homeCategory, .wantToGo)
        XCTAssertEqual(router.padSelection, PadWishSelection(id: "w1", isFinished: false))
        XCTAssertFalse(router.padShowsNewYearChallenge)
    }

    func test_GH178_TC11_아이패드에서이룬위시는_이룬싶항목을고르고_상세열에연다() {
        // Given
        router.setRegularLayout(true)
        router.push(.newYearChallenge)

        // When
        router.openWishFromNewYearChallenge(id: "done", isFinished: true, category: .wantToDo)

        // Then
        XCTAssertEqual(router.padSection, .finished)
        XCTAssertEqual(router.padSelection, PadWishSelection(id: "done", isFinished: true))
    }
}
