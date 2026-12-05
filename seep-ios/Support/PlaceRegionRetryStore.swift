import Foundation

/// 역지오코딩에 실패한 도장과 그 시각 (GH-170 R-6, TC-7). 다음에 도장첩을 열 때 아직 시도하지 않은 도장부터,
/// 그다음 오래전에 실패한 도장 순으로 고르게 해 늘 실패하는 좌표(바다 위 등)가 나머지를 막지 않게 한다.
/// 기기 안 기록이라 서버에 올리지 않는다(지역이 채워지면 지운다)
protocol PlaceRegionRetryStoring: AnyObject {
    func failedAt(wishId: String) -> Date?
    func markFailed(wishIds: [String], at date: Date)
    func clear(wishIds: [String])
}

final class PlaceRegionRetryStore: PlaceRegionRetryStoring {
    static let shared = PlaceRegionRetryStore()

    private static let key = "visitedStampGeocodeFailures"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    private var failures: [String: Double] {
        get { defaults.dictionary(forKey: Self.key) as? [String: Double] ?? [:] }
        set { defaults.set(newValue, forKey: Self.key) }
    }

    func failedAt(wishId: String) -> Date? {
        failures[wishId].map(Date.init(timeIntervalSinceReferenceDate:))
    }

    func markFailed(wishIds: [String], at date: Date) {
        guard !wishIds.isEmpty else { return }
        var current = failures
        for id in wishIds { current[id] = date.timeIntervalSinceReferenceDate }
        failures = current
    }

    func clear(wishIds: [String]) {
        var current = failures
        guard wishIds.contains(where: { current[$0] != nil }) else { return }
        for id in wishIds { current[id] = nil }
        failures = current
    }
}
