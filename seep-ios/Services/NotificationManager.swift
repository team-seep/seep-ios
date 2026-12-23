import os
import UserNotifications


protocol NotificationManagerProtocol {
    /// D-day 알림과 적금 계획 넣는 날 알림(GH-121)을 위시 상태에 맞춰 예약하고, 켜 둔 위시면 근처 알림(GH-126)도 예약한다.
    /// 계획 알림이 필요 없는 상태면 지운다
    func reserveNotifications(wish: Wish)

    /// 위시의 D-day 알림·적금 계획 넣는 날 알림·근처 알림(GH-126)을 모두 지운다. 완료·삭제 어느 경로로 불러도 근처 알림이 남지 않는다 (R-7).
    /// 기념일 알림(GH-131)은 날짜마다 묶여 있어 지우지 않고 다시 맞춘다
    func cancelNotifications(wish: Wish)

    /// 적금 계획 넣는 날 알림만 위시 상태에 맞춘다(필요하면 예약, 아니면 지움). 계획 저장·지우기·모은 돈 기록 뒤에 부른다 (GH-121 R-6)
    func updateSavingPlanNotification(wish: Wish)

    /// D-day 알림만 위시의 기한에 맞춰 다시 예약한다. 같은 id 로 덮어쓰고, 울릴 날이 이미 지난 알림은 지운다 (GH-211)
    func updateDeadlineNotifications(wish: Wish)

    /// 대기 중인 D-day 알림 id. 예전 버전이 남겨 지금 위시에 없는 것도 나온다 (GH-211)
    func pendingDeadlineNotificationIds() async -> [String]

    /// 주인 없는 D-day 알림을 id 로 지운다 (GH-211)
    func removeDeadlineNotifications(ids: [String])

    /// 시스템 알림 권한. 설정 탭 "D-day 알림" 줄에 보여준다 (GH-64 R-25)
    func authorizationStatus() async -> NotificationAuthorization
}

/// 시스템 알림 권한을 화면이 쓰는 값으로 줄인 것 (GH-64 R-25)
enum NotificationAuthorization: Equatable {
    /// 허용 (임시·알림 요약 허용 포함)
    case authorized
    case denied
    /// 아직 묻지 않음
    case notDetermined
}

extension NotificationAuthorization {
    /// 지금 시스템 알림 권한
    static func current() async -> NotificationAuthorization {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return .authorized
        case .denied:
            return .denied
        case .notDetermined:
            return .notDetermined
        @unknown default:
            return .notDetermined
        }
    }
}

/// 로컬 알림을 실제로 넣고 빼는 곳. 테스트는 가짜로 바꿔 예약 요청을 확인한다 (GH-121)
protocol LocalNotificationScheduling {
    func add(request: UNNotificationRequest)
    func removePendingRequests(identifiers: [String])
    func pendingIdentifiers() async -> [String]
}

struct SystemNotificationScheduler: LocalNotificationScheduling {
    func add(request: UNNotificationRequest) {
        UNUserNotificationCenter.current().add(request) { error in
            if let error = error {
                Logger(subsystem: "macgongmon.seep-ios", category: "NotificationManager")
                    .error("알림 예약 실패: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    func removePendingRequests(identifiers: [String]) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: identifiers)
    }

    func pendingIdentifiers() async -> [String] {
        await UNUserNotificationCenter.current().pendingNotificationRequests().map(\.identifier)
    }
}

final class NotificationManager: NotificationManagerProtocol {
    static let shared = NotificationManager()

    private let scheduler: LocalNotificationScheduling
    private let nearbyAlertScheduler: NearbyAlertSchedulerProtocol
    private let onThisDay: OnThisDayNotificationRefreshing
    private let now: () -> Date

    init(
        scheduler: LocalNotificationScheduling = SystemNotificationScheduler(),
        nearbyAlertScheduler: NearbyAlertSchedulerProtocol = NearbyAlertScheduler.shared,
        onThisDay: OnThisDayNotificationRefreshing = OnThisDayNotificationScheduler.shared,
        now: @escaping () -> Date = Date.init
    ) {
        self.scheduler = scheduler
        self.nearbyAlertScheduler = nearbyAlertScheduler
        self.onThisDay = onThisDay
        self.now = now
    }

    func reserveNotifications(wish: Wish) {
        updateSavingPlanNotification(wish: wish)
        // 보내준 싶은 어느 경로(동기화·언어 변경·이전 후처리)로 불려도 알림을 다시 걸지 않는다 (GH-132 R-2)
        guard !wish.isLetGo else { return }
        // 완료 취소로 다시 예약하는 위시는 기념일 알림에서 빠져야 한다 (GH-131 R-7)
        onThisDay.requestRefresh()
        // 동기화로 받은 위시·수정 저장한 위시도 켜져 있으면 다시 건다. 권한이 없으면 스케줄러가 건너뛴다 (GH-126 서버 저장 절)
        if wish.nearbyAlertOn {
            let nearbyScheduler = nearbyAlertScheduler
            // Task 가 시작되기 전에 완료·삭제로 취소돼도 다시 걸지 않게, 취소 횟수는 지금 읽어 넘긴다
            let cancelCount = nearbyScheduler.cancelCount(wishId: wish.id)
            Task { await nearbyScheduler.schedule(wish: wish, cancelCount: cancelCount) }
        }
        updateDeadlineNotifications(wish: wish)
    }

    func updateDeadlineNotifications(wish: Wish) {
        guard !wish.isLetGo, let deadline = wish.endDate else { return }
        for notification in wish.notifications {
            self.reserveNotification(
                title: wish.title,
                deadline: deadline,
                notification: notification
            )
        }
    }
    
    func cancelNotifications(wish: Wish) {
        for notification in wish.notifications {
            self.cancelNotification(notification: notification)
        }
        scheduler.removePendingRequests(identifiers: SavingPlanNotification.identifiers(wishId: wish.id))
        nearbyAlertScheduler.cancel(wishId: wish.id)
        // 완료(새 기념일)·삭제(기념일에서 빠짐) 모두 이 경로를 지난다 (GH-131 R-7)
        onThisDay.requestRefresh()
    }

    func updateSavingPlanNotification(wish: Wish) {
        // 주기·날을 바꿨을 수 있어 예전 요청을 모두 지우고 지금 계획으로 다시 넣는다
        scheduler.removePendingRequests(identifiers: SavingPlanNotification.identifiers(wishId: wish.id))
        for request in SavingPlanNotification.requests(wish: wish) {
            scheduler.add(request: request)
        }
    }

    func pendingDeadlineNotificationIds() async -> [String] {
        // D-day 알림만 UUID 를 그대로 id 로 쓴다. 적금·근처·기념일 알림은 접두사가 있다
        await scheduler.pendingIdentifiers().filter { UUID(uuidString: $0) != nil }
    }

    func removeDeadlineNotifications(ids: [String]) {
        scheduler.removePendingRequests(identifiers: ids)
    }

    func authorizationStatus() async -> NotificationAuthorization {
        await NotificationAuthorization.current()
    }
    
    /// 알림이 울릴 시각. 매일 알림은 시·분만 쓴다
    private static func fireDate(type: SeepNotification.NotificationType, time: Date, deadline: Date) -> Date {
        let date = time.setDay(date: deadline)
        switch type {
        case .targetDay, .everyDay:
            return date
        case .dayAgo:
            return date.addDay(day: -1)
        case .twoDayAgo:
            return date.addDay(day: -2)
        case .weekAgo:
            return date.addDay(day: -7)
        }
    }

    private func reserveNotification(
        title: String,
        deadline: Date,
        notification: SeepNotification
    ) {
        let notificationContent = UNMutableNotificationContent()
        notificationContent.title = Strings.notificationTitle
        notificationContent.body = Strings.notificationBodyFormat(title)
        notificationContent.sound = .default

        let date = Self.fireDate(type: notification.type, time: notification.time, deadline: deadline)
        let isRepeating = notification.type == .everyDay
        guard isRepeating || date > now() else {
            // 이미 지난 날짜는 울릴 일이 없다. 같은 id 로 잘못 걸린 예전 예약이 남지 않게 지운다 (GH-211)
            cancelNotification(notification: notification)
            return
        }
        let components = Calendar.current.dateComponents(
            isRepeating ? [.hour, .minute, .second] : [.year, .month, .day, .hour, .minute, .second],
            from: date
        )
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: isRepeating)

        let request = UNNotificationRequest(
            identifier: notification.id,
            content: notificationContent,
            trigger: trigger
        )
        
        scheduler.add(request: request)
    }
    
    private func cancelNotification(notification: SeepNotification) {
        scheduler.removePendingRequests(identifiers: [notification.id])
    }
}
