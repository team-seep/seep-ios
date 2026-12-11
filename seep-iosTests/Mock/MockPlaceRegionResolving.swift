import Foundation

@testable import seep_ios

/// 역지오코딩 대역 (GH-170 R-6). 좌표의 위도로 지역을 정하고, 없으면 실패(nil = 오프라인)
final class MockPlaceRegionResolving: PlaceRegionResolving, @unchecked Sendable {
    var regionsByLatitude: [Double: String] = [:]
    private(set) var calls: [(latitude: Double, longitude: Double)] = []

    func region(latitude: Double, longitude: Double) async -> String? {
        calls.append((latitude, longitude))
        return regionsByLatitude[latitude]
    }
}
