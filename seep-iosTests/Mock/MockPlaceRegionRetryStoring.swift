import Foundation

@testable import seep_ios

/// 역지오코딩 실패 기록 대역 (GH-170 TC-7). 메모리에만 둔다
final class MockPlaceRegionRetryStoring: PlaceRegionRetryStoring {
    var failures: [String: Date] = [:]

    func failedAt(wishId: String) -> Date? {
        failures[wishId]
    }

    func markFailed(wishIds: [String], at date: Date) {
        for id in wishIds { failures[id] = date }
    }

    func clear(wishIds: [String]) {
        for id in wishIds { failures[id] = nil }
    }
}
