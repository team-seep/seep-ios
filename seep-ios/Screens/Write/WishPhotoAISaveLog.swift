import Foundation

/// 적기 저장 클릭에 붙일 사진 AI 제안 결과 (GH-197 트래킹). 사진 AI 제안이 온 적이 있을 때만 만든다
struct PhotoAISaveLog: Equatable {
    /// AI 제안으로 채운 제목(빈 제목 자동 채움 또는 제목 칩). 채운 적 없으면 nil
    var filledTitle: String?
    /// 사진을 보고 고른 카테고리
    let category: Category

    /// kept: 채운 제목 그대로 저장 / edited: 채운 뒤 고침 / none: AI 제목을 쓰지 않음
    func titleValue(current: String) -> String {
        guard let filledTitle else { return "none" }
        return current == filledTitle ? "kept" : "edited"
    }

    /// kept: 저장한 카테고리가 AI 카테고리와 같다 / changed: 다르다
    func categoryValue(current: Category) -> String {
        current == category ? "kept" : "changed"
    }
}
