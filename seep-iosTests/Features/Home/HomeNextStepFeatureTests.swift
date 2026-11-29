import XCTest

@testable import seep_ios

/// 홈 셀의 다음 단계 칩 — 다음 단계가 보이고 상세에 들어가지 않고 바로 체크한다 (GH-142)
final class HomeNextStepFeatureTests: HomeFeatureTestCase {
    private var sut: HomeViewModel!

    override func setUp() {
        super.setUp()
        preference = Preference(name: "test.homeNextStep")
        sut = makeSut()
    }

    override func tearDown() {
        sut = nil
        super.tearDown()
    }

    /// 제주 여행 4단계. 앞의 `doneCount`개를 체크했다. order 순서와 저장 순서를 일부러 섞는다
    private func tripWish(doneCount: Int, isSuccess: Bool = false) -> Wish {
        let titles = ["항공권 사기", "숙소 예약하기", "렌터카 빌리기", "짐 싸기"]
        let steps = titles.enumerated().map { order, title in
            WishStep(id: "step-\(order)", title: title, isDone: order < doneCount, order: order)
        }
        return Wish(
            id: "wish-trip",
            category: .wantToDo,
            title: "제주도 한 달 살기",
            steps: [steps[2], steps[0], steps[3], steps[1]],
            isSuccess: isSuccess
        )
    }

    /// 저장소가 돌려줄 단계 목록: `stepId`만 뒤집고 order 오름차순 (실제 `toggleStep`과 같은 모양)
    private func toggled(_ wish: Wish, stepId: String) -> [WishStep] {
        wish.steps
            .map { step in
                var step = step
                if step.id == stepId { step.isDone.toggle() }
                return step
            }
            .sorted { $0.order < $1.order }
    }

    private func item(_ id: String) -> HomeWishItem? {
        sut.state.items.first { $0.id == id }
    }

    // MARK: TC-1

    func test_GH142_TC1_단계4개중2개를체크한싶_홈을열면_order가가장작은미체크단계가다음단계이고_진행도2of4다() {
        // When
        load(sut, wishes: [tripWish(doneCount: 2)])

        // Then
        let item = item("wish-trip")
        XCTAssertEqual(item?.nextStep?.id, "step-2")
        XCTAssertEqual(item?.nextStep?.title, "렌터카 빌리기")
        XCTAssertEqual(item?.stepProgress, WishStepProgress(steps: tripWish(doneCount: 2).steps))
        XCTAssertEqual(item?.stepProgress?.doneCount, 2)
        XCTAssertEqual(item?.stepProgress?.totalCount, 4)
    }

    // MARK: TC-2

    func test_GH142_TC2_단계없는싶_모두체크한싶_이룬싶은_다음단계가없다() {
        // Given
        let noSteps = Wish(id: "no-steps", title: "책 읽기")
        let allDone = Wish(
            id: "all-done",
            title: "기타 치기",
            steps: [WishStep(id: "s1", title: "코드 외우기", isDone: true, order: 0)]
        )
        let finished = Wish(
            id: "finished",
            title: "이룬 싶",
            steps: [WishStep(id: "s2", title: "남은 단계", isDone: false, order: 0)],
            isSuccess: true
        )
        let finishedItem = HomeWishItem(wish: finished, photoStorage: photoStorage)

        // When
        load(sut, wishes: [noSteps, allDone])

        // Then
        XCTAssertNil(item("no-steps")?.nextStep)
        XCTAssertNil(item("no-steps")?.stepProgress)
        XCTAssertNil(item("all-done")?.nextStep)
        XCTAssertEqual(item("all-done")?.stepProgress?.doneCount, 1)
        XCTAssertNil(finishedItem.nextStep)
    }

    // MARK: TC-3

    func test_GH142_TC3_남은단계가2개이상인싶_칩을누르면_그단계를1번체크하고_다음단계로바뀌고_토스트가나오고_상세로가지않는다() {
        // Given
        let wish = tripWish(doneCount: 1)
        load(sut, wishes: [wish])
        repository.toggleStepResult = .success(toggled(wish, stepId: "step-1"))

        // When
        sut.send(.tapNextStep(wish))

        // Then
        XCTAssertEqual(repository.toggleStepCalls.count, 1)
        XCTAssertEqual(repository.toggleStepCalls.first?.wishId, "wish-trip")
        XCTAssertEqual(repository.toggleStepCalls.first?.stepId, "step-1")
        XCTAssertEqual(item("wish-trip")?.nextStep?.id, "step-2")
        XCTAssertEqual(item("wish-trip")?.stepProgress?.doneCount, 2)
        XCTAssertEqual(sut.state.toast?.message, "👏 '숙소 예약하기' 했어요 · 다음: 렌터카 빌리기")
        XCTAssertTrue(router.wishPath.isEmpty)
        XCTAssertTrue(repository.finishWishCalls.isEmpty)
        XCTAssertNil(sut.state.sheet)
    }

    // MARK: TC-4

    func test_GH142_TC4_남은단계가하나인싶_칩을누르면_단계를체크하고_완료흐름이시작되고_단계토스트는없다() {
        // Given
        let wish = tripWish(doneCount: 3)
        load(sut, wishes: [wish])
        let steps = toggled(wish, stepId: "step-3")
        repository.toggleStepResult = .success(steps)
        var finishedWish = wish
        finishedWish.steps = steps
        finishedWish.isSuccess = true
        repository.finishWishResult = .success(finishedWish)

        // When
        sut.send(.tapNextStep(wish))

        // Then
        XCTAssertEqual(repository.toggleStepCalls.map(\.stepId), ["step-3"])
        XCTAssertEqual(repository.finishWishCalls.map(\.id), ["wish-trip"])
        XCTAssertEqual(repository.finishWishCalls.first?.steps.allSatisfy(\.isDone), true)
        XCTAssertEqual(finishNoteViewModel(of: sut)?.wish.id, "wish-trip")
        XCTAssertNil(sut.state.toast)
        // 완료 흐름 중인 줄은 흐리게 남고 칩 대신 진행도를 그린다 (R-2)
        XCTAssertNil(item("wish-trip")?.nextStep)
        XCTAssertEqual(item("wish-trip")?.wish.isSuccess, true)
    }

    // MARK: TC-5

    func test_GH142_TC5_단계체크가실패하면_에러알럿이나오고_다음단계는그대로이며_완료하지않는다() {
        // Given
        let wish = tripWish(doneCount: 3)
        load(sut, wishes: [wish])
        repository.toggleStepResult = .failure(.writeFailed)

        // When
        sut.send(.tapNextStep(wish))

        // Then
        XCTAssertNotNil(sut.state.errorMessage)
        XCTAssertEqual(item("wish-trip")?.nextStep?.id, "step-3")
        XCTAssertEqual(item("wish-trip")?.stepProgress?.doneCount, 3)
        XCTAssertTrue(repository.finishWishCalls.isEmpty)
        XCTAssertNil(sut.state.toast)
        XCTAssertNil(sut.state.sheet)
    }

    func test_GH142_TC5_마지막단계체크뒤완료저장이실패하면_에러알럿이나오고_셀은저장된단계를보인다() {
        // Given
        let wish = tripWish(doneCount: 3)
        load(sut, wishes: [wish])
        repository.toggleStepResult = .success(toggled(wish, stepId: "step-3"))
        repository.finishWishResult = .failure(.writeFailed)

        // When
        sut.send(.tapNextStep(wish))

        // Then
        XCTAssertNotNil(sut.state.errorMessage)
        XCTAssertNil(item("wish-trip")?.nextStep)
        XCTAssertEqual(item("wish-trip")?.stepProgress?.doneCount, 4)
        XCTAssertEqual(item("wish-trip")?.wish.isSuccess, false)
        XCTAssertNil(sut.state.sheet)
    }

    // MARK: TC-9

    func test_GH142_TC9_아이패드옆상세열이같은위시면_칩체크뒤상세가다시읽도록알린다() {
        // Given
        let wish = tripWish(doneCount: 1)
        load(sut, wishes: [wish])
        repository.toggleStepResult = .success(toggled(wish, stepId: "step-1"))
        router.padSelection = PadWishSelection(id: "wish-trip", isFinished: false)
        let tokenBefore = router.wishesChangedToken

        // When
        sut.send(.tapNextStep(wish))

        // Then
        XCTAssertEqual(router.wishesChangedToken, tokenBefore + 1)
    }

    func test_GH142_TC9_옆상세열이다른위시면_알리지않는다() {
        // Given
        let wish = tripWish(doneCount: 1)
        load(sut, wishes: [wish])
        repository.toggleStepResult = .success(toggled(wish, stepId: "step-1"))
        router.padSelection = PadWishSelection(id: "other", isFinished: false)
        let tokenBefore = router.wishesChangedToken

        // When
        sut.send(.tapNextStep(wish))

        // Then
        XCTAssertEqual(router.wishesChangedToken, tokenBefore)
    }

    // MARK: TC-6

    func test_GH142_TC6_칩을누르면_check_next_step클릭로그가_category와함께1건전송된다() {
        // Given
        let wish = tripWish(doneCount: 0)
        load(sut, wishes: [wish])
        repository.toggleStepResult = .success(toggled(wish, stepId: "step-0"))

        // When
        sut.send(.tapNextStep(wish))

        // Then
        let events = events(objectId: "check_next_step")
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.name, .click)
        XCTAssertEqual(events.first?.screen, .home)
        XCTAssertEqual(events.first?.parameters[ParameterName.objectType.rawValue] as? String, "button")
        XCTAssertEqual(events.first?.parameters[ParameterName.category.rawValue] as? String, Category.wantToDo.rawValue)
    }

    func test_GH142_TC6_다음단계가없는싶이면_칩동작이무시되고_로그도없다() {
        // Given
        let wish = Wish(id: "no-steps", title: "책 읽기")
        load(sut, wishes: [wish])

        // When
        sut.send(.tapNextStep(wish))

        // Then
        XCTAssertTrue(repository.toggleStepCalls.isEmpty)
        XCTAssertTrue(events(objectId: "check_next_step").isEmpty)
    }
}
