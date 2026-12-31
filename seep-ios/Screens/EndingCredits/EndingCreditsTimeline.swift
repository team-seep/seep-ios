import Foundation

/// 크레딧이 올라가는 속도와 길이 (GH-212 R-6). 화면과 영상이 같은 계산을 쓴다
struct EndingCreditsTimeline: Equatable {
    /// 읽기 편한 기본 속도(pt/초). 전체 길이가 범위를 벗어날 때만 느리거나 빠르게 한다
    static let pointsPerSecond: Double = 60
    /// 마지막 장면에서 멈춰 있는 시간. 전체 길이에 들어간다
    static let endingHold: TimeInterval = 2
    static let durationRange: ClosedRange<TimeInterval> = 10...25

    /// 첫 장면부터 마지막 장면까지 올라갈 거리(pt)
    let distance: Double

    var duration: TimeInterval {
        let natural = distance / Self.pointsPerSecond + Self.endingHold
        return min(max(natural, Self.durationRange.lowerBound), Self.durationRange.upperBound)
    }

    /// 마지막 장면에 닿는 시각
    var scrollDuration: TimeInterval {
        duration - Self.endingHold
    }

    func offset(at elapsed: TimeInterval) -> Double {
        distance * min(max(elapsed / scrollDuration, 0), 1)
    }
}

/// 재생한 시간. 누르고 있거나 앱이 뒤로 가면 멈췄다가 그 자리에서 잇는다 (GH-212 R-7)
struct EndingCreditsPlayback: Equatable {
    private(set) var elapsedBeforeResume: TimeInterval = 0
    /// nil 이면 멈춤
    private(set) var resumedAt: Date?

    var isPlaying: Bool {
        resumedAt != nil
    }

    func elapsed(at date: Date) -> TimeInterval {
        elapsedBeforeResume + (resumedAt.map { max(date.timeIntervalSince($0), 0) } ?? 0)
    }

    mutating func resume(at date: Date) {
        guard resumedAt == nil else { return }
        resumedAt = date
    }

    mutating func pause(at date: Date) {
        elapsedBeforeResume = elapsed(at: date)
        resumedAt = nil
    }

    /// 화면 크기가 바뀌어 길이가 달라져도 보던 줄이 그대로 보이게 시간을 비율로 옮긴다
    mutating func rescale(by ratio: Double, at date: Date) {
        let wasPlaying = isPlaying
        pause(at: date)
        elapsedBeforeResume *= ratio
        if wasPlaying { resume(at: date) }
    }
}
