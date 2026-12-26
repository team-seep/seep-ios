import Foundation

/// 작성 화면을 마친 뒤 갈 곳. 본체가 600줄을 넘지 않게 따로 둔다 (R7)
extension AppRouter {
    /// 작성 화면이 닫혔다. 저장했으면 그 카테고리의 홈을 보여주고, 챌린지에서 열었으면 챌린지에 남는다 (GH-64 R-9, GH-166 R-9)
    func writeDidFinish(savedWish: Wish?) {
        let keepsCurrentScreen = writeKeepsCurrentScreen
        writeCategory = nil
        guard let savedWish else { return }
        if keepsCurrentScreen {
            wishesDidChange()
        } else {
            showSavedWish(category: savedWish.category)
        }
    }

    /// 작성을 마치면 그 카테고리의 홈을 보여준다 (GH-64 R-9, 아이패드는 사이드바 항목, GH-99)
    func showSavedWish(category: Category) {
        wishesDidChange()
        if isRegularLayout {
            selectPadSection(.category(category))
        } else {
            homeCategory = category
            select(.wish)
        }
    }
}
