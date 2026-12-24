import Foundation
import UserNotifications

/// 이룬 날이 돌아온 날 오전 10시 로컬 알림 "n년 전 오늘" (GH-131 R-6, R-7). 알림 문구·id 를 한곳에 모은다
enum OnThisDayNotification {
    /// 기념일 오전 10시 (R-6)
    static let hour = 10
    /// 대기 알림 64개 한도를 나눠 쓰려고 다가오는 기념일 날짜만 이만큼 예약한다 (R-7)
    static let reservationLimit = 3

    /// 날짜마다 알림 하나라, 위시가 아니라 순서 칸으로 id 를 둔다. 다시 맞출 때는 칸을 모두 지우고 새로 넣는다
    static var identifiers: [String] {
        (0..<reservationLimit).map { "onThisDay-\($0)" }
    }

    static func requests(anniversaries: [OnThisDayAnniversary], calendar: Calendar) -> [UNNotificationRequest] {
        zip(identifiers, anniversaries).compactMap { identifier, anniversary in
            guard let content = makeContent(entries: anniversary.entries) else { return nil }
            var components = calendar.dateComponents([.year, .month, .day], from: anniversary.day)
            components.hour = hour
            components.minute = 0
            return UNNotificationRequest(
                identifier: identifier,
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            )
        }
    }

    /// 가장 최근 해의 위시가 제목·딥링크를 맡고, 같은 날 여러 개면 "{제목} 외 n개"로 묶는다 (R-6)
    static func makeContent(entries: [OnThisDayEntry]) -> UNMutableNotificationContent? {
        guard let lead = entries.first else { return nil }
        let content = UNMutableNotificationContent()
        content.title = "\(Strings.OnThisDay.Notification.titleFormat(lead.yearsAgo)) \(lead.wish.emoji)"
            .trimmingCharacters(in: .whitespaces)
        let title = lead.wish.title
        if entries.count > 1 {
            content.body = Strings.OnThisDay.Notification.bodyGroupFormat(title, entries.count - 1)
        } else if lead.wish.finishNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            content.body = Strings.OnThisDay.Notification.bodyFormat(title)
        } else {
            content.body = Strings.OnThisDay.Notification.bodyNoteFormat(title)
        }
        content.sound = .default
        if let url = WidgetDeepLink.wish(id: lead.wish.id, source: .onThisDayNotification).url {
            content.userInfo = [SavingPlanNotification.deepLinkKey: url.absoluteString]
        }
        return content
    }
}

/// 기념일 알림을 지금 데이터에 맞춰 다시 맞추라는 요청 (GH-131 R-7). `NotificationManager`가 완료·완료 취소·삭제 때 부른다
protocol OnThisDayNotificationRefreshing {
    func requestRefresh()
}

/// 기념일 알림 예약기 (GH-131 R-7, R-8). 앱이 활성화될 때와 위시 완료·완료 취소·삭제 때 다시 맞춘다
final class OnThisDayNotificationScheduler: OnThisDayNotificationRefreshing {
    struct Dependency {
        let wishRepository: WishRepository
        let scheduler: LocalNotificationScheduling
        let preference: Preference
        let authorizationStatus: () async -> NotificationAuthorization
        let now: () -> Date
        let calendar: () -> Calendar
        let debounceInterval: Duration

        init(
            wishRepository: WishRepository = WishRepositoryImpl(),
            scheduler: LocalNotificationScheduling = SystemNotificationScheduler(),
            preference: Preference = .shared,
            authorizationStatus: @escaping () async -> NotificationAuthorization = { await NotificationAuthorization.current() },
            now: @escaping () -> Date = Date.init,
            calendar: @escaping () -> Calendar = { .current },
            debounceInterval: Duration = OnThisDayNotificationScheduler.debounceInterval
        ) {
            self.wishRepository = wishRepository
            self.scheduler = scheduler
            self.preference = preference
            self.authorizationStatus = authorizationStatus
            self.now = now
            self.calendar = calendar
            self.debounceInterval = debounceInterval
        }
    }

    static let shared = OnThisDayNotificationScheduler()
    /// 요청이 이어지면(선택 삭제·동기화가 위시마다 부름) 마지막 요청 뒤 이만큼 조용할 때 한 번만 돈다
    static let debounceInterval: Duration = .milliseconds(300)

    private let dependency: Dependency
    /// 기다리는 다시 맞추기. 메인 액터에서만 읽고 쓴다
    @MainActor private var pendingRefresh: Task<Void, Never>?

    init(dependency: Dependency = Dependency()) {
        self.dependency = dependency
    }

    /// 지금 하던 일(DB 쓰기)이 끝나고 요청이 잠잠해지면 메인 액터에서 한 번 다시 맞춘다
    func requestRefresh() {
        Task { @MainActor in
            pendingRefresh?.cancel()
            let interval = dependency.debounceInterval
            pendingRefresh = Task { @MainActor [weak self] in
                try? await Task.sleep(for: interval)
                guard let self, !Task.isCancelled else { return }
                await refresh()
            }
        }
    }

    /// 기념일 알림 칸을 모두 지우고, 켜 두었고 권한이 있으면 다가오는 기념일 날짜 3개를 다시 넣는다 (R-7, R-8).
    /// 기다린 뒤에 DB 를 읽어 지우고 넣는 데까지 끊김 없이 해서, 겹쳐 불러도 마지막 데이터가 남는다
    @MainActor
    @discardableResult
    func refresh() async -> [UNNotificationRequest] {
        let isAuthorized = await dependency.authorizationStatus() == .authorized
        dependency.scheduler.removePendingRequests(identifiers: OnThisDayNotification.identifiers)
        guard dependency.preference.isOnThisDayNotificationOn, isAuthorized else { return [] }

        let calendar = dependency.calendar()
        let anniversaries = OnThisDay.upcomingAnniversaries(
            finishedWishes: dependency.wishRepository.fetchAllFinishedWishes(),
            after: dependency.now(),
            hour: OnThisDayNotification.hour,
            limit: OnThisDayNotification.reservationLimit,
            calendar: calendar
        )
        let requests = OnThisDayNotification.requests(anniversaries: anniversaries, calendar: calendar)
        requests.forEach(dependency.scheduler.add(request:))
        return requests
    }
}
