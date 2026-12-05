import Foundation

/// 설정 줄 하나
enum SettingsRow: Equatable, Identifiable {
    case appLock(title: String, description: String, isOn: Bool)
    case notification(status: NotificationAuthorization?)
    /// "그날의 싶 알림" 켬/끔 (GH-131 R-8)
    case onThisDayNotification(isOn: Bool)
    case viewType(ViewType)
    /// 화면 모드 (GH-85 R-3)
    case appearance(AppAppearance)
    /// 시작 카테고리. nil 이면 마지막으로 본 카테고리 (GH-86 R-1)
    case startCategory(Category?)
    /// 지금 앱 언어 이름. 누르면 iOS 앱 설정 (GH-103 R-8)
    case language(String)
    case widgetGuide
    case controlGuide
    case rateApp
    case contact
    /// 개인정보 처리방침. 로그인·`sync_enabled`와 상관없이 늘 보인다 (GH-145 R-6)
    case privacyPolicy
    case license
    case version(String)

    var id: String {
        switch self {
        case .appLock: return "app_lock"
        case .notification: return "notification"
        case .onThisDayNotification: return "on_this_day_notification"
        case .viewType: return "view_type"
        case .appearance: return "appearance"
        case .startCategory: return "start_category"
        case .language: return "language"
        case .widgetGuide: return "widget_guide"
        case .controlGuide: return "control_guide"
        case .rateApp: return "rate_app"
        case .contact: return "contact"
        case .privacyPolicy: return "privacy_policy"
        case .license: return "license"
        case .version: return "version"
        }
    }
}

struct SettingsGroup: Equatable, Identifiable {
    let title: String
    let rows: [SettingsRow]

    var id: String { title }
}

/// 설정 탭 줄 목록 (GH-64 R-24 ~ R-28, TC-17). 생체 인증 종류에 따라 잠금 줄 이름이 바뀐다
enum SettingsMenuBuilder {
    static func groups(
        biometry: AppLockBiometry,
        isAppLockEnabled: Bool,
        notificationStatus: NotificationAuthorization?,
        isOnThisDayNotificationOn: Bool = true,
        viewType: ViewType,
        appearance: AppAppearance = .system,
        startCategory: Category? = nil,
        language: String? = nil,
        version: String,
        isRateAppAvailable: Bool = true,
        isContactAvailable: Bool = true
    ) -> [SettingsGroup] {
        // 연결할 값이 없는 줄은 눌러도 반응이 없으니 아예 보이지 않는다 (GH-77 R-4)
        let infoRows: [SettingsRow] = [
            isRateAppAvailable ? .rateApp : nil,
            isContactAvailable ? .contact : nil,
            .privacyPolicy,
            .license,
            .version(version)
        ].compactMap { $0 }
        return
        [
            SettingsGroup(title: Strings.Settings.Group.lockNotification, rows: [
                .appLock(
                    title: lockTitle(biometry: biometry),
                    description: lockDescription(biometry: biometry),
                    isOn: isAppLockEnabled
                ),
                .notification(status: notificationStatus),
                .onThisDayNotification(isOn: isOnThisDayNotificationOn)
            ]),
            SettingsGroup(title: Strings.Settings.Group.view, rows: [
                .viewType(viewType),
                .startCategory(startCategory),
                .appearance(appearance),
                language.map(SettingsRow.language)
            ].compactMap { $0 }),
            SettingsGroup(title: Strings.Settings.Group.quickWrite, rows: [
                .widgetGuide,
                .controlGuide
            ]),
            SettingsGroup(title: Strings.Settings.Group.info, rows: infoRows)
        ]
    }

    /// "Face ID로 잠그기" / "Touch ID로 잠그기" / "암호로 잠그기" (R-25)
    static func lockTitle(biometry: AppLockBiometry) -> String {
        switch biometry {
        case .faceID, .touchID:
            return Strings.Settings.Lock.titleFormat(biometry.name)
        case .passcode:
            return Strings.Settings.Lock.titlePasscode
        }
    }

    static func lockDescription(biometry: AppLockBiometry) -> String {
        switch biometry {
        case .faceID, .touchID:
            return Strings.Settings.Lock.descriptionFormat(biometry.name)
        case .passcode:
            return Strings.Settings.Lock.descriptionPasscode
        }
    }
}
