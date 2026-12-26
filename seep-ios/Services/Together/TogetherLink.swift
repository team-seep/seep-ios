import Foundation

/// 초대 링크 (GH-201). 유니버설 링크 `https://{host}/t/{token}`이고, 메신저 안 브라우저처럼 유니버설 링크가 안 열리는 곳을 위해
/// 웹페이지의 "앱에서 열기"는 앱 스킴 `seep://together?token=…`을 쓴다
enum TogetherLink {
    static var host: String { WidgetDeepLink.togetherHost }

    static func url(token: String) -> URL? {
        URL(string: "https://\(host)/t/\(token)")
    }

    static func makeToken() -> String {
        let characters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789")
        var generator = SystemRandomNumberGenerator()
        return String((0..<22).compactMap { _ in characters.randomElement(using: &generator) })
    }
}
