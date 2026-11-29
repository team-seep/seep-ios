import XCTest

@testable import seep_ios

/// 홈 새해 챌린지 카드 (GH-166 R-2 ~ R-5, 트래킹 이벤트)
final class HomeNewYearChallengeFeatureTests: HomeFeatureTestCase {
    override func setUp() {
        super.setUp()
        preference = Preference(name: "test.home.newYearChallenge")
    }

    private func makeViewModel(
        now: Date = NewYearChallengeFixture.inPeriod,
        challenge: NewYearChallenge? = NewYearChallengeFixture.challenge,
        preference: Preference? = nil
    ) -> HomeViewModel {
        makeSut(
            preference: preference,
            now: { now },
            calendar: NewYearChallengeFixture.calendar,
            remoteConfigRepository: StubRemoteConfigRepository(period: nil, newYearChallenge: challenge)
        )
    }

    // MARK: GH-166 TC1

    func test_GH166_TC1_기간안이면_카드가보이고_진행도는전체카테고리합이다() {
        // Given: 기간 안에 하고·갖고·가고 싶어요 하나씩 + 기간 전 하나
        repository.createdWishes = [
            NewYearChallengeFixture.wish("do", category: .wantToDo, createdAt: NewYearChallengeFixture.date(2026, 12, 26)),
            NewYearChallengeFixture.wish("get", category: .wantToGet, createdAt: NewYearChallengeFixture.date(2026, 12, 27)),
            NewYearChallengeFixture.wish("go", category: .wantToGo, createdAt: NewYearChallengeFixture.date(2026, 12, 27)),
            NewYearChallengeFixture.wish("old", createdAt: NewYearChallengeFixture.date(2026, 12, 1))
        ]
        let sut = makeViewModel()

        // When
        sut.send(.onAppear)
        let before = sut.state.newYearChallengeCard
        sut.send(.selectCategory(.wantToGo))

        // Then: 카테고리를 바꿔도 같은 카드
        XCTAssertEqual(before?.displayCount, 3)
        XCTAssertEqual(before?.goal, 10)
        XCTAssertEqual(before?.isCompleted, false)
        XCTAssertEqual(sut.state.newYearChallengeCard, before)
    }

    // MARK: GH-166 TC2

    func test_GH166_TC2_기간전날과다음날에는_카드가없다() {
        for now in [NewYearChallengeFixture.date(2026, 12, 25), NewYearChallengeFixture.date(2027, 1, 16)] {
            // Given
            let sut = makeViewModel(now: now)

            // When
            sut.send(.onAppear)

            // Then
            XCTAssertNil(sut.state.newYearChallengeCard, "\(now)")
        }
    }

    // MARK: GH-166 TC3

    func test_GH166_TC3_RemoteConfig키가없거나꺼져있으면_카드가없다() {
        let disabled = NewYearChallenge.parse(NewYearChallengeFixture.json.replacingOccurrences(of: "true", with: "false"))
        for challenge in [nil, disabled] {
            // Given
            let sut = makeViewModel(challenge: challenge)

            // When
            sut.send(.onAppear)

            // Then
            XCTAssertNil(sut.state.newYearChallengeCard)
        }
    }

    // MARK: GH-166 TC5

    func test_GH166_TC5_X를누르면_카드가사라지고_다시켜도이번챌린지동안보이지않는다() {
        // Given
        let sut = makeViewModel()
        sut.send(.onAppear)
        XCTAssertNotNil(sut.state.newYearChallengeCard)

        // When
        sut.send(.closeNewYearChallengeCard)
        let reopened = makeViewModel()
        reopened.send(.onAppear)

        // Then
        XCTAssertNil(sut.state.newYearChallengeCard)
        XCTAssertNil(reopened.state.newYearChallengeCard)
        XCTAssertEqual(preference.closedNewYearChallengeIds, ["newyear2027"])
    }

    func test_GH166_TC5_다른챌린지id면_닫은기록과상관없이_다시보인다() {
        // Given
        preference.closedNewYearChallengeIds = ["newyear2026"]
        let sut = makeViewModel()

        // When
        sut.send(.onAppear)

        // Then
        XCTAssertNotNil(sut.state.newYearChallengeCard)
    }

    // MARK: GH-166 TC1 · R-4

    func test_GH166_TC1_카드를누르면_챌린지화면을쌓는다() {
        // Given
        let sut = makeViewModel()
        sut.send(.onAppear)

        // When
        sut.send(.tapNewYearChallengeCard)

        // Then
        XCTAssertEqual(router.wishPath, [.newYearChallenge])
        XCTAssertNil(sut.state.newYearChallengeComplete)
    }

    // MARK: GH-166 TC10 (홈 카드)

    func test_GH166_TC10_10개를채우면_카드가다적었어요상태이고_누르면완료화면을연다() {
        // Given
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(10)
        let sut = makeViewModel()

        // When
        sut.send(.onAppear)
        let card = sut.state.newYearChallengeCard
        sut.send(.tapNewYearChallengeCard)

        // Then: 켤 때부터 다 채운 상태면 완료 화면을 저절로 띄우지 않고, 카드를 눌러 연다
        XCTAssertEqual(card?.isCompleted, true)
        XCTAssertEqual(card?.displayCount, 10)
        XCTAssertEqual(sut.state.newYearChallengeComplete?.challenge.id, "newyear2027")
        XCTAssertTrue(router.wishPath.isEmpty)
    }

    func test_GH166_TC10_홈에서적다가처음10개가되면_작성화면이다닫힌뒤완료화면을띄우고_보이면다시안띄운다() {
        // Given: 9개인 홈, 적기 화면이 떠 있다
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(9)
        let sut = makeViewModel()
        sut.send(.onAppear)
        router.writeCategory = .wantToDo

        // When: 10번째를 저장해 다시 읽을 때는 작성 화면이 아직 닫히는 중
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(10)
        sut.send(.wishesChanged)
        let whileClosing = sut.state.newYearChallengeComplete
        router.writeCategory = nil
        sut.send(.modalsCleared)
        let presented = sut.state.newYearChallengeComplete

        // 완료 화면이 보여 기록됐다
        _ = NewYearChallengeFixture.challenge.markCompletedIfNeeded(
            progress: NewYearChallengeProgress(wishes: repository.createdWishes, goal: 10),
            store: preference,
            logManager: logManager
        )
        sut.send(.newYearChallengeCompleteDismissed)
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(11)
        sut.send(.onAppear)

        // Then
        XCTAssertNil(whileClosing)
        XCTAssertEqual(presented?.challenge.id, "newyear2027")
        XCTAssertNil(sut.state.newYearChallengeComplete)
        XCTAssertEqual(logManager.sentEvents.filter { $0.name == .newyearChallengeComplete }.count, 1)
    }

    // MARK: GH-166 TC21

    func test_GH166_TC21_카드가처음보이면_노출1건_누르면_클릭1건() {
        // Given
        let sut = makeViewModel()

        // When
        sut.send(.onAppear)
        sut.send(.selectCategory(.wantToGet))
        sut.send(.tapNewYearChallengeCard)

        // Then
        let impressions = logManager.sentEvents.filter { $0.name == .impression && objectId($0) == "newyear_challenge_card" }
        let clicks = logManager.sentEvents.filter { $0.name == .click && objectId($0) == "newyear_challenge_card" }
        XCTAssertEqual(impressions.count, 1)
        XCTAssertEqual(impressions.first?.screen, .home)
        XCTAssertEqual(impressions.first?.parameters["object_type"] as? String, "card")
        XCTAssertEqual(clicks.count, 1)
        XCTAssertEqual(clicks.first?.parameters["object_type"] as? String, "card")
    }

    func test_GH166_TC21_카드가없으면_노출을보내지않는다() {
        // Given
        let sut = makeViewModel(challenge: nil)

        // When
        sut.send(.onAppear)

        // Then
        XCTAssertTrue(events(objectId: "newyear_challenge_card").isEmpty)
    }

    // MARK: GH-166 TC22

    func test_GH166_TC22_카드X는_클릭1건을보낸다() {
        // Given
        let sut = makeViewModel()
        sut.send(.onAppear)

        // When
        sut.send(.closeNewYearChallengeCard)

        // Then
        let clicks = events(objectId: "close_newyear_challenge_card")
        XCTAssertEqual(clicks.count, 1)
        XCTAssertEqual(clicks.first?.screen, .home)
        XCTAssertEqual(clicks.first?.parameters["object_type"] as? String, "button")
    }
}

extension HomeNewYearChallengeFeatureTests {
    func test_GH166_TC21_챌린지화면이홈위에쌓여있을때_다시읽어도_노출을보내지않는다() {
        // Given: 카드를 눌러 챌린지 화면으로 갔다
        let sut = makeViewModelForStack()
        sut.send(.onAppear)
        sut.send(.tapNewYearChallengeCard)

        // When: 직접 적기 저장으로 홈이 다시 읽는다
        sut.send(.onAppear)

        // Then
        let impressions = logManager.sentEvents.filter { $0.name == .impression && objectId($0) == "newyear_challenge_card" }
        XCTAssertEqual(impressions.count, 1)
    }

    private func makeViewModelForStack() -> HomeViewModel {
        makeSut(
            now: { NewYearChallengeFixture.inPeriod },
            calendar: NewYearChallengeFixture.calendar,
            remoteConfigRepository: StubRemoteConfigRepository(period: nil, newYearChallenge: NewYearChallengeFixture.challenge)
        )
    }
}

extension HomeNewYearChallengeFeatureTests {
    func test_GH166_TC10_홈이가려진동안10개가되면_홈은띄우지도기록하지도않는다() {
        // Given: 9개, 카드를 눌러 챌린지 화면이 홈 위에 있다
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(9)
        let sut = makeViewModelForStack()
        sut.send(.onAppear)
        sut.send(.tapNewYearChallengeCard)

        // When: 챌린지 화면에서 10번째를 저장해 홈이 다시 읽는다
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(10)
        sut.send(.wishesChanged)

        // Then
        XCTAssertNil(sut.state.newYearChallengeComplete)
        XCTAssertTrue(preference.completedNewYearChallengeIds.isEmpty)
        XCTAssertTrue(logManager.sentEvents.filter { $0.name == .newyearChallengeComplete }.isEmpty)
        XCTAssertEqual(sut.state.newYearChallengeCard?.isCompleted, true)
    }

    func test_GH166_TC21_다른곳에서위시가바뀌어다시읽거나_다른탭에있으면_노출을다시보내지않는다() {
        // Given
        let sut = makeViewModelForStack()
        sut.send(.onAppear)

        // When
        sut.send(.wishesChanged)
        router.select(.finished)
        sut.send(.onAppear)

        // Then
        let impressions = logManager.sentEvents.filter { $0.name == .impression && objectId($0) == "newyear_challenge_card" }
        XCTAssertEqual(impressions.count, 1)
    }
}
