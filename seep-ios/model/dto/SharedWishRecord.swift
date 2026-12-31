import Foundation

import GRDB

/// `sharedWish` 테이블 한 줄. 같이 이루는 싶에서 둘이 같이 보는 부분만 떼어 둔 공유 사본 (GH-201, 마이그레이션 v24).
/// 내 `wish`는 `wish.sharedWishId`로 이 줄을 가리킨다. 메모·편지·저금·사진은 여기에 두지 않는다.
/// 멤버(`memberUids`·`memberNames`·`leftAt`)는 서버 함수만 바꾸므로 앱은 받아 적기만 하고 올리지 않는다 (설계 §4.2)
struct SharedWishRecord: Codable, Equatable, FetchableRecord, PersistableRecord, TableRecord {
    static let databaseTableName = "sharedWish"

    var id: String
    /// 멤버 uid 목록 JSON `["a","b"]` (최대 2명)
    var memberUids: String
    /// uid → 상대에게 보일 이름 JSON `{"a":"민준"}`
    var memberNames: String
    var title: String
    var emoji: String
    /// 초대할 때의 카테고리. 받는 사람의 싶을 만들 때만 쓰고, 그 뒤에는 각자 바꾼다
    var category: String
    var date: Date?
    var deadlineKind: String
    /// 먼저 "이뤘어요"를 한 사람
    var finishedByUid: String?
    var finishedAt: Date?
    /// 상대가 그만 같이 하기로 한 시각. 다시 누가 들어오면 nil
    var leftAt: Date?
    /// 나간 사람 이름. 서버는 나간 사람의 이름을 지우므로 이 기기에서만 기억한다(올리지 않는다)
    var leftName: String
    var updatedAt: Date
    var deletedAt: Date?

    enum Columns {
        static let id = Column(CodingKeys.id)
        static let deletedAt = Column(CodingKeys.deletedAt)
    }

    var members: [String] {
        (try? JSONDecoder().decode([String].self, from: Data(memberUids.utf8))) ?? []
    }

    var names: [String: String] {
        (try? JSONDecoder().decode([String: String].self, from: Data(memberNames.utf8))) ?? [:]
    }

    func partnerUid(me: String) -> String? {
        members.first { $0 != me }
    }

    static func json(_ members: [String]) -> String {
        (try? JSONEncoder().encode(members)).map { String(decoding: $0, as: UTF8.self) } ?? "[]"
    }

    static func json(_ names: [String: String]) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return (try? encoder.encode(names)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
    }

    static func databaseDateEncodingStrategy(for column: String) -> DatabaseDateEncodingStrategy { .timeIntervalSinceReferenceDate }
    static func databaseDateDecodingStrategy(for column: String) -> DatabaseDateDecodingStrategy { .timeIntervalSinceReferenceDate }
}

/// `sharedWishStep` 테이블 한 줄. 둘이 같이 체크하는 단계 (GH-201, 마이그레이션 v24).
/// 같이 이루는 동안에는 `wishStep` 대신 이 줄을 읽고 쓴다
struct SharedWishStepRecord: Codable, Equatable, FetchableRecord, PersistableRecord, TableRecord {
    static let databaseTableName = "sharedWishStep"

    var id: String
    var sharedWishId: String
    var title: String
    var isDone: Bool
    var doneAt: Date?
    /// 체크한 사람 uid. 체크를 풀면 nil
    var checkedByUid: String?
    var order: Int
    var updatedAt: Date
    var deletedAt: Date?

    enum Columns {
        static let sharedWishId = Column(CodingKeys.sharedWishId)
        static let isDone = Column(CodingKeys.isDone)
        static let doneAt = Column(CodingKeys.doneAt)
        static let checkedByUid = Column(CodingKeys.checkedByUid)
        static let deletedAt = Column(CodingKeys.deletedAt)
    }

    /// 체크 여부와 체크한 사람·시각을 같이 맞춘다. 이미 체크된 단계를 다시 체크해도 처음 체크한 사람을 지킨다
    mutating func setDone(_ isDone: Bool, by uid: String, at now: Date) {
        guard self.isDone != isDone else { return }
        self.isDone = isDone
        doneAt = isDone ? now : nil
        checkedByUid = isDone ? uid : nil
    }

    static func databaseDateEncodingStrategy(for column: String) -> DatabaseDateEncodingStrategy { .timeIntervalSinceReferenceDate }
    static func databaseDateDecodingStrategy(for column: String) -> DatabaseDateDecodingStrategy { .timeIntervalSinceReferenceDate }
}

/// `sharedWishNote` 테이블 한 줄. 같이 이룬 싶에 한 사람이 남긴 한마디 (GH-223, 마이그레이션 v25).
/// id 는 `{sharedWishId}_{authorUid}` — 한 사람이 싶 하나에 하나만 남기고, 규칙이 상대가 남겼는지 바로 확인한다 (R4 예외).
/// 서버에는 "남겼다는 표시"와 글을 나눠 둔다. 잠긴 글이 상대 기기로 미리 내려가지 않게 하려는 것이다 (설계 §4.2)
struct SharedWishNoteRecord: Codable, Equatable, FetchableRecord, PersistableRecord, TableRecord {
    static let databaseTableName = "sharedWishNote"

    var id: String
    var sharedWishId: String
    var authorUid: String
    /// 상대 글은 열리기 전까지 NULL. 거둔 글도 NULL
    var text: String?
    var updatedAt: Date
    var deletedAt: Date?

    static func databaseDateEncodingStrategy(for column: String) -> DatabaseDateEncodingStrategy { .timeIntervalSinceReferenceDate }
    static func databaseDateDecodingStrategy(for column: String) -> DatabaseDateDecodingStrategy { .timeIntervalSinceReferenceDate }
}

/// 공유 사본 하나와 그 단계들. 초대할 때 올리고, 수락하면 받는다
struct SharedCopy: Equatable {
    var wish: SharedWishRecord
    var steps: [SharedWishStepRecord]
}
