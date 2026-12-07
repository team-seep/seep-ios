import Foundation

/// 다녀온 곳 도장 하나 (GH-170 R-1). 따로 저장하지 않고 위시의 카테고리·장소·이룬 날에서 만든다
struct VisitedStamp: Equatable, Identifiable {
    let wishId: String
    let emoji: String
    let placeName: String
    /// 도장첩에서 묶는 지역. 비어 있으면 아직 모름 → '어딘가' 카드
    let region: String
    let finishDate: Date
    let latitude: Double
    let longitude: Double

    var id: String { wishId }

    /// 도장 기울기(-6°~6°). 위시 id 로 정해 열 때마다 같다 (R-4, TC-10)
    var tiltDegrees: Double { Self.tiltDegrees(wishId: wishId) }

    /// `String.hashValue`는 실행마다 바뀌어 쓰지 않는다. id 글자로 FNV-1a 해시를 만들어 -6…6 정수로 접는다
    static func tiltDegrees(wishId: String) -> Double {
        var hash: UInt32 = 2_166_136_261
        for byte in wishId.utf8 {
            hash ^= UInt32(byte)
            hash = hash &* 16_777_619
        }
        return Double(Int(hash % 13) - 6)
    }
}

/// 지역 카드 하나: "{지역} n곳" + 도장들 (R-4)
struct VisitedStampRegion: Equatable, Identifiable {
    /// 묶음 키(`PlaceRegionName.canonical`). 비어 있으면 '어딘가'
    let key: String
    /// 지금 앱 언어로 보일 이름. 비어 있으면 '어딘가'
    let name: String
    /// 최근 이룬 순
    let stamps: [VisitedStamp]

    var id: String { key }
    var isUnknown: Bool { key.isEmpty }
}

/// 이룬 싶 탭 '다녀온 곳' 카드 내용 (R-3)
struct VisitedStampsSummary: Equatable {
    static let recentLimit = 4

    let count: Int
    let regionCount: Int
    /// 최근 이룬 순 최대 4개
    let recentStamps: [VisitedStamp]
}

/// 도장 조건·지역 묶기 (GH-170 R-1, R-3, R-4)
enum VisitedStampBook {
    /// 가고 싶어요 + 장소 있음 + 이룸 (R-1). 장소 지도 '다녀온 곳' 필터도 같은 조건이다 (R-8)
    static func isStamp(_ wish: Wish) -> Bool {
        wish.category == .wantToGo && wish.place != nil && wish.isSuccess
    }

    /// 도장이 되는 위시를 최근 이룬 순으로
    static func stampWishes(_ wishes: [Wish]) -> [Wish] {
        wishes.filter(isStamp).sorted { finishDate(of: $0) > finishDate(of: $1) }
    }

    static func stamps(from wishes: [Wish]) -> [VisitedStamp] {
        stampWishes(wishes).compactMap { wish in
            guard let place = wish.place else { return nil }
            return VisitedStamp(
                wishId: wish.id,
                emoji: wish.emoji,
                placeName: place.name,
                region: place.region,
                finishDate: finishDate(of: wish),
                latitude: place.latitude,
                longitude: place.longitude
            )
        }
    }

    /// 지역 순서: 도장 많은 순 → 같으면 그 지역에서 가장 최근에 이룬 순. 아직 모르는 지역('어딘가')은 맨 뒤 (R-4, TC-4)
    static func regions(_ stamps: [VisitedStamp], locale: Locale = AppLanguage.shared.locale) -> [VisitedStampRegion] {
        var order: [String] = []
        var names: [String: String] = [:]
        var grouped: [String: [VisitedStamp]] = [:]
        for stamp in stamps.sorted(by: { $0.finishDate > $1.finishDate }) {
            let canonical = PlaceRegionName.canonical(stamp.region, locale: locale)
            if grouped[canonical.key] == nil {
                order.append(canonical.key)
                names[canonical.key] = canonical.name
            }
            grouped[canonical.key, default: []].append(stamp)
        }
        // order 는 최근 이룬 도장이 있는 지역부터라, 개수만 비교하는 안정 정렬이면 같은 개수끼리 최근 순이 남는다
        let regions = order.map { VisitedStampRegion(key: $0, name: names[$0] ?? $0, stamps: grouped[$0] ?? []) }
        let known = regions.filter { !$0.isUnknown }
        let unknown = regions.filter(\.isUnknown)
        return stableSortedByCount(known) + unknown
    }

    /// 'n개 지역'은 알아낸 지역만 센다. 아직 모르는 도장('어딘가')은 지역이 아니다
    static func summary(from wishes: [Wish], locale: Locale = AppLanguage.shared.locale) -> VisitedStampsSummary? {
        let stamps = stamps(from: wishes)
        guard !stamps.isEmpty else { return nil }
        let regionKeys = Set(stamps.map { PlaceRegionName.canonical($0.region, locale: locale).key }.filter { !$0.isEmpty })
        return VisitedStampsSummary(
            count: stamps.count,
            regionCount: regionKeys.count,
            recentStamps: Array(stamps.prefix(VisitedStampsSummary.recentLimit))
        )
    }

    /// 완료일이 없는 옛 데이터는 만든 날로 둔다 (이룬 싶 목록과 같은 규칙)
    static func finishDate(of wish: Wish) -> Date {
        wish.finishDate ?? wish.createdAt
    }

    private static func stableSortedByCount(_ regions: [VisitedStampRegion]) -> [VisitedStampRegion] {
        regions.enumerated()
            .sorted { lhs, rhs in
                lhs.element.stamps.count != rhs.element.stamps.count
                    ? lhs.element.stamps.count > rhs.element.stamps.count
                    : lhs.offset < rhs.offset
            }
            .map(\.element)
    }
}
