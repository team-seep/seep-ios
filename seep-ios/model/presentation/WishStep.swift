import Foundation

struct WishStep: Equatable, Hashable {
    static let maxCount = 10
    static let maxTitleLength = 30

    let id: String
    var title: String
    var isDone: Bool
    let order: Int
    /// 같이 하는 단계를 체크한 사람. 혼자 싶이거나 체크 전이면 nil (GH-201)
    var checker: WishStepChecker?

    init(
        id: String = UUID().uuidString,
        title: String,
        isDone: Bool = false,
        order: Int,
        checker: WishStepChecker? = nil
    ) {
        self.id = id
        self.title = title
        self.isDone = isDone
        self.order = order
        self.checker = checker
    }

    /// 다음에 할 단계: 체크 안 한 단계 중 order 가 가장 작은 것. 없으면 nil (위젯 GH-48 R-3, 홈 GH-142 R-1)
    static func next(in steps: [WishStep]) -> WishStep? {
        steps.filter { !$0.isDone }.min { $0.order < $1.order }
    }
}

/// 단계 진행도. 단계가 없으면 표시하지 않으므로 nil 이 된다.
struct WishStepProgress: Equatable, Hashable {
    let doneCount: Int
    let totalCount: Int

    var ratio: Double {
        Double(doneCount) / Double(totalCount)
    }

    init?(steps: [WishStep]) {
        guard steps.isEmpty == false else { return nil }
        self.doneCount = steps.filter(\.isDone).count
        self.totalCount = steps.count
    }
}
