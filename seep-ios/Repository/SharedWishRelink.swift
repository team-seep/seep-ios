import Foundation

import GRDB

/// 로그아웃한 동안 혼자 싶에서 고친 것을 다시 로그인할 때 같이 하는 싶에 옮긴다 (GH-201).
/// 로그아웃할 때 값을 적어 두고, 다시 이어질 때 그 값과 달라진 것만 사본에 쓴다. 상대가 그사이 고친 나머지는 그대로 둔다
enum SharedWishRelink {
    private static let keyPrefix = "together.signedout."

    struct Snapshot: Codable {
        struct Step: Codable {
            let sharedId: String
            /// 이 기기에 복사한 단계. 지운 것을 못 올린 채 로그아웃했으면 nil
            let soloId: String?
            let title: String
            let isDone: Bool
            let order: Int
            /// 못 올린 채 로그아웃했다. 달라지지 않았어도 이 기기 값을 쓴다
            let isPending: Bool
        }

        /// 못 올린 채 로그아웃한 내 한마디 (GH-223)
        struct PendingNote: Codable {
            /// nil 이면 거둔 것
            let text: String?
            let partnerUid: String
            /// 로그아웃한 사이 다른 기기에서 더 늦게 남기거나 거둔 것이 이기게 한다
            let updatedAt: Date
        }

        let title: String
        let emoji: String
        let date: Date?
        let deadlineKind: String
        let isPending: Bool
        let steps: [Step]
        var pendingNote: PendingNote?
        /// 로그아웃할 때 이룬 싶이었는지. 로그아웃한 동안 취소한 것과, 이 기기가 이룬 것을 아직 모르는 것을 가린다 (GH-223).
        /// 이 값이 없던 버전에서 적었으면 nil
        var isFinished: Bool?
        /// 사본을 마지막으로 고친 때. 못 올린 완료 취소와, 그 뒤 다른 기기에서 이룬 것의 앞뒤를 가린다
        var copyUpdatedAt: Date?
    }

    // MARK: - 로그아웃

    /// `soloIds`: 같이 하는 단계 id → 이 기기에 복사한 단계 id
    static func save(wishId: String, sharedWishId: String, soloIds: [String: String], in db: Database) throws {
        guard let wish = try WishRecord.fetchOne(db, key: wishId) else { return }
        let pendingSteps = try pendingIds(table: SharedWishStepRecord.databaseTableName, in: db)
        let steps = try SharedWishStepRecord.filter(SharedWishStepRecord.Columns.sharedWishId == sharedWishId).fetchAll(db)
            .filter { $0.deletedAt == nil || pendingSteps.contains($0.id) }
            .map {
                Snapshot.Step(
                    sharedId: $0.id,
                    soloId: soloIds[$0.id],
                    title: $0.title,
                    isDone: $0.isDone,
                    order: $0.order,
                    isPending: pendingSteps.contains($0.id)
                )
            }
        let snapshot = Snapshot(
            title: wish.title,
            emoji: wish.emoji,
            date: wish.date,
            deadlineKind: wish.deadlineKind,
            isPending: try pendingIds(table: SharedWishRecord.databaseTableName, in: db).contains(sharedWishId),
            steps: steps,
            pendingNote: try pendingNote(sharedWishId: sharedWishId, in: db),
            isFinished: wish.isSuccess,
            copyUpdatedAt: try SharedWishStore.copy(id: sharedWishId, in: db)?.updatedAt
        )
        let data = try JSONEncoder().encode(snapshot)
        try SharedWishStore.setStateValue(String(bytes: data, encoding: .utf8), for: keyPrefix + wishId, in: db)
    }

    private static func pendingNote(sharedWishId: String, in db: Database) throws -> Snapshot.PendingNote? {
        guard let link = try SharedWishStore.link(sharedWishId: sharedWishId, in: db),
              let partnerUid = link.copy.partnerUid(me: link.uid) else { return nil }
        let id = SharedWishNoteStore.id(sharedWishId: sharedWishId, uid: link.uid)
        guard try pendingIds(table: SharedWishNoteRecord.databaseTableName, in: db).contains(id),
              let note = try SharedWishNoteRecord.fetchOne(db, key: id) else { return nil }
        return Snapshot.PendingNote(text: note.deletedAt == nil ? note.text : nil, partnerUid: partnerUid, updatedAt: note.updatedAt)
    }

    static func forget(wishId: String, in db: Database) throws {
        try SharedWishStore.setStateValue(nil, for: keyPrefix + wishId, in: db)
    }

    static func forgetAll(in db: Database) throws {
        try db.execute(sql: "DELETE FROM syncState WHERE substr(key, 1, ?) = ?", arguments: [keyPrefix.count, keyPrefix])
    }

    private static func pendingIds(table: String, in db: Database) throws -> Set<String> {
        Set(try String.fetchAll(db, sql: "SELECT rowId FROM syncOutbox WHERE tableName = ?", arguments: [table]))
    }

    // MARK: - 다시 로그인

    struct Changes {
        var isWishChanged = false
        var stepIds: [String] = []
        /// 남기거나 거둔 내 한마디
        var noteId: String?
    }

    /// 바뀌어서 다시 올릴 줄을 돌려준다. 적어 둔 값이 없으면(다른 기기에서 로그인) 아무것도 하지 않는다
    static func apply(wishId: String, link: SharedWishStore.Link, now: Date, in db: Database) throws -> Changes {
        guard let stored = try SharedWishStore.stateValue(keyPrefix + wishId, in: db) else { return Changes() }
        try forget(wishId: wishId, in: db)
        guard let snapshot = try? JSONDecoder().decode(Snapshot.self, from: Data(stored.utf8)),
              let wish = try WishRecord.fetchOne(db, key: wishId) else { return Changes() }
        return Changes(
            isWishChanged: try applyContent(of: wish, snapshot: snapshot, link: link, now: now, in: db),
            stepIds: try applySteps(wishId: wishId, snapshot: snapshot, link: link, now: now, in: db),
            noteId: try applyNote(of: wish, snapshot: snapshot, link: link, now: now, in: db)
        )
    }

    /// 로그아웃 전에 못 올린 거두기·남기기를 마저 한다. 로그아웃한 동안 완료를 취소했으면 한마디도 거둔다 (GH-223 R-8)
    private static func applyNote(
        of wish: WishRecord, snapshot: Snapshot, link: SharedWishStore.Link, now: Date, in db: Database
    ) throws -> String? {
        let noteId = SharedWishNoteStore.id(sharedWishId: link.copy.id, uid: link.uid)
        let received = try SharedWishNoteRecord.fetchOne(db, key: noteId)
        var isChanged = false
        if let pending = snapshot.pendingNote, received.map({ $0.updatedAt < pending.updatedAt }) ?? true {
            // 거두고 다시 남긴 것이면 서버의 옛 글이 살아서 내려와 있다. 거둔 다음 남겨야 새 글로 바뀐다
            isChanged = try SharedWishNoteStore.withdraw(link: link, now: now, in: db)
            if wish.isSuccess, let text = pending.text, pending.partnerUid == link.copy.partnerUid(me: link.uid) {
                isChanged = try SharedWishNoteStore.leave(text: text, link: link, now: now, in: db) || isChanged
            }
        } else if !wish.isSuccess, snapshot.isFinished == true {
            // 이 기기가 이룬 것을 모른 채 로그아웃했다면, 다른 기기에서 이루고 남긴 한마디를 거두면 안 된다
            isChanged = try SharedWishNoteStore.withdraw(link: link, now: now, in: db)
        }
        return isChanged ? noteId : nil
    }

    private static func applyContent(
        of wish: WishRecord, snapshot: Snapshot, link: SharedWishStore.Link, now: Date, in db: Database
    ) throws -> Bool {
        var copy = link.copy
        // 혼자 싶일 때 적은 글은 금칙어를 거르지 않았다. 걸리는 글은 상대에게 옮기지 않는다
        if snapshot.isPending || wish.title != snapshot.title, !TogetherText.hasForbiddenWord(wish.title) {
            copy.title = TogetherText.title(wish.title)
        }
        if snapshot.isPending || wish.emoji != snapshot.emoji { copy.emoji = TogetherText.emoji(wish.emoji) }
        if snapshot.isPending || wish.date != snapshot.date || wish.deadlineKind != snapshot.deadlineKind {
            copy.date = wish.date
            copy.deadlineKind = wish.deadlineKind
        }
        if copy.finishedByUid == link.uid, !wish.isSuccess, isCancelled(copy, snapshot: snapshot) {
            copy.finishedByUid = nil
            copy.finishedAt = nil
        }
        guard copy != link.copy else { return false }
        copy.updatedAt = now
        try copy.update(db)
        return true
    }

    /// 내가 완료를 취소한 것인지: 로그아웃한 동안 취소했거나, 취소를 못 올린 채 로그아웃했다.
    /// 이 기기가 이룬 것을 모른 채 로그아웃한 사이 다른 기기에서 이뤘으면 아니다 (GH-223)
    private static func isCancelled(_ copy: SharedWishRecord, snapshot: Snapshot) -> Bool {
        guard snapshot.isFinished == false else { return true }
        guard snapshot.isPending, let updatedAt = snapshot.copyUpdatedAt, let finishedAt = copy.finishedAt else { return false }
        return finishedAt <= updatedAt
    }

    private static func applySteps(
        wishId: String, snapshot: Snapshot, link: SharedWishStore.Link, now: Date, in db: Database
    ) throws -> [String] {
        let solo = try WishRecordStore.aliveSteps(wishId: wishId, in: db)
        let soloById = Dictionary(solo.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var changed: [String] = []
        for before in snapshot.steps {
            let mine = before.soloId.flatMap { soloById[$0] }
            guard var shared = try SharedWishStepRecord.fetchOne(db, key: before.sharedId) else {
                // 한 번도 못 올린 단계. 서버에서 받은 적이 있으면 삭제 표시라도 있다
                if before.isPending, let mine, try insert(mine, id: before.sharedId, link: link, now: now, in: db) {
                    changed.append(before.sharedId)
                }
                continue
            }
            guard shared.deletedAt == nil else { continue }
            let old = shared
            if let mine {
                if before.isPending || mine.title != before.title, !TogetherText.hasForbiddenWord(mine.title) {
                    shared.title = TogetherText.title(mine.title)
                }
                if before.isPending || mine.order != before.order { shared.order = mine.order }
                if before.isPending || mine.isDone != before.isDone { shared.setDone(mine.isDone, by: link.uid, at: now) }
            } else {
                shared.deletedAt = now
            }
            guard shared != old else { continue }
            shared.updatedAt = now
            try shared.update(db)
            changed.append(shared.id)
        }
        let copiedIds = Set(snapshot.steps.compactMap(\.soloId))
        for step in solo where !copiedIds.contains(step.id) {
            let id = UUID().uuidString
            if try insert(step, id: id, link: link, now: now, in: db) { changed.append(id) }
        }
        return changed
    }

    private static func insert(_ step: WishStepRecord, id: String, link: SharedWishStore.Link, now: Date, in db: Database) throws -> Bool {
        guard !TogetherText.hasForbiddenWord(step.title) else { return false }
        var record = SharedWishStepRecord(
            id: id,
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
        return true
    }
}
