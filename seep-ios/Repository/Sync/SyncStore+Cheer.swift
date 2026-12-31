import Foundation

import GRDB

/// 응원 링크의 동기화용 로컬 읽기·쓰기 (GH-196)
extension SyncStore {
    /// 켜 둔 응원 링크 (위시 id → 링크 id)
    func cheerLinks() -> [String: String] {
        (try? database?.writer.read { try CheerLinkStore.links(in: $0) }) ?? [:]
    }

    // MARK: 받은 문서 적용

    /// 받기 전 이 기기의 값. 위시가 아니거나 처음 받는 위시면 nil
    struct CheerLinkBefore {
        let value: String?
        let updatedAt: Double
    }

    struct CheerLinkMerge {
        /// 이 기기가 몰랐던 링크를 채웠거나 꺼진 것을 알았다
        let changesLocal: Bool
        /// 서버 값이 뒤처져 다시 올려야 한다
        let changesRemote: Bool
    }

    static func cheerLinkValue(_ document: SyncDocument, in db: Database) throws -> CheerLinkBefore? {
        guard document.collection == .wish else { return nil }
        return try Row.fetchOne(db, sql: "SELECT cheerLinkId, updatedAt FROM wish WHERE id = ?", arguments: [document.id])
            .map { CheerLinkBefore(value: $0["cheerLinkId"], updatedAt: $0["updatedAt"]) }
    }

    /// 링크만은 줄 단위 LWW 로 정하지 않는다 (R-3). 끊은 링크는 되살릴 수 없어, 링크를 아직 모르는 기기의
    /// 더 새 수정이 친구에게 보낸 링크를 끄면 안 된다. `updatedAt`은 그대로 둬 다른 값의 LWW 판단을 바꾸지 않는다
    static func mergeCheerLink(_ document: SyncDocument, before: CheerLinkBefore?, in db: Database) throws -> CheerLinkMerge? {
        guard let before,
              let row = try Row.fetchOne(
                  db, sql: "SELECT cheerLinkId, deletedAt, letGoAt FROM wish WHERE id = ?", arguments: [document.id]
              ) else { return nil }
        let remote = document.fields["cheerLinkId"]?.stringValue
        let remoteTime = document.updatedAt
        let newer = remoteTime == before.updatedAt ? nil : (remoteTime > before.updatedAt ? remote : before.value)
        var merged = CheerLinkMark.merged(local: before.value, remote: remote, newer: newer)
        // 지우거나 보내준 싶을 다시 꺼내도 링크는 돌아오지 않는다
        if row["deletedAt"] != nil || row["letGoAt"] != nil { merged = CheerLinkMark.off(merged) }
        if merged != row["cheerLinkId"] as String? {
            try db.execute(sql: "UPDATE wish SET cheerLinkId = ? WHERE id = ?", arguments: [merged, document.id])
        }
        return CheerLinkMerge(changesLocal: merged != before.value, changesRemote: merged != remote)
    }

    func pendingCheerRevokes(uid: String) -> [String] {
        (try? database?.writer.read { try CheerLinkStore.pendingRevokes(uid: uid, in: $0) }) ?? []
    }

    func removePendingCheerRevoke(uid: String, linkId: String) {
        _ = try? database?.writer.write { try CheerLinkStore.removePendingRevoke(uid: uid, linkId: linkId, in: $0) }
    }
}
