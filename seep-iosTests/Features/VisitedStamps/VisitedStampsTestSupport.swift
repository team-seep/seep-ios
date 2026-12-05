import Foundation

@testable import seep_ios

/// 역지오코딩 대역 (GH-170 R-6). 좌표의 위도로 지역을 정하고, 없으면 실패(nil = 오프라인)
final class MockPlaceRegionResolver: PlaceRegionResolving, @unchecked Sendable {
    var regionsByLatitude: [Double: String] = [:]
    private(set) var calls: [(latitude: Double, longitude: Double)] = []

    func region(latitude: Double, longitude: Double) async -> String? {
        calls.append((latitude, longitude))
        return regionsByLatitude[latitude]
    }
}

/// 도장 테스트용 위시 만들기
enum StampFixture {
    static let calendar = Calendar(identifier: .gregorian)

    static func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? Date()
    }

    /// 장소가 붙은 이룬 가고 싶어요 = 도장
    static func stamp(
        id: String,
        place name: String = "장소",
        region: String = "",
        finished: Date = date(2026, 11, 1),
        latitude: Double = 33.4,
        category: seep_ios.Category = .wantToGo,
        isSuccess: Bool = true
    ) -> Wish {
        Wish(
            id: id,
            emoji: "🍊",
            category: category,
            title: "위시 \(id)",
            finishDate: isSuccess ? finished : nil,
            isSuccess: isSuccess,
            place: WishPlace(name: name, address: "주소", latitude: latitude, longitude: 126.5, region: region)
        )
    }
}

final class StubStampDeepLinkStore: ReservedDeepLinkStoring {
    var reservedDeepLink = ""
}
