import XCTest

@testable import seep_ios

/// 작성·수정 문서의 예산 블록 (GH-181 R-1~R-3, R-6, R-9, R-10)
final class WishBudgetFormFeatureTests: WishFormFeatureTestCase {
    /// 항목 줄을 하나 더해 이름·금액을 적는다
    private func addItem(_ viewModel: WishFormViewModel, title: String, amount: String) {
        viewModel.send(.tapAddBudgetItem)
        guard let id = viewModel.state.budgetItems.last?.id else { return XCTFail("항목 줄이 없다") }
        viewModel.send(.inputBudgetItemTitle(id: id, title))
        viewModel.send(.inputBudgetItemAmount(id: id, amount))
    }

    /// 예산 블록을 꺼내면 생기는 빈 줄을 지우고 항목을 적는다
    private func makeBudgetWrite(category: seep_ios.Category = .wantToGo) -> WishFormViewModel {
        let viewModel = makeWrite(category: category)
        viewModel.send(.selectCurrency(AmountFormatter.krw))
        viewModel.send(.tapChip(.budget))
        if let empty = viewModel.state.budgetItems.first { viewModel.send(.deleteBudgetItem(id: empty.id)) }
        return viewModel
    }

    private var jejuItems: [WishBudgetItem] {
        [
            WishBudgetItem(id: "b1", title: "항공권", amount: 320_000, order: 0),
            WishBudgetItem(id: "b2", title: "숙소", amount: 900_000, order: 1),
            WishBudgetItem(id: "b3", title: "렌터카", amount: 450_000, order: 2)
        ]
    }

    private func jejuWish(category: seep_ios.Category = .wantToGo) -> Wish {
        Wish(id: "w1", category: category, title: "제주도 한 달 살기", targetAmount: 1_670_000, budgetItems: jejuItems)
    }

    // MARK: TC-1

    func test_GH181_TC1_가고하고싶어요는_예산칩이있고_갖고싶어요로바꾸면_목표금액칩만있다() {
        // Given
        let viewModel = makeViewModel(mode: .add(.wantToGo))

        // Then
        XCTAssertTrue(viewModel.chips.contains(.budget))
        XCTAssertFalse(viewModel.chips.contains(.targetAmount))
        XCTAssertTrue(makeViewModel(mode: .add(.wantToDo)).chips.contains(.budget))

        // When
        viewModel.send(.selectCategory(.wantToGet))

        // Then
        XCTAssertTrue(viewModel.chips.contains(.targetAmount))
        XCTAssertFalse(viewModel.chips.contains(.budget))
    }

    func test_GH181_TC1_예산칩을누르면_블록이펼쳐지고_빈항목한줄의이름칸에커서가간다() {
        // Given
        let viewModel = makeViewModel(mode: .add(.wantToGo))

        // When
        viewModel.send(.tapChip(.budget))

        // Then
        XCTAssertEqual(viewModel.visibleBlocks, [.budget])
        XCTAssertEqual(viewModel.state.budgetItems.count, 1)
        XCTAssertEqual(viewModel.route, .focus(.budgetItemTitle(viewModel.state.budgetItems[0].id)))
        XCTAssertFalse(viewModel.chips.contains(.budget))
        let addBlock = clickEvents(objectId: .addBlock).first
        XCTAssertEqual(addBlock?.extraParameters?[.block] as? String, "budget")
    }

    // MARK: TC-2

    func test_GH181_TC2_항목세개를적고저장하면_목표금액이합계이고_항목이적은순서로저장된다() {
        // Given
        let viewModel = makeBudgetWrite()
        addItem(viewModel, title: "항공권", amount: "320000")
        addItem(viewModel, title: "숙소", amount: "900000")
        addItem(viewModel, title: "렌터카", amount: "450000")

        // Then: 합계 칸은 항목 합이고 고칠 수 없다
        XCTAssertTrue(viewModel.state.isBudgetTotalAuto)
        XCTAssertEqual(viewModel.state.targetAmount, 1_670_000)
        viewModel.send(.inputTargetAmount("1"))
        XCTAssertEqual(viewModel.state.targetAmount, 1_670_000)

        // When
        viewModel.send(.tapSave)

        // Then
        let saved = wishRepository.addedWishes.first
        XCTAssertEqual(saved?.targetAmount, 1_670_000)
        XCTAssertEqual(saved?.budgetItems.map(\.title), ["항공권", "숙소", "렌터카"])
        XCTAssertEqual(saved?.budgetItems.map(\.amount), [320_000, 900_000, 450_000])
        XCTAssertEqual(saved?.budgetItems.map(\.order), [0, 1, 2])
    }

    // MARK: TC-3

    func test_GH181_TC3_항목없이합계만적고저장하면_목표금액만저장된다() {
        // Given
        let viewModel = makeBudgetWrite(category: .wantToDo)
        XCTAssertFalse(viewModel.state.isBudgetTotalAuto)

        // When
        viewModel.send(.inputTargetAmount("500000"))
        viewModel.send(.tapSave)

        // Then
        let saved = wishRepository.addedWishes.first
        XCTAssertEqual(saved?.category, .wantToDo)
        XCTAssertEqual(saved?.targetAmount, 500_000)
        XCTAssertEqual(saved?.budgetItems, [])
    }

    // MARK: TC-6

    func test_GH181_TC6_수정에서숙소금액을바꾸고한항목을지우면_합계가새합계로바뀐다() {
        // Given
        let viewModel = makeEdit(jejuWish())
        XCTAssertTrue(viewModel.visibleBlocks.contains(.budget))
        XCTAssertEqual(viewModel.state.budgetItems.map(\.amountText), ["320,000", "900,000", "450,000"])

        // When
        viewModel.send(.inputBudgetItemAmount(id: "b2", "700000"))
        viewModel.send(.deleteBudgetItem(id: "b3"))
        viewModel.send(.tapSave)

        // Then
        XCTAssertEqual(viewModel.state.targetAmount, 1_020_000)
        let saved = wishRepository.updatedWishes.first
        XCTAssertEqual(saved?.targetAmount, 1_020_000)
        XCTAssertEqual(saved?.budgetItems.map(\.id), ["b1", "b2"])
        XCTAssertEqual(saved?.budgetItems.map(\.amount), [320_000, 700_000])
    }

    func test_GH181_TC6_항목을모두지우면_합계칸을다시직접고칠수있고_마지막합계가남는다() {
        // Given
        let viewModel = makeEdit(jejuWish())

        // When
        for id in ["b1", "b2", "b3"] { viewModel.send(.deleteBudgetItem(id: id)) }

        // Then
        XCTAssertFalse(viewModel.state.isBudgetTotalAuto)
        XCTAssertEqual(viewModel.state.targetAmount, 450_000)
        viewModel.send(.inputTargetAmount("2000000"))
        XCTAssertEqual(viewModel.state.targetAmount, 2_000_000)
    }

    // MARK: TC-7

    func test_GH181_TC7_이름만있거나금액만있는항목은_합계와저장에서빠진다() {
        // Given
        let viewModel = makeBudgetWrite()
        addItem(viewModel, title: "항공권", amount: "320000")
        addItem(viewModel, title: "숙소", amount: "")
        addItem(viewModel, title: "   ", amount: "50000")

        // When
        viewModel.send(.tapSave)

        // Then
        XCTAssertEqual(viewModel.state.targetAmount, 320_000)
        let saved = wishRepository.addedWishes.first
        XCTAssertEqual(saved?.budgetItems.map(\.title), ["항공권"])
        XCTAssertEqual(saved?.targetAmount, 320_000)
    }

    func test_GH181_TC7_항목합계는_목표금액상한을넘지않는다() {
        // Given
        let items = (0..<2).map { WishBudgetItem(title: "항목\($0)", amount: WishSaving.maxAmount, order: $0) }

        // When / Then
        XCTAssertEqual(WishBudgetItem.total(items), WishSaving.maxAmount)
    }

    func test_GH181_TC7_항목이름은20자까지_항목은10개까지다() {
        // Given
        let viewModel = makeBudgetWrite()
        addItem(viewModel, title: String(repeating: "가", count: 25), amount: "1000")

        // Then
        XCTAssertEqual(viewModel.state.budgetItems.first?.title.count, WishBudgetItem.titleMaxLength)

        // When
        for _ in 0..<15 { viewModel.send(.tapAddBudgetItem) }

        // Then
        XCTAssertEqual(viewModel.state.budgetItems.count, WishBudgetItem.maxCount)
        XCTAssertFalse(viewModel.state.isAddBudgetItemEnabled)
    }

    // MARK: TC-9

    func test_GH181_TC9_수정에서갖고싶어요로바꿔저장하면_목표금액은남고_항목은지우지않고숨긴다() {
        // Given
        let viewModel = makeEdit(jejuWish())

        // When
        viewModel.send(.selectCategory(.wantToGet))

        // Then
        XCTAssertEqual(viewModel.visibleBlocks, [.targetAmount])
        XCTAssertEqual(viewModel.state.targetAmountText, "1,670,000")

        // When
        viewModel.send(.tapSave)

        // Then
        let saved = wishRepository.updatedWishes.first
        XCTAssertEqual(saved?.category, .wantToGet)
        XCTAssertEqual(saved?.targetAmount, 1_670_000)
        XCTAssertEqual(saved?.budgetItems.map(\.id), ["b1", "b2", "b3"])
    }

    func test_GH181_TC9_갖고싶어요에서다시가고싶어요로바꾸면_숨겨둔항목과합계가보인다() {
        // Given: 갖고 싶어요로 바뀐 위시(항목 숨김)
        let viewModel = makeEdit(jejuWish(category: .wantToGet))
        XCTAssertEqual(viewModel.visibleBlocks, [.targetAmount])

        // When
        viewModel.send(.selectCategory(.wantToGo))

        // Then
        XCTAssertEqual(viewModel.visibleBlocks, [.budget])
        XCTAssertEqual(viewModel.state.budgetItems.map(\.id), ["b1", "b2", "b3"])
        XCTAssertEqual(viewModel.state.targetAmount, 1_670_000)
    }

    func test_GH181_TC9_갖고싶어요에서적은목표금액은_하고싶어요로바꿔저장해도남는다() {
        // Given: R-6 — 갖고 → 가고·하고로 바꿔도 목표 금액은 남는다 (GH-16 R-1 의 0 으로 저장을 바꾼다)
        let viewModel = makeWrite(category: .wantToGet, title: "에어팟 맥스")
        viewModel.send(.selectCurrency(AmountFormatter.krw))
        viewModel.send(.tapChip(.targetAmount))
        viewModel.send(.inputTargetAmount("769000"))

        // When
        viewModel.send(.selectCategory(.wantToDo))

        // Then: 같은 값이 예산 블록의 합계로 보인다
        XCTAssertEqual(viewModel.visibleBlocks, [.budget])

        // When
        viewModel.send(.tapSave)

        // Then
        XCTAssertEqual(wishRepository.addedWishes.first?.targetAmount, 769_000)
    }

    func test_GH181_TC9_새로적다가갖고싶어요로바꿔저장하면_적던항목은저장하지않는다() {
        // Given
        let viewModel = makeBudgetWrite()
        addItem(viewModel, title: "항공권", amount: "320000")

        // When
        viewModel.send(.selectCategory(.wantToGet))
        viewModel.send(.tapSave)

        // Then: R-10
        let saved = wishRepository.addedWishes.first
        XCTAssertEqual(saved?.budgetItems, [])
        XCTAssertEqual(saved?.targetAmount, 320_000)
    }

    // MARK: TC-14

    func test_GH181_TC14_항목추가를누르면_add_budget_item로그가category와함께한번간다() {
        // Given
        let viewModel = makeBudgetWrite(category: .wantToDo)

        // When
        viewModel.send(.tapAddBudgetItem)

        // Then
        let events = clickEvents(objectId: .addBudgetItem)
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.screen, .write)
        XCTAssertEqual(events.first?.extraParameters?[.category] as? String, seep_ios.Category.wantToDo.rawValue)
    }

    func test_GH181_TC14_수정문서에서는_screen이wish_edit이다() {
        // Given
        let viewModel = makeEdit(jejuWish())

        // When
        viewModel.send(.tapAddBudgetItem)

        // Then
        XCTAssertEqual(clickEvents(objectId: .addBudgetItem).first?.screen, .wishEdit)
    }

    // MARK: TC-17

    func test_GH181_TC17_예산블록만꺼내고합계를적지않으면_목표금액0으로저장된다() {
        // Given
        let viewModel = makeWrite(category: .wantToGo)
        viewModel.send(.tapChip(.budget))

        // When
        viewModel.send(.tapSave)

        // Then
        let saved = wishRepository.addedWishes.first
        XCTAssertEqual(saved?.targetAmount, 0)
        XCTAssertEqual(saved?.budgetItems, [])
    }

    // MARK: R-3 블록 지우기

    func test_GH181_TC6_블록지우기는_항목전부와목표금액을지운다() {
        // Given
        let viewModel = makeEdit(jejuWish())

        // When
        viewModel.send(.removeBlock(.budget))
        viewModel.send(.tapSave)

        // Then
        XCTAssertTrue(viewModel.chips.contains(.budget))
        let saved = wishRepository.updatedWishes.first
        XCTAssertEqual(saved?.targetAmount, 0)
        XCTAssertEqual(saved?.budgetItems, [])
    }

    func test_GH181_TC2_통화를바꾸면_항목금액도새통화로다시읽고_합계를맞춘다() {
        // Given
        let viewModel = makeBudgetWrite()
        addItem(viewModel, title: "항공권", amount: "320")

        // When
        viewModel.send(.selectCurrency("USD"))

        // Then: USD 는 센트 단위
        XCTAssertEqual(viewModel.state.budgetItems.first?.amount, 32_000)
        XCTAssertEqual(viewModel.state.targetAmount, 32_000)
    }
    func test_GH181_TC9_갖고싶어요에서목표금액블록을지워도_숨긴항목은남고_돌아오면예산블록이보인다() throws {
        // Given
        let viewModel = makeBudgetWrite(category: .wantToGo)
        viewModel.send(.tapAddBudgetItem)
        let id = try XCTUnwrap(viewModel.state.budgetItems.first?.id)
        viewModel.send(.inputBudgetItemTitle(id: id, "항공권"))
        viewModel.send(.inputBudgetItemAmount(id: id, "320000"))
        viewModel.send(.selectCategory(.wantToGet))

        // When
        viewModel.send(.removeBlock(.targetAmount))
        viewModel.send(.selectCategory(.wantToGo))

        // Then
        XCTAssertEqual(viewModel.state.budgetItems.map(\.title), ["항공권"])
        XCTAssertTrue(viewModel.visibleBlocks.contains(.budget))
        XCTAssertEqual(viewModel.state.targetAmount, 320_000)
    }
}
