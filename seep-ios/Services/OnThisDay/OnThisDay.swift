import Foundation

/// "1년 전 오늘 이룬 싶"의 한 줄: 그날과 같은 월·일에 예전 해에 이룬 위시 (GH-131 R-1)
struct OnThisDayEntry: Equatable, Identifiable {
    let wish: Wish
    /// 몇 년 전에 이뤘는지 (1 이상)
    let yearsAgo: Int
    /// 이룬 날 (그날 0시)
    let finishDay: Date

    var id: String { wish.id }
}

/// 이룬 날이 돌아온 날짜 하나와 그날의 줄들 (GH-131 R-7)
struct OnThisDayAnniversary: Equatable {
    /// 기념일 0시
    let day: Date
    /// 최근 해부터 (`OnThisDay.entries` 순서)
    let entries: [OnThisDayEntry]
}

/// 이룬 날 기념일 계산. 이룬 싶 탭 카드와 기념일 알림이 같은 규칙을 쓴다 (GH-131 R-1 ~ R-7)
enum OnThisDay {
    /// 카드에 보여 주는 최대 줄 수 (R-3)
    static let cardRowLimit = 3

    /// `finishDate`가 `year`년에 돌아오는 날(0시). 2월 29일은 윤년이 아니면 2월 28일이다 (R-5)
    static func anniversary(of finishDate: Date, inYear year: Int, calendar: Calendar) -> Date? {
        let components = calendar.dateComponents([.month, .day], from: finishDate)
        guard let month = components.month, var day = components.day else { return nil }
        if month == 2, day == 29, !isLeapYear(year, calendar: calendar) {
            day = 28
        }
        return calendar.date(from: DateComponents(year: year, month: month, day: day))
    }

    /// `day`가 기념일인 이룬 싶. 올해(그날의 해) 이룬 것은 빼고, 최근 해부터·같은 해면 늦게 이룬 것부터 (R-1, R-3)
    static func entries(finishedWishes: [Wish], on day: Date, calendar: Calendar) -> [OnThisDayEntry] {
        let targetDay = calendar.startOfDay(for: day)
        let targetYear = calendar.component(.year, from: targetDay)
        var entries: [OnThisDayEntry] = []
        for wish in finishedWishes where wish.isSuccess {
            guard let finishDate = wish.finishDate else { continue }
            let finishYear = calendar.component(.year, from: finishDate)
            guard finishYear < targetYear,
                  anniversary(of: finishDate, inYear: targetYear, calendar: calendar) == targetDay else { continue }
            entries.append(OnThisDayEntry(
                wish: wish,
                yearsAgo: targetYear - finishYear,
                finishDay: calendar.startOfDay(for: finishDate)
            ))
        }
        return entries.sorted(by: isMoreRecent)
    }

    /// 최근 해부터, 같은 해면 늦게 이룬 것부터
    private static func isMoreRecent(_ lhs: OnThisDayEntry, _ rhs: OnThisDayEntry) -> Bool {
        if lhs.yearsAgo != rhs.yearsAgo { return lhs.yearsAgo < rhs.yearsAgo }
        let lhsDate = lhs.wish.finishDate ?? .distantPast
        let rhsDate = rhs.wish.finishDate ?? .distantPast
        return lhsDate > rhsDate
    }

    /// `now` 뒤에 알림이 울릴(그날 `hour`시) 가까운 기념일 날짜부터 `limit`개 (R-7)
    static func upcomingAnniversaries(
        finishedWishes: [Wish],
        after now: Date,
        hour: Int,
        limit: Int,
        calendar: Calendar
    ) -> [OnThisDayAnniversary] {
        let thisYear = calendar.component(.year, from: now)
        var days = Set<Date>()
        for wish in finishedWishes where wish.isSuccess {
            guard let finishDate = wish.finishDate else { continue }
            let finishYear = calendar.component(.year, from: finishDate)
            // 올해 기념일이 이미 지났으면 내년 것이 다음이다
            for year in [thisYear, thisYear + 1] where year > finishYear {
                guard let day = anniversary(of: finishDate, inYear: year, calendar: calendar),
                      let fireDate = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day),
                      fireDate > now else { continue }
                days.insert(day)
                break
            }
        }
        return days.sorted().prefix(limit).map { day in
            OnThisDayAnniversary(day: day, entries: entries(finishedWishes: finishedWishes, on: day, calendar: calendar))
        }
    }

    private static func isLeapYear(_ year: Int, calendar: Calendar) -> Bool {
        guard let date = calendar.date(from: DateComponents(year: year, month: 2, day: 1)),
              let range = calendar.range(of: .day, in: .month, for: date) else { return false }
        return range.count == 29
    }
}
