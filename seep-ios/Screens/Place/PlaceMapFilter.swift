import Foundation

/// 장소 지도 필터 (GH-170 R-8). 선택은 저장하지 않는다 — 지도는 매번 '가고 싶은 곳'으로 열고,
/// 도장첩 '지도로 보기'로 열 때만 '다녀온 곳'으로 연다 (R-12). rawValue 가 로그 `type` 값이다
enum PlaceMapFilter: String, CaseIterable, Hashable {
    /// 가고 싶어요 + 장소 + 미완료
    case want
    /// 가고 싶어요 + 장소 + 이룸 (도장 조건, R-1)
    case visited
}
