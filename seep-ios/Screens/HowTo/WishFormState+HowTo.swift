import Foundation

extension WishFormViewModel.State {
    /// 친구가 보낸 방법을 새 문서에 채운다 (GH-221 R-12 ~ R-14). 날짜·알림은 채우지 않고, 단계는 모두 체크하지 않은 채다
    mutating func fill(with plan: HowToPlan) {
        emoji = plan.emoji
        title = plan.title
        steps = plan.steps.enumerated().map { WishStep(title: $1, order: $0) }
        if !steps.isEmpty { revealedBlocks.insert(.steps) }
        if let budget = plan.budget {
            currency = budget.currency
            targetAmount = budget.total
            targetAmountText = AmountFormatter.inputText(from: budget.total, currency: budget.currency)
            budgetItems = budget.items.enumerated().map { order, item in
                WishFormBudgetItem(
                    item: WishBudgetItem(title: item.title, amount: item.amount, order: order),
                    currency: budget.currency
                )
            }
            // 목표 금액·예산은 같은 값이라 둘 다 펼친다 (GH-181 R-10)
            revealedBlocks.formUnion([.targetAmount, .budget])
        }
        place = plan.place
        if let word = plan.word {
            memo = "💬 " + word
            revealedBlocks.insert(.memo)
        }
    }
}
