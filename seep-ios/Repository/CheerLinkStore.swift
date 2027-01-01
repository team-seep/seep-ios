import Foundation

import GRDB

/// `wish.cheerLinkId`에 적는 값 (GH-196). 처음 켠 링크는 `{id}`, 껐다가 n번째로 켠 링크는 `{n}:{id}`,
/// 끈 링크는 앞에 `off:`가 붙고, NULL 은 "링크를 모른다"다.
/// 끈 것과 모르는 것을 구분하지 않거나 순번이 없으면, 링크를 아직 못 받은 기기가 다른 값을 고쳐 올릴 때 친구에게 보낸 링크가 꺼진다
enum CheerLinkMark {
    private static let offPrefix = "off:"

    /// 켜 둔 링크의 id. 껐거나 모르면 nil
    static func liveId(_ value: String?) -> String? {
        guard let value, !value.hasPrefix(offPrefix) else { return nil }
        return value.split(separator: ":").last.map(String.init)
    }

    static func off(_ value: String?) -> String? {
        guard let value, !value.hasPrefix(offPrefix) else { return value }
        return offPrefix + value
    }

    /// 새로 켠 링크. 앞서 끈 링크가 있으면 순번을 올려, 옛 링크를 아직 든 기기의 값이 이기지 못하게 한다
    static func turningOn(_ linkId: String, after value: String?) -> String {
        guard let value else { return linkId }
        return "\(generation(value) + 1):\(linkId)"
    }

    /// 두 기기의 값을 합친다. 아는 쪽이 모르는 쪽을, 나중 순번이 앞 순번을, 끈 표시가 같은 링크의 켜짐을 이긴다.
    /// 두 기기가 따로 켜서 순번이 같으면 `newer`(시각이 같으면 양쪽이 같은 답을 내도록 큰 쪽)를 고른다
    static func merged(local: String?, remote: String?, newer: String?) -> String? {
        guard let local else { return remote }
        guard let remote, remote != local else { return local }
        let (localGeneration, remoteGeneration) = (generation(local), generation(remote))
        if localGeneration != remoteGeneration { return localGeneration > remoteGeneration ? local : remote }
        if off(local) == off(remote) { return off(local) }
        switch (liveId(local), liveId(remote)) {
        case (nil, .some): return remote
        case (.some, nil): return local
        default: return newer ?? max(local, remote)
        }
    }

    private static func generation(_ value: String) -> Int {
        let parts = value.split(separator: ":").filter { $0 != "off" }
        return parts.count == 2 ? Int(parts[0]) ?? 1 : 1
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
