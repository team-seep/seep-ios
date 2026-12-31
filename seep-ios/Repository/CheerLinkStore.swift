import Foundation

import GRDB

/// `wish.cheerLinkId`에 적는 값 (GH-196). 켜 둔 링크는 id 그대로, 끈 링크는 `off:{id}`, NULL 은 "링크를 모른다"다.
/// 끈 것과 모르는 것을 NULL 하나로 적으면, 링크를 아직 못 받은 기기가 다른 값을 고쳐 올릴 때 친구에게 보낸 링크가 꺼진다
enum CheerLinkMark {
    private static let offPrefix = "off:"

    static func liveId(_ value: String?) -> String? {
        guard let value, !value.hasPrefix(offPrefix) else { return nil }
        return value
    }

    static func off(_ value: String?) -> String? {
        liveId(value).map { offPrefix + $0 } ?? value
    }

    /// 두 기기의 값을 합친다. 아는 쪽이 모르는 쪽을, 끈 표시가 같은 링크의 켜짐을, 켜 둔 새 링크가 옛 링크의 끈 표시를 이긴다.
    /// 서로 다른 링크를 켰으면 `newer`(시각이 같으면 양쪽이 같은 답을 내도록 큰 쪽)를 고른다
    static func merged(local: String?, remote: String?, newer: String?) -> String? {
        guard let local else { return remote }
        guard let remote, remote != local else { return local }
        if off(local) == off(remote) { return off(local) }
        switch (liveId(local), liveId(remote)) {
        case (nil, .some): return remote
        case (.some, nil): return local
        default: return newer ?? max(local, remote)
        }
    }
}

/// 응원 링크의 로컬 줄 (GH-196). 켜 둔 링크는 `wish.cheerLinkId`, 서버에서 끊어야 할 링크는 `syncState`에 적어 둔다.
/// 위젯·공유 확장도 위시를 지우거나 바꿀 수 있는 `WishRecordStore`를 같이 쓰므로 여기도 세 타깃이 같이 쓴다
enum CheerLinkStore {
    private static let revokePrefix = "cheer.revoke."

    /// 링크가 켜져 있는, 살아 있고 보내지 않은 위시 (위시 id → 링크 id)
    static func links(in db: Database) throws -> [String: String] {
        let rows = try WishRecordStore.activeWishes().filter(WishRecord.Columns.cheerLinkId != nil).fetchAll(db)
        return Dictionary(rows.compactMap { row in CheerLinkMark.liveId(row.cheerLinkId).map { (row.id, $0) } }, uniquingKeysWith: { first, _ in first })
    }

    static func linkId(wishId: String, in db: Database) throws -> String? {
        try links(in: db)[wishId]
    }

    // MARK: - 끊기 예약

    /// 오프라인일 수 있어 적어 두고 다음 동기화 때 서버에서 끊는다. 로그아웃한 채면 이 기기가 묶인 계정 이름으로 적는다
    static func scheduleRevoke(linkId: String, in db: Database) throws {
        guard let uid = try SharedWishStore.ownerUid(in: db) else { return }
        try SharedWishStore.setStateValue("1", for: revokeKey(uid: uid, linkId: linkId), in: db)
    }

    static func pendingRevokes(uid: String, in db: Database) throws -> [String] {
        let prefix = revokeKey(uid: uid, linkId: "")
        return try String.fetchAll(db, sql: "SELECT key FROM syncState WHERE substr(key, 1, ?) = ?", arguments: [prefix.count, prefix])
            .map { String($0.dropFirst(prefix.count)) }
    }

    static func removePendingRevoke(uid: String, linkId: String, in db: Database) throws {
        try SharedWishStore.setStateValue(nil, for: revokeKey(uid: uid, linkId: linkId), in: db)
    }

    private static func revokeKey(uid: String, linkId: String) -> String {
        "\(revokePrefix)\(uid).\(linkId)"
    }
}
