import Foundation

extension AppRouter {
    /// 상세 ⋯ "홈 화면에 두는 법" 안내를 보고 위젯을 만든 뒤 바로 누르면, 남아 있던 안내가 링크를 막는다(GH-50).
    /// 안내는 읽기만 하는 화면이라 닫아도 잃는 게 없으니, 맨 위가 안내일 때만 닫고 링크를 연다 (GH-216 R-5)
    /// - Returns: 닫아서 링크를 열 수 있게 됐으면 true
    func closeWidgetGuide(for deepLink: WidgetDeepLink) -> Bool {
        switch deepLink {
        case .wish(_, source: .photoWidget), .home(source: .photoWidget):
            break
        default:
            return false
        }
        guard presentedModalCount == 0, writeCategory == nil, !isEditingDetail else { return false }
        if isRegularLayout, padSectionPath.last == .widgetGuide {
            padSectionPath = []
        } else if path(for: selectedTab).last == .widgetGuide {
            setPath([], for: selectedTab)
        }
        return !isShowingAboveRoot
    }
}
