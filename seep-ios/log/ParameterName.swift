import Foundation

struct ParameterName: RawRepresentable, Hashable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }
}

extension ParameterName {
    static let screen = ParameterName(rawValue: "screen")
    static let objectId = ParameterName(rawValue: "object_id")
    static let objectType = ParameterName(rawValue: "object_type")
    static let type = ParameterName(rawValue: "type")
    static let value = ParameterName(rawValue: "value")
    static let count = ParameterName(rawValue: "count")
    static let category = ParameterName(rawValue: "category")
    static let wishId = ParameterName(rawValue: "wish_id")
    static let isDone = ParameterName(rawValue: "is_done")
    static let hasTargetAmount = ParameterName(rawValue: "has_target_amount")
    /// 저장한 위시의 태그 수 (GH-136)
    static let tagCount = ParameterName(rawValue: "tag_count")
    /// 홈 태그 칩: 기본 태그 rawValue / custom / all. 직접 입력한 글자는 보내지 않는다 (GH-136)
    static let tagType = ParameterName(rawValue: "tag_type")
    static let year = ParameterName(rawValue: "year")
    static let badgeId = ParameterName(rawValue: "badge_id")
    /// 설정 탭 잠금 줄을 눌렀을 때 잠금이 켜져 있었는지 (GH-64)
    static let enabled = ParameterName(rawValue: "enabled")
    /// 더하기 칩으로 꺼낸 칸 (GH-70)
    static let block = ParameterName(rawValue: "block")
    /// 사진 속 글자 칩 종류: title / amount (GH-144)
    static let kind = ParameterName(rawValue: "kind")
    /// 사진 속 글자 칩 줄의 제목 칩 수 (GH-144)
    static let titleCount = ParameterName(rawValue: "title_count")
    /// 사진 속 글자 칩 줄에 금액 칩이 있는지 (GH-144)
    static let hasAmount = ParameterName(rawValue: "has_amount")
    /// 완료 소감 시트에서 고른 기대 비교: worse / same / better (GH-139)
    static let expectation = ParameterName(rawValue: "expectation")
    /// 보내주기 이유 칩 키(`LetGoReason`) 또는 none (GH-132)
    static let reason = ParameterName(rawValue: "reason")
    /// 보내주기 한 줄을 남겼는지. 글자는 보내지 않는다 (GH-132)
    static let hasNote = ParameterName(rawValue: "has_note")
    /// db_migration 결과: success / failure (GH-79 R-22)
    static let result = ParameterName(rawValue: "result")
    static let wishCount = ParameterName(rawValue: "wish_count")
    /// 겹치거나 비어 있어 새 id 를 붙인 레코드 수
    static let reassignedIdCount = ParameterName(rawValue: "reassigned_id_count")
    static let errorType = ParameterName(rawValue: "error_type")
    /// db_migration 이 돈 계기: launch / retry / reimport (GH-96)
    static let trigger = ParameterName(rawValue: "trigger")
    /// sync_push 에서 올린 사진 수, sync_pull 에서 내려받은 사진 수 (GH-93 3단계)
    static let photoCount = ParameterName(rawValue: "photo_count")
    /// sync_pull 에서 물리 삭제한 로컬 줄 수: 90일 지난 삭제 표시 + 전체 다시 받기에서 서버에 없던 줄 (GH-93 4단계)
    static let purgeCount = ParameterName(rawValue: "purge_count")
    /// sync_pull 이 오래 안 켠 기기라 전체 다시 받기였으면 1 (GH-93 4단계)
    static let isFullPull = ParameterName(rawValue: "is_full_pull")
    /// 원본 Realm 의 위시 수. wish_count 와 다르면 이전에서 빠진 것이 있다 (GH-96 R-15)
    static let realmWishCount = ParameterName(rawValue: "realm_wish_count")
    /// 재이전으로 새로 들어간 위시 수·하위 줄 수 (GH-96 R-7)
    static let restoredWishCount = ParameterName(rawValue: "restored_wish_count")
    static let restoredRowCount = ParameterName(rawValue: "restored_row_count")
    /// 공유 확장 시트가 받은 것: link / map / text (GH-130)
    static let contentType = ParameterName(rawValue: "content_type")
    /// "1년 전 오늘" 카드 줄이 몇 년 전에 이룬 싶인지 (GH-131)
    static let yearsAgo = ParameterName(rawValue: "years_ago")
    /// 설정 스위치를 바꾼 뒤 값 (GH-131 R-8)
    static let isOn = ParameterName(rawValue: "is_on")
}
