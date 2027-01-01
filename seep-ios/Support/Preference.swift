import Foundation

final class Preference {
    static let shared = Preference()
    
    private let instance: UserDefaults
    private let isStandard: Bool
    
    init(name: String? = nil) {
        if let name {
            UserDefaults().removePersistentDomain(forName: name)
            instance = UserDefaults(suiteName: name)!
        } else {
            instance = UserDefaults.standard
        }
        isStandard = name == nil
    }
    
    var viewType: ViewType {
        set {
            instance.set(newValue.rawValue, forKey: "viewType")
        }
        get {
            let viewTypeRawValue = instance.integer(forKey: "viewType")
            
            return ViewType(rawValue: viewTypeRawValue) ?? .list
        }
    }
    
    /// 화면 모드. 없으면 시스템 설정 따르기 (GH-85 R-3)
    var appearance: AppAppearance {
        set {
            instance.set(newValue.rawValue, forKey: AppAppearance.storageKey)
        }
        get {
            instance.string(forKey: AppAppearance.storageKey).flatMap(AppAppearance.init(rawValue:)) ?? .system
        }
    }

    /// 앱을 켤 때 홈이 처음 보일 카테고리. nil 이면 마지막으로 본 카테고리 (GH-86 R-1)
    var startCategory: Category? {
        set {
            instance.set(newValue?.rawValue, forKey: "startCategory")
        }
        get {
            instance.string(forKey: "startCategory").flatMap(Category.init(rawValue:))
        }
    }

    /// 홈에서 마지막으로 본 카테고리 (GH-86 R-2)
    var lastHomeCategory: Category {
        set {
            instance.set(newValue.rawValue, forKey: "lastHomeCategory")
        }
        get {
            instance.string(forKey: "lastHomeCategory").flatMap(Category.init(rawValue:)) ?? .wantToDo
        }
    }

    /// 홈 정렬. 없으면 완료일 가까운순 (GH-73 R-2)
    var homeSortOrder: HomeSortOrder {
        set {
            instance.set(newValue.rawValue, forKey: "homeSortOrder")
        }
        get {
            instance.string(forKey: "homeSortOrder").flatMap(HomeSortOrder.init(rawValue:)) ?? .deadlineOrder
        }
    }
    
    /// 설정 "그날의 싶 알림"(GH-131 R-8). 없으면 켬. 알림 받을 기기를 기기마다 정하는 값이라 서버에 올리지 않는다
    var isOnThisDayNotificationOn: Bool {
        set {
            instance.set(newValue, forKey: "isOnThisDayNotificationOn")
        }
        get {
            instance.object(forKey: "isOnThisDayNotificationOn") as? Bool ?? true
        }
    }

    /// 같이 이루기에서 마지막에 쓴 "상대에게 보일 내 이름" (GH-201)
    var togetherName: String {
        set {
            instance.set(newValue, forKey: "togetherName")
        }
        get {
            instance.string(forKey: "togetherName") ?? ""
        }
    }

    /// 응원 링크마다 마지막으로 읽은 수와 이미 본 수 (GH-196). 다시 받을 수 있는 값이라 DB 가 아니라 이 기기에만 둔다
    var cheerRecords: [String: CheerRecord] {
        set {
            instance.set(try? JSONEncoder().encode(newValue), forKey: "cheerRecords")
        }
        get {
            instance.data(forKey: "cheerRecords").flatMap { try? JSONDecoder().decode([String: CheerRecord].self, from: $0) } ?? [:]
        }
    }

    /// 로그인하지 않고 연 초대 링크. 로그인하면 수락 화면을 다시 띄우고 비운다 (GH-201)
    var pendingTogetherToken: String {
        set {
            instance.set(newValue, forKey: "pendingTogetherToken")
        }
        get {
            instance.string(forKey: "pendingTogetherToken") ?? ""
        }
    }

    var reservedDeepLink: String {
        set {
            instance.set(newValue, forKey: "reservedDeepLink")
        }
        get {
            instance.string(forKey: "reservedDeepLink") ?? ""
        }
    }
    
    /// 위시 id → 캘린더에 추가한 이벤트 id (GH-28 R-4). "캘린더에 추가됨" 표시에만 쓴다.
    func calendarEventId(wishId: String) -> String? {
        let eventIds = instance.dictionary(forKey: "calendarEventIds") as? [String: String]
        return eventIds?[wishId]
    }
    
    func setCalendarEventId(_ eventId: String?, wishId: String) {
        var eventIds = instance.dictionary(forKey: "calendarEventIds") as? [String: String] ?? [:]
        eventIds[wishId] = eventId
        instance.set(eventIds, forKey: "calendarEventIds")
    }
    
    /// 홈 연말 회고 배너를 X로 닫은 대상 연도들 (GH-34 R-2)
    var closedYearReviewYears: [Int] {
        set {
            instance.set(newValue, forKey: "closedYearReviewYears")
        }
        get {
            instance.array(forKey: "closedYearReviewYears") as? [Int] ?? []
        }
    }
    
    /// 홈 새해 챌린지 카드를 "오늘 하루 보지 않기"로 숨긴 날. 챌린지 id → "yyyy-MM-dd"(기기 시간대), 기기 전용 (GH-178 R-8).
    /// 기간 내내 닫던 GH-166 `closedNewYearChallengeIds`는 더 읽지 않는다 — 이미 닫은 사람도 다음 날부터 다시 보인다
    var hiddenNewYearChallengeDays: [String: String] {
        set {
            instance.set(newValue, forKey: "hiddenNewYearChallengeDays")
        }
        get {
            instance.dictionary(forKey: "hiddenNewYearChallengeDays") as? [String: String] ?? [:]
        }
    }

    /// 새해 챌린지 완료 화면을 이미 띄운 챌린지 id (GH-166 R-11). 기기 전용
    var completedNewYearChallengeIds: [String] {
        set {
            instance.set(newValue, forKey: "completedNewYearChallengeIds")
        }
        get {
            instance.stringArray(forKey: "completedNewYearChallengeIds") ?? []
        }
    }

    /// 축하 시트를 이미 보여준(또는 업데이트 직후 축하 없이 넘긴) 배지 id. 완료 취소로 잠겨도 지우지 않는다 (GH-35 R-7, R-9)
    var celebratedBadgeIds: Set<String> {
        set {
            instance.set(newValue.sorted(), forKey: "celebratedBadgeIds")
        }
        get {
            Set(instance.stringArray(forKey: "celebratedBadgeIds") ?? [])
        }
    }
    
    /// 예약해 둔 D-day 알림 문구의 언어("ko" 등). 없으면 한국어로 예약된 것으로 본다 (GH-100 R-14)
    var notificationLanguage: String? {
        set {
            instance.set(newValue, forKey: "notificationLanguage")
        }
        get {
            instance.string(forKey: "notificationLanguage")
        }
    }

    /// 1일 전·2일 전 알림이 기한 뒤로 잘못 예약된 것을 다시 예약했는지. 한 번만 돈다 (GH-211)
    var isDayAgoNotificationFixed: Bool {
        set {
            instance.set(newValue, forKey: "isDayAgoNotificationFixed")
        }
        get {
            instance.bool(forKey: "isDayAgoNotificationFixed")
        }
    }

    /// 앱 잠금(Face ID·기기 암호)을 켰는지 (GH-46 R-9)
    var isAppLockEnabled: Bool {
        set {
            instance.set(newValue, forKey: "isAppLockEnabled")
            // 공유 확장도 같은 잠금 정책을 따른다 (GH-130 R-8). 테스트용 Preference(name:)는 App Group 을 건드리지 않는다
            if isStandard { SharedAppLock.shared.isEnabled = newValue }
        }
        get {
            instance.bool(forKey: "isAppLockEnabled")
        }
    }

    /// 마지막으로 백그라운드에 들어간 시각. 돌아올 때 60초가 지났으면 잠근다 (GH-46 R-5)
    var appLockBackgroundAt: Date? {
        set {
            instance.set(newValue, forKey: "appLockBackgroundAt")
        }
        get {
            instance.object(forKey: "appLockBackgroundAt") as? Date
        }
    }

    /// 업데이트 직후 이미 얻은 배지를 축하함으로 넘기는 처리를 했는지 (GH-35 R-8)
    var isBadgeInitialized: Bool {
        set {
            instance.set(newValue, forKey: "isBadgeInitialized")
        }
        get {
            instance.bool(forKey: "isBadgeInitialized")
        }
    }
}
