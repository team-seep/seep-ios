import Foundation

extension AppRouter {
    /// 새해 챌린지 화면에서 연다(내 위시 → 상세, GH-178). 아이패드 상세 열의 챌린지면 열을 바꾸지 않고 챌린지 위에 쌓아
    /// 뒤로 가면 챌린지로 돌아온다. 아이폰은 탭 스택에 쌓는다
    func pushFromNewYearChallenge(_ destination: AppDestination) {
        if isRegularLayout, padShowsNewYearChallenge, padSelection == nil {
            padChallengePath.append(destination)
        } else {
            push(destination)
        }
    }
}

extension AppDestination {
    var isWishDetail: Bool {
        if case .wishDetail = self { return true }
        return false
    }
}
