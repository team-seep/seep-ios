import Foundation

/// 메인 탭 (GH-64 R-1). 적기는 탭이 아니라 시트라 여기 없다
enum MainTab: Hashable {
    case wish
    case finished
    case settings
}

/// 탭 내비게이션 스택에 쌓는 화면. 화면은 `DestinationView`가 고른다
enum AppDestination: Hashable {
    case wishDetail(id: String, isFinished: Bool)
    /// 사람별 모아보기 (GH-122 R-5)
    case companionWishes(personId: String, name: String)
    /// 검색. 이룬 싶 탭에서 열면 완료한 위시만 찾는다 (R-19)
    case search(finishedOnly: Bool)
    case badgeCollection
    case yearReviewList(year: Int)
    /// 장소 지도. `focusWishId`가 있으면 그 핀을 골라 카메라를 옮긴 채 연다 (GH-134 R-6).
    /// `filter`는 처음 고를 필터 — 도장첩 '지도로 보기'만 `.visited`로 연다 (GH-170 R-10, R-12)
    case placeMap(focusWishId: String? = nil, filter: PlaceMapFilter = .want)
    /// 다녀온 곳 도장첩 (GH-170 R-4)
    case visitedStamps
    case widgetGuide
    case controlGuide
    case license
    /// 새해 챌린지 (GH-166 R-4, R-13)
    case newYearChallenge
    /// 싶 달력 (GH-207 R-1)
    case wishCalendar
}

/// 아이패드 사이드바 항목 (GH-99 R-4). 싶: 카테고리 3개 / 돌아보기: 이룬 싶·배지·지도 / 앱: 설정
enum PadSection: Hashable {
    case category(Category)
    case finished
    case badges
    case placeMap
    case settings
}

/// 아이패드에서 목록 옆 상세 열에 보이는 위시 (GH-99 R-5, R-7)
struct PadWishSelection: Hashable {
    let id: String
    let isFinished: Bool
}

extension Category: Identifiable {
    var id: String { rawValue }
}

/// 위젯 링크를 앱이 뜨기 전까지 맡아 두는 곳 (GH-50 `Preference.reservedDeepLink`)
protocol ReservedDeepLinkStoring: AnyObject {
    var reservedDeepLink: String { get set }
}

extension Preference: ReservedDeepLinkStoring {}

/// 홈 시작 카테고리 설정과 마지막으로 본 카테고리 (GH-86 R-1, R-2)
protocol HomeCategoryStoring: AnyObject {
    var startCategory: Category? { get }
    var lastHomeCategory: Category { get set }
}

extension Preference: HomeCategoryStoring {}
