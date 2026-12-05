import Foundation
import MapKit

/// 지도 앱 공유에서 읽어 낸 장소 단서 (GH-130 R-5). 이름·주소·좌표 중 있는 것만 채운다
struct MapPlaceQuery: Equatable {
    var name: String = ""
    var address: String = ""
    var latitude: Double?
    var longitude: Double?

    /// 찾을 말(이름·주소)이 있는가. 좌표만 있으면(떨군 핀) 메타데이터 제목을 이름으로 채워 찾는다
    var hasSearchTerm: Bool {
        !name.isEmpty || !address.isEmpty
    }

    /// 아무 단서도 없다
    var isEmpty: Bool {
        !hasSearchTerm && coordinate == nil
    }

    var coordinate: CLLocationCoordinate2D? {
        guard let latitude, let longitude else { return nil }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

/// 공유받은 지도 링크를 실제 장소(이름·좌표·주소)로 푼다 (GH-130 R-5). 서버·API 키·위치 권한 없이 Apple 지도 검색만 쓴다
protocol MapPlaceResolving {
    /// 풀지 못하면 nil. completion 은 메인 스레드에서 부른다
    func resolve(_ query: MapPlaceQuery, completion: @escaping (WishPlace?) -> Void)
}

final class MapPlaceResolver: MapPlaceResolving {
    /// 좌표 주변에서만 찾는 범위(도). 같은 이름의 다른 지점을 고르지 않게 한다
    private static let searchSpan = 0.05

    func resolve(_ query: MapPlaceQuery, completion: @escaping (WishPlace?) -> Void) {
        let finish: (WishPlace?) -> Void = { place in DispatchQueue.main.async { completion(place) } }

        // 이름과 좌표가 다 있으면(Apple 지도 링크) 검색하지 않는다
        if !query.name.isEmpty, let coordinate = query.coordinate {
            finish(WishPlace(name: query.name, address: query.address, latitude: coordinate.latitude, longitude: coordinate.longitude))
            return
        }

        // 좌표 없이 주소가 오면(네이버·카카오 공유) 주소로 지역을 먼저 잡고 그 근처에서 이름을 찾는다.
        // 이름만으로 전국을 찾으면 같은 이름의 다른 지점(다른 도시의 체인점)을 고를 수 있다
        if query.coordinate == nil, !query.address.isEmpty {
            searchFirst(query.address, near: nil) { [weak self] addressItem in
                guard let self else { return }
                guard let addressItem else {
                    searchFirst(query.name, near: nil) { finish($0.flatMap { Self.place(from: $0, query: query) }) }
                    return
                }
                guard !query.name.isEmpty else {
                    finish(Self.place(from: addressItem, query: query))
                    return
                }
                searchFirst(query.name, near: Self.coordinate(of: addressItem)) { nameItem in
                    finish(Self.place(from: nameItem ?? addressItem, query: query))
                }
            }
            return
        }

        // 좌표가 있으면 그 주변에서, 없으면 이름으로 찾는다
        searchFirst(query.name.isEmpty ? query.address : query.name, near: query.coordinate) { item in
            finish(item.flatMap { Self.place(from: $0, query: query) })
        }
    }

    /// 첫 검색 결과. 찾을 말이 비었거나 결과가 없으면 nil
    private func searchFirst(_ term: String, near center: CLLocationCoordinate2D?, completion: @escaping (MKMapItem?) -> Void) {
        guard !term.isEmpty else {
            completion(nil)
            return
        }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = term
        if let center {
            request.region = MKCoordinateRegion(
                center: center,
                span: MKCoordinateSpan(latitudeDelta: Self.searchSpan, longitudeDelta: Self.searchSpan)
            )
        }
        MKLocalSearch(request: request).start { response, _ in
            completion(response?.mapItems.first)
        }
    }

    /// 공유받은 이름·주소를 우선하고, 없는 것만 검색 결과로 채운다
    private static func place(from mapItem: MKMapItem, query: MapPlaceQuery) -> WishPlace? {
        let coordinate = coordinate(of: mapItem)
        let name = query.name.isEmpty ? (mapItem.name ?? "") : query.name
        let address = query.address.isEmpty ? address(of: mapItem) : query.address
        return WishPlace.stored(name: name, address: address, latitude: coordinate.latitude, longitude: coordinate.longitude)
    }

    private static func coordinate(of mapItem: MKMapItem) -> CLLocationCoordinate2D {
        if #available(iOS 26.0, *) {
            return mapItem.location.coordinate
        } else {
            return mapItem.placemark.coordinate
        }
    }

    private static func address(of mapItem: MKMapItem) -> String {
        if #available(iOS 26.0, *) {
            return mapItem.address?.shortAddress ?? mapItem.address?.fullAddress ?? ""
        } else {
            return mapItem.placemark.title ?? ""
        }
    }
}
