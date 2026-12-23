import Foundation

/// v2.13.0까지 1일 전·2일 전 알림이 기한 1일 뒤·2일 뒤로 예약됐다. 업데이트 뒤 처음 앱을 열 때 한 번,
/// 못 이룬 싶의 기한 알림을 맞는 날짜로 다시 예약한다 (GH-211)
struct DayAgoNotificationFix {
    struct Dependency {
        let wishRepository: WishRepository
        let notificationManager: NotificationManagerProtocol
        let preference: Preference

        init(
            wishRepository: WishRepository = WishRepositoryImpl(),
            notificationManager: NotificationManagerProtocol = NotificationManager.shared,
            preference: Preference = .shared
        ) {
            self.wishRepository = wishRepository
            self.notificationManager = notificationManager
            self.preference = preference
        }
    }

    let dependency: Dependency

    init(dependency: Dependency = Dependency()) {
        self.dependency = dependency
    }

    /// 다시 예약한 위시 수를 돌려준다
    @discardableResult
    func run() -> Int {
        guard !dependency.preference.isDayAgoNotificationFixed else { return 0 }

        // isOnlyFinished: false 는 이룬 싶도 돌려준다. 이룬 싶의 지운 알림을 되살리지 않게 뺀다
        let wishes = [Category.wantToDo, .wantToGet, .wantToGo]
            .flatMap { category in
                dependency.wishRepository.fetchWishes(category: category, sort: .deadlineOrder, isOnlyFinished: false)
            }
            .filter { !$0.isSuccess && $0.endDate != nil && !$0.notifications.isEmpty }
        for wish in wishes {
            dependency.notificationManager.updateDeadlineNotifications(wish: wish)
        }
        dependency.preference.isDayAgoNotificationFixed = true
        return wishes.count
    }
}
