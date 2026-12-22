import XCTest

@testable import seep_ios

/// 홈에서 같이 이루는 싶 (GH-201)
final class HomeTogetherFeatureTests: HomeFeatureTestCase {
    private func makeWish(id: String = "w1", partner: String? = "지은", isFinishedByPartner: Bool = false) -> Wish {
        var wish = Wish(id: id, category: .wantToDo, title: "제주에서 한 달 살기")
        wish.together = partner.map {
            WishTogether(sharedWishId: "shared-\(id)", status: .together(partnerName: $0), isFinishedByPartner: isFinishedByPartner)
        }
        return wish
    }

    // MARK: TC-9

    func test_GH201_TC9_홈셀에_같이하는표시와_상대가이뤘다는줄이생긴다() {
        // Given
        let sut = makeSut()

        // When
        load(sut, wishes: [makeWish(isFinishedByPartner: true), makeWish(id: "w2", partner: nil)])

        // Then
        XCTAssertEqual(sut.state.items.map(\.isTogether), [true, false])
        XCTAssertEqual(sut.state.items.map(\.finishedPartnerName), ["지은", nil])
    }

    func test_GH201_TC9_상세에서나도이뤘어요를누르고오면_평소이루기흐름이열린다() {
        // Given
        let wish = makeWish(isFinishedByPartner: true)
        let sut = makeSut()
        load(sut, wishes: [wish])
        router.requestFinish(wish)

        // When
        sut.send(.takePendingFinish)

        // Then
        XCTAssertEqual(repository.finishWishCalls.count, 1)
        XCTAssertNil(router.pendingFinishWishId)
    }

    // MARK: TC-26

    func test_GH201_TC26_상대가Dday만고쳐도_홈셀을다시그린다() {
        let before = makeWish()
        var after = before
        after.endDate = Date(timeIntervalSinceReferenceDate: 800_000_000)
        XCTAssertNotEqual(
            HomeWishItem(wish: before, photoStorage: photoStorage),
            HomeWishItem(wish: after, photoStorage: photoStorage)
        )
    }

    // MARK: TC-23

    func test_GH201_TC23_같이하는싶을지우면_확인을거치고_혼자싶은바로지운다() {
        // Given
        let together = makeWish()
        let alone = makeWish(id: "w2", partner: nil)
        let sut = makeSut()
        load(sut, wishes: [together, alone])

        // When / Then
        sut.send(.delete(together))
        XCTAssertEqual(sut.state.togetherDeleteWish, together)
        XCTAssertTrue(repository.deleteWishCalledIds.isEmpty)
        sut.send(.cancelDeleteTogether)
        XCTAssertNil(sut.state.togetherDeleteWish)
        XCTAssertTrue(repository.deleteWishCalledIds.isEmpty)
        sut.send(.delete(together))
        sut.send(.confirmDeleteTogether(together))
        sut.send(.delete(alone))
        XCTAssertEqual(repository.deleteWishCalledIds, ["w1", "w2"])
    }
}

/// 같이 이루는 싶을 고칠 때 (GH-201)
final class WishFormTogetherFeatureTests: WishFormFeatureTestCase {
    private func makeWish(isShared: Bool) -> Wish {
        var wish = Wish(id: "w1", category: .wantToGo, title: "제주", steps: [WishStep(id: "s1", title: "항공권", order: 0)])
        if isShared {
            wish.together = WishTogether(sharedWishId: "shared-1", status: .inviting)
        }
        return wish
    }

    // MARK: TC-16

    func test_GH201_TC16_같이하는싶의제목에금칙어가있으면_저장하지않고알린다() {
        // Given
        let sut = makeEdit(makeWish(isShared: true))

        // When
        sut.send(.inputTitle("시발 제주"))
        sut.send(.tapSave)

        // Then
        XCTAssertEqual(sut.route, .toast(Strings.Together.Error.forbiddenText))
    }

    func test_GH201_TC16_혼자싶이면_무슨글이든저장한다() {
        // Given
        let sut = makeEdit(makeWish(isShared: false))

        // When
        sut.send(.inputTitle("시발 제주"))
        sut.send(.tapSave)

        // Then
        XCTAssertNotEqual(sut.route, .toast(Strings.Together.Error.forbiddenText))
    }

    // MARK: TC-26

    func test_GH201_TC26_수정문서는_열때의싶을같이넘겨_고친것만저장하게한다() {
        // Given
        let wish = makeWish(isShared: true)
        let sut = makeEdit(wish)

        // When
        sut.send(.inputTitle("제주에서 두 달 살기"))
        sut.send(.tapSave)

        // Then
        XCTAssertEqual(wishRepository.updateWishOriginals.map(\.title), [wish.title])
    }
}
