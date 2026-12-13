import Foundation

/// 위시의 예산 항목 한 줄 (GH-181). "항공권 320,000원"처럼 이름과 금액을 적고, 항목 합계가 목표 금액이 된다.
/// 금액은 위시 통화(`Wish.currency`)의 최소 단위 정수다
struct WishBudgetItem: Equatable, Hashable, Identifiable {
    /// 위시 하나에 적을 수 있는 최대 항목 수 (R-9)
    static let maxCount = 10
    /// 항목 이름 최대 글자 수 (R-9)
    static let titleMaxLength = 20

    let id: String
    var title: String
    var amount: Int
    /// 적은 순서 (R-3)
    var order: Int

    init(id: String = UUID().uuidString, title: String, amount: Int, order: Int) {
        self.id = id
        self.title = title
        self.amount = amount
        self.order = order
    }

    /// 저장할 수 있는 항목인지 — 이름과 금액이 모두 있어야 한다 (R-3)
    var isComplete: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && amount > 0
    }

    /// 항목 금액 합계 (R-2). 항목마다 상한이 있어도 10개를 더하면 넘을 수 있어, 목표 금액 상한(`WishSaving.maxAmount`)으로 자른다
    static func total(_ items: [WishBudgetItem]) -> Int {
        min(items.reduce(0) { $0 + $1.amount }, WishSaving.maxAmount)
    }
}

extension Wish {
    /// 예산 항목 합계. 항목이 없으면 0 (GH-181)
    var budgetTotal: Int {
        WishBudgetItem.total(budgetItems)
    }

    /// 예산을 보이는 카테고리 — 가고·하고 싶은 것. 갖고 싶은 것은 목표 금액만 쓰고 항목은 숨긴다 (R-1, R-6)
    var usesBudget: Bool {
        category != .wantToGet
    }

    /// 목표 금액을 항목 합계로 다시 맞춰야 하는지. 구버전 앱이 가고·하고 위시를 고치며 목표 금액을 0으로 덮는 경우만 고친다 (R-11, 설계 §6.4).
    /// 0 이 아닌 어긋남은 위시와 항목이 다른 배치로 도착한 사이일 수 있어, 옛 항목 쪽으로 되돌리지 않는다
    var needsBudgetTargetAlignment: Bool {
        usesBudget && targetAmount == 0 && budgetTotal > 0
    }
}
