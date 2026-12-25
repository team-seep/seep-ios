import XCTest

@testable import seep_ios

/// 같이 이루기 — 내 다른 기기·로그아웃·위젯·지우기·고치기·마이그레이션 (GH-201)
final class TogetherSyncEditTests: TogetherSyncTestCase {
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

    func test_GH201_TC26_수정문서를연사이_상대가고친것은_내저장으로지워지지않는다() async throws {
        // Given: 민준이 문서를 열었다
        let wishId = try await startTogether()
        let original = try XCTUnwrap(minjun.wish("w1"))

        // When: 그사이 지은이 단계를 더하고 체크하고 제목과 D-day 를 바꿨다
        var theirs = try XCTUnwrap(jieun.wish(wishId))
        theirs.title = "제주에서 두 달 살기"
        theirs.endDate = endDate.addingTimeInterval(86_400)
        theirs.steps[1].isDone = true
        theirs.steps.append(WishStep(id: "s-new", title: "렌터카 알아보기", order: 2))
        _ = try jieun.device.repository.updateWish(theirs).get()
        await jieun.sync(.localChange)
        await minjun.sync()
        tick()
        // 민준은 메모와 첫 단계 이름만 고치고 저장한다
        var form = original
        form.memo = "새 메모"
        form.steps[0].title = "숙소 정하기"
        _ = try minjun.device.repository.updateWish(form, original: original).get()

        // Then
        let saved = try XCTUnwrap(minjun.wish("w1"))
        XCTAssertEqual(saved.title, "제주에서 두 달 살기")
        XCTAssertEqual(saved.endDate, endDate.addingTimeInterval(86_400))
        XCTAssertEqual(saved.memo, "새 메모")
        XCTAssertEqual(saved.steps.map(\.title), ["숙소 정하기", "항공권 예약하기", "렌터카 알아보기"])
        XCTAssertEqual(saved.steps.map(\.checker), [.me, .partner(name: "지은"), nil])

        // When: 이번에는 단계를 지운다. 내가 지운 것만 지워진다
        form = saved
        form.steps.removeFirst()
        _ = try minjun.device.repository.updateWish(form, original: saved).get()
        XCTAssertEqual(minjun.wish("w1")?.steps.map(\.title), ["항공권 예약하기", "렌터카 알아보기"])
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
}
