import Foundation
import CoreLocation
import MapKit

/// 도장첩에서 묶는 지역 이름 (GH-170 R-2). 국내(KR)는 시·도 짧은 이름, 해외는 앱 언어로 된 나라 이름
enum PlaceRegionName {
    /// 시·도 하나. `matchers`는 지오코더가 돌려주는 한국어·영어 이름의 앞부분(소문자)이다
    fileprivate struct Province {
        let korean: String
        let english: String
        let matchers: [String]
    }

    private static let provinces: [Province] = [
        Province(korean: "서울", english: "Seoul", matchers: ["서울", "seoul"]),
        Province(korean: "부산", english: "Busan", matchers: ["부산", "busan"]),
        Province(korean: "대구", english: "Daegu", matchers: ["대구", "daegu"]),
        Province(korean: "인천", english: "Incheon", matchers: ["인천", "incheon"]),
        Province(korean: "광주", english: "Gwangju", matchers: ["광주", "gwangju"]),
        Province(korean: "대전", english: "Daejeon", matchers: ["대전", "daejeon"]),
        Province(korean: "울산", english: "Ulsan", matchers: ["울산", "ulsan"]),
        Province(korean: "세종", english: "Sejong", matchers: ["세종", "sejong"]),
        Province(korean: "경기", english: "Gyeonggi", matchers: ["경기", "gyeonggi"]),
        Province(korean: "강원", english: "Gangwon", matchers: ["강원", "gangwon"]),
        Province(korean: "충북", english: "Chungbuk", matchers: ["충청북", "충북", "chungcheongbuk", "north chungcheong", "chungbuk"]),
        Province(korean: "충남", english: "Chungnam", matchers: ["충청남", "충남", "chungcheongnam", "south chungcheong", "chungnam"]),
        Province(korean: "전북", english: "Jeonbuk", matchers: ["전라북", "전북", "jeollabuk", "north jeolla", "jeonbuk"]),
        Province(korean: "전남", english: "Jeonnam", matchers: ["전라남", "전남", "jeollanam", "south jeolla", "jeonnam"]),
        Province(korean: "경북", english: "Gyeongbuk", matchers: ["경상북", "경북", "gyeongsangbuk", "north gyeongsang", "gyeongbuk"]),
        Province(korean: "경남", english: "Gyeongnam", matchers: ["경상남", "경남", "gyeongsangnam", "south gyeongsang", "gyeongnam"]),
        Province(korean: "제주", english: "Jeju", matchers: ["제주", "jeju"])
    ]

    /// - Parameters:
    ///   - isoCountryCode: "KR"·"JP" … 없으면 지역을 정하지 못한다("")
    ///   - administrativeArea: 시·도("제주특별자치도"·"Jeju-do")
    ///   - locale: 나라 이름과 시·도 표기 언어. 한국어가 아니면 시·도는 영어 짧은 이름이다
    static func make(isoCountryCode: String?, administrativeArea: String?, locale: Locale) -> String {
        guard let code = isoCountryCode?.uppercased(), !code.isEmpty else { return "" }
        let countryName = locale.localizedString(forRegionCode: code) ?? code
        guard code == "KR" else { return countryName }

        let area = (administrativeArea ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let lowered = area.lowercased()
        guard let province = provinces.first(where: { province in province.matchers.contains { lowered.hasPrefix($0) } }) else {
            // 표에 없는 이름이면 받은 그대로, 그마저 없으면 나라 이름으로 묶는다
            return area.isEmpty ? countryName : area
        }
        return province.name(locale: locale)
    }

    /// 저장된 지역 이름 → 묶음 키와 지금 앱 언어로 보일 이름 (GH-170 R-4).
    /// 지역은 저장 당시 언어로 적혀 있어, 앱 언어를 바꿨거나 다른 언어 기기에서 동기화돼도 같은 시·도·나라는 한 카드로 묶는다.
    /// 시·도는 한·영 이름, 나라는 지원 언어(ko·en·ja·zh-Hans·zh-Hant) 나라 이름으로 알아보고, 모르는 이름은 받은 그대로 둔다
    static func canonical(_ stored: String, locale: Locale) -> (key: String, name: String) {
        let trimmed = stored.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return ("", "") }
        let lowered = trimmed.lowercased()
        if let province = provinces.first(where: { $0.korean == trimmed || $0.english.lowercased() == lowered }) {
            return ("KR-\(province.korean)", province.name(locale: locale))
        }
        if let code = countryCodesByName[lowered] {
            return ("ISO-\(code)", locale.localizedString(forRegionCode: code) ?? trimmed)
        }
        return (trimmed, trimmed)
    }

    /// 지원 언어의 나라 이름(소문자) → ISO 코드. 처음 쓸 때 한 번 만든다
    private static let countryCodesByName: [String: String] = {
        let locales = ["ko", "en", "ja", "zh-Hans", "zh-Hant"].map(Locale.init(identifier:))
        var result: [String: String] = [:]
        for region in Locale.Region.isoRegions where region.identifier.count == 2 {
            for locale in locales {
                if let name = locale.localizedString(forRegionCode: region.identifier) {
                    result[name.lowercased()] = region.identifier
                }
            }
        }
        return result
    }()
}

private extension PlaceRegionName.Province {
    func name(locale: Locale) -> String {
        locale.language.languageCode == .korean ? korean : english
    }
}

/// 좌표 → 지역 이름 (GH-170 R-6). 기기 안 MapKit/CoreLocation 지오코더만 쓰고 위치 권한은 필요 없다
protocol PlaceRegionResolving {
    /// 알아내지 못하면(오프라인·결과 없음) nil
    func region(latitude: Double, longitude: Double) async -> String?
}

struct PlaceRegionResolver: PlaceRegionResolving {
    func region(latitude: Double, longitude: Double) async -> String? {
        let location = CLLocation(latitude: latitude, longitude: longitude)
        // 지오코더 요청은 한 번에 하나씩만 보낸다(애플 지오코더 사용량 제한). 요청마다 새로 만든다
        let geocoder = CLGeocoder()
        guard let placemark = try? await geocoder.reverseGeocodeLocation(location).first else { return nil }
        let region = PlaceRegionName.make(
            isoCountryCode: placemark.isoCountryCode,
            administrativeArea: placemark.administrativeArea,
            locale: AppLanguage.shared.locale
        )
        return region.isEmpty ? nil : region
    }
}

extension PlaceRegionName {
    /// 장소 검색 결과의 지역 이름. 장소를 붙이거나 바꿀 때 채운다 (GH-170 R-2, TC-5)
    static func make(mapItem: MKMapItem, locale: Locale = AppLanguage.shared.locale) -> String {
        let placemark = mapItem.placemark
        return make(isoCountryCode: placemark.isoCountryCode, administrativeArea: placemark.administrativeArea, locale: locale)
    }
}
