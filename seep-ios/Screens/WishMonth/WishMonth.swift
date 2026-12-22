import Foundation

/// 싶 달력의 하루 칸 (GH-207 R-3)
struct WishMonthDay: Equatable, Identifiable {
    /// 그날 0시
    let date: Date
    let number: Int
    /// 칸에 보일 이모지. 이루기 전 싶이 먼저다. 싶이 없으면 nil
    let emoji: String?
    /// 보이는 이모지의 싶을 이미 이뤘는지 — 흐리게 그린다
    let isEmojiFinished: Bool
    let wishCount: Int
    let isToday: Bool
    let isPast: Bool

    var id: Date { date }
    /// 이모지 말고 더 있는 싶 수. 0 이면 "+n"을 숨긴다
    var extraCount: Int { max(wishCount - 1, 0) }

    /// "12월 25일 금요일, 싶 2개" (R-10). 싶이 없으면 날짜만
    func accessibilityLabel(locale: Locale = AppLanguage.shared.locale, calendar: Calendar) -> String {
        let dateText = WishMonth.dayTitle(date, locale: locale, calendar: calendar)
        return wishCount > 0 ? Strings.WishCalendar.dayAccessibilityFormat(dateText, wishCount) : dateText
    }
}

/// 싶 달력의 한 달 (GH-207 R-2, R-3). UI 를 모르는 순수 타입
struct WishMonth: Equatable {
    /// 그 달 1일 0시
    let start: Date
    /// 1일 앞에 비워 둘 칸 수. 첫 요일은 기기 설정을 따른다
    let leadingBlankCount: Int
    let days: [WishMonthDay]

    var rowCount: Int { (leadingBlankCount + days.count + 6) / 7 }

    static func make(containing date: Date, wishesByDay: [Date: [Wish]], today: Date, calendar: Calendar) -> WishMonth {
        let start = monthStart(of: date, calendar: calendar)
        let startOfToday = calendar.startOfDay(for: today)
        let dayCount = calendar.range(of: .day, in: .month, for: start)?.count ?? 0
        let days = (0..<dayCount).compactMap { offset -> WishMonthDay? in
            guard let next = calendar.date(byAdding: .day, value: offset, to: start) else { return nil }
            let day = calendar.startOfDay(for: next)
            let wishes = wishesByDay[day] ?? []
            return WishMonthDay(
                date: day,
                number: calendar.component(.day, from: day),
                emoji: wishes.first?.emoji,
                isEmojiFinished: wishes.first?.isSuccess ?? false,
                wishCount: wishes.count,
                isToday: day == startOfToday,
                isPast: day < startOfToday
            )
        }
        let weekday = calendar.component(.weekday, from: start)
        return WishMonth(start: start, leadingBlankCount: (weekday - calendar.firstWeekday + 7) % 7, days: days)
    }

    static func monthStart(of date: Date, calendar: Calendar) -> Date {
        calendar.dateInterval(of: .month, for: date)?.start ?? calendar.startOfDay(for: date)
    }

    /// 싶을 보일 날. 이뤘으면 이룬 날, 아니면 날짜로 정한 기한. 기간 기한·날짜 없음은 nil (R-3, R-4)
    static func day(of wish: Wish, calendar: Calendar) -> Date? {
        if wish.isSuccess {
            return wish.finishDate.map { calendar.startOfDay(for: $0) }
        }
        guard !wish.deadlineKind.isPeriod else { return nil }
        return wish.endDate.map { calendar.startOfDay(for: $0) }
    }

    /// 한 날 안의 순서: 이루기 전 싶이 먼저, 그 안에서는 먼저 담은 순 (R-3)
    static func isOrderedBefore(_ lhs: Wish, _ rhs: Wish) -> Bool {
        if lhs.isSuccess != rhs.isSuccess { return !lhs.isSuccess }
        return (lhs.createdAt, lhs.id) < (rhs.createdAt, rhs.id)
    }

    /// 달력 머리의 요일. 첫 요일부터 7개
    static func weekdaySymbols(locale: Locale = AppLanguage.shared.locale, calendar: Calendar) -> [String] {
        // 달력에 로케일을 넣으면 기기에서 고른 첫 요일이 바뀔 수 있어 이름만 따로 읽는다
        let formatter = DateFormatter()
        formatter.locale = locale
        let symbols = formatter.shortStandaloneWeekdaySymbols ?? []
        guard symbols.count == 7 else { return symbols }
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }

    /// "12월 25일 금요일" / "Friday, Dec 25"
    static func dayTitle(_ date: Date, locale: Locale = AppLanguage.shared.locale, calendar: Calendar) -> String {
        DisplayDate.string(date, template: "MMMEEEEd", locale: locale, calendar: calendar)
    }
}
