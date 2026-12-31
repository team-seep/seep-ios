import XCTest

@testable import seep_ios

/// 친구가 보낸 방법으로 채워진 작성 화면 (GH-221 R-12 ~ R-15)
final class ReceivedHowToFeatureTests: WishFormFeatureTestCase {
    private let plan = HowToPlan(
        emoji: "🌅",
        title: "성산일출봉 해돋이",
        category: .wantToGo,
        steps: ["숙소 잡기", "시간 찾기", "오르기"],
        duration: .init(months: 5),
        budget: .init(currency: "USD", total: 9_000, items: [.init(title: "숙소", amount: 7_000), .init(title: "택시", amount: 2_000)]),
        place: WishPlace(name: "성산일출봉", address: "서귀포시", latitude: 33.4581, longitude: 126.9425),
        word: "장갑 챙기세요"
    )

    private func makeForm(_ plan: HowToPlan, repository: WishRepository? = nil) -> WishFormViewModel {
        WishFormViewModel(
            config: .init(mode: .add(plan.category), howTo: plan),
            dependency: .init(
                wishRepository: repository ?? wishRepository,
                notificationManager: notificationManager,
                logManager: logManager,
                userDefaults: userDefaults,
                linkMetadataProvider: linkMetadataProvider,
                linkPreviewCache: linkPreviewCache,
                photoStorage: photoStorage,
                photoTextRecognizer: photoTextRecognizer,
                photoWishRecognizer: photoWishRecognizer,
                linkPreviewDelay: nil,
                randomEmoji: { "🎲" },
                now: { [unowned self] in self.now }
            )
        )
    }

    private func makeRouter() -> AppRouter {
        let router = AppRouter(dependency: .init(wishRepository: wishRepository, deepLinkStore: StubTogetherNameStore()))
        router.mainDidAppear()
        return router
    }

    private func link(_ plan: HowToPlan) throws -> URL {
        try XCTUnwrap(HowToLink.url(for: plan))
    }

    // MARK: TC-10

    func test_GH221_TC10_깨진링크를열면_작성화면이뜨지않고_알린다() throws {
        // Given
        let router = makeRouter()
        let url = try XCTUnwrap(URL(string: "https://\(WidgetDeepLink.togetherHost)/r#v2.abc"))

        // When
        router.open(url: url)

        // Then
        XCTAssertNil(router.writeCategory)
        XCTAssertNil(router.waitingHowTo)
        XCTAssertEqual(router.brokenHowToToken, 1)
    }

    // MARK: TC-11

    func test_GH221_TC11_링크를열면_채워진작성화면이열리고_단계는체크안됨이다() throws {
        // Given
        let router = makeRouter()

        // When
        router.open(url: try link(plan))

        // Then
        XCTAssertEqual(router.writeCategory, .wantToGo)
        XCTAssertEqual(router.writeHowTo, plan)

        // When
        let form = makeForm(plan)

        // Then
        XCTAssertEqual(form.state.emoji, "🌅")
        XCTAssertEqual(form.state.title, "성산일출봉 해돋이")
        XCTAssertEqual(form.state.steps.map(\.title), ["숙소 잡기", "시간 찾기", "오르기"])
        XCTAssertFalse(form.state.steps.contains(where: \.isDone))
        XCTAssertEqual(form.state.budgetItems.map(\.amountText), ["70", "20"])
        XCTAssertEqual(form.state.place?.name, "성산일출봉")
        XCTAssertEqual(form.state.memo, "💬 장갑 챙기세요")
        XCTAssertEqual(form.visibleBlocks, [.memo, .steps, .budget, .place])
        XCTAssertFalse(form.state.isDeadlineEnabled)
        XCTAssertFalse(form.state.isNotificationEnabled)
        XCTAssertEqual(form.state.saveButtonState, .active)
        XCTAssertFalse(form.isCaptureBatchEntryVisible)
    }

    func test_GH221_TC11_앱을켜면서온링크는_메인이뜬뒤열린다() throws {
        // Given
        let router = AppRouter(dependency: .init(wishRepository: wishRepository, deepLinkStore: StubTogetherNameStore()))

        // When
        router.open(url: try link(plan))

        // Then
        XCTAssertNil(router.writeCategory)

        // When
        router.mainDidAppear()

        // Then
        XCTAssertEqual(router.writeHowTo, plan)
    }

    // MARK: TC-12

    func test_GH221_TC12_단계하나를지우고저장하면_고친내용으로싶하나가생긴다() throws {
        // Given
        let repository = WishRepositoryImpl(database: try AppDatabase.makeInMemory())
        let form = makeForm(plan, repository: repository)

        // When
        form.send(.deleteStep(index: 1))
        form.send(.tapSave)

        // Then
        waitUntil { self.finishedWish(form) != nil }
        let wishes = repository.fetchWishes(category: .wantToGo, sort: .deadlineOrder, isOnlyFinished: false)
        let wish = try XCTUnwrap(wishes.first)
        XCTAssertEqual(wishes.count, 1)
        XCTAssertEqual(wish.steps.map(\.title), ["숙소 잡기", "오르기"])
        XCTAssertFalse(wish.steps.contains(where: \.isDone))
        XCTAssertEqual(wish.budgetItems.map(\.title), ["숙소", "택시"])
        XCTAssertEqual(wish.targetAmount, 9_000)
        XCTAssertEqual(wish.currency, "USD")
        XCTAssertEqual(wish.place?.address, "서귀포시")
        XCTAssertEqual(wish.memo, "💬 장갑 챙기세요")
        XCTAssertNil(wish.endDate)
        XCTAssertTrue(wish.notifications.isEmpty)
    }

    func test_GH221_TC12_작성한도보다긴제목을고쳐도_뒤가잘리지않는다() {
        // Given
        let title = "Watch the first sunrise of the year"
        let form = makeForm(HowToPlan(emoji: "", title: title, category: .wantToDo, steps: ["단계"]))

        // When
        form.send(.inputTitle(String(title.dropLast())))

        // Then
        XCTAssertEqual(form.state.title, String(title.dropLast()))
        XCTAssertNil(form.state.titleError)

        // When
        form.send(.inputTitle(title + "!"))

        // Then: 받은 길이보다 길어지지는 않는다
        XCTAssertEqual(form.state.title, title)
    }

    // MARK: TC-13

    func test_GH221_TC13_취소하면_싶이생기지않는다() throws {
        // Given
        let repository = WishRepositoryImpl(database: try AppDatabase.makeInMemory())
        let form = makeForm(plan, repository: repository)

        // When: 고친 게 없으면 묻지 않고 닫는다
        form.send(.tapClose)

        // Then
        XCTAssertEqual(form.route, .finish(nil))
        XCTAssertTrue(repository.fetchWishes(category: .wantToGo, sort: .deadlineOrder, isOnlyFinished: false).isEmpty)
        XCTAssertTrue(clickEvents(objectId: .saveReceivedHowTo).isEmpty)
    }

    // MARK: TC-14

    func test_GH221_TC14_갖고싶은것을담으면_목표금액과통화만채워진다() throws {
        // Given
        let repository = WishRepositoryImpl(database: try AppDatabase.makeInMemory())
        let form = makeForm(
            HowToPlan(emoji: "📷", title: "필름 카메라", category: .wantToGet, budget: .init(currency: "USD", total: 12_950, items: [])),
            repository: repository
        )
        XCTAssertEqual(form.visibleBlocks, [.targetAmount])
        XCTAssertEqual(form.state.targetAmountText, "129.50")

        // When
        form.send(.tapSave)

        // Then
        waitUntil { self.finishedWish(form) != nil }
        let wish = try XCTUnwrap(repository.fetchWishes(category: .wantToGet, sort: .deadlineOrder, isOnlyFinished: false).first)
        XCTAssertEqual(wish.targetAmount, 12_950)
        XCTAssertEqual(wish.currency, "USD")
        XCTAssertTrue(wish.budgetItems.isEmpty)
    }

    // MARK: TC-15

    func test_GH221_TC15_다른싶을쓰는중이면_닫은뒤에채워진작성화면이열린다() throws {
        // Given: 작성 화면이 떠 있다
        let router = makeRouter()
        router.writeCategory = .wantToDo
        router.modalDidAppear()

        // When
        router.open(url: try link(plan))

        // Then: 쓰던 화면 그대로
        XCTAssertEqual(router.writeCategory, .wantToDo)
        XCTAssertNil(router.writeHowTo)

        // When
        router.writeCategory = nil
        router.modalDidDisappear()

        // Then
        XCTAssertEqual(router.writeCategory, .wantToGo)
        XCTAssertEqual(router.writeHowTo, plan)

        // When: 닫으면 다음 작성에 남지 않는다
        router.writeCategory = nil

        // Then
        XCTAssertNil(router.writeHowTo)
        XCTAssertNil(router.waitingHowTo)
    }

    func test_GH221_TC15_채워진작성중에위젯적기를누르면_다른카테고리에친구의방법이남지않는다() throws {
        // Given
        let router = makeRouter()
        router.open(url: try link(plan))
        XCTAssertEqual(router.writeHowTo, plan)

        // When
        router.handle(.add(.wantToGet, source: nil))

        // Then
        XCTAssertEqual(router.writeCategory, .wantToGet)
        XCTAssertNil(router.writeHowTo)
    }

    func test_GH221_TC15_같은링크를또누르면_저장한뒤다시열리지않는다() throws {
        // Given
        let router = makeRouter()
        router.open(url: try link(plan))
        router.modalDidAppear()

        // When
        router.open(url: try link(plan))
        router.writeCategory = nil
        router.modalDidDisappear()

        // Then
        XCTAssertNil(router.writeCategory)
        XCTAssertNil(router.waitingHowTo)
    }

    func test_GH221_TC15_상세에서고치는중이면_끝난뒤에열린다() throws {
        // Given
        let router = makeRouter()
        router.isEditingDetail = true

        // When
        router.open(url: try link(plan))

        // Then
        XCTAssertNil(router.writeCategory)

        // When
        router.isEditingDetail = false

        // Then
        XCTAssertEqual(router.writeHowTo, plan)
    }

    func test_GH221_TC15_초대와같이기다리면_초대를먼저보이고_닫힌뒤연다() throws {
        // Given
        let router = makeRouter()
        router.modalDidAppear()
        router.openTogetherInvite(token: "abcdefghijklmnopqrstuv")
        router.open(url: try link(plan))

        // When
        router.modalDidDisappear()

        // Then
        XCTAssertNotNil(router.togetherInvite)
        XCTAssertNil(router.writeCategory)

        // When
        router.modalDidAppear()
        router.togetherInvite = nil
        router.modalDidDisappear()

        // Then
        XCTAssertEqual(router.writeHowTo, plan)
    }

    // MARK: TC-17 · TC-18

    func test_GH221_TC17_비회원이담아도_로그인없이이기기에저장된다() throws {
        // Given: 로그인하지 않은 기기
        let device = try SyncTestDevice(server: FakeSyncServer(), clock: now)
        let form = makeForm(plan, repository: device.repository)

        // When
        form.send(.tapSave)

        // Then
        waitUntil { self.finishedWish(form) != nil }
        XCTAssertEqual(device.repository.fetchWishes(category: .wantToGo, sort: .deadlineOrder, isOnlyFinished: false).count, 1)
    }

    func test_GH221_TC18_로그인한기기에서저장하면_다른기기에도단계와예산이보인다() async throws {
        // Given
        let server = FakeSyncServer()
        let deviceA = try SyncTestDevice(server: server, clock: now)
        let deviceB = try SyncTestDevice(server: server, clock: now.addingTimeInterval(5))
        _ = await deviceA.engine.startSession(uid: "uid-1") { _, _ in }
        _ = await deviceB.engine.startSession(uid: "uid-1") { _, _ in }
        let form = makeForm(plan, repository: deviceA.repository)

        // When
        form.send(.tapSave)
        await fulfillment(of: [expectation(for: NSPredicate { _, _ in self.finishedWish(form) != nil }, evaluatedWith: nil)], timeout: 5)
        _ = await deviceA.engine.sync(trigger: .manual)
        _ = await deviceB.engine.sync(trigger: .manual)

        // Then
        let wish = try XCTUnwrap(deviceB.repository.fetchWishes(category: .wantToGo, sort: .deadlineOrder, isOnlyFinished: false).first)
        XCTAssertEqual(wish.steps.map(\.title), plan.steps)
        XCTAssertEqual(wish.budgetItems.map(\.amount), [7_000, 2_000])
        XCTAssertEqual(wish.currency, "USD")
    }

    // MARK: TC-19

    func test_GH221_TC19_채워진화면노출과저장을_내용없이1건씩보낸다() {
        // Given
        let form = makeForm(plan)

        // When
        form.send(.onAppear)
        form.send(.onAppear)
        form.send(.tapSave)
        waitUntil { self.finishedWish(form) != nil }

        // Then
        let impressions = logManager.sentEvents.filter { ($0.extraParameters?[.objectId] as? LogObjectId) == .receivedHowTo }
        XCTAssertEqual(impressions.count, 1)
        XCTAssertEqual(impressions.first?.name, .impression)
        XCTAssertEqual(impressions.first?.screen, .write)
        XCTAssertEqual(impressions.first?.parameters["object_type"] as? String, "card")
        let saves = clickEvents(objectId: .saveReceivedHowTo)
        XCTAssertEqual(saves.count, 1)
        XCTAssertEqual(saves.first?.parameters["count"] as? Int, 3)
        let text = logManager.sentEvents.map { "\($0.parameters)" }.joined()
        for content in ["성산", "숙소", "장갑"] {
            XCTAssertFalse(text.contains(content), content)
        }
    }

    func test_GH221_TC19_평소작성은_방법로그를보내지않는다() {
        // Given
        let form = makeWrite(category: .wantToDo)

        // When
        form.send(.onAppear)
        form.send(.tapSave)
        waitUntil { self.finishedWish(form) != nil }

        // Then
        XCTAssertTrue(clickEvents(objectId: .saveReceivedHowTo).isEmpty)
        XCTAssertFalse(logManager.sentEvents.contains { ($0.extraParameters?[.objectId] as? LogObjectId) == .receivedHowTo })
    }
}
