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

    func test_GH166_TC10_10개를채우면_카드가다적었어요상태이고_완료화면을저절로띄우지않는다() {
        // Given
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(10)
        let sut = makeViewModel()

        // When
        sut.send(.onAppear)
        let card = sut.state.newYearChallengeCard

        // Then: 켤 때부터 다 채운 상태면 완료 화면을 저절로 띄우지 않는다 (공유하기로 연다, GH-178 TC-24)
        XCTAssertEqual(card?.isCompleted, true)
        XCTAssertEqual(card?.displayCount, 10)
        XCTAssertNil(sut.state.newYearChallengeComplete)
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

/// 홈 챌린지 카드 "오늘 하루 보지 않기" (GH-178 R-8, 검수 피드백 2026-12-01)
final class HomeNewYearChallengeHideTodayFeatureTests: HomeFeatureTestCase {
    private var now = NewYearChallengeFixture.date(2026, 12, 28, hour: 23)

    override func setUp() {
        super.setUp()
        preference = Preference(name: "test.home.newYearChallenge.hideToday")
    }

    private func makeViewModel() -> HomeViewModel {
        makeSut(
            preference: preference,
            now: { [unowned self] in now },
            calendar: NewYearChallengeFixture.calendar,
            remoteConfigRepository: StubRemoteConfigRepository(period: nil, newYearChallenge: NewYearChallengeFixture.challenge)
        )
    }

    // MARK: GH-178 TC13

    func test_GH178_TC13_오늘하루보지않기를누르면_그날은카드가없고_다시켜도그날은없다() {
        // Given: 12/28 23시, 카드가 보인다
        let sut = makeViewModel()
        sut.send(.onAppear)
        XCTAssertNotNil(sut.state.newYearChallengeCard)

        // When: 숨기고, 같은 날 자정 직전에 다시 켠다
        sut.send(.closeNewYearChallengeCard)
        now = NewYearChallengeFixture.date(2026, 12, 28, hour: 23).addingTimeInterval(59 * 60)
        let reopened = makeViewModel()
        reopened.send(.onAppear)
        sut.send(.calendarDayChanged)

        // Then: 기기 시간대 날짜로 저장된다
        XCTAssertNil(sut.state.newYearChallengeCard)
        XCTAssertNil(reopened.state.newYearChallengeCard)
        XCTAssertEqual(preference.hiddenNewYearChallengeDays, ["newyear2027": "2026-12-28"])
    }

    // MARK: GH-178 TC14

    func test_GH178_TC14_다음날홈에들어오면_기간안이면_카드가다시보인다() {
        // Given: 12/28에 숨겼다
        let sut = makeViewModel()
        sut.send(.onAppear)
        sut.send(.closeNewYearChallengeCard)

        // When: 다음 날 0시 1분에 다시 켠다
        now = NewYearChallengeFixture.date(2026, 12, 29, hour: 0).addingTimeInterval(60)
        let reopened = makeViewModel()
        reopened.send(.onAppear)

        // Then
        XCTAssertNotNil(reopened.state.newYearChallengeCard)
    }

    // MARK: GH-178 TC15

    func test_GH178_TC15_기간마지막날숨기면_다음날은기간밖이라_카드가없다() {
        // Given: 기간 마지막 날(1/15)에 숨겼다
        now = NewYearChallengeFixture.date(2027, 1, 15)
        let sut = makeViewModel()
        sut.send(.onAppear)
        XCTAssertNotNil(sut.state.newYearChallengeCard)
        sut.send(.closeNewYearChallengeCard)

        // When: 다음 날(기간 밖) 다시 켠다
        now = NewYearChallengeFixture.date(2027, 1, 16)
        let reopened = makeViewModel()
        reopened.send(.onAppear)

        // Then
        XCTAssertNil(reopened.state.newYearChallengeCard)
    }

    func test_GH178_TC15_기간밖이면_숨긴기록이없어도_카드가없다() {
        for date in [NewYearChallengeFixture.date(2026, 12, 25), NewYearChallengeFixture.date(2027, 1, 16)] {
            // Given
            now = date
            let sut = makeViewModel()

            // When
            sut.send(.onAppear)

            // Then
            XCTAssertNil(sut.state.newYearChallengeCard, "\(date)")
        }
    }

    // MARK: GH-178 TC16

    func test_GH178_TC16_완료카드도_그날만숨기고_다음날다시보인다() {
        // Given: 10개를 채워 완료 카드
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(10)
        let sut = makeViewModel()
        sut.send(.onAppear)
        XCTAssertEqual(sut.state.newYearChallengeCard?.isCompleted, true)

        // When
        sut.send(.closeNewYearChallengeCard)
        let sameDay = makeViewModel()
        sameDay.send(.onAppear)
        now = NewYearChallengeFixture.date(2026, 12, 29)
        let nextDay = makeViewModel()
        nextDay.send(.onAppear)

        // Then
        XCTAssertNil(sut.state.newYearChallengeCard)
        XCTAssertNil(sameDay.state.newYearChallengeCard)
        XCTAssertEqual(nextDay.state.newYearChallengeCard?.isCompleted, true)
    }

    // MARK: GH-178 TC17

    func test_GH178_TC17_예전에X로닫은기록은_읽지않아_카드가보인다() {
        // Given: GH-166 때 X로 닫은 기록
        UserDefaults(suiteName: "test.home.newYearChallenge.hideToday")?.set(["newyear2027"], forKey: "closedNewYearChallengeIds")
        let sut = makeViewModel()

        // When
        sut.send(.onAppear)

        // Then
        XCTAssertNotNil(sut.state.newYearChallengeCard)
    }

    func test_GH178_TC17_다른챌린지id를숨긴기록은_이번챌린지에_영향이없다() {
        // Given
        preference.hiddenNewYearChallengeDays = ["newyear2026": "2026-12-28"]
        let sut = makeViewModel()

        // When
        sut.send(.onAppear)

        // Then
        XCTAssertNotNil(sut.state.newYearChallengeCard)
    }

    // MARK: GH-178 TC18

    func test_GH178_TC18_앱이켜진채자정을넘기면_다시계산해카드가다시보인다() {
        // Given: 숨긴 채 홈이 떠 있다
        let sut = makeViewModel()
        sut.send(.onAppear)
        sut.send(.closeNewYearChallengeCard)

        // When: 자정을 넘겨 날짜 변경 알림을 받는다
        now = NewYearChallengeFixture.date(2026, 12, 29, hour: 0).addingTimeInterval(60)
        sut.send(.calendarDayChanged)

        // Then
        XCTAssertNotNil(sut.state.newYearChallengeCard)
    }

    // MARK: GH-178 TC19

    func test_GH178_TC19_오늘하루보지않기를누르면_기존닫기클릭로그를1건보낸다() {
        // Given
        let sut = makeViewModel()
        sut.send(.onAppear)

        // When
        sut.send(.closeNewYearChallengeCard)

        // Then
        let clicks = logManager.sentEvents.filter {
            $0.name == .click && $0.parameters["object_id"] as? String == "close_newyear_challenge_card"
        }
        XCTAssertEqual(clicks.count, 1)
        XCTAssertEqual(clicks.first?.screen, .home)
        XCTAssertEqual(clicks.first?.parameters["object_type"] as? String, "button")
    }
}

// MARK: GH-178 R-10 완료 뒤에도 고치기 (검수 피드백 2)
extension HomeNewYearChallengeFeatureTests {
    // MARK: GH-178 TC23

    func test_GH178_TC23_완료카드본문을누르면_챌린지화면을쌓고_type_challenge클릭() {
        // Given
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(10)
        let sut = makeViewModel()
        sut.send(.onAppear)

        // When
        sut.send(.tapNewYearChallengeCard)

        // Then
        XCTAssertEqual(router.wishPath, [.newYearChallenge])
        XCTAssertNil(sut.state.newYearChallengeComplete)
        let clicks = logManager.sentEvents.filter { $0.name == .click && objectId($0) == "newyear_challenge_card" }
        XCTAssertEqual(clicks.count, 1)
        XCTAssertEqual(clicks.first?.parameters["type"] as? String, "challenge")
    }

    // MARK: GH-178 TC24

    func test_GH178_TC24_완료카드공유하기를누르면_완료화면을열고_type_share클릭() {
        // Given
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(10)
        let sut = makeViewModel()
        sut.send(.onAppear)

        // When
        sut.send(.tapNewYearChallengeShare)

        // Then
        XCTAssertEqual(sut.state.newYearChallengeComplete?.challenge.id, "newyear2027")
        XCTAssertTrue(router.wishPath.isEmpty)
        let clicks = logManager.sentEvents.filter { $0.name == .click && objectId($0) == "newyear_challenge_card" }
        XCTAssertEqual(clicks.count, 1)
        XCTAssertEqual(clicks.first?.parameters["type"] as? String, "share")
    }

    func test_GH178_TC24_진행중카드에는_공유하기가동작하지않는다() {
        // Given
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(9)
        let sut = makeViewModel()
        sut.send(.onAppear)

        // When
        sut.send(.tapNewYearChallengeShare)

        // Then
        XCTAssertNil(sut.state.newYearChallengeComplete)
        XCTAssertTrue(logManager.sentEvents.filter { $0.name == .click }.isEmpty)
    }

    // MARK: GH-178 TC26

    func test_GH178_TC26_홈에서연완료화면의위시고치기는_완료화면을닫고_챌린지화면을쌓는다() {
        // Given
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(10)
        let sut = makeViewModel()
        sut.send(.onAppear)
        sut.send(.tapNewYearChallengeShare)

        // When
        sut.send(.newYearChallengeCompleteEditWishes)

        // Then
        XCTAssertNil(sut.state.newYearChallengeComplete)
        XCTAssertEqual(router.wishPath, [.newYearChallenge])
    }

    // MARK: GH-178 TC27

    func test_GH178_TC27_지워서목표밑이면_진행중카드로돌아가고_다시채워도_완료화면을다시띄우지않는다() {
        // Given: 10개를 채우고 완료 화면을 이미 봤다
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(9)
        let sut = makeViewModel()
        sut.send(.onAppear)
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(10)
        sut.send(.wishesChanged)
        XCTAssertNotNil(sut.state.newYearChallengeComplete)
        _ = NewYearChallengeFixture.challenge.markCompletedIfNeeded(
            progress: NewYearChallengeProgress(wishes: repository.createdWishes, goal: 10),
            store: preference,
            logManager: logManager
        )
        sut.send(.newYearChallengeCompleteDismissed)

        // When: 하나 지운다
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(9)
        sut.send(.wishesChanged)
        let afterDelete = sut.state.newYearChallengeCard

        // When: 다시 채운다
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(10)
        sut.send(.wishesChanged)
        sut.send(.modalsCleared)

        // Then
        XCTAssertEqual(afterDelete?.isCompleted, false)
        XCTAssertEqual(afterDelete?.displayCount, 9)
        XCTAssertEqual(sut.state.newYearChallengeCard?.isCompleted, true)
        XCTAssertNil(sut.state.newYearChallengeComplete)
        XCTAssertEqual(logManager.sentEvents.filter { $0.name == .newyearChallengeComplete }.count, 1)
    }
}
