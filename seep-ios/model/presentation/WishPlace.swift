import Foundation

/// 가고 싶은 곳에 붙인 실제 장소 (GH-31). 좌표는 MapKit 검색 결과를 그대로 저장한다.
struct WishPlace: Equatable, Hashable {
    let name: String
    let address: String
    let latitude: Double
    let longitude: Double
    /// 도장첩에서 묶는 지역 이름. 국내는 시·도 짧은 이름(서울·제주), 해외는 나라 이름(일본). 비어 있으면 아직 모름 (GH-170 R-2)
    var region: String

    init(name: String, address: String, latitude: Double, longitude: Double, region: String = "") {
        self.name = name
        self.address = address
        self.latitude = latitude
        self.longitude = longitude
        self.region = region
    }

    /// DB 에 저장된 값에서 만든다. 이름이 비어 있으면 장소 없음(nil)이다.
    static func stored(name: String, address: String, latitude: Double, longitude: Double, region: String = "") -> WishPlace? {
        guard !name.isEmpty else { return nil }
        return WishPlace(name: name, address: address, latitude: latitude, longitude: longitude, region: region)
    }
}

/// 역지오코딩으로 알아낸 지역 하나 (GH-170 R-6). 그사이 장소가 바뀌었으면 저장하지 않도록 지오코딩한 좌표를 같이 둔다
struct PlaceRegionUpdate: Equatable {
    let wishId: String
    let latitude: Double
    let longitude: Double
    let region: String
}
