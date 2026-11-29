import FirebaseRemoteConfig

protocol RemoteConfigRepository {
    func fetchForceUpdateVersion() async -> Result<String, Error>
    /// 최신 값을 받아 적용한다. 실패하면 마지막으로 적용된 값이 그대로 남는다 (GH-34 R-9)
    func fetchAndActivate() async
    /// 마지막으로 적용된 연말 회고 노출 기간. 값이 없거나 틀리면 nil (GH-34 R-9)
    func fetchYearReviewPeriod() -> YearReviewPeriod?
    /// 마지막으로 적용된 새해 챌린지 설정. 값이 없거나 틀리면 nil (GH-166 R-1)
    func fetchNewYearChallenge() -> NewYearChallenge?
    /// 마지막으로 적용된 Realm 재이전 토큰. 비어 있으면 재이전하지 않는다 (GH-96 R-2)
    func fetchLegacyRealmReimportToken() -> String
    /// 로그인·동기화 킬 스위치. 마지막으로 적용된 값, 받은 적 없으면 false (GH-93 R-30)
    func fetchSyncEnabled() -> Bool
}

struct RemoteConfigRepositoryImpl: RemoteConfigRepository {
    enum Constant {
        static let timeout: TimeInterval = 1800
        static let yearReviewPeriodKey = "year_review_period"
        static let newYearChallengeKey = "newyear_challenge"
        static let legacyRealmReimportTokenKey = "legacy_realm_reimport_token"
        static let syncEnabledKey = "sync_enabled"
    }
    
    private let instance = RemoteConfig.remoteConfig()
    
    func fetchForceUpdateVersion() async -> Result<String, Error> {
        do {
            let fetchResult = try await instance.fetch(withExpirationDuration: Constant.timeout)
            
            switch fetchResult {
            case .success:
                let minimumVersion = instance["minimumVersion"].stringValue
                
                return .success(minimumVersion)
            default:
                return .failure(RemoteConfigError.fetchingFailed)
            }
        } catch {
            return .failure(error)
        }
    }
    
    func fetchAndActivate() async {
        _ = try? await instance.fetch(withExpirationDuration: Constant.timeout)
        _ = try? await instance.activate()
        // 처음 설치처럼 적용된 값이 없을 때 온 링크·숨은 카드를 다시 보게 알린다 (GH-166 R-14)
        await MainActor.run {
            RemoteConfigActivation.didActivate = true
            NotificationCenter.default.post(name: .remoteConfigDidActivate, object: nil)
        }
    }
    
    func fetchYearReviewPeriod() -> YearReviewPeriod? {
        #if DEBUG
        // 개발 빌드에서 기간 밖에도 확인하려면 실행 인자 `-year_review_period '{"enabled":true,…}'` (GH-166 TC-19 확인용)
        if let override = Self.launchArgument(Constant.yearReviewPeriodKey) {
            return YearReviewPeriod.parse(override)
        }
        #endif
        return YearReviewPeriod.parse(instance[Constant.yearReviewPeriodKey].stringValue)
    }

    func fetchNewYearChallenge() -> NewYearChallenge? {
        #if DEBUG
        // 개발 빌드에서 콘솔 값 없이 확인하려면 실행 인자 `-newyear_challenge '{"enabled":true,…}'`
        if let override = Self.launchArgument(Constant.newYearChallengeKey) {
            return NewYearChallenge.parse(override)
        }
        #endif
        return NewYearChallenge.parse(instance[Constant.newYearChallengeKey].stringValue)
    }

    #if DEBUG
    /// 실행 인자 `-{key} {값}`의 값, 없으면 `defaults write … {key} -string {값}`으로 넣은 값(링크로 냉시작할 때).
    /// `{`로 시작하는 JSON 실행 인자는 UserDefaults 가 plist 로 읽어 버려 인자를 그대로 본다
    private static func launchArgument(_ key: String) -> String? {
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "-\(key)"), arguments.indices.contains(index + 1) {
            return arguments[index + 1]
        }
        return UserDefaults.standard.string(forKey: key)
    }
    #endif

    func fetchLegacyRealmReimportToken() -> String {
        instance[Constant.legacyRealmReimportTokenKey].stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func fetchSyncEnabled() -> Bool {
        #if DEBUG
        // 개발 빌드에서 콘솔 값과 상관없이 켜 보려면 실행 인자 `-sync_enabled YES`
        if UserDefaults.standard.object(forKey: Constant.syncEnabledKey) != nil {
            return UserDefaults.standard.bool(forKey: Constant.syncEnabledKey)
        }
        #endif
        return instance[Constant.syncEnabledKey].boolValue
    }
}

/// 이번 실행에서 Remote Config 적용을 마쳤는지. 알림이 화면이 구독하기 전에 지나가도 놓치지 않게 남긴다 (GH-166 R-14)
enum RemoteConfigActivation {
    @MainActor static var didActivate = false
}

extension Notification.Name {
    /// Remote Config 를 받아 적용을 마쳤다(성공·실패 모두). 앱 실행마다 한 번
    static let remoteConfigDidActivate = Notification.Name("remoteConfigDidActivate")
}

enum RemoteConfigError: LocalizedError {
    case fetchingFailed
    
    var errorDescription: String? {
        switch self {
        case .fetchingFailed:
            return Strings.Common.temporaryError
        }
    }
}
