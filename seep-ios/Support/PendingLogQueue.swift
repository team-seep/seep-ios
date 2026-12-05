import Foundation

/// Firebase 를 띄우지 않는 확장 프로세스(공유 확장, GH-130)가 남긴 로그를 App Group 에 쌓아 두고,
/// 앱이 활성화될 때 `LogManager`로 대신 보낸다. 체크 위젯의 `widgetActionLogs`와 같은 방식이다.
/// 값은 plist 로 저장할 수 있는 문자열·숫자·불리언만 남긴다 (`LogObjectId`·`LogObjectType`은 rawValue 로 바꾼다)
final class PendingLogQueue {
    static let shared = PendingLogQueue()

    private enum Key {
        /// 개발 앱 확장의 로그를 운영 앱이 운영 Firebase 로 보내지 않게 빌드마다 키를 나눈다
        static let events = "pendingLogEvents." + Bundle.appGroupKeySuffix
    }

    private let userDefaults: UserDefaults

    init(userDefaults: UserDefaults? = UserDefaults(suiteName: AppDatabase.appGroupIdentifier)) {
        self.userDefaults = userDefaults ?? .standard
    }

    var pendingEvents: [StoredLogEvent] {
        let raw = userDefaults.array(forKey: Key.events) as? [[String: Any]] ?? []
        return raw.compactMap(StoredLogEvent.init(plist:))
    }

    func append(_ event: LogEventType) {
        let raw = userDefaults.array(forKey: Key.events) as? [[String: Any]] ?? []
        userDefaults.set(raw + [StoredLogEvent(event).plist], forKey: Key.events)
    }

    /// 쌓인 로그를 모두 보내고 비운다. 전송 시각은 앱이 활성화된 시각이라 실제 시각과 다를 수 있다
    func flush(to logManager: LogManagerProtocol) {
        let raw = userDefaults.array(forKey: Key.events) as? [[String: Any]] ?? []
        guard !raw.isEmpty else { return }
        // 읽은 것만 id 로 지운다. 그사이 확장이 덧붙인 로그는 다음 활성화 때 보낸다
        let sentIds = Set(raw.compactMap { $0[StoredLogEvent.idKey] as? String })
        let latest = userDefaults.array(forKey: Key.events) as? [[String: Any]] ?? []
        userDefaults.set(latest.filter { !sentIds.contains($0[StoredLogEvent.idKey] as? String ?? "") }, forKey: Key.events)
        raw.compactMap(StoredLogEvent.init(plist:)).forEach { logManager.sendEvent(event: $0) }
    }
}

/// App Group 에 저장했다 다시 읽은 로그 한 건
struct StoredLogEvent: LogEventType {
    fileprivate static let idKey = "id"

    var screen: ScreenName
    var name: EventName
    var extraParameters: [ParameterName: Any]?

    init(_ event: LogEventType) {
        screen = event.screen
        name = event.name
        extraParameters = event.extraParameters
    }

    fileprivate init?(plist: [String: Any]) {
        guard let screen = plist["screen"] as? String,
              let name = (plist["name"] as? String).flatMap(EventName.init(rawValue:)) else { return nil }
        self.screen = ScreenName(rawValue: screen)
        self.name = name
        let parameters = plist["parameters"] as? [String: Any] ?? [:]
        var extra: [ParameterName: Any] = [:]
        parameters.forEach { extra[ParameterName(rawValue: $0.key)] = $0.value }
        extraParameters = extra.isEmpty ? nil : extra
    }

    fileprivate var plist: [String: Any] {
        var parameters: [String: Any] = [:]
        extraParameters?.forEach { key, value in
            switch value {
            case let objectId as LogObjectId:
                parameters[key.rawValue] = objectId.rawValue
            case let objectType as LogObjectType:
                parameters[key.rawValue] = objectType.rawValue
            case let text as String:
                parameters[key.rawValue] = text
            case let number as NSNumber:
                parameters[key.rawValue] = number
            default:
                parameters[key.rawValue] = String(describing: value)
            }
        }
        return [Self.idKey: UUID().uuidString, "screen": screen.rawValue, "name": name.rawValue, "parameters": parameters]
    }
}

/// 확장에서 쓰는 `LogManagerProtocol`. 보내지 않고 `PendingLogQueue`에 쌓는다
final class PendingLogManager: LogManagerProtocol {
    private let queue: PendingLogQueue

    init(queue: PendingLogQueue = .shared) {
        self.queue = queue
    }

    func sendPageView(screen: ScreenName, type: AnyObject.Type) {}

    func sendPageView(screen: ScreenName, type: AnyObject.Type, extraParameters: [ParameterName: Any]?) {}

    func sendEvent(event: LogEventType) {
        queue.append(event)
    }
}
