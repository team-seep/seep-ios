import XCTest

@testable import seep_ios

extension SyncEngineTests {
    // MARK: GH-212 TC17

    func test_GH212_TC17_A에서이룬싶을동기화하면_B에서같은크레딧이나온다() async throws {
        // Given
        await signInBoth()
        let wish = Wish(
            id: "w1",
            emoji: "🏔️",
            title: "한라산",
            steps: [WishStep(id: "s1", title: "등산화", order: 0), WishStep(id: "s2", title: "예약", order: 1)],
            targetAmount: 100_000,
            companions: [WishCompanion(personId: "p1", name: "지우")]
        )
        _ = try deviceA.repository.addWish(wish).get()
        _ = try deviceA.repository.toggleStep(wishId: "w1", stepId: "s1").get()
        _ = try deviceA.repository.addSaving(wishId: "w1", amount: 30_000).get()
        _ = try deviceA.repository.addJournal(wishId: "w1", text: "무릎이 떨렸다").get()
        _ = try deviceA.repository.finishWish(wish: XCTUnwrap(deviceA.repository.fetchWish(id: "w1"))).get()
        _ = try deviceA.repository.updateFinishNote(wishId: "w1", note: "또 오자", feeling: nil).get()

        // When
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)

        // Then
        let creditsA = EndingCredits(wish: try XCTUnwrap(deviceA.repository.fetchWish(id: "w1")), hasPhoto: false)
        let creditsB = EndingCredits(wish: try XCTUnwrap(deviceB.repository.fetchWish(id: "w1")), hasPhoto: false)
        XCTAssertEqual(creditsB, creditsA)
        XCTAssertEqual(creditsB.sections.count, 8)
    }
}
