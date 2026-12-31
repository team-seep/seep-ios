import CryptoKit
import Foundation

import GRDB

/// 같이 이루는 싶의 공유 사본을 읽고 쓴다 (GH-201). `WishRecordStore`가 단계·제목·D-day 를 다룰 때 부르고,
/// 화면·위젯은 지금처럼 `Wish`만 본다. 앱·위젯·공유 확장이 같이 쓴다
enum SharedWishStore {
    private enum StateKey {
        /// `SyncStore.StateKey.uid`와 같은 키. 위젯에는 동기화 코드가 없어 여기서도 이름을 안다
        static let uid = "uid"
        static let boundUid = "boundUid"
        static let leavePrefix = "together.leave."
        static let invitePrefix = "together.invite."
    }

    /// 살아 있는 공유 사본과 지금 로그인한 나
    struct Link {
        var copy: SharedWishRecord
        let uid: String
    }

    // MARK: - 읽기

    static func stateValue(_ key: String, in db: Database) throws -> String? {
        try String.fetchOne(db, sql: "SELECT value FROM syncState WHERE key = ?", arguments: [key])
    }

    static func setStateValue(_ value: String?, for key: String, in db: Database) throws {
        if let value {
            try db.execute(sql: "INSERT OR REPLACE INTO syncState (key, value) VALUES (?, ?)", arguments: [key, value])
        } else {
            try db.execute(sql: "DELETE FROM syncState WHERE key = ?", arguments: [key])
        }
    }

    static func currentUid(in db: Database) throws -> String? {
        try stateValue(StateKey.uid, in: db)
    }

    static func copy(id: String, in db: Database) throws -> SharedWishRecord? {
        try SharedWishRecord
            .filter(SharedWishRecord.Columns.id == id && SharedWishRecord.Columns.deletedAt == nil)
            .fetchOne(db)
    }

    /// 이 위시가 같이 이루는 중이면 그 사본. 로그아웃했거나 사본이 이 기기에 없으면 nil(혼자 싶)
    static func link(wishId: String, in db: Database) throws -> Link? {
        guard let sharedId = try String.fetchOne(
            db, sql: "SELECT sharedWishId FROM wish WHERE id = ? AND deletedAt IS NULL", arguments: [wishId]
        ) else { return nil }
        return try link(sharedWishId: sharedId, in: db)
    }

    static func link(sharedWishId: String, in db: Database) throws -> Link? {
        guard let uid = try currentUid(in: db), let copy = try copy(id: sharedWishId, in: db) else { return nil }
        return Link(copy: copy, uid: uid)
    }

    static func aliveSteps(sharedWishId: String, in db: Database) throws -> [SharedWishStepRecord] {
        try SharedWishStepRecord
            .filter(SharedWishStepRecord.Columns.sharedWishId == sharedWishId && SharedWishStepRecord.Columns.deletedAt == nil)
            .fetchAll(db)
            // 둘이 동시에 단계를 더하면 order 가 같을 수 있다. 두 기기가 같은 순서로 보게 id 로 가른다
            .sorted { ($0.order, $0.id) < ($1.order, $1.id) }
    }

    /// 이 공유 사본에 이어진 내 살아 있는 위시
    static func wishIds(sharedWishId: String, in db: Database) throws -> [String] {
        try String.fetchAll(db, sql: "SELECT id FROM wish WHERE sharedWishId = ? AND deletedAt IS NULL", arguments: [sharedWishId])
    }

    /// 같이 이루는 위시면 단계와 상태를 사본 값으로 바꾼다. 대부분의 사용자는 이어진 위시가 없어 질의를 더 하지 않는다
    static func attach(to wishes: [Wish], records: [WishRecord], in db: Database) throws -> [Wish] {
        let sharedIds = Dictionary(records.compactMap { record in record.sharedWishId.map { (record.id, $0) } }, uniquingKeysWith: { first, _ in first })
        guard !sharedIds.isEmpty else { return wishes }
        return try wishes.map { wish in
            guard let sharedId = sharedIds[wish.id], let link = try link(sharedWishId: sharedId, in: db) else { return wish }
            var wish = wish
            wish.steps = try aliveSteps(sharedWishId: sharedId, in: db).map { step(from: $0, link: link) }
            var together = together(link)
            together.notes = try SharedWishNoteStore.notes(link: link, finishNote: wish.finishNote, in: db)
            wish.together = together
            return wish
        }
    }

    static func together(_ link: Link) -> WishTogether {
        let copy = link.copy
        let partnerUid = copy.partnerUid(me: link.uid)
        let status: WishTogether.Status
        if let partnerUid {
            status = .together(partnerName: copy.names[partnerUid] ?? "")
        } else if copy.leftAt != nil {
            status = .partnerLeft(name: copy.leftName.isEmpty ? nil : copy.leftName)
        } else {
            status = .inviting
        }
        return WishTogether(
            sharedWishId: copy.id,
            status: status,
            isFinishedByPartner: partnerUid != nil && copy.finishedByUid == partnerUid
        )
    }

    private static func step(from record: SharedWishStepRecord, link: Link) -> WishStep {
        WishStep(id: record.id, title: record.title, isDone: record.isDone, order: record.order, checker: checker(of: record, link: link))
    }

    private static func checker(of record: SharedWishStepRecord, link: Link) -> WishStepChecker? {
        guard record.isDone, let uid = record.checkedByUid else { return nil }
        if uid == link.uid { return .me }
        let name = link.copy.names[uid] ?? link.copy.leftName
        return name.isEmpty ? nil : .partner(name: name)
    }

    // MARK: - 같이 보는 값 쓰기

    /// 단계 하나를 체크하거나 푼다
    static func setStepDone(_ isDone: (Bool) -> Bool, stepId: String, link: Link, now: Date, in db: Database) throws {
        guard var step = try aliveSteps(sharedWishId: link.copy.id, in: db).first(where: { $0.id == stepId }) else { return }
        let before = step
        step.setDone(isDone(step.isDone), by: link.uid, at: now)
        guard step != before else { return }
        step.updatedAt = now
        try step.update(db)
    }

    /// 수정 문서의 단계로 바꾼다. 바뀐 줄만 쓴다 — 안 바뀐 줄까지 다시 쓰면 상대가 방금 체크한 것을 옛 값으로 덮는다
    static func replaceSteps(with steps: [WishStep], link: Link, now: Date, in db: Database) throws {
        let alive = try aliveSteps(sharedWishId: link.copy.id, in: db)
        let keepIds = Set(steps.map(\.id))
        for old in alive where !keepIds.contains(old.id) {
            var deleted = old
            deleted.deletedAt = now
            deleted.updatedAt = now
            try deleted.update(db)
        }
        let aliveById = Dictionary(alive.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for step in steps {
            guard let old = aliveById[step.id] else {
                try insertStep(step, link: link, now: now, in: db)
                continue
            }
            var record = old
            let title = TogetherText.title(step.title)
            record.title = title
            record.order = step.order
            record.setDone(step.isDone, by: link.uid, at: now)
            guard record != old else { continue }
            record.updatedAt = now
            try record.update(db)
        }
    }

    private static func insertStep(_ step: WishStep, link: Link, now: Date, in db: Database) throws {
        // 고치는 사이 지워진 단계의 id 가 폼에 남아 있을 수 있다. 삭제가 이기므로(설계 §6.2) 되살리지 않는다
        guard try SharedWishStepRecord.fetchOne(db, key: step.id) == nil else { return }
        var record = SharedWishStepRecord(
            id: step.id,
            sharedWishId: link.copy.id,
            title: TogetherText.title(step.title),
            isDone: false,
            doneAt: nil,
            checkedByUid: nil,
            order: step.order,
            updatedAt: now,
            deletedAt: nil
        )
        record.setDone(step.isDone, by: link.uid, at: now)
        try record.insert(db)
    }

    /// 내가 고친 제목·이모지·D-day 를 사본에도 쓴다. 같으면 쓰지 않는다
    static func copyContent(fromWish wishId: String, now: Date, in db: Database) throws {
        guard var link = try link(wishId: wishId, in: db),
              let wish = try WishRecord.fetchOne(db, key: wishId) else { return }
        let before = link.copy
        link.copy.title = TogetherText.title(wish.title)
        link.copy.emoji = TogetherText.emoji(wish.emoji)
        link.copy.date = wish.date
        link.copy.deadlineKind = wish.deadlineKind
        guard link.copy != before else { return }
        link.copy.updatedAt = now
        try link.copy.update(db)
    }

    /// 받은 사본의 제목·이모지·D-day 를 내 위시에 맞춘다. 바꿨으면 true.
    /// `updatedAt`은 그대로 둔다 — 같은 사본을 받는 내 다른 기기도 스스로 맞추므로 위시를 다시 올릴 필요가 없다
    static func align(wishId: String, with copy: SharedWishRecord, in db: Database) throws -> Bool {
        guard var wish = try WishRecord.fetchOne(db, key: wishId) else { return false }
        let before = wish
        // 잘라 올린 긴 제목은 그대로 둔다
        if TogetherText.title(wish.title) != copy.title { wish.title = copy.title }
        if TogetherText.emoji(wish.emoji) != copy.emoji { wish.emoji = copy.emoji }
        wish.date = copy.date
        wish.deadlineKind = copy.deadlineKind
        guard wish != before else { return false }
        try wish.update(db)
        return true
    }

    /// 내가 이뤘다고 사본에 남긴다. 상대가 먼저 이뤘으면 그대로 둔다. 나간 사람의 표시는 없는 것으로 본다
    static func markFinished(wishId: String, now: Date, in db: Database) throws {
        guard var link = try link(wishId: wishId, in: db),
              !link.copy.members.contains(link.copy.finishedByUid ?? "") else { return }
        link.copy.finishedByUid = link.uid
        link.copy.finishedAt = now
        link.copy.updatedAt = now
        try link.copy.update(db)
    }

    /// 내 이룬 표시를 지우고, 그 완료에 남긴 한마디도 거둔다 (GH-223 R-8). 앱·위젯의 완료 취소가 모두 여기를 지난다
    static func unmarkFinished(wishId: String, now: Date, in db: Database) throws {
        guard var link = try link(wishId: wishId, in: db) else { return }
        try SharedWishNoteStore.withdraw(link: link, now: now, in: db)
        guard link.copy.finishedByUid == link.uid else { return }
        link.copy.finishedByUid = nil
        link.copy.finishedAt = nil
        link.copy.updatedAt = now
        try link.copy.update(db)
    }

    // MARK: - 혼자 싶으로

    enum SoloReason {
        /// 나갔거나, 취소했거나, 사본이 서버에서 사라졌다. 연결을 끊는다
        case left
        /// 로그아웃. 연결 id 를 남겨 다시 로그인하면 이어진다
        case signedOut
    }

    /// 단계를 내 `wishStep`으로 복사하고 사본을 이 기기에서 지운다
    static func convertToSolo(sharedWishId: String, reason: SoloReason, now: Date, in db: Database) throws {
        let steps = try aliveSteps(sharedWishId: sharedWishId, in: db)
        let uid = try currentUid(in: db)
        for wishId in try wishIds(sharedWishId: sharedWishId, in: db) {
            let soloIds = Dictionary(
                steps.map { ($0.id, soloStepId($0.id, wishId: wishId, reason: reason)) }, uniquingKeysWith: { first, _ in first }
            )
            for step in steps {
                let record = WishStepRecord(
                    id: soloIds[step.id] ?? UUID().uuidString,
                    wishId: wishId,
                    title: step.title,
                    isDone: step.isDone,
                    // 내가 체크한 것만 내 활동으로 센다 (GH-146)
                    doneAt: step.checkedByUid == uid ? step.doneAt : nil,
                    order: step.order,
                    updatedAt: now,
                    deletedAt: nil
                )
                try record.upsert(db)
            }
            if reason == .signedOut {
                try SharedWishRelink.save(wishId: wishId, sharedWishId: sharedWishId, soloIds: soloIds, in: db)
            } else {
                try WishRecordStore.updateWish(id: wishId, now: now, in: db) { $0.sharedWishId = nil }
            }
        }
        try deleteCopy(id: sharedWishId, in: db)
    }

    /// 내 기기 두 대가 각자 혼자 싶으로 바꿔도 같은 단계가 둘이 되지 않게 id 를 정해진 값으로 만든다.
    /// 로그아웃은 한 기기의 일이고 여러 번 할 수 있어 매번 새 id 를 쓴다(지운 id 를 되살리면 삭제가 이긴다)
    private static func soloStepId(_ stepId: String, wishId: String, reason: SoloReason) -> String {
        guard reason == .left else { return UUID().uuidString }
        let digest = Array(SHA256.hash(data: Data("\(wishId):\(stepId)".utf8)))
        return digest.withUnsafeBytes { NSUUID(uuidBytes: $0.bindMemory(to: UInt8.self).baseAddress).uuidString }
    }

    /// 사본을 이 기기에서만 지운다. 물리 삭제라 아웃박스 트리거가 불리지 않는다
    static func deleteCopy(id: String, in db: Database) throws {
        try SharedWishNoteStore.deleteAll(sharedWishId: id, in: db)
        try db.execute(sql: "DELETE FROM sharedWishStep WHERE sharedWishId = ?", arguments: [id])
        try db.execute(sql: "DELETE FROM sharedWish WHERE id = ?", arguments: [id])
        try setStateValue(nil, for: StateKey.invitePrefix + id, in: db)
    }

    // MARK: - 나가기 예약

    /// 같이 하던 위시를 지웠다. 오프라인일 수 있어 나가기는 적어 두고 다음 동기화 때 보낸다.
    /// 로그아웃한 채 지웠으면 이 기기가 묶인 계정 이름으로 적어 둔다
    static func scheduleLeave(sharedWishId: String, in db: Database) throws {
        if let uid = try currentUid(in: db) ?? stateValue(StateKey.boundUid, in: db) {
            try setStateValue("1", for: leaveKey(uid: uid, sharedWishId: sharedWishId), in: db)
        }
        try deleteCopy(id: sharedWishId, in: db)
    }

    static func pendingLeaves(uid: String, in db: Database) throws -> [String] {
        let prefix = leaveKey(uid: uid, sharedWishId: "")
        return try String.fetchAll(db, sql: "SELECT key FROM syncState WHERE substr(key, 1, ?) = ?", arguments: [prefix.count, prefix])
            .map { String($0.dropFirst(prefix.count)) }
    }

    static func removePendingLeave(uid: String, sharedWishId: String, in db: Database) throws {
        try setStateValue(nil, for: leaveKey(uid: uid, sharedWishId: sharedWishId), in: db)
    }

    private static func leaveKey(uid: String, sharedWishId: String) -> String {
        "\(StateKey.leavePrefix)\(uid).\(sharedWishId)"
    }

    // MARK: - 보낸 초대

    static func invite(sharedWishId: String, in db: Database) throws -> SentInvite? {
        try stateValue(StateKey.invitePrefix + sharedWishId, in: db).flatMap(SentInvite.init(stored:))
    }

    static func setInvite(_ invite: SentInvite, sharedWishId: String, in db: Database) throws {
        try setStateValue(invite.stored, for: StateKey.invitePrefix + sharedWishId, in: db)
    }

    /// "이 기기 싶 지우기": 사본도 지운다. 같이 하기에서 나가지는 않는다(로그인하면 다시 받는다)
    static func eraseAll(in db: Database) throws {
        try SharedWishNoteRecord.deleteAll(db)
        try SharedWishStepRecord.deleteAll(db)
        try SharedWishRecord.deleteAll(db)
        try SharedWishRelink.forgetAll(in: db)
        try db.execute(
            sql: "DELETE FROM syncState WHERE substr(key, 1, ?) = ?",
            arguments: [StateKey.invitePrefix.count, StateKey.invitePrefix]
        )
    }
}

/// 이 기기에서 보낸 초대 링크. 다시 보내기가 아직 쓸 수 있는 링크면 같은 링크를 쓴다
struct SentInvite: Equatable {
    let token: String
    let expiresAt: Date

    init(token: String, expiresAt: Date) {
        self.token = token
        self.expiresAt = expiresAt
    }

    init?(stored: String) {
        let parts = stored.split(separator: "|")
        guard parts.count == 2, let seconds = Double(parts[1]) else { return nil }
        self.init(token: String(parts[0]), expiresAt: Date(timeIntervalSinceReferenceDate: seconds))
    }

    var stored: String { "\(token)|\(expiresAt.timeIntervalSinceReferenceDate)" }
}
