import Foundation

/// 날짜 없는 진행 중 싶이 담긴 지 얼마나 됐는지 (GH-133 R-1, R-3).
/// 홈 뱃지("담은 지 2년")와 상세 D-day 줄 보조 문구("2024년 11월에 담았어요 · 2년째")가 같은 경계를 쓴다
struct WaitingSince: Equatable {
    enum Elapsed: Equatable {
        /// 담은 날
        case today
        /// 1~29일
        case days(Int)
        /// 30일~1년 미만. 달력 개월로 세고 최소 1
        case months(Int)
        /// 1년 이상, 내림
        case years(Int)
    }

    /// 이 날수부터 개월로 센다 (R-1 "30일~1년 미만")
    static let monthThresholdDays = 30

    let createdAt: Date
    let elapsed: Elapsed

    /// 날짜를 정하지 않았고 이루지도 보내주지도 않은 싶만. 아니면 nil — 지금 뱃지·D-day 줄을 그대로 쓴다 (R-2)
    init?(wish: Wish, now: Date = Date(), calendar: Calendar = .current) {
        guard wish.endDate == nil, !wish.isSuccess, !wish.isLetGo else { return nil }
        self.init(createdAt: wish.createdAt, now: now, calendar: calendar)
    }

    /// 기기 달력의 날짜(자정 기준)로 센다. 기기 시계가 앞서 담은 날이 미래여도 "오늘"로 본다
    init(createdAt: Date, now: Date = Date(), calendar: Calendar = .current) {
        self.createdAt = createdAt
        let from = calendar.startOfDay(for: createdAt)
        let to = calendar.startOfDay(for: now)
        let days = calendar.dateComponents([.day], from: from, to: to).day ?? 0
        let components = calendar.dateComponents([.year, .month], from: from, to: to)
        let years = components.year ?? 0

        if days <= 0 {
            elapsed = .today
        } else if days < Self.monthThresholdDays {
            elapsed = .days(days)
        } else if years >= 1 {
            elapsed = .years(years)
        } else {
            // 30일이어도 달력으로는 1개월이 안 될 수 있다(1월 1일 → 1월 31일). 경계는 날수로 정했으니 최소 1개월
            elapsed = .months(max(components.month ?? 0, 1))
        }
    }

    /// 홈 뱃지 문구: "오늘 담음" · "담은 지 12일" · "담은 지 5개월" · "담은 지 2년"
    var badgeText: String {
        switch elapsed {
        case .today:
            return Strings.Home.WaitingSince.today
        case .days(let days):
            return Strings.Home.WaitingSince.daysFormat(days)
        case .months(let months):
            return Strings.Home.WaitingSince.monthsFormat(months)
        case .years(let years):
            return Strings.Home.WaitingSince.yearsFormat(years)
        }
    }

    /// 상세 D-day 줄 보조 문구: "2024년 11월에 담았어요 · 2년째", 담은 날이면 "오늘 담았어요".
    /// 두 문구는 메타 줄처럼 " · "로 나란히 둔다 — 한 문장을 이어 붙이는 것이 아니다
    func detailText(locale: Locale = AppLanguage.shared.locale, calendar: Calendar = .current) -> String {
        let count: String
        switch elapsed {
        case .today:
            return Strings.Detail.WaitingSince.today
        case .days(let days):
            count = Strings.Detail.WaitingSince.daysFormat(days)
        case .months(let months):
            count = Strings.Detail.WaitingSince.monthsFormat(months)
        case .years(let years):
            count = Strings.Detail.WaitingSince.yearsFormat(years)
        }
        let components = calendar.dateComponents([.year, .month], from: createdAt)
        let yearMonth = DisplayDate.yearMonth(
            year: components.year ?? 0,
            month: components.month ?? 1,
            locale: locale,
            calendar: calendar
        )
        return [Strings.Detail.WaitingSince.addedFormat(yearMonth), count].joined(separator: " · ")
    }
}
