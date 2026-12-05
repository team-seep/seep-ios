import Foundation

/// 지우지 않고 보내준 기록 (GH-132 R-1, R-5). 저장 값은 `wish.letGoAt`·`letGoReason`·`letGoNote`
struct WishLetGo: Hashable {
    /// 보내준 시각
    let at: Date
    /// 고른 이유 칩. nil 이면 칩 없음
    let reason: LetGoReason?
    /// 남긴 한 줄. 비어 있으면 없음
    let note: String

    /// 한 줄 최대 글자 수. 이모지 하나를 한 글자로 센다 (R-4)
    static let maxNoteLength = 50

    init(at: Date, reason: LetGoReason?, note: String) {
        self.at = at
        self.reason = reason
        self.note = note
    }

    /// 저장 값에서 읽는다. 보낸 시각이 없으면 nil. 모르는 칩 키(미래 버전)는 칩 없음으로 본다 (R-5)
    init?(at: Date?, storedReason: String, note: String) {
        guard let at else { return nil }
        self.init(at: at, reason: LetGoReason(rawValue: storedReason), note: note)
    }

    /// 한 줄을 저장할 값으로 다듬는다: 줄바꿈을 빈칸으로, 앞뒤 공백을 지우고 최대 글자 수까지
    static func cleanedNote(_ text: String) -> String {
        String(singleLine(text).trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxNoteLength))
    }

    /// 줄바꿈(\n·\r\n·U+2028 등)을 모두 빈칸으로. 붙여 넣은 글도 한 줄로 보이게 한다
    static func singleLine(_ text: String) -> String {
        text.components(separatedBy: .newlines).joined(separator: " ")
    }
}

/// 보내주기 시트의 이유 칩 4개 (R-4). rawValue 가 `wish.letGoReason` 컬럼·로그 `reason` 값이다
enum LetGoReason: String, CaseIterable {
    case changedMind = "changed_mind"
    case notNow = "not_now"
    case replaced
    case unrealistic

    /// 칩·목록 줄 문구. 저장은 키로 하고 보여 줄 때 앱 언어로 바꾼다
    var title: String {
        switch self {
        case .changedMind: return Strings.LetGo.Reason.changedMind
        case .notNow: return Strings.LetGo.Reason.notNow
        case .replaced: return Strings.LetGo.Reason.replaced
        case .unrealistic: return Strings.LetGo.Reason.unrealistic
        }
    }
}
