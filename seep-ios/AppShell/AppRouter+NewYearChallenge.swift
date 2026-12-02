import Foundation

extension AppRouter {
    /// 새해 챌린지 "내가 담은 위시"에서 위시를 연다 (GH-178).
    /// 아이폰은 챌린지 위에 쌓는다. 아이패드는 상세 열이 한 화면만 보여 주므로(GH-166 TC-20) 위젯·알림 링크처럼
    /// 그 위시의 사이드바 항목을 고르고 상세 열에 연다. 내 위시는 카테고리가 섞여 있어 지금 목록과 다를 수 있기 때문이다.
    /// 챌린지는 옆 목록 열의 챌린지 카드로 다시 연다
    func openWishFromNewYearChallenge(id: String, isFinished: Bool, category: Category) {
        guard isRegularLayout else {
            push(.wishDetail(id: id, isFinished: isFinished))
            return
        }
        selectPadSection(isFinished ? .finished : .category(category))
        padSelection = PadWishSelection(id: id, isFinished: isFinished)
    }
}
