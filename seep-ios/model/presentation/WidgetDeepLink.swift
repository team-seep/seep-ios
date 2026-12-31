import Foundation

/// 위젯·컨트롤 링크(`widget://…`). 위젯·컨트롤은 이 타입으로 URL 을 만들고, 앱은 같은 타입으로 읽는다 (GH-47 R-11, GH-48 R-9, GH-49 R-6).
/// 적금 계획 알림(GH-121)도 누르면 같은 링크로 위시 상세를 연다
/// App Store 인앱 이벤트 링크(`seep://challenge…`, 개발 앱 `seep-dev://`)도 같은 타입으로 읽는다 (GH-166 R-13)
enum WidgetDeepLink: Equatable {
    /// 바로 적기 위젯·싶 적기 컨트롤·단축어 → 작성 화면. `widget://add?category=…&source=…`
    case add(Category, source: Source? = nil)
    /// 잠금화면 D-day 위젯·체크 위젯의 위시 줄·적금 계획 알림 → 위시 상세. `widget://wish?id=…&source=…`
    case wish(id: String, source: Source?)
    /// 홈만 연다. `widget://home?source=…`
    case home(source: Source?)
    /// 새해 챌린지 화면. `seep://challenge?source=app_event` (GH-166 R-13)
    case challenge(source: Source?)
    /// 같이 이루기 초대 수락 화면 (GH-201). 유니버설 링크 `https://{host}/t/{token}` 또는 웹페이지 "앱에서 열기"의 `seep://together?token=…`
    case together(token: String)
    /// 친구가 이룬 방법 링크 (GH-221). 유니버설 링크 `https://{host}/r#{code}` 또는 웹페이지 "나도 해 볼래요"의 `seep://how-to?code=…`.
    /// 위젯도 이 파일을 쓰므로 내용은 풀지 않고 글자 그대로 넘긴다(`HowToLink.decode`)
    case howTo(code: String)

    /// 어디서 열렸는지. 앱이 클릭 로그로 남긴다
    enum Source: String {
        case lockscreenDday = "lockscreen_dday"
        case lockscreenRemain = "lockscreen_remain"
        case checkWidget = "check_widget"
        /// 싶 적기 컨트롤(제어 센터·잠금화면·동작 버튼) (GH-49)
        case control
        /// 단축어·Siri·Spotlight (GH-49)
        case shortcut
        /// 적금 계획 넣는 날 로컬 알림 (GH-121)
        case savingPlanNotification = "saving_plan_notification"
        /// 근처 알림을 눌러 연 위시 상세 (GH-126 R-8). 위시가 이뤄졌거나 지워졌으면 홈을 연다
        case nearbyAlert = "nearby_alert"
        /// App Store 인앱 이벤트 (GH-166)
        case appEvent = "app_event"
        /// 이룬 날이 돌아온 날 "n년 전 오늘" 로컬 알림 (GH-131 R-6)
        case onThisDayNotification = "on_this_day_notification"
    }

    static let scheme = "widget"

    /// 앱에 등록한 URL 스킴(Info.plist `CFBundleURLSchemes` = 빌드 설정 `APP_URL_SCHEME`). 두 앱을 같이 깔아도 겹치지 않게 개발 앱은 따로 쓴다 (GH-166 R-13).
    /// 개발 전용 타깃(seep-ios-dev)은 Release 로 아카이브해도 개발 앱이라 `DEV_APP`도 본다
    static var appScheme: String {
        #if DEBUG || DEV_APP
        return "seep-dev"
        #else
        return "seep"
        #endif
    }

    /// 초대 링크 도메인. 빌드 설정 `TOGETHER_LINK_HOST`(엔타이틀먼트 `applinks:`)와 같아야 한다 (GH-201)
    static var togetherHost: String {
        #if DEBUG || DEV_APP
        return "seep-dev.web.app"
        #else
        return "seep-ios.web.app"
        #endif
    }

    static func isTogetherToken(_ text: String) -> Bool {
        text.count == 22 && text.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) }
    }

    /// 읽을 수 있는 앱 스킴. 시스템은 등록한 스킴으로만 앱을 열지만, 맡아 둔 링크를 읽을 때는 둘 다 받는다
    private static let appSchemes: Set<String> = ["seep", "seep-dev"]

    init?(string: String) {
        guard let components = URLComponents(string: string),
              let scheme = components.scheme else { return nil }
        if scheme == "https" {
            self.init(universalLink: components)
            return
        }
        if Self.appSchemes.contains(scheme) {
            self.init(appLink: components)
            return
        }
        guard scheme == Self.scheme else { return nil }
        let queryItems = components.queryItems ?? []
        let query: (String) -> String? = { name in
            queryItems.first(where: { $0.name == name })?.value
        }
        let source = query("source").flatMap(Source.init(rawValue:))

        switch components.host {
        case "add":
            guard let category = query("category").flatMap(Category.init(rawValue:)) else { return nil }
            self = .add(category, source: source)

        case "wish":
            guard let id = query("id"), !id.isEmpty else { return nil }
            self = .wish(id: id, source: source)

        case "home":
            self = .home(source: source)

        default:
            return nil
        }
    }

    /// `https://seep-ios.web.app/t/{token}` (GH-201), `/r#{code}` (GH-221). 엔타이틀먼트에 적은 도메인만 앱으로 온다
    private init?(universalLink components: URLComponents) {
        let path = components.path.split(separator: "/").map(String.init)
        guard components.host == Self.togetherHost else { return nil }
        if path == ["r"] {
            self = .howTo(code: components.fragment ?? "")
            return
        }
        guard path.count == 2, path[0] == "t", Self.isTogetherToken(path[1]) else { return nil }
        self = .together(token: path[1])
    }

    /// 앱 스킴 링크. 새해 챌린지(GH-166 R-13)와 같이 이루기 초대(GH-201)
    private init?(appLink components: URLComponents) {
        let source = components.queryItems?.first(where: { $0.name == "source" })?.value.flatMap(Source.init(rawValue:))
        switch components.host {
        case "challenge":
            self = .challenge(source: source)
        case "together":
            guard let token = components.queryItems?.first(where: { $0.name == "token" })?.value,
                  Self.isTogetherToken(token) else { return nil }
            self = .together(token: token)
        case "how-to":
            self = .howTo(code: components.queryItems?.first(where: { $0.name == "code" })?.value ?? "")
        default:
            return nil
        }
    }

    var source: Source? {
        switch self {
        case .add(_, let source), .wish(_, let source), .home(let source), .challenge(let source):
            return source
        case .together, .howTo:
            return nil
        }
    }

    var url: URL? {
        var components = URLComponents()
        components.scheme = Self.scheme
        var queryItems: [URLQueryItem] = []

        switch self {
        case .add(let category, let source):
            components.host = "add"
            queryItems.append(URLQueryItem(name: "category", value: category.rawValue))
            if let source {
                queryItems.append(URLQueryItem(name: "source", value: source.rawValue))
            }

        case .wish(let id, let source):
            components.host = "wish"
            queryItems.append(URLQueryItem(name: "id", value: id))
            if let source {
                queryItems.append(URLQueryItem(name: "source", value: source.rawValue))
            }

        case .home(let source):
            components.host = "home"
            if let source {
                queryItems.append(URLQueryItem(name: "source", value: source.rawValue))
            }

        case .challenge(let source):
            components.scheme = Self.appScheme
            components.host = "challenge"
            if let source {
                queryItems.append(URLQueryItem(name: "source", value: source.rawValue))
            }

        case .together(let token):
            components.scheme = Self.appScheme
            components.host = "together"
            queryItems.append(URLQueryItem(name: "token", value: token))

        case .howTo(let code):
            components.scheme = Self.appScheme
            components.host = "how-to"
            queryItems.append(URLQueryItem(name: "code", value: code))
        }
        components.queryItems = queryItems.isEmpty ? nil : queryItems
        return components.url
    }
}
