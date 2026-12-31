import Foundation

import GRDB

/// 응원 링크의 동기화용 로컬 읽기·쓰기 (GH-196)
extension SyncStore {
    /// 켜 둔 응원 링크 (위시 id → 링크 id)
    func cheerLinks() -> [String: String] {
        (try? database?.writer.read { try CheerLinkStore.links(in: $0) }) ?? [:]
    }

    func pendingCheerRevokes(uid: String) -> [String] {
        (try? database?.writer.read { try CheerLinkStore.pendingRevokes(uid: uid, in: $0) }) ?? []
    }

    func removePendingCheerRevoke(uid: String, linkId: String) {
        _ = try? database?.writer.write { try CheerLinkStore.removePendingRevoke(uid: uid, linkId: linkId, in: $0) }
    }
}
