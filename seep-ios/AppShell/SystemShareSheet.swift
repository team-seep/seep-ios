import UIKit

/// 시스템 공유 시트를 띄운다. View 만 부르고, UIKit 은 이 파일에만 둔다 (GH-201)
///
/// SwiftUI `ShareLink`는 누르기 전에 공유할 값이 있어야 한다. 초대 링크는 버튼을 누른 뒤 서버에 만들어지므로
/// `UIActivityViewController`를 직접 연다 (RULES.md R1 예외)
@MainActor
enum SystemShareSheet {
    static func present(url: URL) {
        present(items: [url])
    }

    /// 문구와 링크를 한 글로 보낸다. 따로 넣으면 둘 중 하나만 받는 앱이 있다 (GH-221 R-7)
    static func present(text: String) {
        present(items: [text])
    }

    private static func present(items: [Any]) {
        // 빠르게 두 번 눌러도 공유 시트는 하나만 띄운다
        guard let presenter = topViewController(), !(presenter is UIActivityViewController) else { return }
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        // 아이패드는 팝오버라 붙일 곳이 있어야 한다. 없으면 크래시한다
        if let popover = controller.popoverPresentationController {
            popover.sourceView = presenter.view
            popover.sourceRect = CGRect(x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 0, height: 0)
            popover.permittedArrowDirections = []
        }
        presenter.present(controller, animated: true)
    }

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        var top = scene?.windows.first(where: \.isKeyWindow)?.rootViewController
        while let next = top?.presentedViewController, !next.isBeingDismissed {
            top = next
        }
        return top
    }
}
