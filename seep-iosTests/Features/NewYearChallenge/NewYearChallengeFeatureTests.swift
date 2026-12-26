import XCTest

@testable import seep_ios

/// 새해 챌린지 화면 · 완료·공유 화면 (GH-166 R-6 ~ R-12, 트래킹 이벤트)
final class NewYearChallengeFeatureTests: ViewModelTestCase {
    private var repository: MockWishRepository!
    private var store: StubNewYearChallengeStore!
    private var now = NewYearChallengeFixture.inPeriod
    private var homeViewType: ViewType = .list

    override func setUp() {
        super.setUp()
        repository = MockWishRepository()
        store = StubNewYearChallengeStore()
        now = NewYearChallengeFixture.inPeriod
        homeViewType = .list
    }

    override func tearDown() {
        repository = nil
        store = nil
        super.tearDown()
    }

    private func makeSut(challenge: NewYearChallenge? = NewYearChallengeFixture.challenge) -> NewYearChallengeViewModel {
        NewYearChallengeViewModel(dependency: .init(
            wishRepository: repository,
            remoteConfigRepository: StubRemoteConfigRepository(period: nil, newYearChallenge: challenge),
            store: store,
            logManager: logManager,
            notificationManager: MockNotificationManager(),
            now: { [unowned self] in self.now },
            calendar: NewYearChallengeFixture.calendar,
            viewType: { [unowned self] in self.homeViewType }
        ))
    }

    private func makeCompleteSut() -> NewYearChallengeCompleteViewModel {
        NewYearChallengeCompleteViewModel(
            config: .init(challenge: NewYearChallengeFixture.challenge),
            dependency: .init(wishRepository: repository, store: store, logManager: logManager, calendar: NewYearChallengeFixture.calendar)
        )
    }

    private func objectId(_ event: any LogEventType) -> String? {
        event.parameters[ParameterName.objectId.rawValue] as? String
    }

    // MARK: GH-166 TC6

    func test_GH166_TC6_예시담기를누르면_그카테고리에제목·이모지위시가생기고_진행도가오르고_담았어요_토스트() throws {
        // Given
        let sut = makeSut()
        sut.send(.onAppear)
        sut.send(.selectCategory(.wantToGo))
        let row = try XCTUnwrap(sut.state.rows.first)
        XCTAssertEqual(sut.state.displayCount, 0)

        // When
        sut.send(.tapAddTemplate(id: row.id))

        // Then
        let added = try XCTUnwrap(repository.addedWishes.last)
        XCTAssertEqual(added.category, .wantToGo)
        XCTAssertEqual(added.title, row.template.title)
        XCTAssertEqual(added.emoji, row.template.emoji)
        XCTAssertNil(added.endDate)
        XCTAssertEqual(added.createdAt, now)
        XCTAssertEqual(sut.state.displayCount, 1)
        XCTAssertEqual(sut.state.rows.first(where: { $0.id == row.id })?.isAdded, true)
        XCTAssertEqual(sut.route, .templateAdded(toast: Strings.Challenge.Newyear.Toast.added))
    }

    // MARK: GH-166 TC7

    func test_GH166_TC7_이미담은예시는_다시열어도담았어요이고_다시담을수없다() throws {
        // Given: 기간 안에 같은 카테고리·같은 제목 위시가 있다. 다른 카테고리의 같은 제목·기간 전 위시는 담은 것이 아니다
        let doTemplates = NewYearChallengeTemplate.all(category: .wantToDo)
        repository.createdWishes = [
            NewYearChallengeFixture.wish("a", category: .wantToDo, title: doTemplates[0].title, createdAt: NewYearChallengeFixture.date(2026, 12, 26)),
            NewYearChallengeFixture.wish("b", category: .wantToGo, title: doTemplates[1].title, createdAt: NewYearChallengeFixture.date(2026, 12, 26)),
            NewYearChallengeFixture.wish("c", category: .wantToDo, title: doTemplates[2].title, createdAt: NewYearChallengeFixture.date(2026, 12, 1))
        ]
        let sut = makeSut()

        // When
        sut.send(.onAppear)
        sut.send(.tapAddTemplate(id: doTemplates[0].id))

        // Then
        XCTAssertEqual(sut.state.rows.map(\.isAdded), [true, false, false, false, false])
        XCTAssertTrue(repository.addedWishes.isEmpty)
        XCTAssertNil(sut.route)
    }

    // MARK: GH-166 TC8

    func test_GH166_TC8_다른예시를누르면_다음5개가보이고_8개를넘으면처음으로돈다() {
        // Given
        let sut = makeSut()
        sut.send(.onAppear)
        let ids = NewYearChallengeTemplate.all(category: .wantToDo).map(\.id)
        XCTAssertEqual(sut.state.rows.map(\.id), Array(ids[0..<5]))

        // When
        sut.send(.tapMoreTemplates)
        let second = sut.state.rows.map(\.id)
        sut.send(.tapMoreTemplates)
        let third = sut.state.rows.map(\.id)

        // Then
        XCTAssertEqual(second, [ids[5], ids[6], ids[7], ids[0], ids[1]])
        XCTAssertEqual(third, [ids[2], ids[3], ids[4], ids[5], ids[6]])
    }

    func test_GH166_TC8_카테고리마다_예시8개이고_같은카테고리만보인다() {
        for category in [seep_ios.Category.wantToDo, .wantToGet, .wantToGo] {
            // Given
            let sut = makeSut()
            sut.send(.onAppear)

            // When
            sut.send(.selectCategory(category))

            // Then
            XCTAssertEqual(NewYearChallengeTemplate.all(category: category).count, 8)
            XCTAssertEqual(sut.state.rows.count, 5)
            XCTAssertTrue(sut.state.rows.allSatisfy { $0.template.category == category })
            XCTAssertTrue(sut.state.rows.allSatisfy { !$0.template.title.isEmpty && !$0.template.emoji.isEmpty })
        }
    }

    // MARK: GH-166 TC9

    func test_GH166_TC9_직접적기는_지금카테고리로작성화면을열고_저장뒤다시읽으면진행도가오른다() {
        // Given
        let sut = makeSut()
        sut.send(.onAppear)
        sut.send(.selectCategory(.wantToGet))

        // When
        sut.send(.tapWrite)
        let route = sut.route
        sut.send(.routeHandled)
        repository.createdWishes.append(NewYearChallengeFixture.wish("written", category: .wantToGet, createdAt: now))
        sut.send(.reload)

        // Then
        XCTAssertEqual(route, .write(.wantToGet))
        XCTAssertEqual(sut.state.displayCount, 1)
    }

    func test_GH166_TC9_챌린지에서연작성화면은_저장해도챌린지화면에남는다() {
        // Given
        let router = AppRouter(dependency: .init(
            wishRepository: MockWishRepository(),
            deepLinkStore: Preference(name: "test.gh166.write.router"),
            activeNewYearChallenge: { NewYearChallengeFixture.challenge }
        ))
        router.push(.newYearChallenge)
        let token = router.wishesChangedToken

        // When
        router.openWriteKeepingCurrentScreen(category: .wantToGet)
        let opened = router.writeCategory
        router.writeDidFinish(savedWish: Wish(category: .wantToGet, title: "새 위시"))

        // Then
        XCTAssertEqual(opened, .wantToGet)
        XCTAssertNil(router.writeCategory)
        XCTAssertEqual(router.wishPath, [.newYearChallenge])
        XCTAssertEqual(router.wishesChangedToken, token + 1)
    }

    func test_GH166_TC9_다른곳에서연작성화면은_지금처럼홈으로돌아간다() {
        // Given
        let router = AppRouter(dependency: .init(
            wishRepository: MockWishRepository(),
            deepLinkStore: Preference(name: "test.gh166.write.router.normal")
        ))
        router.push(.newYearChallenge)
        router.openWriteKeepingCurrentScreen(category: .wantToDo)
        router.writeDidFinish(savedWish: nil)

        // When
        router.writeCategory = .wantToGo
        router.writeDidFinish(savedWish: Wish(category: .wantToGo, title: "새 위시"))

        // Then
        XCTAssertTrue(router.wishPath.isEmpty)
        XCTAssertEqual(router.homeCategory, .wantToGo)
    }

    // MARK: GH-166 TC10

    func test_GH166_TC10_진행도9에서하나더담으면_완료화면이한번뜨고_이후더담아도다시뜨지않는다() throws {
        // Given
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(9)
        let sut = makeSut()
        sut.send(.onAppear)
        XCTAssertNil(sut.state.completePresentation)

        // When: 10번째를 담으면 완료 화면을 띄우고, 화면이 보이면 기록한다
        sut.send(.tapAddTemplate(id: try XCTUnwrap(sut.state.rows.first?.id)))
        let presented = sut.state.completePresentation
        makeCompleteSut().send(.onAppear)
        sut.send(.completeDismissed)
        sut.send(.tapAddTemplate(id: try XCTUnwrap(sut.state.rows.first(where: { !$0.isAdded })?.id)))
        let reopened = makeSut()
        reopened.send(.onAppear)

        // Then
        XCTAssertEqual(presented?.challenge.id, "newyear2027")
        XCTAssertNil(sut.state.completePresentation)
        XCTAssertNil(reopened.state.completePresentation)
        XCTAssertEqual(sut.state.displayCount, 10)
        XCTAssertEqual(store.completedNewYearChallengeIds, ["newyear2027"])
    }

    func test_GH166_TC10_띄우기만하고보이지않은완료화면은_기록하지않고_다음에다시띄운다() {
        // Given: 10개, 화면을 열어 완료 화면을 띄우려 했지만 보이기 전에 닫혔다
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(10)
        let sut = makeSut()
        sut.send(.onAppear)
        XCTAssertNotNil(sut.state.completePresentation)

        // When
        sut.send(.completeDismissed)
        sut.send(.reload)

        // Then
        XCTAssertTrue(store.completedNewYearChallengeIds.isEmpty)
        XCTAssertNotNil(sut.state.completePresentation)
        XCTAssertTrue(logManager.sentEvents.filter { $0.name == .newyearChallengeComplete }.isEmpty)
    }

    func test_GH166_TC10_작성화면이닫히는중이거나_화면이가려져있으면_완료화면을미뤘다가_다닫히면띄운다() {
        // Given: 9개, 직접 적기 작성 화면이 떠 있다
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(9)
        let sut = makeSut()
        sut.send(.onAppear)
        sut.send(.modalsChanged(isClear: false))

        // When: 10번째를 저장하고 작성 화면이 닫히는 중에 다시 읽는다
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(10)
        sut.send(.reload)
        let whileClosing = sut.state.completePresentation
        sut.send(.modalsChanged(isClear: true))

        // Then
        XCTAssertNil(whileClosing)
        XCTAssertNotNil(sut.state.completePresentation)

        // Given / When: 다른 탭으로 가 가려진 동안 동기화로 다시 읽는다
        let hidden = makeSut()
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(9)
        hidden.send(.onAppear)
        hidden.send(.onDisappear)
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(10)
        hidden.send(.reload)

        // Then
        XCTAssertNil(hidden.state.completePresentation)
    }

    // MARK: GH-166 TC11

    func test_GH166_TC11_기간안에담은싶12개면_공유카드에먼저담은10개가들어간다() {
        // Given
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(12).reversed()
        let sut = NewYearChallengeCompleteViewModel(
            config: .init(challenge: NewYearChallengeFixture.challenge),
            dependency: .init(wishRepository: repository, store: store, logManager: logManager, calendar: NewYearChallengeFixture.calendar)
        )

        // When
        sut.send(.onAppear)

        // Then
        XCTAssertEqual(sut.state.year, 2027)
        XCTAssertEqual(sut.state.goal, 10)
        XCTAssertEqual(sut.state.wishes.map(\.id), (0..<10).map { "in-\($0)" })
        XCTAssertEqual(sut.state.wishes.first?.emoji, "✨")
    }

    func test_GH166_TC11_다음에할게요는_완료화면을닫는다() {
        // Given
        let sut = NewYearChallengeCompleteViewModel(
            config: .init(challenge: NewYearChallengeFixture.challenge),
            dependency: .init(wishRepository: repository, store: store, logManager: logManager, calendar: NewYearChallengeFixture.calendar)
        )

        // When
        sut.send(.tapClose)

        // Then
        XCTAssertEqual(sut.route, .dismiss)
        XCTAssertTrue(logManager.sentEvents.isEmpty)
    }

    // MARK: GH-166 R-15 (화면이 떠 있는 동안 기간이 끝남)

    func test_GH166_TC14_기간밖이면_챌린지화면은비어있고_담기·직접적기가동작하지않는다() {
        // Given
        now = NewYearChallengeFixture.date(2027, 1, 16)
        let sut = makeSut()

        // When
        sut.send(.onAppear)
        sut.send(.tapWrite)
        sut.send(.tapAddTemplate(id: "do_1"))

        // Then
        XCTAssertNil(sut.state.challenge)
        XCTAssertTrue(sut.state.rows.isEmpty)
        XCTAssertNil(sut.route)
        XCTAssertTrue(repository.addedWishes.isEmpty)
    }

    // MARK: GH-166 TC23

    func test_GH166_TC23_예시담기는_카테고리와함께클릭1건_직접적기는클릭1건() throws {
        // Given
        let sut = makeSut()
        sut.send(.onAppear)
        sut.send(.selectCategory(.wantToGet))

        // When
        sut.send(.tapAddTemplate(id: try XCTUnwrap(sut.state.rows.first?.id)))
        sut.send(.tapWrite)

        // Then
        let add = logManager.sentEvents.filter { objectId($0) == "add_challenge_template" }
        let write = logManager.sentEvents.filter { objectId($0) == "write_challenge_wish" }
        XCTAssertEqual(add.count, 1)
        XCTAssertEqual(add.first?.screen, .newyearChallenge)
        XCTAssertEqual(add.first?.name, .click)
        XCTAssertEqual(add.first?.parameters["object_type"] as? String, "button")
        XCTAssertEqual(add.first?.parameters["category"] as? String, "category_want_to_get")
        XCTAssertEqual(write.count, 1)
        XCTAssertEqual(write.first?.screen, .newyearChallenge)
    }

    // MARK: GH-166 TC24

    func test_GH166_TC24_10개도달은_완료이벤트1건_공유하기는클릭1건() throws {
        // Given
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(9)
        let sut = makeSut()
        sut.send(.onAppear)

        // When: 완료 화면이 보이고(두 번 열어도) 공유하기
        sut.send(.tapAddTemplate(id: try XCTUnwrap(sut.state.rows.first?.id)))
        let complete = makeCompleteSut()
        complete.send(.onAppear)
        makeCompleteSut().send(.onAppear)
        complete.send(.didTapShare)

        // Then
        let completeEvents = logManager.sentEvents.filter { $0.name == .newyearChallengeComplete }
        XCTAssertEqual(completeEvents.count, 1)
        XCTAssertEqual(completeEvents.first?.screen, .newyearChallenge)
        let share = logManager.sentEvents.filter { objectId($0) == "share_newyear_challenge" }
        XCTAssertEqual(share.count, 1)
        XCTAssertEqual(share.first?.screen, .newyearChallengeComplete)
        XCTAssertEqual(share.first?.name, .click)
        XCTAssertEqual(share.first?.parameters["object_type"] as? String, "button")
    }

    // MARK: GH-166 TC28 (검수 피드백)

    func test_GH166_TC28_홈이그리드면_챌린지예시도그리드_목록이면목록() {
        homeViewType = .grid
        let sut = makeSut()

        sut.send(.onAppear)

        XCTAssertEqual(sut.state.viewType, .grid)
        XCTAssertEqual(sut.state.rows.count, NewYearChallengeTemplate.pageSize)

        homeViewType = .list
        let listSut = makeSut()
        listSut.send(.onAppear)

        XCTAssertEqual(listSut.state.viewType, .list)
    }

    func test_GH166_TC28_홈에서보기방식을바꾸고돌아오면_챌린지화면도바뀐방식을따른다() {
        let sut = makeSut()
        sut.send(.onAppear)
        XCTAssertEqual(sut.state.viewType, .list)

        homeViewType = .grid
        sut.send(.onDisappear)
        sut.send(.onAppear)

        XCTAssertEqual(sut.state.viewType, .grid)
    }
}
