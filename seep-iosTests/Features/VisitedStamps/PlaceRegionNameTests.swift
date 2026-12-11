import XCTest

@testable import seep_ios

/// 장소 → 도장첩 지역 이름 (GH-170 R-2, TC-5)
final class PlaceRegionNameTests: XCTestCase {
    private let korean = Locale(identifier: "ko_KR")
    private let english = Locale(identifier: "en_US")

    // MARK: GH-170 TC5

    func test_GH170_TC5_성산일출봉은제주_도쿄타워는일본이다() {
        // When
        let jeju = PlaceRegionName.make(isoCountryCode: "KR", administrativeArea: "제주특별자치도", locale: korean)
        let tokyo = PlaceRegionName.make(isoCountryCode: "JP", administrativeArea: "도쿄도", locale: korean)

        // Then
        XCTAssertEqual(jeju, "제주")
        XCTAssertEqual(tokyo, "일본")
    }

    func test_GH170_TC5_국내시도는짧은이름으로_지오코더가영어로줘도같은지역이다() {
        // Given
        let cases: [(String, String)] = [
            ("서울특별시", "서울"), ("부산광역시", "부산"), ("경기도", "경기"), ("강원특별자치도", "강원"),
            ("충청북도", "충북"), ("전북특별자치도", "전북"), ("전라남도", "전남"), ("경상북도", "경북"),
            ("세종특별자치시", "세종"), ("Seoul", "서울"), ("Jeju-do", "제주"), ("Gyeongsangnam-do", "경남"),
            ("North Chungcheong", "충북")
        ]

        // Then
        for (area, expected) in cases {
            XCTAssertEqual(PlaceRegionName.make(isoCountryCode: "KR", administrativeArea: area, locale: korean), expected, area)
        }
    }

    func test_GH170_TC5_한국어가아니면_시도는영어짧은이름_나라는그언어이름이다() {
        // Then
        XCTAssertEqual(PlaceRegionName.make(isoCountryCode: "KR", administrativeArea: "제주특별자치도", locale: english), "Jeju")
        XCTAssertEqual(PlaceRegionName.make(isoCountryCode: "FR", administrativeArea: "Île-de-France", locale: english), "France")
        XCTAssertEqual(PlaceRegionName.make(isoCountryCode: "FR", administrativeArea: nil, locale: korean), "프랑스")
    }

    func test_GH170_TC5_나라를모르면빈값_시도를모르면나라이름이다() {
        // Then
        XCTAssertEqual(PlaceRegionName.make(isoCountryCode: nil, administrativeArea: "서울특별시", locale: korean), "")
        XCTAssertEqual(PlaceRegionName.make(isoCountryCode: "KR", administrativeArea: nil, locale: korean), "대한민국")
    }
}
