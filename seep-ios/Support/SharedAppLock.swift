import Foundation

/// 앱 잠금(GH-46)을 켰는지를 App Group 에도 적어 둔 값. 공유 확장(GH-130 R-8)은 앱의 UserDefaults 를 못 읽어 이 값을 본다.
/// 앱이 잠금 설정을 바꿀 때(`Preference.isAppLockEnabled`)와 켜질 때 같이 적는다
final class SharedAppLock {
    static let shared = SharedAppLock()

    /// 개발 앱·운영 앱이 서로의 잠금 설정을 덮어쓰지 않게 빌드마다 키를 나눈다
    private static let key = "isAppLockEnabled." + Bundle.appGroupKeySuffix
    private let userDefaults: UserDefaults

    init(userDefaults: UserDefaults? = UserDefaults(suiteName: AppDatabase.appGroupIdentifier)) {
        self.userDefaults = userDefaults ?? .standard
    }

    var isEnabled: Bool {
        get { userDefaults.bool(forKey: Self.key) }
        set { userDefaults.set(newValue, forKey: Self.key) }
    }
}
