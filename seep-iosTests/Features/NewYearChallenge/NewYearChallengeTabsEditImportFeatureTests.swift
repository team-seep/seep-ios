import XCTest

@testable import seep_ios

/// 새해 챌린지 검수 피드백 3 (GH-178 R-13 ~ R-15): 서브탭 · "내가 담은 위시" 편집(빼기·삭제) · 기존 위시 가져오기
final class NewYearChallengeTabsEditImportFeatureTests: ViewModelTestCase {
    private var repository: MockWishRepository!
    private var store: StubNewYearChallengeStore!
    private var notificationManager: MockNotificationManager!
    private var cleanedWishIds: [String] = []

    override func setUp() {
        super.setUp()
        repository = MockWishRepository()
        store = StubNewYearChallengeStore()
        notificationManager = MockNotificationManager()
        cleanedWishIds = []
    }

    override func tearDown() {
        repository = nil
        store = nil
        notificationManager = nil
        super.tearDown()
    }

    private var challenge: NewYearChallenge { NewYearChallengeFixture.challenge }

    private func makeSut() -> NewYearChallengeViewModel {
        NewYearChallengeViewModel(dependency: .init(
            wishRepository: repository,
            remoteConfigRepository: StubRemoteConfigRepository(period: nil, newYearChallenge: challenge),
            store: store,
            logManager: logManager,
            notificationManager: notificationManager,
            deletionCleanup: { [unowned self] wish in self.cleanedWishIds.append(wish.id) },
            now: { NewYearChallengeFixture.inPeriod },
            calendar: NewYearChallengeFixture.calendar,
            viewType: { .list }
        ))
    }

    private func makeImportSut() -> NewYearChallengeImportViewModel {
        NewYearChallengeImportViewModel(
            config: .init(challenge: challenge),
            dependency: .init(wishRepository: repository, logManager: logManager, calendar: NewYearChallengeFixture.calendar)
        )
    }

    /// 기간 전에 만든 위시
    private func oldWish(_ id: String, category: seep_ios.Category = .wantToDo, title: String? = nil, isSuccess: Bool = false) -> Wish {
        NewYearChallengeFixture.wish(id, category: category, title: title, createdAt: NewYearChallengeFixture.date(2026, 11, 1), isSuccess: isSuccess)
    }

    // MARK: GH-178 TC31

    func test_GH178_TC31_담은게없으면_추천탭이_기본이다() {
        // Given
        let sut = makeSut()

        // When
        sut.send(.onAppear)

        // Then
        XCTAssertEqual(sut.state.tab, .recommended)
    }

    func test_GH178_TC31_하나라도담았으면_내위시탭이_기본이고_고른탭은다시읽어도지킨다() {
        // Given
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(1)
        let sut = makeSut()

        // When
        sut.send(.onAppear)

        // Then
        XCTAssertEqual(sut.state.tab, .myWishes)

        // When — 추천으로 바꾼 뒤 다시 읽는다(작성 화면에서 돌아옴)
        sut.send(.selectTab(.recommended))
        sut.send(.reload)

        // Then
        XCTAssertEqual(sut.state.tab, .recommended)
    }

    // MARK: GH-178 TC32

    func test_GH178_TC32_탭을바꾸면_type과함께클릭로그1건_같은탭은로그없음() {
        // Given
        let sut = makeSut()
        sut.send(.onAppear)

        // When
        sut.send(.selectTab(.recommended))
        sut.send(.selectTab(.myWishes))

        // Then
        let events = clickEvents(objectId: .newyearChallengeTab)
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.parameters["type"] as? String, "my_wishes")
        XCTAssertEqual(events.first?.parameters["screen"] as? String, "newyear_challenge")
    }

    // MARK: GH-178 TC33

    func test_GH178_TC33_편집모드에서_위시를누르면_상세로가지않고_골라진다() throws {
        // Given
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(3)
        let sut = makeSut()
        sut.send(.onAppear)

        // When
        sut.send(.tapEdit)
        sut.send(.tapMyWish(id: "in-1"))

        // Then
        XCTAssertTrue(sut.state.isEditing)
        XCTAssertEqual(sut.state.selectedIds, ["in-1"])
        XCTAssertNil(sut.route)
        XCTAssertTrue(sut.state.canActOnSelection)
        XCTAssertEqual(clickEvents(objectId: .editChallengeWishes).count, 1)
        XCTAssertTrue(clickEvents(objectId: .challengeMyWish).isEmpty)

        // When — 다시 누르면 풀린다
        sut.send(.tapMyWish(id: "in-1"))

        // Then
        XCTAssertTrue(sut.state.selectedIds.isEmpty)
        XCTAssertFalse(sut.state.canActOnSelection)
    }

    func test_GH178_TC33_전체선택은_모두고르고_다시누르면_모두풀며_완료하면_편집이끝난다() {
        // Given
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(3)
        let sut = makeSut()
        sut.send(.onAppear)
        sut.send(.tapEdit)

        // When
        sut.send(.selectAll)

        // Then
        XCTAssertEqual(sut.state.selectedIds, ["in-0", "in-1", "in-2"])

        // When
        sut.send(.selectAll)

        // Then
        XCTAssertTrue(sut.state.selectedIds.isEmpty)

        // When
        sut.send(.selectAll)
        sut.send(.tapEdit)

        // Then
        XCTAssertFalse(sut.state.isEditing)
        XCTAssertTrue(sut.state.selectedIds.isEmpty)
    }

    func test_GH178_TC33_담은게없으면_편집모드에들어가지않는다() {
        // Given
        let sut = makeSut()
        sut.send(.onAppear)

        // When
        sut.send(.tapEdit)

        // Then
        XCTAssertFalse(sut.state.isEditing)
    }

    // MARK: GH-178 TC34

    func test_GH178_TC34_챌린지에서빼면_위시는남고_진행바가바로줄며_로그가남는다() {
        // Given
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(3)
        let sut = makeSut()
        sut.send(.onAppear)
        sut.send(.tapEdit)
        sut.send(.tapMyWish(id: "in-0"))
        sut.send(.tapMyWish(id: "in-2"))

        // When
        sut.send(.tapRemoveSelected)

        // Then
        XCTAssertEqual(repository.updateChallengeMembershipCalls.count, 1)
        XCTAssertEqual(repository.updateChallengeMembershipCalls.first?.wishIds, ["in-2", "in-0"])
        XCTAssertEqual(repository.updateChallengeMembershipCalls.first?.challengeId, "newyear2027")
        XCTAssertEqual(repository.updateChallengeMembershipCalls.first?.state, .removed)
        XCTAssertTrue(repository.deleteWishesCalls.isEmpty)
        XCTAssertEqual(sut.state.myWishes.map(\.id), ["in-1"])
        XCTAssertEqual(sut.state.displayCount, 1)
        XCTAssertFalse(sut.state.isEditing)
        XCTAssertEqual(sut.route, .wishesChanged(toast: Strings.Challenge.Newyear.Toast.removedFormat(2)))
        let events = clickEvents(objectId: .removeChallengeWishes)
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.parameters["count"] as? Int, 2)
    }

    func test_GH178_TC34_다채운뒤빼서9개가되면_진행중으로돌아가고_다시채워도축하가뜨지않는다() throws {
        // Given — 이미 축하 화면을 본 10/10
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(10)
        store.completedNewYearChallengeIds = ["newyear2027"]
        repository.createdWishes.append(oldWish("old"))
        repository.fetchWishesResult = [oldWish("old")]
        let sut = makeSut()
        sut.send(.modalsChanged(isClear: true))
        sut.send(.onAppear)
        XCTAssertTrue(sut.state.isCompleted)

        // When
        sut.send(.tapEdit)
        sut.send(.tapMyWish(id: "in-3"))
        sut.send(.tapRemoveSelected)

        // Then
        XCTAssertFalse(sut.state.isCompleted)
        XCTAssertEqual(sut.state.displayCount, 9)

        // When — 기존 위시를 가져와 다시 10개
        let importer = makeImportSut()
        importer.send(.onAppear)
        importer.send(.tapWish(id: "old"))
        importer.send(.tapConfirm)
        sut.send(.importFinished(count: 1))

        // Then
        XCTAssertTrue(sut.state.isCompleted)
        XCTAssertNil(sut.state.completePresentation)
    }

    func test_GH178_TC34_빼기에실패하면_오류를띄우고_진행도는그대로다() {
        // Given
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(2)
        repository.updateChallengeMembershipResult = .failure(.noDatabase)
        let sut = makeSut()
        sut.send(.onAppear)
        sut.send(.tapEdit)
        sut.send(.tapMyWish(id: "in-0"))

        // When
        sut.send(.tapRemoveSelected)

        // Then
        XCTAssertEqual(sut.state.displayCount, 2)
        guard case .errorAlert = sut.route else { return XCTFail("오류 라우트여야 한다") }
        XCTAssertTrue(clickEvents(objectId: .removeChallengeWishes).isEmpty)
    }

    // MARK: GH-178 TC35

    func test_GH178_TC35_삭제는_확인창을거쳐_위시를지우고_알림과사진을정리한다() {
        // Given
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(3)
        let sut = makeSut()
        sut.send(.onAppear)
        sut.send(.tapEdit)
        sut.send(.tapMyWish(id: "in-1"))

        // When
        sut.send(.tapDeleteSelected)

        // Then — 확인창만 뜨고 아직 안 지운다
        XCTAssertEqual(sut.state.deleteConfirmCount, 1)
        XCTAssertTrue(repository.deleteWishesCalls.isEmpty)

        // When
        sut.send(.confirmDeleteSelected)

        // Then
        XCTAssertNil(sut.state.deleteConfirmCount)
        XCTAssertEqual(repository.deleteWishesCalls, [["in-1"]])
        XCTAssertEqual(notificationManager.cancelledWishes.map(\.id), ["in-1"])
        XCTAssertEqual(cleanedWishIds, ["in-1"])
        XCTAssertEqual(sut.state.myWishes.map(\.id), ["in-2", "in-0"])
        XCTAssertEqual(sut.state.displayCount, 2)
        XCTAssertFalse(sut.state.isEditing)
        XCTAssertEqual(sut.route, .wishesChanged(toast: nil))
        let events = clickEvents(objectId: .deleteChallengeWishes)
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.parameters["count"] as? Int, 1)
    }

    func test_GH178_TC35_삭제확인창에서취소하면_아무것도지우지않고_고른것은남는다() {
        // Given
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(2)
        let sut = makeSut()
        sut.send(.onAppear)
        sut.send(.tapEdit)
        sut.send(.tapMyWish(id: "in-0"))
        sut.send(.tapDeleteSelected)

        // When
        sut.send(.cancelDeleteSelected)

        // Then
        XCTAssertNil(sut.state.deleteConfirmCount)
        XCTAssertTrue(repository.deleteWishesCalls.isEmpty)
        XCTAssertTrue(notificationManager.cancelledWishes.isEmpty)
        XCTAssertEqual(sut.state.selectedIds, ["in-0"])
        XCTAssertTrue(clickEvents(objectId: .deleteChallengeWishes).isEmpty)
    }

    // MARK: GH-178 TC36

    func test_GH178_TC36_가져오기후보는_아직안이뤘고_챌린지에안담긴위시뿐이고_뺀위시는다시후보다() {
        // Given
        var removed = NewYearChallengeFixture.wish("removed", createdAt: NewYearChallengeFixture.inPeriod)
        removed.challengeMembership = WishChallengeMembership(challengeId: "newyear2027", state: .removed, changedAt: NewYearChallengeFixture.inPeriod)
        var added = oldWish("added")
        added.challengeMembership = WishChallengeMembership(challengeId: "newyear2027", state: .added, changedAt: NewYearChallengeFixture.inPeriod)
        var otherChallenge = oldWish("other-challenge")
        otherChallenge.challengeMembership = WishChallengeMembership(challengeId: "newyear2026", state: .added, changedAt: NewYearChallengeFixture.date(2025, 12, 30))
        repository.fetchWishesResult = [
            oldWish("old"),
            oldWish("finished", isSuccess: true),
            NewYearChallengeFixture.wish("in-period", createdAt: NewYearChallengeFixture.inPeriod),
            removed,
            added,
            otherChallenge
        ]
        let sut = makeImportSut()

        // When
        sut.send(.onAppear)

        // Then
        XCTAssertEqual(sut.state.rows.map(\.id), ["old", "removed", "other-challenge"])
        XCTAssertFalse(sut.state.canConfirm)
    }

    func test_GH178_TC36_검색어로거르고_카테고리를바꿔도_고른것은남는다() {
        // Given
        repository.fetchWishesResult = [oldWish("a", title: "제주 한 달 살기"), oldWish("b", title: "책 50권 읽기")]
        let sut = makeImportSut()
        sut.send(.onAppear)
        sut.send(.tapWish(id: "a"))

        // When
        sut.send(.keywordChanged("책"))

        // Then
        XCTAssertEqual(sut.state.rows.map(\.id), ["b"])

        // When
        sut.send(.selectCategory(.wantToGo))

        // Then
        XCTAssertEqual(sut.state.category, .wantToGo)
        XCTAssertEqual(sut.state.selectedIds, ["a"])
    }

    // MARK: GH-178 TC37

    func test_GH178_TC37_가져와담으면_진행바에세고_내위시맨앞에오며_토스트와로그가남는다() {
        // Given
        repository.createdWishes = NewYearChallengeFixture.wishesInPeriod(2) + [oldWish("old-1"), oldWish("old-2")]
        repository.fetchWishesResult = [oldWish("old-1"), oldWish("old-2")]
        repository.challengeMembershipNow = NewYearChallengeFixture.date(2026, 12, 29)
        let sut = makeSut()
        sut.send(.onAppear)
        sut.send(.tapImport)
        XCTAssertNotNil(sut.state.importPresentation)
        let importer = makeImportSut()
        importer.send(.onAppear)
        importer.send(.tapWish(id: "old-1"))
        importer.send(.tapWish(id: "old-2"))

        // When
        importer.send(.tapConfirm)

        // Then
        XCTAssertEqual(importer.route, .finished(count: 2))
        XCTAssertEqual(repository.updateChallengeMembershipCalls.first?.state, .added)
        XCTAssertEqual(repository.updateChallengeMembershipCalls.first?.wishIds, ["old-1", "old-2"])
        let confirm = logManager.sentEvents.filter { ($0.extraParameters?[.objectId] as? LogObjectId) == .confirmImportChallengeWishes }
        XCTAssertEqual(confirm.count, 1)
        XCTAssertEqual(confirm.first?.parameters["count"] as? Int, 2)
        XCTAssertEqual(confirm.first?.parameters["screen"] as? String, "newyear_challenge_import")

        // When
        sut.send(.importFinished(count: 2))

        // Then
        XCTAssertNil(sut.state.importPresentation)
        XCTAssertEqual(sut.state.displayCount, 4)
        XCTAssertEqual(Set(sut.state.myWishes.prefix(2).map(\.id)), ["old-1", "old-2"])
        XCTAssertEqual(sut.state.tab, .myWishes)
        XCTAssertEqual(sut.route, .wishesChanged(toast: Strings.Challenge.Newyear.Toast.importedFormat(2)))
        XCTAssertEqual(clickEvents(objectId: .importChallengeWishes).count, 1)
    }

    func test_GH178_TC37_가져오기를그냥닫으면_아무것도바뀌지않는다() {
        // Given
        repository.fetchWishesResult = [oldWish("old")]
        let sut = makeSut()
        sut.send(.onAppear)
        sut.send(.tapImport)
        let importer = makeImportSut()
        importer.send(.onAppear)
        importer.send(.tapWish(id: "old"))

        // When
        importer.send(.tapClose)
        sut.send(.importFinished(count: nil))

        // Then
        XCTAssertEqual(importer.route, .finished(count: nil))
        XCTAssertTrue(repository.updateChallengeMembershipCalls.isEmpty)
        XCTAssertNil(sut.state.importPresentation)
        XCTAssertEqual(sut.state.displayCount, 0)
        XCTAssertNil(sut.route)
    }

    // MARK: GH-178 TC39

    func test_GH178_TC39_새문구가_5개언어로있다() throws {
        // Given
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("seep-ios/Resources/Localization.xcstrings")
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try XCTUnwrap(json["strings"] as? [String: [String: Any]])
        let keys = [
            "challenge.newyear.tab.recommended",
            "challenge.newyear.edit",
            "challenge.newyear.edit_done",
            "challenge.newyear.remove_format",
            "challenge.newyear.import.title",
            "challenge.newyear.import.confirm_format",
            "challenge.newyear.import.empty",
            "challenge.newyear.toast.imported_format",
            "challenge.newyear.toast.removed_format"
        ]

        // Then
        for key in keys {
            let localizations = strings[key]?["localizations"] as? [String: [String: Any]] ?? [:]
            for language in ["ko", "en", "ja", "zh-Hans", "zh-Hant"] {
                let unit = localizations[language]
                let plain = (unit?["stringUnit"] as? [String: Any])?["value"] as? String
                let plural = (((unit?["variations"] as? [String: Any])?["plural"] as? [String: Any])?["other"] as? [String: Any])
                    .flatMap { ($0["stringUnit"] as? [String: Any])?["value"] as? String }
                XCTAssertFalse((plain ?? plural)?.isEmpty ?? true, "\(language) \(key)")
            }
        }
    }
}
