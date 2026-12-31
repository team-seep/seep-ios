import Foundation

import GRDB

/// 상대가 한 일. 앱을 열 때 받아온 변경에서 찾아 토스트 한 번으로 알린다 (GH-201 소식)
struct TogetherNews: Equatable {
    let wishId: String
    let partnerName: String
    var checkedCount = 0
    var hasJoined = false
    var hasFinished = false
    var hasLeft = false
    /// 한마디를 남겼다 (GH-223)
    var hasNewNote = false
    /// 상대의 한마디가 이번에 열렸다
    var hasOpenedNote = false

    var isEmpty: Bool { checkedCount == 0 && !hasJoined && !hasFinished && !hasLeft && !hasNewNote && !hasOpenedNote }

    /// 같은 싶의 소식은 하나로 묶는다
    static func merged(_ news: [TogetherNews]) -> [TogetherNews] {
        news.reduce(into: []) { result, item in
            guard let index = result.firstIndex(where: { $0.wishId == item.wishId }) else {
                result.append(item)
                return
            }
            var merged = item
            merged.checkedCount += result[index].checkedCount
            merged.hasJoined = item.hasJoined || result[index].hasJoined
            merged.hasFinished = item.hasFinished || result[index].hasFinished
            merged.hasLeft = item.hasLeft || (result[index].hasLeft && !item.hasJoined)
            merged.hasNewNote = item.hasNewNote || result[index].hasNewNote
            merged.hasOpenedNote = item.hasOpenedNote || result[index].hasOpenedNote
            result[index] = merged
        }
    }
}

/// 받은 문서를 적용하면서 같이 이루는 싶을 맞춘다 (GH-201, 설계 §4.2). 적용 전 상태를 들고 있다가 `finish`에서
/// 내 위시 맞추기·끊긴 사본 정리·상대 소식 찾기를 한다. 한 트랜잭션 안에서만 쓴다
struct TogetherApply {
    struct Result {
        var changedWishIds: Set<String> = []
        var news: [TogetherNews] = []
        /// 맞추면서 바뀌어 다시 올릴 줄: 삭제 표시한 내 줄(같이 하는 단계로 바뀐 내 단계, D-day 가 없어져 지운 알림), 내 이룬 표시를 채운 사본
        var rowsToPush: [(collection: SyncCollection, id: String)] = []
    }

    private let copiesBefore: [String: SharedWishRecord]
    private let stepsBefore: [String: SharedWishStepRecord]
    /// 이 배치에서 받은 위시 id → 받기 전 이어져 있던 사본 id
    private let linksBefore: [String: String]
    private let sharedIds: Set<String>
    private let sharedStepIds: [String]
    private let notesBefore: [String: SharedWishNoteRecord]
    /// 이 배치에서 받은 한마디 표시 (GH-223)
    private let noteIds: Set<String>
    /// 이 배치에서 받은 위시 중 받기 전에 이룬 것
    private let finishedBefore: Set<String>

    init(documents: [SyncDocument], in db: Database) throws {
        let wishIds = documents.filter { $0.collection == .wish }.map(\.id)
        linksBefore = try Dictionary(
            uniqueKeysWithValues: Row
                .fetchAll(db, sql: "SELECT id, sharedWishId FROM wish WHERE sharedWishId IS NOT NULL")
                .map { (row: Row) -> (String, String) in (row["id"], row["sharedWishId"]) }
                .filter { wishIds.contains($0.0) }
        )
        finishedBefore = try Set(String.fetchAll(db, sql: "SELECT id FROM wish WHERE isSuccess")).intersection(wishIds)
        sharedIds = Set(documents.compactMap(\.sharedWishId)).union(linksBefore.values)
        sharedStepIds = documents.filter { $0.collection == .sharedWishStep }.map(\.id)
        noteIds = Set(documents.filter { $0.collection == .sharedWishNote }.map(\.id))
        notesBefore = try Dictionary(uniqueKeysWithValues: SharedWishNoteRecord.fetchAll(db, keys: noteIds).map { ($0.id, $0) })
        copiesBefore = try Dictionary(uniqueKeysWithValues: SharedWishRecord.fetchAll(db, keys: sharedIds).map { ($0.id, $0) })
        stepsBefore = try Dictionary(uniqueKeysWithValues: SharedWishStepRecord.fetchAll(db, keys: sharedStepIds).map { ($0.id, $0) })
    }

    /// 멤버·이름·나간 시각만 쓴다. 사본이 아직 없으면 아무것도 하지 않는다(새 줄은 통째로 들어간다)
    static func writeMembership(_ document: SyncDocument, in db: Database) throws {
        guard var copy = try SharedWishRecord.fetchOne(db, key: document.id) else { return }
        let before = copy
        copy.memberUids = document.fields["memberUids"]?.stringValue ?? copy.memberUids
        copy.memberNames = document.fields["memberNames"]?.stringValue ?? copy.memberNames
        copy.leftAt = document.fields["leftAt"]?.doubleValue.map(Date.init(timeIntervalSinceReferenceDate:))
        // 나간 사람의 "이뤘다" 표시는 서버 함수가 지운다. 남겨 두면 내 이룬 표시가 안 올라간다
        if let finisher = copy.finishedByUid, !copy.members.contains(finisher) {
            copy.finishedByUid = nil
            copy.finishedAt = nil
        }
        guard copy != before else { return }
        try copy.update(db)
    }

    func finish(in db: Database) throws -> Result {
        var result = Result()
        guard !sharedIds.isEmpty else { return result }
        try removeUnlinkedCopies(in: db)
        guard let uid = try SharedWishStore.currentUid(in: db) else { return result }

        for sharedId in sharedIds.sorted() {
            guard var copy = try SharedWishStore.copy(id: sharedId, in: db) else { continue }
            try rememberLeftName(&copy, me: uid, in: db)
            try settleNotes(of: copy, me: uid, in: db)
            for wishId in try SharedWishStore.wishIds(sharedWishId: sharedId, in: db) {
                // 로그아웃한 동안 고친 것을 먼저 옮긴다. 옮기고 나면 복사해 둔 단계는 지운다
                let relinked = try SharedWishRelink.apply(wishId: wishId, link: .init(copy: copy, uid: uid), now: Date(), in: db)
                if relinked.isWishChanged {
                    result.rowsToPush.append((.sharedWish, sharedId))
                    copy = try SharedWishStore.copy(id: sharedId, in: db) ?? copy
                }
                result.rowsToPush += relinked.stepIds.map { (.sharedWishStep, $0) }
                if let noteId = relinked.noteId { result.rowsToPush.append((.sharedWishNote, noteId)) }
                if let noteId = try withdrawNoteIfUnfinished(wishId: wishId, link: .init(copy: copy, uid: uid), in: db) {
                    result.rowsToPush.append((.sharedWishNote, noteId))
                }
                result.rowsToPush += try replaceSoloSteps(wishId: wishId, in: db).map { (.wishStep, $0) }
                if try SharedWishStore.align(wishId: wishId, with: copy, in: db) || hasChanged(copy)
                    || hasChangedSteps(of: sharedId, in: db) || hasChangedNotes(of: sharedId, in: db) {
                    result.changedWishIds.insert(wishId)
                }
                if copy.date == nil {
                    result.rowsToPush += try removeNotifications(wishId: wishId, in: db).map { (.wishNotification, $0) }
                }
                // 둘 다 이뤘는데 먼저 이룬 상대가 취소하면 표시가 빈다. 내가 이룬 것을 알린다
                if copy.finishedByUid == nil, try isFinishedByMe(wishId: wishId, in: db) {
                    try SharedWishStore.markFinished(wishId: wishId, now: Date(), in: db)
                    result.rowsToPush.append((.sharedWish, sharedId))
                }
                if let news = try news(of: copy, wishId: wishId, me: uid, in: db) { result.news.append(news) }
            }
        }
        return result
    }

    /// 내 다른 기기에서 완료를 취소했다. 그 기기가 한마디를 아직 모르거나 예전 버전이면 거두지 못하므로 여기서 거둔다 (GH-223 R-8).
    /// 이룬 상태에서 바뀐 것만 본다 — 원래 안 이룬 것으로 알던 기기는 다른 기기가 이루고 남긴 것을 아직 못 받았을 수 있다
    private func withdrawNoteIfUnfinished(wishId: String, link: SharedWishStore.Link, in db: Database) throws -> String? {
        guard finishedBefore.contains(wishId), try !isFinishedByMe(wishId: wishId, in: db),
              try SharedWishNoteStore.withdraw(link: link, now: Date(), in: db) else { return nil }
        return SharedWishNoteStore.id(sharedWishId: link.copy.id, uid: link.uid)
    }

    private func isFinishedByMe(wishId: String, in db: Database) throws -> Bool {
        try WishRecord.fetchOne(db, key: wishId)?.isSuccess == true
    }

    /// 내 다른 기기에서 지웠거나 그만 같이 하기로 한 위시의 사본을 이 기기에서도 지운다
    private func removeUnlinkedCopies(in db: Database) throws {
        for sharedId in Set(linksBefore.values) where try SharedWishStore.wishIds(sharedWishId: sharedId, in: db).isEmpty {
            try SharedWishStore.deleteCopy(id: sharedId, in: db)
        }
    }

    /// 서버는 나간 사람의 이름을 지운다. "지은님이 그만 같이 하기로 했어요"를 보일 수 있게 이 기기에 남긴다
    private func rememberLeftName(_ copy: inout SharedWishRecord, me: String, in db: Database) throws {
        let name: String
        if copy.partnerUid(me: me) != nil {
            name = ""
        } else if let before = copiesBefore[copy.id], let partner = before.partnerUid(me: me) {
            name = before.names[partner] ?? ""
        } else {
            return
        }
        guard copy.leftName != name else { return }
        copy.leftName = name
        try copy.update(db)
    }

    /// 같이 하는 단계가 있으면 내 `wishStep`은 쓰지 않는다. 로그아웃하면서 복사해 둔 단계가 남아 있으면 지운다 (TC-14)
    private func replaceSoloSteps(wishId: String, in db: Database) throws -> [String] {
        let steps = try WishRecordStore.aliveSteps(wishId: wishId, in: db)
        let now = Date()
        for step in steps {
            var deleted = step
            deleted.deletedAt = now
            deleted.updatedAt = now
            try deleted.update(db)
        }
        return steps.map(\.id)
    }

    /// 상대가 D-day 를 지웠다. 알림은 날짜가 있어야 해서 같이 지운다 (`updateDeadline`과 같은 규칙)
    private func removeNotifications(wishId: String, in db: Database) throws -> [String] {
        let ids = try String.fetchAll(db, sql: "SELECT id FROM wishNotification WHERE wishId = ? AND deletedAt IS NULL", arguments: [wishId])
        if !ids.isEmpty { try WishRecordStore.replaceNotifications(wishId: wishId, with: [], now: Date(), in: db) }
        return ids
    }

    /// 상대가 나갔거나 바뀌면 서버가 두 사람의 한마디를 모두 지운다. 받아오기로는 지워진 것을 알 수 없어 여기서 맞춘다 (GH-223).
    /// 내 한마디가 없으면(다른 기기에서 거뒀으면) 상대 글도 다시 잠근다
    private func settleNotes(of copy: SharedWishRecord, me: String, in db: Database) throws {
        let partner = copy.partnerUid(me: me)
        if partner == nil {
            try SharedWishNoteStore.deleteAll(sharedWishId: copy.id, in: db)
        } else if let before = copiesBefore[copy.id], before.partnerUid(me: me) != partner {
            try SharedWishNoteStore.deleteAll(sharedWishId: copy.id, except: noteIds, in: db)
        }
        if try SharedWishNoteStore.aliveNote(sharedWishId: copy.id, uid: me, in: db) == nil {
            try SharedWishNoteStore.relock(sharedWishId: copy.id, uid: me, in: db)
        }
    }

    private func hasChangedNotes(of sharedId: String, in db: Database) throws -> Bool {
        try SharedWishNoteRecord.fetchAll(db, keys: noteIds).contains { $0.sharedWishId == sharedId && notesBefore[$0.id] != $0 }
    }

    private func hasChanged(_ copy: SharedWishRecord) -> Bool {
        copiesBefore[copy.id] != copy
    }

    private func hasChangedSteps(of sharedId: String, in db: Database) throws -> Bool {
        try SharedWishStepRecord.fetchAll(db, keys: sharedStepIds)
            .contains { $0.sharedWishId == sharedId && stepsBefore[$0.id] != $0 }
    }

    /// 상대가 한 것이 확실한 변경만 알린다. 이 기기에 사본이 처음 들어온 것(로그인·새 기기)은 소식이 아니다
    private func news(of copy: SharedWishRecord, wishId: String, me: String, in db: Database) throws -> TogetherNews? {
        guard let before = copiesBefore[copy.id] else { return nil }
        let partnerBefore = before.partnerUid(me: me)
        guard let partner = copy.partnerUid(me: me) else {
            guard let partnerBefore else { return nil }
            return TogetherNews(wishId: wishId, partnerName: before.names[partnerBefore] ?? "", hasLeft: true)
        }
        var news = TogetherNews(wishId: wishId, partnerName: copy.names[partner] ?? "")
        news.hasJoined = partnerBefore == nil
        news.hasFinished = copy.finishedByUid == partner && before.finishedByUid != partner
        news.checkedCount = try SharedWishStepRecord.fetchAll(db, keys: sharedStepIds).filter { step in
            step.sharedWishId == copy.id && step.deletedAt == nil && step.isDone && step.checkedByUid == partner
                && stepsBefore[step.id]?.isDone != true
        }.count
        let noteId = SharedWishNoteStore.id(sharedWishId: copy.id, uid: partner)
        let isNoteAliveBefore = notesBefore[noteId].map { $0.deletedAt == nil } ?? false
        news.hasNewNote = try noteIds.contains(noteId) && !isNoteAliveBefore
            && SharedWishNoteStore.aliveNote(sharedWishId: copy.id, uid: partner, in: db) != nil
        return news.isEmpty ? nil : news
    }
}

// MARK: - 엔진이 쓰는 공유 사본 읽기·쓰기

extension SyncStore {
    private static let suspectsKey = "together.suspects"

    func currentUid() -> String? {
        value(StateKey.uid)
    }

    func sharedMemberUids(_ sharedWishId: String) -> [String]? {
        readShared { try SharedWishStore.copy(id: sharedWishId, in: $0)?.members }
    }

    /// 공유 사본에 이어진 위시. 받기 전 알림을 지우려면 적용하기 전에 알아야 한다
    func wishIds(sharedWishIds: Set<String>) -> [String] {
        readShared { db in try sharedWishIds.flatMap { try SharedWishStore.wishIds(sharedWishId: $0, in: db) } } ?? []
    }

    /// 나갔거나 사라진 사본을 혼자 싶으로 바꾼다. 바뀐 위시 id 를 돌려준다
    @discardableResult
    func convertToSolo(sharedWishId: String, now: Date) -> [String] {
        writeShared { db in
            let wishIds = try SharedWishStore.wishIds(sharedWishId: sharedWishId, in: db)
            try SharedWishStore.convertToSolo(sharedWishId: sharedWishId, reason: .left, now: now, in: db)
            return wishIds
        } ?? []
    }

    /// 로그아웃: 같이 하던 싶을 모두 이 기기에 혼자 싶으로 남긴다 (TC-14).
    /// 계정을 지웠으면(`unlinks`) 다시 이어질 일이 없어 연결도 끊는다
    func convertAllToSolo(unlinks: Bool, now: Date) {
        writeShared { db in
            for id in try String.fetchAll(db, sql: "SELECT id FROM sharedWish") {
                try SharedWishStore.convertToSolo(sharedWishId: id, reason: .signedOut, now: now, in: db)
            }
            if unlinks {
                try db.execute(sql: "UPDATE wish SET sharedWishId = NULL WHERE sharedWishId IS NOT NULL")
                try SharedWishRelink.forgetAll(in: db)
            }
        }
    }

    func pendingLeaves(uid: String) -> [String] {
        readShared { try SharedWishStore.pendingLeaves(uid: uid, in: $0) } ?? []
    }

    func removePendingLeave(uid: String, sharedWishId: String) {
        writeShared { db in
            try SharedWishStore.removePendingLeave(uid: uid, sharedWishId: sharedWishId, in: db)
            // 나가기 전에 받아 온 사본이 남았을 수 있다
            if try SharedWishStore.wishIds(sharedWishId: sharedWishId, in: db).isEmpty {
                try SharedWishStore.deleteCopy(id: sharedWishId, in: db)
            }
        }
    }

    // MARK: 올리기가 막힌 사본

    /// 서버가 거부한 사본. 받기까지 성공한 뒤(= 로그인·연결은 멀쩡한데) 다시 확인해서, 정말 없어졌을 때만 혼자 싶으로 바꾼다
    func suspectSharedWishIds() -> [String] {
        value(Self.suspectsKey)?.split(separator: ",").map(String.init) ?? []
    }

    func addSuspect(_ sharedWishId: String) {
        let ids = suspectSharedWishIds()
        guard !ids.contains(sharedWishId) else { return }
        setValue((ids + [sharedWishId]).joined(separator: ","), for: Self.suspectsKey)
    }

    func clearSuspects() {
        guard value(Self.suspectsKey) != nil else { return }
        setValue(nil, for: Self.suspectsKey)
    }

    /// 거부돼 버린 변경을 다시 올릴 수 있게 사본과 단계를 큐에 넣는다
    func enqueueShared(_ sharedWishId: String, now: Date) {
        writeShared { db in
            try db.execute(
                sql: """
                    INSERT INTO syncOutbox (tableName, rowId, enqueuedAt)
                    SELECT 'sharedWish', id, ? FROM sharedWish WHERE id = ?
                    UNION ALL
                    SELECT 'sharedWishStep', id, ? FROM sharedWishStep WHERE sharedWishId = ?
                    UNION ALL
                    SELECT 'sharedWishNote', id, ? FROM sharedWishNote
                    WHERE sharedWishId = ? AND authorUid = (SELECT value FROM syncState WHERE key = 'uid')
                    """,
                arguments: [
                    now.timeIntervalSinceReferenceDate, sharedWishId,
                    now.timeIntervalSinceReferenceDate, sharedWishId,
                    now.timeIntervalSinceReferenceDate, sharedWishId
                ]
            )
        }
    }

    // MARK: 한마디 글 (GH-223)

    /// 표시는 있는데 글이 이 기기에 없는 한마디
    struct ClosedNote {
        let record: SharedWishNoteRecord
        let isMine: Bool
        let myNoteId: String
        let wishIds: [String]
        let partnerName: String
    }

    /// 서버에서 글을 읽어 올 한마디. 상대 것은 내 한마디가 서버에 올라간 뒤에만 읽을 수 있다(규칙이 막는다). 내 것이 먼저다
    func notesToOpen(uid: String) -> [ClosedNote] {
        readShared { db in
            let pending = Set(try String.fetchAll(db, sql: "SELECT rowId FROM syncOutbox WHERE tableName = 'sharedWishNote'"))
            let records = try SharedWishNoteRecord.fetchAll(
                db, sql: "SELECT * FROM sharedWishNote WHERE deletedAt IS NULL AND text IS NULL ORDER BY authorUid <> ?, id", arguments: [uid]
            )
            return try records.compactMap { record -> ClosedNote? in
                let myNoteId = SharedWishNoteStore.id(sharedWishId: record.sharedWishId, uid: uid)
                guard let copy = try SharedWishStore.copy(id: record.sharedWishId, in: db), !pending.contains(myNoteId),
                      try SharedWishNoteStore.aliveNote(sharedWishId: record.sharedWishId, uid: uid, in: db) != nil else { return nil }
                return ClosedNote(
                    record: record,
                    isMine: record.authorUid == uid,
                    myNoteId: myNoteId,
                    wishIds: try SharedWishStore.wishIds(sharedWishId: record.sharedWishId, in: db),
                    partnerName: copy.names[record.authorUid] ?? ""
                )
            }
        } ?? []
    }

    /// 읽는 사이 거뒀거나 다시 남겼으면 적지 않는다. 적었으면 true
    func open(_ note: ClosedNote, text: String) -> Bool {
        writeShared { db in
            guard try SharedWishNoteRecord.fetchOne(db, key: note.record.id) == note.record,
                  let mine = try SharedWishNoteRecord.fetchOne(db, key: note.myNoteId), mine.deletedAt == nil else { return false }
            try db.execute(sql: "UPDATE sharedWishNote SET text = ? WHERE id = ?", arguments: [text, note.record.id])
            return true
        } ?? false
    }

    func enqueueNote(id: String, now: Date) {
        writeShared { db in
            try db.execute(
                sql: "INSERT INTO syncOutbox (tableName, rowId, enqueuedAt) VALUES ('sharedWishNote', ?, ?)",
                arguments: [id, now.timeIntervalSinceReferenceDate]
            )
        }
    }

    private func readShared<T>(_ block: (Database) throws -> T?) -> T? {
        (try? database?.writer.read(block)) ?? nil
    }

    @discardableResult
    private func writeShared<T>(_ block: (Database) throws -> T) -> T? {
        try? database?.writer.write(block)
    }
}
