import XCTest

@testable import seep_ios

/// 같이 이루기 — 두 사람의 기기가 서버 하나를 같이 쓴다 (GH-201, 설계 §4.2)
final class TogetherSyncTests: XCTestCase {
    private var server: FakeSyncServer!
    private var shared: FakeTogetherStore.Shared!
    /// 초대하는 민준
    private var minjun: TogetherTestDevice!
    /// 받는 지은
    private var jieun: TogetherTestDevice!
    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private var endDate: Date { start.addingTimeInterval(48 * 86_400) }

    override func setUpWithError() throws {
        try super.setUpWithError()
        AppLanguage.shared.select(nil)
        server = FakeSyncServer()
        shared = FakeTogetherStore.Shared()
        minjun = try makeDevice("minjun")
        jieun = try makeDevice("jieun")
    }

    override func tearDown() {
        server = nil
        shared = nil
        minjun = nil
        jieun = nil
        super.tearDown()
    }

    private func makeDevice(_ uid: String) throws -> TogetherTestDevice {
        try TogetherTestDevice(uid: uid, server: server, shared: shared, clock: start)
    }

    private func tick(_ seconds: TimeInterval = 60) {
        minjun.device.tick(seconds)
        jieun.device.tick(seconds)
    }

    /// 민준의 "제주에서 한 달 살기"(단계 2개, 하나는 체크)와 다른 싶 하나
    private func signInBoth() async throws {
        await minjun.signIn()
        await jieun.signIn()
        _ = try minjun.device.repository.addWish(Wish(
            id: "w1",
            emoji: "🌴",
            category: .wantToGo,
            title: "제주에서 한 달 살기",
            endDate: endDate,
            notifications: [SeepNotification(id: "n1", type: .dayAgo, time: start)],
            steps: [
                WishStep(id: "s1", title: "숙소 고르기", isDone: true, order: 0),
                WishStep(id: "s2", title: "항공권 예약하기", order: 1)
            ],
            memo: "비밀 메모",
            photoFileName: "secret.jpg",
            futureLetter: "비밀 편지"
        )).get()
        _ = try minjun.device.repository.addWish(Wish(id: "other", category: .wantToDo, title: "혼자 싶")).get()
        await minjun.sync()
        tick()
    }

    @discardableResult
    private func invite() async throws -> String {
        let url = try await minjun.manager.invite(wishId: "w1", name: "민준")
        return url.lastPathComponent
    }

    /// 초대하고 수락까지. 지은의 위시 id 를 돌려준다
    private func startTogether() async throws -> String {
        try await signInBoth()
        let token = try await invite()
        tick()
        let wishId = try await jieun.manager.accept(token: token, name: "지은")
        await jieun.sync()
        tick()
        await minjun.sync()
        tick()
        return wishId
    }

    private func sharedId(_ device: TogetherTestDevice, _ wishId: String) throws -> String {
        try XCTUnwrap(device.wish(wishId)?.together?.sharedWishId)
    }

    // MARK: TC-1

    func test_GH201_TC1_초대하면_사본과단계와초대가생기고_링크와같이하는단계가된다() async throws {
        // Given
        try await signInBoth()

        // When
        let url = try await minjun.manager.invite(wishId: "w1", name: " 민준 ")

        // Then
        XCTAssertEqual(server.documents[.sharedWish]?.count, 1)
        XCTAssertEqual(server.documents[.sharedWishStep]?.count, 2)
        let invite = try XCTUnwrap(shared.invites.values.first)
        XCTAssertEqual(url.absoluteString, "https://seep-dev.web.app/t/\(invite.token)")
        XCTAssertEqual(invite.token.count, 22)
        XCTAssertEqual(invite.inviterName, "민준")
        XCTAssertEqual(invite.expiresAt, minjun.device.clock.addingTimeInterval(7 * 86_400))
        let wish = try XCTUnwrap(minjun.wish("w1"))
        XCTAssertEqual(wish.together?.status, .inviting)
        XCTAssertEqual(wish.steps.map(\.title), ["숙소 고르기", "항공권 예약하기"])
        XCTAssertEqual(wish.steps.map(\.checker), [.me, nil])
        XCTAssertEqual(minjun.nameStore.togetherName, "민준")
    }

    // MARK: TC-4

    func test_GH201_TC4_수락하면_상대홈에같은싶이생기고_나만보는것은가지않는다() async throws {
        // Given / When
        let wishId = try await startTogether()

        // Then
        let wish = try XCTUnwrap(jieun.wish(wishId))
        XCTAssertEqual(wish.title, "제주에서 한 달 살기")
        XCTAssertEqual(wish.emoji, "🌴")
        XCTAssertEqual(wish.category, .wantToGo)
        XCTAssertEqual(wish.endDate, endDate)
        XCTAssertEqual(wish.steps.map(\.title), ["숙소 고르기", "항공권 예약하기"])
        XCTAssertEqual(wish.steps.first?.checker, .partner(name: "민준"))
        XCTAssertEqual(wish.together?.status, .together(partnerName: "민준"))
        XCTAssertEqual(wish.memo, "")
        XCTAssertEqual(wish.futureLetter, "")
        XCTAssertEqual(wish.photoFileName, "")
        XCTAssertEqual(jieun.allWishes.map(\.id), [wishId])
        XCTAssertEqual(minjun.wish("w1")?.together?.status, .together(partnerName: "지은"))
        // 사본 문서 어디에도 나만 보는 글이 없다
        let stored = server.documents[.sharedWish]?.values.flatMap { $0.fields.values.compactMap(\.stringValue) } ?? []
        XCTAssertFalse(stored.contains { $0.contains("비밀") || $0.contains("secret") })
    }

    func test_GH201_TC4_같은링크를두번수락해도_싶은하나다() async throws {
        // Given
        let wishId = try await startTogether()
        let token = try XCTUnwrap(shared.invites.keys.first)

        // When
        let again = try await jieun.manager.accept(token: token, name: "지은")

        // Then
        XCTAssertEqual(again, wishId)
        XCTAssertEqual(jieun.allWishes.count, 1)
    }

    // MARK: TC-7

    func test_GH201_TC7_상대가체크하면_이름이보이고_소식은한번만온다() async throws {
        // Given
        let wishId = try await startTogether()
        _ = try jieun.device.repository.toggleStep(wishId: wishId, stepId: XCTUnwrap(jieun.wish(wishId)?.steps.last?.id)).get()
        await jieun.sync(.localChange)
        tick()

        // When
        let first = await minjun.sync()
        let second = await minjun.sync()

        // Then
        XCTAssertEqual(minjun.wish("w1")?.steps.last?.checker, .partner(name: "지은"))
        XCTAssertEqual(TogetherNewsToast(news: first.news)?.message, "지은님이 단계 1개를 체크했어요")
        XCTAssertEqual(TogetherNewsToast(news: first.news)?.wishId, "w1")
        XCTAssertNil(TogetherNewsToast(news: second.news))
    }

    func test_GH201_TC7_내가체크한것은_소식이아니다() async throws {
        // Given
        _ = try await startTogether()
        _ = try minjun.device.repository.toggleStep(wishId: "w1", stepId: XCTUnwrap(minjun.wish("w1")?.steps.last?.id)).get()

        // When
        let report = await minjun.sync()

        // Then
        XCTAssertTrue(report.news.isEmpty)
        XCTAssertEqual(minjun.wish("w1")?.steps.last?.checker, .me)
    }

    // MARK: TC-8

    func test_GH201_TC8_오프라인에서체크하면_연결된뒤올라가고_나중수정이이긴다() async throws {
        // Given: 둘 다 같은 단계를 체크한다. 지은이 나중이다
        let wishId = try await startTogether()
        let stepId = try XCTUnwrap(minjun.wish("w1")?.steps.last?.id)
        server.failPush = true
        _ = try minjun.device.repository.toggleStep(wishId: "w1", stepId: stepId).get()
        let failed = await minjun.sync(.localChange)
        XCTAssertEqual(failed.failedStage, "push")
        tick()
        _ = try jieun.device.repository.toggleStep(wishId: wishId, stepId: stepId).get()

        // When: 연결됨. 지은이 먼저 올리고 민준이 늦게 올린다
        server.failPush = false
        // 늦게 올라온 옛 값은 서버를 잠시 덮지만, 더 새 값을 가진 지은이 받을 때 알아채고 다시 올린다 (설계 §6.2)
        await jieun.sync()
        await minjun.sync()
        await jieun.sync()
        await jieun.sync(.localChange)
        await minjun.sync()

        // Then: 두 기기가 같은 값을 본다
        XCTAssertEqual(minjun.wish("w1")?.steps.last?.isDone, true)
        XCTAssertEqual(jieun.wish(wishId)?.steps.last?.isDone, true)
        XCTAssertEqual(minjun.device.store.pendingCount(), 0)
        XCTAssertEqual(jieun.wish(wishId)?.steps.last?.checker, .me)
        XCTAssertEqual(minjun.wish("w1")?.steps.last?.checker, .partner(name: "지은"))
    }

    // MARK: TC-9

    func test_GH201_TC9_상대가이뤄도_내싶은그대로고_이뤘다는표시만온다() async throws {
        // Given
        let wishId = try await startTogether()

        // When
        _ = try jieun.device.repository.finishWish(wish: XCTUnwrap(jieun.wish(wishId))).get()
        await jieun.sync()
        let report = await minjun.sync()

        // Then
        let wish = try XCTUnwrap(minjun.wish("w1"))
        XCTAssertFalse(wish.isSuccess)
        XCTAssertEqual(wish.together?.isFinishedByPartner, true)
        XCTAssertEqual(TogetherNewsToast(news: report.news)?.message, "지은님이 이뤘다고 했어요")
        XCTAssertEqual(jieun.wish(wishId)?.together?.isFinishedByPartner, false)
    }

    // MARK: TC-10

    func test_GH201_TC10_그만같이하면_나는단계가복사된혼자싶이되고_상대는다시초대를본다() async throws {
        // Given
        let wishId = try await startTogether()

        // When
        try await jieun.manager.leave(sharedWishId: sharedId(jieun, wishId), blocksPartner: false)
        await jieun.sync()
        let report = await minjun.sync()

        // Then
        let mine = try XCTUnwrap(jieun.wish(wishId))
        XCTAssertNil(mine.together)
        XCTAssertEqual(mine.steps.map(\.title), ["숙소 고르기", "항공권 예약하기"])
        XCTAssertEqual(mine.steps.map(\.isDone), [true, false])
        XCTAssertEqual(minjun.wish("w1")?.together?.status, .partnerLeft(name: "지은"))
        XCTAssertEqual(minjun.wish("w1")?.steps.count, 2)
        XCTAssertEqual(report.news.first?.hasLeft, true)
    }

    func test_GH201_TC10_다시받지않기를체크하면_그사람의새초대를수락할수없다() async throws {
        // Given
        let wishId = try await startTogether()
        try await jieun.manager.leave(sharedWishId: sharedId(jieun, wishId), blocksPartner: true)
        await minjun.sync()

        // When
        let url = try await minjun.manager.resendInvite(sharedWishId: sharedId(minjun, "w1"))

        // Then
        XCTAssertEqual(shared.blocks, ["jieun_minjun"])
        await assertThrows(.notFound) { try await self.jieun.manager.accept(token: url.lastPathComponent, name: "지은") }
    }

    // MARK: TC-11

    func test_GH201_TC11_이미둘이거나_7일이지났으면_세번째사람은거부된다() async throws {
        // Given
        try await signInBoth()
        let hana = try makeDevice("hana")
        await hana.signIn()
        let token = try await invite()

        // When / Then: 만료
        hana.device.tick(8 * 86_400)
        await assertThrows(.expired) { try await hana.manager.accept(token: token, name: "하나") }

        // When / Then: 지은이 먼저 수락했다
        _ = try await jieun.manager.accept(token: token, name: "지은")
        await assertThrows(.used) { try await hana.manager.accept(token: token, name: "하나") }
        XCTAssertTrue(hana.allWishes.isEmpty)
    }

    // MARK: TC-13

    func test_GH201_TC13_내다른기기에서도_체크와연결이이어진다() async throws {
        // Given: 민준의 둘째 기기
        _ = try await startTogether()
        let second = try makeDevice("minjun")
        second.device.clock = minjun.device.clock
        await second.signIn()
        XCTAssertEqual(second.wish("w1")?.together?.status, .together(partnerName: "지은"))

        // When
        let stepId = try XCTUnwrap(minjun.wish("w1")?.steps.last?.id)
        _ = try minjun.device.repository.toggleStep(wishId: "w1", stepId: stepId).get()
        await minjun.sync(.localChange)
        await second.sync()

        // Then
        XCTAssertEqual(second.wish("w1")?.steps.last?.checker, .me)
        XCTAssertEqual(try sharedId(second, "w1"), try sharedId(minjun, "w1"))
    }

    // MARK: TC-14

    func test_GH201_TC14_로그아웃하면혼자싶이고_다시로그인하면하나로이어진다() async throws {
        // Given
        _ = try await startTogether()

        // When: 이 기기에 남기고 로그아웃
        await minjun.device.engine.endSession(unbindDevice: false, flushPending: true)

        // Then
        XCTAssertNil(minjun.wish("w1")?.together)
        XCTAssertEqual(minjun.wish("w1")?.steps.map(\.title), ["숙소 고르기", "항공권 예약하기"])

        // When
        tick()
        await minjun.signIn()
        await minjun.sync()

        // Then
        XCTAssertEqual(minjun.wish("w1")?.together?.status, .together(partnerName: "지은"))
        XCTAssertEqual(minjun.wish("w1")?.steps.map(\.title), ["숙소 고르기", "항공권 예약하기"])
        XCTAssertEqual(Set(minjun.allWishes.map(\.id)), ["w1", "other"])
        // 로그아웃한 동안의 복사본이 상대나 서버에 남지 않는다
        XCTAssertEqual(server.documents[.sharedWish]?.count, 1)
    }

    // MARK: TC-22

    func test_GH201_TC22_위젯에서체크하면_내이름으로체크되고_상대에게간다() async throws {
        // Given
        let wishId = try await startTogether()
        let stepId = try XCTUnwrap(minjun.wish("w1")?.steps.last?.id)
        let widget = WidgetCheckRepositoryImpl(
            database: minjun.device.database,
            store: WidgetCheckStore(userDefaults: UserDefaults(suiteName: "test.together.widget")),
            now: { self.minjun.device.clock }
        )

        // When
        _ = try widget.checkStep(wishId: "w1", stepId: stepId).get()
        await minjun.sync(.localChange)
        await jieun.sync()

        // Then
        XCTAssertEqual(minjun.wish("w1")?.steps.last?.checker, .me)
        XCTAssertEqual(jieun.wish(wishId)?.steps.last?.checker, .partner(name: "민준"))
    }

    // MARK: TC-23

    func test_GH201_TC23_지우면같이하기에서도나가고_오프라인이면다음동기화때나간다() async throws {
        // Given
        let wishId = try await startTogether()

        // When: 오프라인에서 여러 개 지우기
        shared.isOffline = true
        _ = try jieun.device.repository.deleteWishes(ids: [wishId]).get()
        await jieun.sync(.localChange)
        XCTAssertNil(jieun.wish(wishId))
        await minjun.sync()
        XCTAssertEqual(minjun.wish("w1")?.together?.status, .together(partnerName: "지은"))

        // When: 연결됨
        shared.isOffline = false
        await jieun.sync(.localChange)
        await minjun.sync()

        // Then
        XCTAssertEqual(minjun.wish("w1")?.together?.status, .partnerLeft(name: "지은"))
        await jieun.sync()
        XCTAssertTrue(jieun.allWishes.isEmpty)
    }

    // MARK: TC-24

    func test_GH201_TC24_다시보내기는_쓸수있으면같은링크_아니면새링크다() async throws {
        // Given
        try await signInBoth()
        let token = try await invite()
        let id = try sharedId(minjun, "w1")

        // When
        let same = try await minjun.manager.resendInvite(sharedWishId: id)
        minjun.device.tick(8 * 86_400)
        let renewed = try await minjun.manager.resendInvite(sharedWishId: id)

        // Then
        XCTAssertEqual(same.lastPathComponent, token)
        XCTAssertNotEqual(renewed.lastPathComponent, token)
    }

    func test_GH201_TC24_취소하면_초대가못쓰게되고_단계그대로혼자싶이된다() async throws {
        // Given
        try await signInBoth()
        let token = try await invite()

        // When
        try await minjun.manager.cancelInvite(sharedWishId: sharedId(minjun, "w1"))

        // Then
        XCTAssertNil(minjun.wish("w1")?.together)
        XCTAssertEqual(minjun.wish("w1")?.steps.map(\.title), ["숙소 고르기", "항공권 예약하기"])
        XCTAssertEqual(minjun.wish("w1")?.steps.map(\.isDone), [true, false])
        await assertThrows(.notFound) { try await self.jieun.manager.accept(token: token, name: "지은") }
    }

    func test_GH201_TC24_취소하려는데_상대가이미수락했으면_취소하지않는다() async throws {
        // Given
        try await signInBoth()
        let token = try await invite()
        let id = try sharedId(minjun, "w1")
        _ = try await jieun.manager.accept(token: token, name: "지은")

        // When / Then
        await assertThrows(.full) { try await self.minjun.manager.cancelInvite(sharedWishId: id) }
        XCTAssertEqual(minjun.wish("w1")?.together?.status, .together(partnerName: "지은"))
    }

    // MARK: TC-25

    func test_GH201_TC25_상대가방금수락해멤버가오래돼도_단계가올라가고_다른싶도올라간다() async throws {
        // Given: 민준은 지은이 들어온 것을 아직 모른다
        try await signInBoth()
        let token = try await invite()
        let wishId = try await jieun.manager.accept(token: token, name: "지은")
        await jieun.sync()
        tick()

        // When: 단계를 더하고 다른 싶도 고친다
        var wish = try XCTUnwrap(minjun.wish("w1"))
        wish.steps.append(WishStep(id: "s-new", title: "렌터카 알아보기", order: 2))
        _ = try minjun.device.repository.updateWish(wish).get()
        _ = try minjun.device.repository.addWish(Wish(id: "later", title: "나중 싶")).get()
        let report = await minjun.sync(.localChange)
        await jieun.sync()

        // Then
        XCTAssertNil(report.failedStage)
        XCTAssertEqual(minjun.device.store.pendingCount(), 0)
        XCTAssertEqual(jieun.wish(wishId)?.steps.map(\.title), ["숙소 고르기", "항공권 예약하기", "렌터카 알아보기"])
        XCTAssertNotNil(server.documents[.wish]?["later"])

        // 상대가 들어온 소식은 다음에 받을 때 온다
        let pulled = await minjun.sync()
        XCTAssertEqual(pulled.news.first?.hasJoined, true)
    }

    // MARK: TC-26

    func test_GH201_TC26_한쪽이제목과Dday를고치면_상대싶도바뀌고_알림을다시예약한다() async throws {
        // Given: 민준의 싶에는 D-day 알림이 있다
        let wishId = try await startTogether()
        var wish = try XCTUnwrap(jieun.wish(wishId))
        wish.title = "제주에서 두 달 살기"
        wish.emoji = "🍊"
        wish.endDate = endDate.addingTimeInterval(86_400)
        wish.memo = "지은의 메모"
        minjun.device.notifications.reservedWishes = []

        // When
        _ = try jieun.device.repository.updateWish(wish).get()
        await jieun.sync(.localChange)
        await minjun.sync()

        // Then
        let updated = try XCTUnwrap(minjun.wish("w1"))
        XCTAssertEqual(updated.title, "제주에서 두 달 살기")
        XCTAssertEqual(updated.emoji, "🍊")
        XCTAssertEqual(updated.endDate, endDate.addingTimeInterval(86_400))
        XCTAssertEqual(updated.memo, "비밀 메모")
        XCTAssertEqual(updated.notifications.count, 1)
        XCTAssertEqual(minjun.device.notifications.reservedWishes.map(\.id), ["w1"])
    }

    // MARK: TC-16

    func test_GH201_TC16_금칙어가든이름이나단계면_서버에만들기전에거부한다() async throws {
        // Given
        try await signInBoth()
        _ = try minjun.device.repository.addWish(
            Wish(id: "bad", category: .wantToDo, title: "여행", steps: [WishStep(id: "b1", title: "병신 같은 단계", order: 0)])
        ).get()

        // When / Then
        await assertThrows(.forbiddenWord) { try await self.minjun.manager.invite(wishId: "w1", name: "시발") }
        await assertThrows(.forbiddenWord) { try await self.minjun.manager.invite(wishId: "bad", name: "민준") }
        await assertThrows(.invalidName) { try await self.minjun.manager.invite(wishId: "w1", name: "  ") }
        XCTAssertNil(server.documents[.sharedWish])
    }

    // MARK: TC-21

    func test_GH201_TC21_이전버전DB를올리면_싶과단계가그대로고_연결은비어있다() throws {
        // Given: 2.13.0 기기(v22)
        let database = try AppDatabase.makeInMemory(migratedUpTo: "v22", seedSQL: [
            "INSERT INTO wish (id, category, title, hashtag, createdAt, updatedAt) VALUES ('w1', 'category_want_to_go', '제주', '', 100, 10)",
            "INSERT INTO wishStep (id, wishId, title, isDone, \"order\", updatedAt) VALUES ('s1', 'w1', '항공권', 1, 0, 10)"
        ])

        // When
        try database.migrateToLatest()

        // Then
        let wish = try XCTUnwrap(WishRepositoryImpl(database: database).fetchWish(id: "w1"))
        XCTAssertEqual(wish.title, "제주")
        XCTAssertEqual(wish.steps.map(\.title), ["항공권"])
        XCTAssertEqual(wish.steps.map(\.isDone), [true])
        XCTAssertNil(wish.together)
        XCTAssertNil(try database.snapshot().wishes.first?.sharedWishId)
        XCTAssertTrue(try database.snapshot().sharedWishes.isEmpty)
    }

    // MARK: - 도우미

    private func assertThrows<T>(
        _ expected: TogetherError,
        file: StaticString = #filePath,
        line: UInt = #line,
        _ operation: () async throws -> T
    ) async {
        do {
            _ = try await operation()
            XCTFail("오류를 던져야 한다", file: file, line: line)
        } catch {
            XCTAssertEqual(error as? TogetherError, expected, file: file, line: line)
        }
    }
}
