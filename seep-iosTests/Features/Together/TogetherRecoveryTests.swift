import XCTest

@testable import seep_ios

/// 같이 이루기 — 연결이 끊겼을 때, 로그아웃한 동안 고쳤을 때, 소식을 늦게 알릴 때 (GH-201)
final class TogetherRecoveryTests: TogetherSyncTestCase {
    private func signOutMinjun() async {
        await minjun.device.engine.endSession(unbindDevice: false, flushPending: true)
        tick()
    }

    private func signInMinjun() async {
        await minjun.signIn()
        await minjun.sync()
        tick()
        await jieun.sync()
        await minjun.sync()
    }

    private func edit(_ change: (Wish) -> Wish) throws {
        let wish = try XCTUnwrap(minjun.wish("w1"))
        _ = try minjun.device.repository.updateWish(change(wish), original: wish).get()
    }

    // MARK: TC-10 · TC-24 오프라인

    func test_GH201_TC10_연결이없으면_초대와나가기를기다리지않고바로알린다() async throws {
        // Given
        _ = try await startTogether()
        let sharedWishId = try sharedId(minjun, "w1")
        minjun.network.isConnected = false

        // When & Then
        await assertThrows(.offline) { try await self.minjun.manager.invite(wishId: "other", name: "민준") }
        await assertThrows(.offline) { try await self.minjun.manager.resendInvite(sharedWishId: sharedWishId) }
        await assertThrows(.offline) { try await self.minjun.manager.cancelInvite(sharedWishId: sharedWishId) }
        await assertThrows(.offline) { try await self.minjun.manager.leave(sharedWishId: sharedWishId, blocksPartner: true) }
        XCTAssertNotNil(minjun.wish("w1")?.together)
        XCTAssertNil(minjun.wish("other")?.together)
        XCTAssertTrue(shared.blocks.isEmpty)
    }

    func test_GH201_TC10_끝나지않는쓰기는_정한시간까지만기다린다() async throws {
        // Given
        let late = expectation(description: "늦게 성공하면 뒷정리를 한다")

        // When
        let result: Int? = try await Deadline.wait(seconds: 0.05, onLateSuccess: { late.fulfill() }, {
            try await Task.sleep(for: .milliseconds(300))
            return 1
        })

        // Then
        XCTAssertNil(result)
        await fulfillment(of: [late], timeout: 5)
        let quick = try await Deadline.wait(seconds: 5) { 2 }
        XCTAssertEqual(quick, 2)
    }

    // MARK: TC-14 로그아웃한 동안 고친 것

    func test_GH201_TC14_로그아웃한동안고친것은_다시로그인하면상대에게도간다() async throws {
        // Given
        let wishId = try await startTogether()
        await signOutMinjun()
        let steps = try XCTUnwrap(minjun.wish("w1")?.steps)

        // When: 제목을 고치고, 첫 단계를 지우고, 둘째를 체크하고, 새 단계를 더한다
        try edit { wish in
            var wish = wish
            wish.title = "제주에서 두 달 살기"
            let second = WishStep(id: steps[1].id, title: steps[1].title, isDone: true, order: 0)
            wish.steps = [second, WishStep(id: "new", title: "렌터카 빌리기", order: 1)]
            return wish
        }
        tick()
        await signInMinjun()

        // Then
        for (device, id) in [(minjun!, "w1"), (jieun!, wishId)] {
            let wish = try XCTUnwrap(device.wish(id))
            XCTAssertEqual(wish.title, "제주에서 두 달 살기")
            XCTAssertEqual(wish.steps.map(\.title), ["항공권 예약하기", "렌터카 빌리기"])
            XCTAssertEqual(wish.steps.map(\.isDone), [true, false])
            XCTAssertEqual(wish.together?.status, .together(partnerName: device === minjun ? "지은" : "민준"))
        }
    }

    func test_GH201_TC14_로그아웃한동안상대가고친것은_내가안고친곳이면그대로다() async throws {
        // Given
        let wishId = try await startTogether()
        await signOutMinjun()

        // When: 나는 제목만, 상대는 둘째 단계 체크
        try edit { wish in
            var wish = wish
            wish.title = "제주에서 두 달 살기"
            return wish
        }
        let stepId = try XCTUnwrap(jieun.wish(wishId)?.steps.last?.id)
        _ = try jieun.device.repository.toggleStep(wishId: wishId, stepId: stepId).get()
        await jieun.sync()
        tick()
        await signInMinjun()

        // Then
        XCTAssertEqual(minjun.wish("w1")?.steps.map(\.isDone), [true, true])
        XCTAssertEqual(minjun.wish("w1")?.steps.last?.checker, .partner(name: "지은"))
        XCTAssertEqual(jieun.wish(wishId)?.title, "제주에서 두 달 살기")
        XCTAssertEqual(jieun.wish(wishId)?.steps.map(\.isDone), [true, true])
    }

    func test_GH201_TC14_못올린체크를둔채로그아웃해도_다시로그인하면올라간다() async throws {
        // Given: 올리지 못하고 로그아웃했다
        let wishId = try await startTogether()
        let stepId = try XCTUnwrap(minjun.wish("w1")?.steps.last?.id)
        _ = try minjun.device.repository.toggleStep(wishId: "w1", stepId: stepId).get()
        await minjun.device.engine.endSession(unbindDevice: false, flushPending: false)
        tick()

        // When
        await signInMinjun()

        // Then
        XCTAssertEqual(minjun.wish("w1")?.steps.map(\.isDone), [true, true])
        XCTAssertEqual(jieun.wish(wishId)?.steps.map(\.isDone), [true, true])
        XCTAssertEqual(jieun.wish(wishId)?.steps.count, 2)
    }

    // MARK: TC-24 다시 초대

    func test_GH201_TC24_다시로그인하고아직못받은싶을초대하면_새로만들지않고이어준다() async throws {
        // Given: 로그인은 됐지만 사본을 아직 못 받았다
        _ = try await startTogether()
        await signOutMinjun()
        minjun.device.store.setValue("minjun", for: SyncStore.StateKey.uid)
        XCTAssertNil(minjun.wish("w1")?.together)

        // When
        await assertThrows(.full) { try await self.minjun.manager.invite(wishId: "w1", name: "민준") }

        // Then
        XCTAssertEqual(minjun.wish("w1")?.together?.status, .together(partnerName: "지은"))
        XCTAssertEqual(server.documents[.sharedWish]?.count, 1)
    }

    func test_GH201_TC24_초대한뒤제목을고쳤으면_다시보낼때새링크를만든다() async throws {
        // Given
        try await signInBoth()
        let first = try await invite()
        try edit { wish in
            var wish = wish
            wish.title = "제주에서 두 달 살기"
            return wish
        }

        // When
        let second = try await minjun.manager.resendInvite(sharedWishId: sharedId(minjun, "w1")).lastPathComponent

        // Then
        XCTAssertNotEqual(first, second)
        XCTAssertEqual(shared.invites[second]?.title, "제주에서 두 달 살기")
    }

    func test_GH201_TC16_단계에금칙어가생겼으면_다시보내지않는다() async throws {
        // Given: 저장소는 글을 거르지 않는다
        try await signInBoth()
        try await invite()
        let sharedWishId = try sharedId(minjun, "w1")
        try edit { wish in
            var wish = wish
            wish.steps[1].title = "씨발 예약하기"
            return wish
        }

        // When & Then
        await assertThrows(.forbiddenWord) { try await self.minjun.manager.resendInvite(sharedWishId: sharedWishId) }
    }

    // MARK: TC-7 소식

    func test_GH201_TC7_지금동기화로받은소식은_다음에앱을열때한번알린다() async throws {
        // Given
        let wishId = try await startTogether()
        let stepId = try XCTUnwrap(jieun.wish(wishId)?.steps.last?.id)
        _ = try jieun.device.repository.toggleStep(wishId: wishId, stepId: stepId).get()
        await jieun.sync()
        tick()

        // When
        await minjun.sync(.manual)
        let opened = await minjun.sync(.foreground)
        let again = await minjun.sync(.foreground)

        // Then
        XCTAssertEqual(opened.news.map(\.checkedCount), [1])
        XCTAssertTrue(again.news.isEmpty)
    }
}
