import XCTest

@testable import seep_ios

/// 같이 이루기 — 초대·수락·체크·이루기·나가기 (GH-201, 설계 §4.2)
final class TogetherSyncTests: TogetherSyncTestCase {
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

    func test_GH201_TC4_수락했는데응답을못받았으면_링크를다시열때싶이생긴다() async throws {
        // Given: 서버는 받아들였지만 이 기기에는 저장되지 않았다
        try await signInBoth()
        let token = try await invite()
        _ = try await jieun.remote.join(token: token, name: "지은")
        let opened = try await jieun.manager.fetchInvite(token: token)
        XCTAssertTrue(opened.isUsed)

        // When
        let wishId = try await jieun.manager.recoverAccepted(invite: opened)

        // Then
        XCTAssertEqual(jieun.allWishes.map(\.id), [wishId])
        XCTAssertEqual(jieun.allWishes.first?.together?.status, .together(partnerName: "민준"))

        // 다른 기기에서 수락한 것이면 그 싶을 받는다. 둘이 되지 않는다
        await jieun.sync(.localChange)
        let second = try makeDevice("jieun")
        await second.signIn()
        let sameId = try await second.manager.recoverAccepted(invite: opened)
        XCTAssertEqual(sameId, wishId)
        XCTAssertEqual(second.allWishes.count, 1)

        // 멤버가 아닌 사람에게는 아무 일도 없다
        let hana = try makeDevice("hana")
        await hana.signIn()
        let none = try await hana.manager.recoverAccepted(invite: opened)
        XCTAssertNil(none)
        XCTAssertTrue(hana.allWishes.isEmpty)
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

    func test_GH201_TC9_둘다이룬뒤먼저이룬사람이취소하면_나중에이룬사람의소식이간다() async throws {
        // Given: 지은, 민준 순서로 이뤘다
        let wishId = try await startTogether()
        _ = try jieun.device.repository.finishWish(wish: XCTUnwrap(jieun.wish(wishId))).get()
        await jieun.sync()
        await minjun.sync()
        tick()
        _ = try minjun.device.repository.finishWish(wish: XCTUnwrap(minjun.wish("w1"))).get()
        await minjun.sync()
        tick()

        // When
        _ = try jieun.device.repository.cancelFinish(wishId: wishId).get()
        await jieun.sync()
        await minjun.sync()
        await minjun.sync(.localChange)
        await jieun.sync()

        // Then
        XCTAssertEqual(jieun.wish(wishId)?.together?.isFinishedByPartner, true)
    }

    func test_GH201_TC9_이룬사람이나가고새사람이들어와도_내가이룬소식이간다() async throws {
        // Given: 지은이 이루고 나갔다. 민준이 하나를 다시 초대했다
        let wishId = try await startTogether()
        _ = try jieun.device.repository.finishWish(wish: XCTUnwrap(jieun.wish(wishId))).get()
        await jieun.sync()
        try await jieun.manager.leave(sharedWishId: sharedId(jieun, wishId), blocksPartner: false)
        await minjun.sync()
        let url = try await minjun.manager.resendInvite(sharedWishId: sharedId(minjun, "w1"))
        let hana = try makeDevice("hana")
        hana.device.clock = minjun.device.clock
        await hana.signIn()
        let hanaWishId = try await hana.manager.accept(token: url.lastPathComponent, name: "하나")
        await minjun.sync()
        tick()

        // When
        _ = try minjun.device.repository.finishWish(wish: XCTUnwrap(minjun.wish("w1"))).get()
        await minjun.sync()
        await hana.sync()

        // Then
        XCTAssertEqual(hana.wish(hanaWishId)?.together?.isFinishedByPartner, true)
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
}
