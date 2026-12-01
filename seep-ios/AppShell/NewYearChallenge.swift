import Foundation

/// 새해 챌린지 설정 (GH-166 R-1). Remote Config `newyear_challenge` 로만 받고 앱에는 기본값을 두지 않는다.
/// `{"enabled":true,"id":"newyear2027","start":"2026-12-26","end":"2027-01-15","goal":10}`
struct NewYearChallenge: Equatable {
    struct Day: Equatable, Comparable {
        let year: Int
        let month: Int
        let day: Int

        /// "yyyy-MM-dd". 없는 날짜면 nil
        init?(text: String) {
            let parts = text.split(separator: "-")
            guard parts.count == 3,
                  let year = Int(parts[0]),
                  let month = Int(parts[1]),
                  let day = Int(parts[2]),
                  DateComponents(calendar: Calendar(identifier: .gregorian), year: year, month: month, day: day).isValidDate
            else { return nil }
            self.init(year: year, month: month, day: day)
        }

        init(year: Int, month: Int, day: Int) {
            self.year = year
            self.month = month
            self.day = day
        }

        /// 받은 달력의 시간대로 본 그날(그레고리력)
        init(date: Date, calendar: Calendar) {
            let components = NewYearChallenge.gregorian(like: calendar).dateComponents([.year, .month, .day], from: date)
            self.init(year: components.year ?? 0, month: components.month ?? 0, day: components.day ?? 0)
        }

        /// "yyyy-MM-dd"
        var text: String {
            String(format: "%04d-%02d-%02d", year, month, day)
        }

        static func < (lhs: Day, rhs: Day) -> Bool {
            (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
        }

        /// 그날 00:00(받은 달력의 시간대). 설정 날짜는 그레고리력이라 기기 달력이 불교력·일본 연호여도 그레고리력으로 만든다
        func startOfDay(calendar: Calendar) -> Date? {
            NewYearChallenge.gregorian(like: calendar).date(from: DateComponents(year: year, month: month, day: day))
        }
    }

    let isEnabled: Bool
    let id: String
    let start: Day
    let end: Day
    let goal: Int

    /// 비었거나 형식이 틀리면(필드 없음·없는 날짜·시작이 끝보다 늦음·목표 1 미만·id 없음) nil — 카드·화면·딥링크를 모두 끈다
    static func parse(_ json: String) -> NewYearChallenge? {
        struct Payload: Decodable {
            let enabled: Bool
            let id: String
            let start: String
            let end: String
            let goal: Int
        }

        guard let data = json.data(using: .utf8),
              let payload = try? JSONDecoder().decode(Payload.self, from: data),
              !payload.id.isEmpty,
              payload.goal > 0,
              let start = Day(text: payload.start),
              let end = Day(text: payload.end),
              start <= end else { return nil }
        return NewYearChallenge(isEnabled: payload.enabled, id: payload.id, start: start, end: end, goal: payload.goal)
    }

    /// 챌린지가 겨냥하는 해. 해를 넘겨 끝나는 기간이라 끝나는 해다 ("2027년에 하고 싶은 것")
    var targetYear: Int { end.year }

    /// 설정 날짜(그레고리력)와 비교할 달력. 기기 시간대는 그대로 쓴다
    static func gregorian(like calendar: Calendar) -> Calendar {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        return gregorian
    }

    /// 오늘(기기 로컬 날짜)이 기간 안이고 켜져 있는지 (R-1)
    func isActive(now: Date, calendar: Calendar) -> Bool {
        let components = Self.gregorian(like: calendar).dateComponents([.year, .month, .day], from: now)
        guard isEnabled,
              let year = components.year,
              let month = components.month,
              let day = components.day else { return false }
        let today = Day(year: year, month: month, day: day)
        return start <= today && today <= end
    }

    /// 진행도를 세는 [시작일 00:00, 종료일 다음 날 00:00) (서버 저장 절: 기간 안에 createdAt 이 있는 위시)
    func dateRange(calendar: Calendar) -> (from: Date, to: Date)? {
        guard let from = start.startOfDay(calendar: calendar),
              let endStart = end.startOfDay(calendar: calendar),
              let to = Self.gregorian(like: calendar).date(byAdding: .day, value: 1, to: endStart) else { return nil }
        return (from, to)
    }

    /// 종료일 00:00. "{종료일}까지" 문구용
    func endDate(calendar: Calendar) -> Date? {
        end.startOfDay(calendar: calendar)
    }
}

/// 챌린지에 담은 싶과 진행도 (GH-166 R-3, R-10). 카테고리·완료 여부와 상관없이 지워지지 않은 위시를 센다.
/// 기간 안에 만든 위시(챌린지에서 뺀 것 제외) + 기존 위시에서 가져온 위시 (GH-178 R-11)
struct NewYearChallengeProgress: Equatable {
    /// 챌린지에 담은 싶, 먼저 담은 순(가져온 위시는 가져온 시각)
    let wishes: [Wish]
    let goal: Int

    var count: Int { wishes.count }
    /// 진행 표시는 목표에서 멈춘다 (R-10)
    var displayCount: Int { min(count, goal) }
    var isCompleted: Bool { count >= goal }

    /// 공유 카드에 들어가는 먼저 담은 목표 개수만큼 (R-12)
    var shareWishes: [Wish] { Array(wishes.prefix(goal)) }

    static func make(challenge: NewYearChallenge, wishRepository: WishRepository, calendar: Calendar) -> NewYearChallengeProgress {
        guard let range = challenge.dateRange(calendar: calendar) else {
            return NewYearChallengeProgress(wishes: [], goal: challenge.goal)
        }
        let wishes = wishRepository.fetchChallengeWishes(challengeId: challenge.id, from: range.from, to: range.to)
        return NewYearChallengeProgress(wishes: wishes, goal: challenge.goal)
    }
}

/// 이 기기에서 챌린지 카드를 오늘 숨겼는지·완료 화면을 봤는지 (서버 저장 절: 기기 전용, 챌린지 id 별)
protocol NewYearChallengeStoring: AnyObject {
    /// 챌린지 id → 홈 카드를 "오늘 하루 보지 않기"로 숨긴 날("yyyy-MM-dd", 기기 시간대) (GH-178 R-8)
    var hiddenNewYearChallengeDays: [String: String] { get set }
    var completedNewYearChallengeIds: [String] { get set }
}

extension Preference: NewYearChallengeStoring {}

extension NewYearChallenge {
    /// 지금 켜져 있는 챌린지. 기간 밖이거나 Remote Config 가 꺼져 있으면 nil (R-1, R-15)
    static func active(remoteConfigRepository: RemoteConfigRepository, now: Date, calendar: Calendar) -> NewYearChallenge? {
        guard let challenge = remoteConfigRepository.fetchNewYearChallenge(),
              challenge.isActive(now: now, calendar: calendar) else { return nil }
        return challenge
    }

    /// 홈 카드를 오늘 숨겼는지. 숨긴 날이 지나면(기기 시간대 자정) 다시 보인다 (GH-178 R-8)
    func isCardHiddenToday(store: NewYearChallengeStoring, now: Date, calendar: Calendar) -> Bool {
        store.hiddenNewYearChallengeDays[id] == Day(date: now, calendar: calendar).text
    }

    /// 홈 카드를 오늘(기기 시간대) 하루 숨긴다 (GH-178 R-8)
    func hideCardForToday(store: NewYearChallengeStoring, now: Date, calendar: Calendar) {
        store.hiddenNewYearChallengeDays[id] = Day(date: now, calendar: calendar).text
    }

    /// 목표에 닿았고 이 기기에서 아직 완료 화면을 보지 않았는지. 보여 줄지 판단만 하고 기록은 하지 않는다 (R-11)
    func needsCompletion(progress: NewYearChallengeProgress, store: NewYearChallengeStoring) -> Bool {
        progress.isCompleted && !store.completedNewYearChallengeIds.contains(id)
    }

    /// 완료 화면이 실제로 보였을 때 부른다. 이 기기·이 챌린지에서 한 번만 기록하고 완료 이벤트를 보낸다. 처음이면 true (R-11, TC-24).
    /// 띄우려다 보이지 않은 완료 화면이 한 번뿐인 기록을 쓰지 않게, 띄울 때가 아니라 보일 때 기록한다
    func markCompletedIfNeeded(
        progress: NewYearChallengeProgress,
        store: NewYearChallengeStoring,
        logManager: LogManagerProtocol
    ) -> Bool {
        guard progress.isCompleted, !store.completedNewYearChallengeIds.contains(id) else { return false }
        store.completedNewYearChallengeIds.append(id)
        logManager.sendEvent(event: CustomEvent(
            screen: .newyearChallenge,
            name: .newyearChallengeComplete,
            extraParameters: [.count: progress.count]
        ))
        return true
    }
}
