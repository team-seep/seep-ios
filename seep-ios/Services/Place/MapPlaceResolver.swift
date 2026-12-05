import Foundation
import MapKit

/// 지도 앱 공유에서 읽어 낸 장소 단서 (GH-130 R-5). 이름·주소·좌표 중 있는 것만 채운다
struct MapPlaceQuery: Equatable {
    var name: String = ""
    var address: String = ""
    var latitude: Double?
    var longitude: Double?

    /// 이름·주소가 없으면 찾을 말이 없다. 좌표만 있으면(떨군 핀) 메타데이터 제목으로 찾는다
    var isEmpty: Bool {
        name.isEmpty && address.isEmpty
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
        // 이름과 좌표가 다 있으면(Apple 지도 링크) 검색하지 않는다
        if !query.name.isEmpty, let latitude = query.latitude, let longitude = query.longitude {
            let place = WishPlace(name: query.name, address: query.address, latitude: latitude, longitude: longitude)
            DispatchQueue.main.async { completion(place) }
            return
        }

        let terms = [query.name, query.address].filter { !$0.isEmpty }
        search(terms: terms, query: query, completion: completion)
    }

    /// 이름으로 먼저 찾고, 없으면 주소로 찾는다
    private func search(terms: [String], query: MapPlaceQuery, completion: @escaping (WishPlace?) -> Void) {
        guard let term = terms.first else {
            DispatchQueue.main.async { completion(nil) }
            return
        }

        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = term
        if let latitude = query.latitude, let longitude = query.longitude {
            request.region = MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
                span: MKCoordinateSpan(latitudeDelta: Self.searchSpan, longitudeDelta: Self.searchSpan)
            )
        }
        MKLocalSearch(request: request).start { [weak self] response, _ in
            guard let mapItem = response?.mapItems.first else {
                self?.search(terms: Array(terms.dropFirst()), query: query, completion: completion)
                return
            }
            let coordinate = Self.coordinate(of: mapItem)
            let name = query.name.isEmpty ? (mapItem.name ?? "") : query.name
            let address = query.address.isEmpty ? Self.address(of: mapItem) : query.address
            let place = WishPlace.stored(name: name, address: address, latitude: coordinate.latitude, longitude: coordinate.longitude)
            DispatchQueue.main.async { completion(place) }
        }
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
