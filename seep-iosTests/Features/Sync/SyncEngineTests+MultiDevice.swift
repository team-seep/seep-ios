import XCTest

@testable import seep_ios

/// 기기 두 대 기본 동기화 TC (GH-93 TC-25 ~ TC-33). 기능별 필드가 늘며 SyncEngineTests 본문이 400줄을 넘어 나눴다 (R7)
extension SyncEngineTests {
    // MARK: TC-25

    func test_GH93_TC25_A에서만든위시가_B에서받아진다() async throws {
        // Given
        await signInBoth()
        _ = try deviceA.repository.addWish(Wish(id: "w1", title: "제주", steps: [WishStep(id: "s1", title: "항공권", order: 0)], tags: ["여행", "봄"])).get()
        await deviceA.engine.sync(trigger: .manual)

        // When
        let report = await deviceB.engine.sync(trigger: .manual)

        // Then
        let wish = deviceB.repository.fetchWish(id: "w1")
        XCTAssertEqual(wish?.title, "제주")
        XCTAssertEqual(wish?.steps.map(\.title), ["항공권"])
        XCTAssertEqual(wish?.tags, ["여행", "봄"])
        XCTAssertEqual(report.changedWishIds, ["w1"])
        XCTAssertEqual(deviceB.widgetReloadCount, 1)
    }

    // MARK: TC-26

    func test_GH93_TC26_두기기에서같은위시를고치면_나중에고친쪽이이긴다() async throws {
        // Given
        await signInBoth()
        _ = try deviceA.repository.addWish(Wish(id: "w1", title: "제주")).get()
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)

        // When: A 가 먼저, B 가 나중에 고친다(오프라인), 그다음 A·B 순으로 올린다
        deviceA.tick(60)
        var fromA = try XCTUnwrap(deviceA.repository.fetchWish(id: "w1"))
        fromA.title = "A 제목"
        _ = try deviceA.repository.updateWish(fromA).get()
        deviceB.tick(120)
        var fromB = try XCTUnwrap(deviceB.repository.fetchWish(id: "w1"))
        fromB.title = "B 제목"
        _ = try deviceB.repository.updateWish(fromB).get()
        await deviceB.engine.sync(trigger: .manual)
        await deviceA.engine.sync(trigger: .manual) // A 의 옛 값이 서버의 B 값을 덮는다
        await deviceB.engine.sync(trigger: .manual) // B 는 받은 옛 값보다 자기 값이 새것이라 다시 올릴 줄을 쌓는다
        await deviceB.engine.sync(trigger: .localChange)

        // Then: 두 기기 모두 나중에 고친 B 값으로 맞춰진다
        await deviceA.engine.sync(trigger: .manual)
        XCTAssertEqual(deviceA.repository.fetchWish(id: "w1")?.title, "B 제목")
        XCTAssertEqual(deviceB.repository.fetchWish(id: "w1")?.title, "B 제목")
    }

    // MARK: TC-27

    func test_GH93_TC27_한쪽이지우고다른쪽이나중에고쳐도_삭제가이긴다() async throws {
        // Given
        await signInBoth()
        _ = try deviceA.repository.addWish(Wish(id: "w1", title: "제주")).get()
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)

        // When: A 가 지우고, B 가 더 나중에 고친다
        deviceA.tick(60)
        deviceA.repository.deleteWish(id: "w1")
        deviceB.tick(600)
        var fromB = try XCTUnwrap(deviceB.repository.fetchWish(id: "w1"))
        fromB.title = "고침"
        _ = try deviceB.repository.updateWish(fromB).get()
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual) // B 의 고친 값이 서버의 삭제 표시를 덮는다
        await deviceA.engine.sync(trigger: .manual) // A 는 지운 줄이 서버에 살아 있으면 삭제를 다시 올릴 줄을 쌓는다
        await deviceA.engine.sync(trigger: .localChange)
        await deviceB.engine.sync(trigger: .manual)

        // Then
        XCTAssertNil(deviceA.repository.fetchWish(id: "w1"))
        XCTAssertNil(deviceB.repository.fetchWish(id: "w1"))
        XCTAssertFalse(server.documents[.wish]?["w1"]?.fields["deletedAt"]?.isNull ?? true)
    }

    // MARK: TC-28

    func test_GH93_TC28_받아서적용한줄은_다시올리지않는다() async throws {
        // Given
        await signInBoth()
        _ = try deviceA.repository.addWish(Wish(id: "w1", title: "제주")).get()
        await deviceA.engine.sync(trigger: .manual)
        let pushesBefore = server.pushCallCount

        // When
        await deviceB.engine.sync(trigger: .manual)

        // Then
        XCTAssertEqual(deviceB.store.pendingCount(), 0)
        let again = await deviceB.engine.sync(trigger: .manual)
        XCTAssertEqual(again.pushed, 0)
        XCTAssertEqual(server.pushCallCount, pushesBefore)
    }

    // MARK: TC-29

    func test_GH93_TC29_하위줄이부모보다먼저와도_다음사이클에적용된다() async throws {
        // Given: 서버에 단계만 먼저 있다
        await signInBoth()
        let stepFields: [String: SyncValue] = [
            "wishId": .text("w9"), "title": .text("항공권"), "isDone": .integer(0), "order": .integer(0),
            "updatedAt": .double(800_000_100), "deletedAt": .null
        ]
        server.put(.wishStep, id: "s9", fields: stepFields)
        let first = await deviceB.engine.sync(trigger: .manual)
        XCTAssertNil(first.failedStage)
        XCTAssertNil(deviceB.repository.fetchWish(id: "w9"))

        // When: 부모 위시가 나중에 온다
        _ = try deviceA.repository.addWish(Wish(id: "w9", title: "오사카")).get()
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)

        // Then
        XCTAssertEqual(deviceB.repository.fetchWish(id: "w9")?.steps.map(\.id), ["s9"])
    }

    // MARK: TC-30

    func test_GH93_TC30_비회원위시가있는기기에서처음로그인하면_로컬과서버위시가합쳐진다() async throws {
        // Given: A 는 로그인해서 올려 두었고, B 에는 비회원으로 적은 위시가 있다
        _ = try deviceA.repository.addWish(Wish(id: "from-a", title: "A 위시")).get()
        _ = await deviceA.engine.startSession(uid: "uid-1") { _, _ in }
        _ = try deviceB.repository.addWish(Wish(id: "from-b", title: "B 위시")).get()

        // When
        var progress: [Int] = []
        let outcome = await deviceB.engine.startSession(uid: "uid-1") { done, _ in progress.append(done) }

        // Then
        XCTAssertEqual(outcome, .merged)
        XCTAssertNotNil(deviceB.repository.fetchWish(id: "from-a"))
        XCTAssertNotNil(deviceB.repository.fetchWish(id: "from-b"))
        XCTAssertNotNil(server.documents[.wish]?["from-b"])
        XCTAssertEqual(progress.last, 1)
        await deviceA.engine.sync(trigger: .manual)
        XCTAssertNotNil(deviceA.repository.fetchWish(id: "from-b"))
    }

    // MARK: TC-31

    func test_GH93_TC31_다른계정위시가남은기기에서로그인하면_합치지않는다() async throws {
        // Given: uid-1 로 쓰다가 "남기기"로 로그아웃
        _ = try deviceA.repository.addWish(Wish(id: "w1", title: "1번 계정 위시")).get()
        _ = await deviceA.engine.startSession(uid: "uid-1") { _, _ in }
        await deviceA.engine.endSession(unbindDevice: false, flushPending: true)
        let pushesBefore = server.pushCallCount

        // When
        let outcome = await deviceA.engine.startSession(uid: "uid-2") { _, _ in }

        // Then
        XCTAssertEqual(outcome, .accountMismatch)
        XCTAssertEqual(server.pushCallCount, pushesBefore)

        // 같은 계정으로 돌아오면 합친다 (S7')
        let sameAccount = await deviceA.engine.startSession(uid: "uid-1") { _, _ in }
        XCTAssertEqual(sameAccount, .merged)
    }

    // MARK: TC-32

    func test_GH93_TC32_받은위시의알림은다시예약되고_삭제완료된위시알림은취소된다() async throws {
        // Given
        await signInBoth()
        let notification = SeepNotification(type: .targetDay, time: start)
        _ = try deviceA.repository.addWish(Wish(id: "w1", title: "제주", endDate: start.addingTimeInterval(86_400 * 10), notifications: [notification])).get()
        await deviceA.engine.sync(trigger: .manual)

        // When: 받으면 예약
        await deviceB.engine.sync(trigger: .manual)

        // Then
        XCTAssertEqual(deviceB.notifications.reservedWishes.map(\.id), ["w1"])

        // When: A 가 지운 것을 받으면 취소
        deviceA.tick(60)
        deviceA.repository.deleteWish(id: "w1")
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)

        // Then
        XCTAssertEqual(deviceB.notifications.cancelledWishes.map(\.id), ["w1"])
        XCTAssertEqual(deviceB.notifications.reservedWishes.count, 1)
    }

    // MARK: TC-33

    func test_GH93_TC33_고정과내순서도_다른기기에반영된다() async throws {
        // Given
        await signInBoth()
        _ = try deviceA.repository.addWish(Wish(id: "w1", title: "하나")).get()
        _ = try deviceA.repository.addWish(Wish(id: "w2", title: "둘")).get()
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)

        // When
        deviceA.tick(60)
        _ = try deviceA.repository.updatePin(wishId: "w2", isPinned: true).get()
        _ = try deviceA.repository.moveWish(wishId: "w1", orderedIds: ["w2", "w1"]).get()
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)

        // Then
        let a1 = try XCTUnwrap(deviceA.repository.fetchWish(id: "w1"))
        let b1 = try XCTUnwrap(deviceB.repository.fetchWish(id: "w1"))
        XCTAssertNotNil(deviceB.repository.fetchWish(id: "w2")?.pinnedAt)
        XCTAssertEqual(b1.manualOrder, a1.manualOrder)
    }
}
