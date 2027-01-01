import XCTest

@testable import seep_ios

/// 응원 링크의 저장·동기화 (GH-196). 실제 저장소·엔진에 서버만 대역이다
final class CheerLinkSyncTests: XCTestCase {
    private var server: FakeSyncServer!
    private var cheer: FakeCheerStore!
    private var phone: CheerTestDevice!
    private var pad: CheerTestDevice!
    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private let link1 = "AAAAAAAAAAAAAAAAAAAAA1"
    private let link2 = "AAAAAAAAAAAAAAAAAAAAA2"

    override func setUpWithError() throws {
        try super.setUpWithError()
        AppLanguage.shared.select(nil)
        server = FakeSyncServer()
        cheer = FakeCheerStore()
        phone = try CheerTestDevice(server: server, cheer: cheer, clock: start, linkIds: [link1, link2])
        pad = try CheerTestDevice(server: server, cheer: cheer, clock: start, linkIds: ["BBBBBBBBBBBBBBBBBBBBB1"])
    }

    override func tearDown() {
        server = nil
        cheer = nil
        phone = nil
        pad = nil
        super.tearDown()
    }

    private func hallasan() -> Wish {
        Wish(
            id: "w1",
            emoji: "🏔️",
            category: .wantToDo,
            title: "한라산 백록담 올라가기",
            endDate: start.addingTimeInterval(42 * 86_400),
            steps: [
                WishStep(id: "s1", title: "등산화 사기", isDone: true, order: 0),
                WishStep(id: "s2", title: "관음사 코스 예약하기", order: 1)
            ],
            targetAmount: 300_000,
            savings: [WishSaving(id: "m1", amount: 10_000, createdAt: start)],
            memo: "비밀 메모",
            place: WishPlace(name: "비밀 장소", address: "주소", latitude: 33, longitude: 126),
            photoFileName: "secret.jpg",
            futureLetter: "비밀 편지"
        )
    }

    /// 로그인하고 링크를 켜서 서버까지 올린 상태
    private func startCheering() async throws {
        await phone.signIn()
        _ = try phone.device.repository.addWish(hallasan()).get()
        _ = try await phone.manager.createLink(wishId: "w1")
        await phone.sync()
    }

    // MARK: TC-1

    func test_GH196_TC1_링크를만들면_cheerLinkId가저장되고_사본에는공개하는값만있다() async throws {
        // Given
        await phone.signIn()
        _ = try phone.device.repository.addWish(hallasan()).get()

        // When
        let url = try await phone.manager.createLink(wishId: "w1")

        // Then
        XCTAssertEqual(url.absoluteString, "https://\(TogetherLink.host)/c/\(link1)")
        XCTAssertEqual(phone.wish("w1")?.cheerLinkId, link1)
        let copy = try XCTUnwrap(cheer.links[link1]?.copy)
        XCTAssertEqual(copy.title, "한라산 백록담 올라가기")
        XCTAssertEqual([copy.stepsDone, copy.stepsTotal], [1, 2])
        // 필드가 늘면 이 목록과 firestore.rules 를 같이 본다
        XCTAssertEqual(Set(Mirror(reflecting: copy).children.compactMap(\.label)), [
            "wishId", "emoji", "title", "category", "ddayDate", "softDeadline", "startedDate", "finishedDate", "timeZone", "stepsDone", "stepsTotal"
        ])
        XCTAssertFalse(String(describing: copy).contains("비밀"))
        XCTAssertFalse(String(describing: copy).contains("등산화"))
    }

    func test_GH196_TC1_이미켜둔싶이면_같은링크를돌려준다() async throws {
        // Given
        try await startCheering()

        // When
        let url = try await phone.manager.createLink(wishId: "w1")

        // Then
        XCTAssertEqual(url.lastPathComponent, link1)
        XCTAssertEqual(cheer.links.count, 1)
    }

    func test_GH196_TC1_사본의날짜는_주인시간대의하루이고_긴제목은40자로줄인다() throws {
        // Given: 서울에서 2027-01-23 23:59:59
        let seoul = try XCTUnwrap(TimeZone(identifier: "Asia/Seoul"))
        let end = try XCTUnwrap(ISO8601DateFormatter().date(from: "2027-01-23T14:59:59Z"))
        let wish = Wish(category: .wantToDo, title: String(repeating: "가", count: 60), endDate: end, deadlineKind: .date, startedAt: end)

        // When
        let copy = CheerLinkCopy(wish: wish, now: end, timeZone: seoul)

        // Then
        XCTAssertEqual(copy.ddayDate, "2027-01-23")
        XCTAssertEqual(copy.startedDate, "2027-01-23")
        XCTAssertNil(copy.finishedDate)
        XCTAssertEqual(copy.timeZone, "Asia/Seoul")
        XCTAssertEqual(copy.title.count, 40)
    }

    // MARK: TC-2

    func test_GH196_TC2_비회원은_서버에아무것도보내지않는다() async throws {
        // Given
        _ = try phone.device.repository.addWish(hallasan()).get()

        // When / Then
        await assertThrows(.notSignedIn) { try await self.phone.manager.createLink(wishId: "w1") }
        let news = await phone.manager.checkNews()
        XCTAssertEqual(news, CheerNews())
        XCTAssertEqual(cheer.publishCount, 0)
        XCTAssertEqual(cheer.fetchCount, 0)
        XCTAssertNil(phone.wish("w1")?.cheerLinkId)
    }

    // MARK: TC-4

    func test_GH196_TC4_링크를보낸뒤온응원은_본것으로하기전까지새응원이다() async throws {
        // Given
        try await startCheering()
        cheer.cheer(link1, .cheer, count: 2)
        cheer.cheer(link1, .cando)

        // When
        let news = await phone.manager.checkNews()
        phone.manager.markSeen(linkIds: news.linkIds)
        let again = await phone.manager.checkNews()

        // Then
        XCTAssertEqual(news, CheerNews(count: 3, linkIds: [link1]))
        XCTAssertEqual(again.count, 0)
        XCTAssertEqual(phone.manager.cachedSummary(linkId: link1)?.count(.cheer), 2)

        // When: 하나 더 온다
        cheer.cheer(link1, .cheer)
        let more = await phone.manager.checkNews()

        // Then
        XCTAssertEqual(more.count, 1)
    }

    // MARK: TC-5

    func test_GH196_TC5_단계를체크하고이루면_사본이따라간다() async throws {
        // Given
        try await startCheering()

        // When
        _ = try phone.device.repository.toggleStep(wishId: "w1", stepId: "s2").get()
        await phone.sync(.localChange)

        // Then
        XCTAssertEqual(cheer.links[link1]?.copy.stepsDone, 2)
        XCTAssertNil(cheer.links[link1]?.copy.finishedDate)

        // When
        let wish = try XCTUnwrap(phone.wish("w1"))
        _ = try phone.device.repository.finishWish(wish: wish).get()
        await phone.sync(.localChange)

        // Then
        XCTAssertNotNil(cheer.links[link1]?.copy.finishedDate)
    }

    func test_GH196_TC5_링크없는싶만바뀌면_사본을올리지않는다() async throws {
        // Given
        try await startCheering()
        let before = cheer.publishCount

        // When
        _ = try phone.device.repository.addWish(Wish(id: "other", title: "다른 싶")).get()
        await phone.sync(.localChange)

        // Then
        XCTAssertEqual(cheer.publishCount, before)
    }

    func test_GH196_TC5_서버가사본을거부해도_내싶동기화는막히지않는다() async throws {
        // Given
        try await startCheering()
        cheer.rejectedLinkIds = [link1]

        // When
        _ = try phone.device.repository.toggleStep(wishId: "w1", stepId: "s2").get()
        let report = await phone.sync(.localChange)

        // Then
        XCTAssertNil(report.failedStage)
        XCTAssertEqual(phone.device.store.pendingCount(), 0)
    }

    func test_GH196_TC5_사본을올리다연결이끊기면_다음동기화에서다시올린다() async throws {
        // Given
        try await startCheering()
        cheer.isOffline = true
        _ = try phone.device.repository.toggleStep(wishId: "w1", stepId: "s2").get()
        let failed = await phone.sync(.localChange)
        XCTAssertEqual(failed.failedStage, "push")

        // When
        cheer.isOffline = false
        await phone.sync(.localChange)

        // Then
        XCTAssertEqual(cheer.links[link1]?.copy.stepsDone, 2)
    }

    // MARK: TC-6

    func test_GH196_TC6_오프라인에서끄면_바로꺼지고_다음동기화때서버에서끊긴다() async throws {
        // Given
        try await startCheering()
        cheer.isOffline = true

        // When
        _ = try phone.manager.stop(wishId: "w1").get()
        await phone.sync()

        // Then
        XCTAssertNil(phone.wish("w1")?.cheerLinkId)
        XCTAssertEqual(cheer.links[link1]?.isRevoked, false)

        // When
        cheer.isOffline = false
        await phone.sync()

        // Then
        XCTAssertEqual(cheer.links[link1]?.isRevoked, true)
        XCTAssertEqual(phone.device.store.pendingCheerRevokes(uid: "alice"), [])

        // When: 다시 켜면 새 링크다
        let url = try await phone.manager.createLink(wishId: "w1")

        // Then
        XCTAssertEqual(url.lastPathComponent, link2)
    }

    func test_GH196_TC6_싶을지우거나보내주면_링크가끊기고_다시꺼내도돌아오지않는다() async throws {
        // Given
        try await startCheering()
        _ = try phone.device.repository.addWish(Wish(id: "w2", title: "보낼 싶")).get()
        _ = try await phone.manager.createLink(wishId: "w2")
        await phone.sync()

        // When
        phone.device.repository.deleteWish(id: "w1")
        _ = try phone.device.repository.letGoWish(wishId: "w2", reason: nil, note: "").get()
        await phone.sync()

        // Then
        XCTAssertEqual(cheer.links[link1]?.isRevoked, true)
        XCTAssertEqual(cheer.links[link2]?.isRevoked, true)
        XCTAssertNil(try phone.device.repository.restoreLetGoWish(wishId: "w2").get().cheerLinkId)
    }

    func test_GH196_TC6_링크를모르는앱이지운싶은_받은기기가끊는다() async throws {
        // Given
        try await startCheering()
        var fields = try XCTUnwrap(server.documents[.wish]?["w1"]?.fields)
        let deletedAt = start.addingTimeInterval(3_600).timeIntervalSinceReferenceDate
        fields["deletedAt"] = .double(deletedAt)
        fields["updatedAt"] = .double(deletedAt)
        server.put(.wish, id: "w1", fields: fields)

        // When
        await phone.sync()

        // Then
        XCTAssertNil(phone.wish("w1"))
        XCTAssertEqual(cheer.links[link1]?.isRevoked, true)
    }

    func test_GH196_TC6_로그아웃한채지우면_다시로그인한뒤끊긴다() async throws {
        // Given
        try await startCheering()
        await phone.device.engine.endSession(unbindDevice: false, flushPending: true)
        phone.device.tick()
        phone.device.repository.deleteWish(id: "w1")
        XCTAssertEqual(cheer.links[link1]?.isRevoked, false)

        // When
        await phone.signIn()
        await phone.sync()

        // Then
        XCTAssertEqual(cheer.links[link1]?.isRevoked, true)
    }

    // MARK: TC-9

    func test_GH196_TC9_폰에서켜면_패드에도같은링크와수가보이고_처음받은응원은새응원이아니다() async throws {
        // Given
        try await startCheering()
        cheer.cheer(link1, .cheer, count: 4)
        await pad.signIn()
        await pad.sync()

        // When
        let news = await pad.manager.checkNews()

        // Then
        XCTAssertEqual(pad.wish("w1")?.cheerLinkId, link1)
        XCTAssertEqual(pad.manager.cachedSummary(linkId: link1)?.total, 4)
        XCTAssertEqual(news.count, 0)

        // When: 패드에서 고친 것도 페이지에 나간다
        _ = try pad.device.repository.toggleStep(wishId: "w1", stepId: "s2").get()
        await pad.sync(.localChange)

        // Then
        XCTAssertEqual(cheer.links[link1]?.copy.stepsDone, 2)

        // When: 패드에서 끄면 폰에서도 꺼진다
        _ = try pad.manager.stop(wishId: "w1").get()
        await pad.sync()
        await phone.sync()

        // Then
        XCTAssertNil(phone.wish("w1")?.cheerLinkId)
        XCTAssertEqual(cheer.links[link1]?.isRevoked, true)
    }

    func test_GH196_TC9_링크를못받은기기가다른값을고쳐도_보낸링크는끊기지않고_그기기에도채워진다() async throws {
        // Given: 패드는 링크를 켜기 전의 싶만 받았다
        await phone.signIn()
        _ = try phone.device.repository.addWish(hallasan()).get()
        await phone.sync()
        await pad.signIn()
        await pad.sync()
        _ = try await phone.manager.createLink(wishId: "w1")
        await phone.sync()

        // When: 패드가 더 나중에 고치고, 올리기를 받기보다 먼저 한다
        pad.device.clock = phone.device.clock.addingTimeInterval(60)
        _ = try pad.device.repository.toggleStep(wishId: "w1", stepId: "s2").get()
        await pad.sync(.localChange)
        phone.device.clock = pad.device.clock
        await phone.sync()
        await phone.sync()
        await pad.sync()

        // Then
        XCTAssertEqual(phone.wish("w1")?.cheerLinkId, link1)
        XCTAssertEqual(pad.wish("w1")?.cheerLinkId, link1)
        XCTAssertEqual(cheer.links[link1]?.isRevoked, false)
        XCTAssertEqual(cheer.links[link1]?.copy.stepsDone, 2)

        // When: 끈 뒤에는 되살아나지 않는다
        _ = try phone.manager.stop(wishId: "w1").get()
        await phone.sync()
        await pad.sync()
        await phone.sync()

        // Then
        XCTAssertNil(phone.wish("w1")?.cheerLinkId)
        XCTAssertNil(pad.wish("w1")?.cheerLinkId)
        XCTAssertEqual(cheer.links[link1]?.isRevoked, true)
    }

    func test_GH196_TC9_껐다가다시켠뒤_옛링크를든기기가고쳐도_새링크는끊기지않는다() async throws {
        // Given: 두 기기 모두 첫 링크를 안다. 폰에서 끄고 새 링크를 켰다
        try await startCheering()
        await pad.signIn()
        await pad.sync()
        _ = try phone.manager.stop(wishId: "w1").get()
        _ = try await phone.manager.createLink(wishId: "w1")
        await phone.sync()

        // When: 그 사실을 모르는 패드가 더 나중에 고친다
        pad.device.clock = phone.device.clock.addingTimeInterval(60)
        _ = try pad.device.repository.toggleStep(wishId: "w1", stepId: "s2").get()
        await pad.sync(.localChange)
        phone.device.clock = pad.device.clock
        await phone.sync()
        await phone.sync()
        await pad.sync()

        // Then
        XCTAssertEqual(phone.wish("w1")?.cheerLinkId, link2)
        XCTAssertEqual(pad.wish("w1")?.cheerLinkId, link2)
        XCTAssertEqual(cheer.links[link1]?.isRevoked, true)
        XCTAssertEqual(cheer.links[link2]?.isRevoked, false)
        XCTAssertEqual(cheer.links[link2]?.copy.stepsDone, 2)
    }

    func test_GH196_TC9_링크를모르는기기가고치면_다시받을때바로채워진다() async throws {
        // Given: 패드는 링크를 켜기 전의 싶만 받았다
        await phone.signIn()
        _ = try phone.device.repository.addWish(hallasan()).get()
        await phone.sync()
        await pad.signIn()
        await pad.sync()
        _ = try await phone.manager.createLink(wishId: "w1")
        await phone.sync()

        // When: 폰은 다시 열지 않는다
        pad.device.clock = phone.device.clock.addingTimeInterval(60)
        _ = try pad.device.repository.toggleStep(wishId: "w1", stepId: "s2").get()
        await pad.sync()

        // Then
        XCTAssertEqual(pad.wish("w1")?.cheerLinkId, link1)
    }

    func test_GH196_TC9_업데이트전에받은싶도_다시받아링크가채워진다() async throws {
        // Given: 패드는 링크를 모르는 앱이라 링크 없이 받았다
        try await startCheering()
        let fields = try XCTUnwrap(server.documents[.wish]?["w1"]?.fields)
        var known = fields
        known["cheerLinkId"] = nil
        server.put(.wish, id: "w1", fields: known)
        await pad.signIn()
        XCTAssertNil(pad.wish("w1")?.cheerLinkId)

        // When: 업데이트하면 v26 이 위시 커서를 비워, `updatedAt`이 같은 문서를 다시 받는다
        server.put(.wish, id: "w1", fields: fields)
        pad.device.store.setCursor(nil, for: .wish)
        await pad.sync()

        // Then
        XCTAssertEqual(pad.wish("w1")?.cheerLinkId, link1)
        XCTAssertEqual(cheer.links[link1]?.isRevoked, false)
    }

    func test_GH196_TC9_기기사이링크값을합치는규칙() {
        func merged(_ local: String?, _ remote: String?) -> String? { CheerLinkMark.merged(local: local, remote: remote, newer: nil) }
        XCTAssertEqual(merged(nil, "A"), "A")
        XCTAssertEqual(merged("A", nil), "A")
        XCTAssertEqual(merged("off:A", "A"), "off:A")
        XCTAssertEqual(merged("A", "off:A"), "off:A")
        XCTAssertEqual(merged("B", "off:A"), "B")
        XCTAssertEqual(merged("off:A", "B"), "B")
        XCTAssertEqual(merged("A", "B"), merged("B", "A"))
        XCTAssertEqual(merged("2:B", "A"), "2:B")
        XCTAssertEqual(merged("A", "2:B"), "2:B")
        XCTAssertEqual(merged("A", "off:2:B"), "off:2:B")
        XCTAssertEqual(CheerLinkMark.merged(local: "2:B", remote: "A", newer: "A"), "2:B")
        XCTAssertEqual(CheerLinkMark.turningOn("C", after: "off:2:B"), "3:C")
        XCTAssertEqual(CheerLinkMark.liveId("3:C"), "C")
        XCTAssertNil(CheerLinkMark.liveId("off:3:C"))
        XCTAssertEqual(CheerLinkMark.merged(local: "A", remote: "B", newer: "A"), "A")
    }

    // MARK: TC-11

    func test_GH196_TC11_v24기기를올리면_기존위시는링크없이그대로다() throws {
        // Given: 지난 출시(v24까지) DB
        let database = try AppDatabase.makeInMemory(migratedUpTo: "v24", seedSQL: [
            "INSERT INTO wish (id, category, title, memo, createdAt, updatedAt) VALUES ('A', 'category_want_to_get', '에어팟', '메모', 100, 10)",
            "INSERT INTO syncState (key, value) VALUES ('cursor.wish', '5:0'), ('cursor.wishStep', '6:0')"
        ])

        // When
        try database.migrateToLatest()

        // Then
        let old = try XCTUnwrap(WishRepositoryImpl(database: database).fetchWish(id: "A"))
        XCTAssertNil(old.cheerLinkId)
        XCTAssertEqual(old.title, "에어팟")
        XCTAssertEqual(old.memo, "메모")
        XCTAssertEqual(try database.snapshot().wishes.first?.updatedAt, Date(timeIntervalSinceReferenceDate: 10))
        XCTAssertEqual(SyncStore(database: database).cheerLinks(), [:])
        // 업데이트 전에 놓친 링크를 받도록 위시만 처음부터 다시 받는다
        XCTAssertNil(SyncStore(database: database).cursor(.wish))
        XCTAssertNotNil(SyncStore(database: database).cursor(.wishStep))
    }

    // MARK: TC-12

    func test_GH196_TC12_오프라인이면_만들지않고_아무것도저장하지않는다() async throws {
        // Given
        await phone.signIn()
        _ = try phone.device.repository.addWish(hallasan()).get()
        phone.network.isConnected = false

        // When / Then
        await assertThrows(.offline) { try await self.phone.manager.createLink(wishId: "w1") }
        XCTAssertNil(phone.wish("w1")?.cheerLinkId)
        XCTAssertEqual(cheer.publishCount, 0)
    }

    func test_GH196_TC12_서버가거부하면_저장하지않는다() async throws {
        // Given
        await phone.signIn()
        _ = try phone.device.repository.addWish(hallasan()).get()
        cheer.rejectedLinkIds = [link1]

        // When / Then
        await assertThrows(.failed) { try await self.phone.manager.createLink(wishId: "w1") }
        XCTAssertNil(phone.wish("w1")?.cheerLinkId)
    }

    func test_GH196_TC12_만드는사이싶을지웠으면_만든링크를끊는다() async throws {
        // Given
        await phone.signIn()
        _ = try phone.device.repository.addWish(hallasan()).get()
        cheer.didPublish = { [phone] in phone?.device.repository.deleteWish(id: "w1") }

        // When
        await assertThrows(.failed) { try await self.phone.manager.createLink(wishId: "w1") }

        // Then
        for _ in 0..<100 where cheer.links[link1]?.isRevoked == false {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(cheer.links[link1]?.isRevoked, true)
    }

    // MARK: TC-13

    func test_GH196_TC13_서버에서꺼진링크는_이기기에서도꺼진다() async throws {
        // Given
        try await startCheering()
        cheer.revokeByOperator(link1)

        // When
        let news = await phone.manager.checkNews()

        // Then
        XCTAssertTrue(news.hasStoppedLink)
        XCTAssertNil(phone.wish("w1")?.cheerLinkId)
        XCTAssertNil(phone.manager.cachedSummary(linkId: link1))
    }

    // MARK: - 도우미

    private func assertThrows<T>(
        _ expected: TogetherError, file: StaticString = #filePath, line: UInt = #line, _ operation: () async throws -> T
    ) async {
        do {
            _ = try await operation()
            XCTFail("오류를 던져야 한다", file: file, line: line)
        } catch {
            XCTAssertEqual(error as? TogetherError, expected, file: file, line: line)
        }
    }
}
