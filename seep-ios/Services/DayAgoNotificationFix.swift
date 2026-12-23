import Foundation

/// v2.13.0까지 1일 전·2일 전 알림이 기한 1일 뒤·2일 뒤로 예약됐다. 업데이트 뒤 처음 앱을 열 때 한 번,
/// 못 이룬 싶의 기한 알림을 맞는 날짜로 다시 예약하고 주인 없는 예약은 지운다 (GH-211)
struct DayAgoNotificationFix {
    struct Dependency {
        let wishRepository: WishRepository
        let notificationManager: NotificationManagerProtocol
        let preference: Preference
        /// Realm 1회 이전이 실패한 상태인지
        let hasImportError: () -> Bool

        init(
            wishRepository: WishRepository = WishRepositoryImpl(),
            notificationManager: NotificationManagerProtocol = NotificationManager.shared,
            preference: Preference = .shared,
            hasImportError: @escaping () -> Bool = { AppDatabase.sharedLegacyImportError != nil }
        ) {
            self.wishRepository = wishRepository
            self.notificationManager = notificationManager
            self.preference = preference
            self.hasImportError = hasImportError
        }
    }

    let dependency: Dependency

    init(dependency: Dependency = Dependency()) {
        self.dependency = dependency
    }

    /// 다시 예약한 위시 수를 돌려준다
    @MainActor
    @discardableResult
    func run() async -> Int {
        // 1회 이전에 실패했으면 아직 위시가 다 없다. 이전이 끝난 다음 실행에서 고친다
        guard !dependency.preference.isDayAgoNotificationFixed, !dependency.hasImportError() else { return 0 }

        // 대기 목록을 위시보다 먼저 읽는다. 그 사이 새로 적은 싶의 알림을 주인 없는 것으로 보지 않게 한다
        let pendingIds = await dependency.notificationManager.pendingDeadlineNotificationIds()
        // 못 읽었으면 완료 표시를 남기지 않고 다음 실행에서 다시 한다
        guard let unfinishedWishes = dependency.wishRepository.fetchUnfinishedWishes() else { return 0 }

        // v2.5.0 전에는 알림 id 가 읽을 때마다 바뀌어(GH-48) 수정·완료·삭제해도 예전 예약이 남았다
        let ownedIds = Set(unfinishedWishes.flatMap { $0.notifications.map(\.id) })
        dependency.notificationManager.removeDeadlineNotifications(ids: pendingIds.filter { !ownedIds.contains($0) })

        let wishes = unfinishedWishes.filter { $0.endDate != nil && !$0.notifications.isEmpty }
        for wish in wishes {
            dependency.notificationManager.updateDeadlineNotifications(wish: wish)
        }
        dependency.preference.isDayAgoNotificationFixed = true
        return wishes.count
    }
}
