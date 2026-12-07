import Foundation

@testable import seep_ios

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
