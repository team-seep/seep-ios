import Foundation

/// 두 장소 사이 직선 거리와 그 표기 (GH-134 R-4a, R-8). 위치 권한 없이 저장된 좌표끼리만 계산한다
enum NearbyDistance {
    /// "가는 김에" 반경 (R-2)
    static let radiusMeters: Double = 1000
    /// 이보다 가까우면 같은 곳으로 본다 (R-4a)
    static let samePlaceMeters: Double = 1

    private static let earthRadiusMeters: Double = 6_371_000
    private static let metersPerFoot: Double = 0.3048
    private static let metersPerMile: Double = 1609.344

    /// 하버사인 직선 거리(m)
    static func meters(from origin: WishPlace, to destination: WishPlace) -> Double {
        let lat1 = origin.latitude * .pi / 180
        let lat2 = destination.latitude * .pi / 180
        let deltaLat = (destination.latitude - origin.latitude) * .pi / 180
        let deltaLon = (destination.longitude - origin.longitude) * .pi / 180
        let haversine = sin(deltaLat / 2) * sin(deltaLat / 2)
            + cos(lat1) * cos(lat2) * sin(deltaLon / 2) * sin(deltaLon / 2)
        return 2 * earthRadiusMeters * atan2(sqrt(haversine), sqrt(1 - haversine))
    }

    /// 거리 숫자·단위 ("250m", "1km", "800 ft", "0.4 mi"). 미터 지역은 50m 단위(최소 50m)·1km 이상은 km,
    /// 마일 지역은 1,000ft 미만이면 50ft 단위(최소 50ft), 그 이상은 0.1mi 단위 (R-4a, R-9)
    static func formatted(meters: Double, locale: Locale) -> String {
        formatter(locale: locale).string(from: rounded(meters: meters, locale: locale))
    }

    /// 카드마다 다시 그릴 때 포매터를 새로 만들지 않게 로케일별로 둔다 (메인 스레드에서만 쓴다)
    private static var formatters: [String: MeasurementFormatter] = [:]

    private static func formatter(locale: Locale) -> MeasurementFormatter {
        if let cached = formatters[locale.identifier] { return cached }
        let formatter = MeasurementFormatter()
        formatter.locale = locale
        formatter.unitOptions = .providedUnit
        formatter.unitStyle = .medium
        formatter.numberFormatter.maximumFractionDigits = 1
        formatters[locale.identifier] = formatter
        return formatter
    }

    /// 카드 거리 줄: "여기서 {거리}" / 같은 좌표면 "같은 곳이에요"
    static func label(meters: Double, locale: Locale) -> String {
        guard meters >= samePlaceMeters else { return Strings.Detail.Nearby.samePlace }
        return Strings.Detail.Nearby.distanceFormat(formatted(meters: meters, locale: locale))
    }

    private static func rounded(meters: Double, locale: Locale) -> Measurement<UnitLength> {
        switch locale.measurementSystem {
        case .us, .uk:
            let feet = roundedUp(meters / metersPerFoot, step: 50)
            if feet < 1000 {
                return Measurement(value: feet, unit: .feet)
            }
            return Measurement(value: (meters / metersPerMile * 10).rounded() / 10, unit: .miles)
        default:
            let roundedMeters = roundedUp(meters, step: 50)
            if roundedMeters < 1000 {
                return Measurement(value: roundedMeters, unit: .meters)
            }
            return Measurement(value: (roundedMeters / 100).rounded() / 10, unit: .kilometers)
        }
    }

    /// `step` 단위로 반올림하되 `step`보다 작아지지 않는다 (30m → 50m)
    private static func roundedUp(_ value: Double, step: Double) -> Double {
        max(step, (value / step).rounded() * step)
    }
}

/// "가는 김에" 카드 하나 (GH-134 R-4)
struct NearbyWishItem: Equatable, Identifiable {
    let id: String
    let emoji: String
    let title: String
    /// 사진 파일 이름. 파일이 실제로 있을 때만 (없으면 이모지 배경)
    let photoFileName: String?
    let meters: Double
}

/// 다른 가고 싶은 곳 중 반경 안의 것을 가까운 순으로 고른다 (GH-134 R-2)
enum NearbyWishFinder {
    static let maxCount = 10

    struct Result: Equatable {
        /// 가까운 순, 최대 `maxCount`개
        let items: [NearbyWishItem]
        /// 조건에 맞는 전체 개수(10개가 넘어도 전체)
        let totalCount: Int

        static let empty = Result(items: [], totalCount: 0)
    }

    /// 기준 위시가 섹션을 가질 수 있는지: 가고 싶어요 + 장소 있음 + 미완료 (R-1)
    static func isEligible(_ wish: Wish) -> Bool {
        wish.category == .wantToGo && wish.place != nil && !wish.isSuccess
    }

    /// - Parameter hasPhoto: 사진 파일이 실제로 있는지 (`WishPhotoStorage.photoURL`)
    static func find(
        for wish: Wish,
        in candidates: [Wish],
        hasPhoto: (String) -> Bool
    ) -> Result {
        guard isEligible(wish), let origin = wish.place else { return .empty }
        let matches = candidates.enumerated().compactMap { index, candidate -> (item: NearbyWishItem, index: Int)? in
            guard candidate.id != wish.id, isEligible(candidate), let place = candidate.place else { return nil }
            let meters = NearbyDistance.meters(from: origin, to: place)
            guard meters <= NearbyDistance.radiusMeters else { return nil }
            let photoFileName = candidate.photoFileName.isEmpty || !hasPhoto(candidate.photoFileName)
                ? nil
                : candidate.photoFileName
            let item = NearbyWishItem(
                id: candidate.id,
                emoji: candidate.emoji,
                title: candidate.title,
                photoFileName: photoFileName,
                meters: meters
            )
            return (item, index)
        }
        // 같은 거리면 저장소가 돌려준 순서를 지킨다
        let sorted = matches.sorted { (lhs: (item: NearbyWishItem, index: Int), rhs: (item: NearbyWishItem, index: Int)) -> Bool in
            if lhs.item.meters != rhs.item.meters {
                return lhs.item.meters < rhs.item.meters
            }
            return lhs.index < rhs.index
        }
        let items: [NearbyWishItem] = sorted.prefix(maxCount).map { $0.item }
        return Result(items: items, totalCount: sorted.count)
    }
}
