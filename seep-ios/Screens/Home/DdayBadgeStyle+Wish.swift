import Foundation

// 앱·위젯 두 타깃에 들어간다 (GH-216)
extension DdayBadgeStyle {
    /// 위시의 D-day 뱃지. 기간 기한이면 "이번 달 안" · "올해 안" · "내년까지" · "올해가 지났어요"를 쓴다 (GH-118 R-4, R-6)
    init(wish: Wish, today: Date = Date(), calendar: Calendar = .current) {
        self.init(endDate: wish.endDate, deadlineKind: wish.deadlineKind, today: today, calendar: calendar)
    }

    init(endDate: Date?, deadlineKind: DeadlineKind, today: Date = Date(), calendar: Calendar = .current) {
        self.init(
            endDate: endDate,
            label: SoftDeadline(endDate: endDate, kind: deadlineKind, now: today, calendar: calendar)?.badgeText,
            today: today,
            calendar: calendar
        )
    }
}
