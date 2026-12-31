import Foundation

/// 로컬 SQLite 값 ⇄ Firestore 값 사이의 공통 표현. 엔진·저장소가 Firebase·GRDB 타입을 서로 모르게 한다 (GH-93)
enum SyncValue: Equatable {
    case null
    case integer(Int64)
    case double(Double)
    case text(String)
    case blob(Data)

    var doubleValue: Double? {
        switch self {
        case .integer(let value): return Double(value)
        case .double(let value): return value
        default: return nil
        }
    }

    var stringValue: String? {
        if case .text(let value) = self { return value }
        return nil
    }

    var isNull: Bool { self == .null }
}

/// 동기화하는 테이블 하나 = Firestore 최상위 컬렉션 하나 (설계 §4). 순서는 부모(`wish`)가 먼저
enum SyncCollection: String, CaseIterable {
    case wish
    case wishStep
    case wishSaving
    case wishNotification
    case wishJournal
    case wishTag
    case wishCompanion
    /// 예산 항목 (GH-181)
    case wishBudgetItem
    /// 같이 이루는 싶의 공유 사본. 내 문서와 달리 멤버 둘이 쓴다 (GH-201)
    case sharedWish
    case sharedWishStep
    /// 둘의 한마디 중 "남겼다는 표시" (GH-223). 글은 `sharedWishNoteTexts`에서 한 건씩 읽는다
    case sharedWishNote

    var tableName: String { rawValue }

    var collectionName: String {
        switch self {
        case .wish: return "wishes"
        case .wishStep: return "wishSteps"
        case .wishSaving: return "wishSavings"
        case .wishNotification: return "wishNotifications"
        case .wishJournal: return "wishJournals"
        case .wishTag: return "wishTags"
        case .wishCompanion: return "wishCompanions"
        case .wishBudgetItem: return "wishBudgetItems"
        case .sharedWish: return "sharedWishes"
        case .sharedWishStep: return "sharedWishSteps"
        case .sharedWishNote: return "sharedWishNotes"
        }
    }

    /// `wishId`로 위시에 딸린 줄인지
    var isChild: Bool { self != .wish && !isShared }

    /// 멤버 둘이 같이 보는 문서인지. 올리는 길이 따로다(`RemoteWishStore.pushShared`·`pushNote`)
    var isShared: Bool { self == .sharedWish || self == .sharedWishStep || self == .sharedWishNote }

    init?(tableName: String) {
        self.init(rawValue: tableName)
    }
}

/// Firestore `serverUpdatedAt`. 받아오기 커서로 쓴다 (기기 시계와 무관)
struct RemoteTimestamp: Comparable, Equatable {
    let seconds: Int64
    let nanoseconds: Int32

    static func < (lhs: RemoteTimestamp, rhs: RemoteTimestamp) -> Bool {
        (lhs.seconds, lhs.nanoseconds) < (rhs.seconds, rhs.nanoseconds)
    }

    /// `syncState`에 문자열로 둔다
    var stored: String { "\(seconds):\(nanoseconds)" }

    init(seconds: Int64, nanoseconds: Int32) {
        self.seconds = seconds
        self.nanoseconds = nanoseconds
    }

    init?(stored: String) {
        let parts = stored.split(separator: ":")
        guard parts.count == 2, let seconds = Int64(parts[0]), let nanoseconds = Int32(parts[1]) else { return nil }
        self.init(seconds: seconds, nanoseconds: nanoseconds)
    }
}

/// 서버와 주고받는 문서 하나. `fields`는 로컬 컬럼 이름 그대로다(ownerUid 등 서버 전용 필드는 빠진다)
struct SyncDocument: Equatable {
    let collection: SyncCollection
    let id: String
    var fields: [String: SyncValue]
    /// 받은 문서에만 있다
    var serverUpdatedAt: RemoteTimestamp?

    var updatedAt: Double { fields["updatedAt"]?.doubleValue ?? 0 }
    var isDeleted: Bool { !(fields["deletedAt"]?.isNull ?? true) }
    /// 이 문서가 속한 위시. 위시면 자기 id, 하위 문서면 `wishId`
    var wishId: String? { collection == .wish ? id : fields["wishId"]?.stringValue }
    /// 이 문서가 속한 공유 사본. 내 위시면 이어진 사본 id (GH-201)
    var sharedWishId: String? { collection == .sharedWish ? id : fields["sharedWishId"]?.stringValue }
}

/// push 할 때 서버 문서에 같이 쓰는 값
struct SyncMetadata: Equatable {
    let ownerUid: String
    let schemaVersion: String
    /// 삭제 표시 문서의 Firestore TTL 시각(`purgeAt`). 이 시각이 지나면 서버가 문서를 지운다 (설계 §6.5)
    let purgeAt: Date
}

/// 삭제 표시 정리 기준 (GH-93 4단계, 설계 §6.5)
enum TombstonePolicy {
    /// 서버 TTL·로컬 물리 삭제 모두 삭제 표시 후 90일
    static let retention: TimeInterval = 90 * 24 * 60 * 60
    /// 마지막으로 받은 지 이만큼 지난 기기는 증분 대신 전체를 다시 받는다.
    /// TTL 시각은 올린 기기의 시계로 정해지므로 기기 사이 시계 차이만큼 90일보다 여유를 둔다
    static let fullPullAfter: TimeInterval = 80 * 24 * 60 * 60
}
