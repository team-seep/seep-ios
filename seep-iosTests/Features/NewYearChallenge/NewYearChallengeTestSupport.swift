import Foundation

@testable import seep_ios

/// 새해 챌린지 테스트 공용 값 (GH-166). 날짜는 서울 달력 정오로 만든다
enum NewYearChallengeFixture {
    static let json = #"{"enabled":true,"id":"newyear2027","start":"2026-12-26","end":"2027-01-15","goal":10}"#

    static var challenge: NewYearChallenge {
        guard let challenge = NewYearChallenge.parse(json) else { preconditionFailure("고정 JSON 이 읽혀야 한다") }
        return challenge
    }

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul") ?? .current
        return calendar
    }

    static func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)) ?? Date()
    }

    /// 기간 안 하루
    static var inPeriod: Date { date(2026, 12, 28) }

    static func wish(_ id: String, category: seep_ios.Category = .wantToDo, title: String? = nil, createdAt: Date, isSuccess: Bool = false) -> Wish {
        Wish(id: id, emoji: "✨", category: category, title: title ?? id, isSuccess: isSuccess, createdAt: createdAt)
    }

    /// 기간 안에 만든 위시 n개 (1분 간격, 먼저 만든 것이 앞)
    static func wishesInPeriod(_ count: Int, startingAt start: Date = date(2026, 12, 26, hour: 9)) -> [Wish] {
        (0..<count).map { index in
            wish("in-\(index)", title: "위시 \(index)", createdAt: start.addingTimeInterval(Double(index) * 60))
        }
    }
}

/// 챌린지 카드 오늘 숨김·완료 화면 기록 대역
final class StubNewYearChallengeStore: NewYearChallengeStoring {
    var hiddenNewYearChallengeDays: [String: String] = [:]
    var completedNewYearChallengeIds: [String] = []
}
