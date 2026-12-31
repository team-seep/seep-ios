import SwiftUI

/// 작성·수정 폼을 여는 방식 (GH-64 P2)
enum WishFormMode: Identifiable, Equatable {
    case add(Category)
    case edit(Wish)

    var id: String {
        switch self {
        case .add(let category): return "add-" + category.rawValue
        case .edit(let wish): return "edit-" + wish.id
        }
    }

    static func == (lhs: WishFormMode, rhs: WishFormMode) -> Bool {
        lhs.id == rhs.id
    }
}

/// 폼에서 키보드로 입력하는 칸
enum WishFormField: Hashable {
    case title
    case targetAmount
    case link
    case memo
    case hashtag
    /// 예산 항목 줄의 이름 칸 (GH-181). 값은 항목 id
    case budgetItemTitle(String)
    case budgetItemAmount(String)
}

/// 작성 화면 (GH-70 R-10). 빈 문서를 전체 화면으로 띄운다.
/// `onFinish`는 저장한 위시(닫기면 nil)를 넘기고, 화면 닫기는 띄운 쪽이 한다
struct WishFormScreen: View {
    let mode: WishFormMode
    let onFinish: (Wish?) -> Void

    @State private var viewModel: WishFormViewModel

    /// - Parameters:
    ///   - previousWishId: "이어서 적기"로 열었으면 앞 위시 id (GH-84 R-2)
    ///   - companions: 미리 넣어 둘 함께할 사람. 사람별 모아보기에서 열었을 때 (GH-122 R-6)
    ///   - deadline: 미리 넣어 둘 날짜 기한. 싶 달력에서 열었을 때 (GH-207 R-8)
    ///   - howTo: 친구가 보낸 방법 링크로 열었을 때 채울 내용 (GH-221 R-12)
    init(
        mode: WishFormMode,
        previousWishId: String? = nil,
        companions: [WishCompanion] = [],
        deadline: Date? = nil,
        howTo: HowToPlan? = nil,
        onFinish: @escaping (Wish?) -> Void
    ) {
        self.mode = mode
        self.onFinish = onFinish
        _viewModel = State(initialValue: WishFormViewModel(config: .init(
            mode: mode,
            previousWishId: previousWishId,
            companions: companions,
            deadline: deadline,
            howTo: howTo
        )))
    }

    /// 테스트·프리뷰에서 ViewModel 을 넣는다
    init(mode: WishFormMode, viewModel: WishFormViewModel, onFinish: @escaping (Wish?) -> Void) {
        self.mode = mode
        self.onFinish = onFinish
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        NavigationStack {
            WishDocumentEditor(viewModel: viewModel, onFinish: onFinish)
                .toolbar { WishDocumentToolbar(viewModel: viewModel) }
        }
    }
}
