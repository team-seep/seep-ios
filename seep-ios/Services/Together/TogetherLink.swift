import Foundation

/// 초대 링크 (GH-201). 유니버설 링크 `https://{host}/t/{token}`이고, 메신저 안 브라우저처럼 유니버설 링크가 안 열리는 곳을 위해
/// 웹페이지의 "앱에서 열기"는 앱 스킴 `seep://together?token=…`을 쓴다
enum TogetherLink {
    /// 빌드 설정 `TOGETHER_LINK_HOST`(엔타이틀먼트 `applinks:`)와 같아야 한다
    static var host: String {
        #if DEBUG || DEV_APP
        return "seep-dev.web.app"
        #else
        return "seep-ios.web.app"
        #endif
    }

    static func url(token: String) -> URL? {
        URL(string: "https://\(host)/t/\(token)")
    }

    static func makeToken() -> String {
        let characters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789")
        var generator = SystemRandomNumberGenerator()
        return String((0..<22).compactMap { _ in characters.randomElement(using: &generator) })
    }

    static func isToken(_ text: String) -> Bool {
        text.count == 22 && text.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) }
    }
}
