import Foundation

import GRDB

/// 같이 이룬 싶에 둘이 남기는 한마디 (GH-223). 내 줄만 고치고, 상대 줄은 서버에서 받은 값만 적는다.
/// 상대 글은 내 한마디가 서버에 있을 때만 받아 두고, 내 것을 거두면 이 기기에서도 바로 지운다. 앱·위젯이 같이 쓴다
enum SharedWishNoteStore {
    static func id(sharedWishId: String, uid: String) -> String {
        "\(sharedWishId)_\(uid)"
    }

    static func aliveNote(sharedWishId: String, uid: String, in db: Database) throws -> SharedWishNoteRecord? {
        guard let note = try SharedWishNoteRecord.fetchOne(db, key: id(sharedWishId: sharedWishId, uid: uid)),
              note.deletedAt == nil else { return nil }
        return note
    }

    /// 화면에 보일 상태. 내 다른 기기에서 남긴 글을 아직 못 받았으면 내 위시의 소감을 쓴다
    static func notes(link: SharedWishStore.Link, finishNote: String, in db: Database) throws -> TogetherNotes {
        guard let partnerUid = link.copy.partnerUid(me: link.uid) else { return TogetherNotes() }
        let mine = try aliveNote(sharedWishId: link.copy.id, uid: link.uid, in: db).map { $0.text ?? finishNote }
        let partner = try aliveNote(sharedWishId: link.copy.id, uid: partnerUid, in: db)
        guard let partner else { return TogetherNotes(mine: mine) }
        // 내 것이 없으면 글이 있어도 잠근다
        guard mine != nil, let text = partner.text else { return TogetherNotes(mine: mine, partner: .locked) }
        return TogetherNotes(mine: mine, partner: .opened(text))
    }

    // MARK: - 내 한마디

    /// 상대가 없거나 이미 남겼으면 아무것도 하지 않는다(남긴 글은 고칠 수 없다). 남겼으면 true
    @discardableResult
    static func leave(text: String, link: SharedWishStore.Link, now: Date, in db: Database) throws -> Bool {
        guard link.copy.partnerUid(me: link.uid) != nil,
              let text = TogetherText.cleanedNote(text) else { return false }
        let noteId = id(sharedWishId: link.copy.id, uid: link.uid)
        let old = try SharedWishNoteRecord.fetchOne(db, key: noteId)
        guard old == nil || old?.deletedAt != nil else { return false }
        try SharedWishNoteRecord(
            id: noteId,
            sharedWishId: link.copy.id,
            authorUid: link.uid,
            text: text,
            updatedAt: later(than: old, now: now),
            deletedAt: nil
        ).save(db)
        return true
    }

    /// 거두면 상대 글도 이 기기에서 지워 다시 잠근다. 거뒀으면 true
    @discardableResult
    static func withdraw(link: SharedWishStore.Link, now: Date, in db: Database) throws -> Bool {
        guard var note = try aliveNote(sharedWishId: link.copy.id, uid: link.uid, in: db) else { return false }
        let now = later(than: note, now: now)
        note.text = nil
        note.deletedAt = now
        note.updatedAt = now
        try note.update(db)
        try relock(sharedWishId: link.copy.id, uid: link.uid, in: db)
        return true
    }

    /// 상대 글을 지운다. `updatedAt`을 건드리지 않아 아웃박스에 쌓이지 않는다(v25 트리거)
    static func relock(sharedWishId: String, uid: String, in db: Database) throws {
        try db.execute(
            sql: "UPDATE sharedWishNote SET text = NULL WHERE sharedWishId = ? AND authorUid <> ? AND text IS NOT NULL",
            arguments: [sharedWishId, uid]
        )
    }

    /// 거두고 다시 남기기는 `updatedAt`으로만 앞뒤를 가린다. 다른 기기 시계가 빨랐어도 지금 한 일이 이기게 한다
    private static func later(than old: SharedWishNoteRecord?, now: Date) -> Date {
        guard let old, old.updatedAt >= now else { return now }
        return old.updatedAt.addingTimeInterval(0.001)
    }

    // MARK: - 이 기기에서 지우기

    /// 물리 삭제라 아웃박스 트리거가 불리지 않는다. 서버의 글은 `leaveTogether`가 지운다
    static func deleteAll(sharedWishId: String, except ids: Set<String> = [], in db: Database) throws {
        for noteId in try String.fetchAll(db, sql: "SELECT id FROM sharedWishNote WHERE sharedWishId = ?", arguments: [sharedWishId])
        where !ids.contains(noteId) {
            try db.execute(sql: "DELETE FROM sharedWishNote WHERE id = ?", arguments: [noteId])
        }
    }
}
