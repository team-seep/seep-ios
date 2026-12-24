import XCTest

@testable import seep_ios

/// 10개를 채운 뒤에도 챌린지 화면에서 위시를 고치기 (GH-178 R-10, 검수 피드백 2)
final class NewYearChallengeEditAfterCompleteFeatureTests: ViewModelTestCase {
    private var repository: MockWishRepository!
    private var store: StubNewYearChallengeStore!

    override func setUp() {
        super.setUp()
        repository = MockWishRepository()
        store = StubNewYearChallengeStore()
    }

    override func tearDown() {
        repository = nil
        store = nil
        super.tearDown()
    }

    private func makeSut() -> NewYearChallengeViewModel {
        NewYearChallengeViewModel(dependency: .init(
            wishRepository: repository,
            remoteConfigRepository: StubRemoteConfigRepository(period: nil, newYearChallenge: NewYearChallengeFixture.challenge),
            store: store,
            logManager: logManager,
            notificationManager: MockNotificationManager(),
            now: { NewYearChallengeFixture.inPeriod },
            calendar: NewYearChallengeFixture.calendar,
            viewType: { .list }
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

    // MARK: GH-178 TC25

    func test_GH178_TC25_다채운챌린지화면은_완료상태이고_내위시상세와예시담기가된다() throws {
        // Given: 10개를 채웠고 완료 화면은 이미 봤다
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(10)
        store.completedNewYearChallengeIds = ["newyear2027"]
        let sut = makeSut()

        // When
        sut.send(.onAppear)
        let completed = sut.state
        sut.send(.tapMyWish(id: "in-3"))
        let detailRoute = sut.route
        sut.send(.routeHandled)
        sut.send(.tapAddTemplate(id: try XCTUnwrap(sut.state.rows.first?.id)))

        // Then
        XCTAssertTrue(completed.isCompleted)
        XCTAssertEqual(completed.displayCount, 10)
        XCTAssertNil(completed.completePresentation)
        XCTAssertEqual(detailRoute, .wishDetail(id: "in-3", isFinished: false, category: .wantToDo))
        XCTAssertEqual(sut.state.myWishes.count, 11)
        XCTAssertTrue(sut.state.isCompleted)
        XCTAssertNil(sut.state.completePresentation)
    }

    func test_GH178_TC25_다채운챌린지화면의공유하기는_완료화면을열고_클릭1건() {
        // Given
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(10)
        store.completedNewYearChallengeIds = ["newyear2027"]
        let sut = makeSut()
        sut.send(.onAppear)

        // When
        sut.send(.tapShare)

        // Then
        XCTAssertEqual(sut.state.completePresentation?.challenge.id, "newyear2027")
        let share = logManager.sentEvents.filter { objectId($0) == "share_newyear_challenge" }
        XCTAssertEqual(share.count, 1)
        XCTAssertEqual(share.first?.screen, .newyearChallenge)
        XCTAssertEqual(share.first?.name, .click)
    }

    func test_GH178_TC25_진행중이면_공유하기가동작하지않는다() {
        // Given
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(9)
        let sut = makeSut()
        sut.send(.onAppear)

        // When
        sut.send(.tapShare)

        // Then
        XCTAssertFalse(sut.state.isCompleted)
        XCTAssertNil(sut.state.completePresentation)
        XCTAssertTrue(logManager.sentEvents.isEmpty)
    }

    // MARK: GH-178 TC26

    func test_GH178_TC26_완료화면의위시고치기는_editWishes라우트와_클릭1건() {
        // Given
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(10)
        let complete = makeCompleteSut()
        complete.send(.onAppear)

        // When
        complete.send(.tapEditWishes)

        // Then
        XCTAssertEqual(complete.route, .editWishes)
        let edit = logManager.sentEvents.filter { objectId($0) == "edit_newyear_challenge_wishes" }
        XCTAssertEqual(edit.count, 1)
        XCTAssertEqual(edit.first?.screen, .newyearChallengeComplete)
        XCTAssertEqual(edit.first?.parameters["object_type"] as? String, "button")
    }

    func test_GH178_TC26_챌린지화면에서연완료화면의위시고치기는_닫고챌린지화면에남는다() {
        // Given: 챌린지 화면에서 공유하기로 완료 화면을 열었다
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(10)
        store.completedNewYearChallengeIds = ["newyear2027"]
        let sut = makeSut()
        sut.send(.onAppear)
        sut.send(.tapShare)

        // When: 화면은 '위시 고치기'를 받으면 completeDismissed 를 보낸다
        sut.send(.completeDismissed)
        sut.send(.reload)

        // Then: 다시 읽어도 저절로 다시 띄우지 않는다
        XCTAssertNil(sut.state.completePresentation)
        XCTAssertTrue(sut.state.isCompleted)
    }

    // MARK: GH-178 TC27

    func test_GH178_TC27_지워서목표밑이면_진행중으로돌아가고_다시채워도_완료화면을다시띄우지않는다() throws {
        // Given: 10개를 채워 완료 화면을 봤다
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(10)
        let sut = makeSut()
        sut.send(.onAppear)
        XCTAssertNotNil(sut.state.completePresentation)
        makeCompleteSut().send(.onAppear)
        sut.send(.completeDismissed)

        // When: 상세에서 하나 지우고 돌아온다
        repository.createdWishes = Array(NewYearChallengeFixture.wishesInPeriod(10).dropFirst())
        sut.send(.onAppear)
        let afterDelete = sut.state

        // When: 예시로 다시 채운다
        sut.send(.tapAddTemplate(id: try XCTUnwrap(sut.state.rows.first?.id)))

        // Then
        XCTAssertFalse(afterDelete.isCompleted)
        XCTAssertEqual(afterDelete.displayCount, 9)
        XCTAssertTrue(sut.state.isCompleted)
        XCTAssertNil(sut.state.completePresentation)
        XCTAssertEqual(logManager.sentEvents.filter { $0.name == .newyearChallengeComplete }.count, 1)
    }

    func test_GH178_TC27_다시채운뒤공유카드는_그때먼저담은10개다() {
        // Given: 처음 10개 중 in-0 을 지우고 나중에 하나 더 담았다
        let later = NewYearChallengeFixture.wish("later", createdAt: NewYearChallengeFixture.date(2026, 12, 28))
        repository.createdWishes = Array(NewYearChallengeFixture.wishesInPeriod(10).dropFirst()) + [later]
        let complete = makeCompleteSut()

        // When
        complete.send(.onAppear)

        // Then
        XCTAssertEqual(complete.state.wishes.map(\.id), (1..<10).map { "in-\($0)" } + ["later"])
    }

    // MARK: GH-178 TC28

    func test_GH178_TC28_위시고치기문구가_5개언어로있다() throws {
        // Given
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("seep-ios/Resources/Localization.xcstrings")
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try XCTUnwrap(json["strings"] as? [String: [String: Any]])

        // Then
        let localizations = strings["challenge.newyear.complete.edit_wishes"]?["localizations"] as? [String: [String: Any]] ?? [:]
        for language in ["ko", "en", "ja", "zh-Hans", "zh-Hant"] {
            let value = (localizations[language]?["stringUnit"] as? [String: Any])?["value"] as? String
            XCTAssertFalse(value?.isEmpty ?? true, language)
        }
        XCTAssertEqual((localizations["ko"]?["stringUnit"] as? [String: Any])?["value"] as? String, "위시 고치기")
    }
}
