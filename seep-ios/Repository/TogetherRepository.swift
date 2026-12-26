import Foundation

import GRDB

/// 같이 이루기의 로컬 쪽 (GH-201): 초대할 사본 만들기, 서버가 받아들인 뒤 내 위시와 잇기, 혼자 싶으로 되돌리기.
/// 단계 체크·제목 수정처럼 평소 쓰기는 `WishRepository`가 지금처럼 맡는다
protocol TogetherRepository {
    func currentUid() -> String?
    var schemaVersion: String { get }

    /// 이 위시로 올릴 공유 사본. 아직 아무것도 저장하지 않는다. 지워진 위시면 nil
    func draftCopy(wishId: String, name: String, now: Date) -> SharedCopy?
    /// 서버에 만든 사본을 내 위시와 잇는다. 단계는 같이 하는 단계로 옮긴다
    func link(_ copy: SharedCopy, toWish wishId: String, invite: SentInvite) -> Result<Void, RepositoryError>
    /// 수락한 사본으로 그 카테고리 맨 위에 싶을 만든다. 이미 이어진 싶이 있으면 그 싶을 쓴다. 위시 id 를 돌려준다
    func addAccepted(_ copy: SharedCopy) -> Result<String, RepositoryError>
    /// 나간 뒤 혼자 싶으로 바꾼다. 단계는 복사된다
    func convertToSolo(sharedWishId: String) -> Result<Void, RepositoryError>

    /// 이어져 있던 사본 id 는 있는데 사본이 이 기기에 없다. 다시 로그인하고 아직 못 받았을 때다
    func hasUnloadedLink(wishId: String) -> Bool
    /// 사본의 단계 제목
    func stepTitles(sharedWishId: String) -> [String]
    func copy(sharedWishId: String) -> SharedWishRecord?
    /// 이 사본에 이어진 내 위시 id
    func wishId(sharedWishId: String) -> String?
    func sentInvite(sharedWishId: String) -> SentInvite?
    func saveInvite(_ invite: SentInvite, sharedWishId: String)
}

final class TogetherRepositoryImpl: TogetherRepository {
    private let database: AppDatabase?
    private let now: () -> Date

    init(database: AppDatabase? = AppDatabase.shared, now: @escaping () -> Date = Date.init) {
        self.database = database
        self.now = now
    }

    var schemaVersion: String {
        SyncStore(database: database).schemaVersion
    }

    func currentUid() -> String? {
        read { try SharedWishStore.currentUid(in: $0) }
    }

    func draftCopy(wishId: String, name: String, now: Date) -> SharedCopy? {
        read { db in
            guard let uid = try SharedWishStore.currentUid(in: db),
                  let wish = try WishRecordStore.aliveWishes().filter(WishRecord.Columns.id == wishId).fetchOne(db) else { return nil }
            let copy = SharedWishRecord(
                id: UUID().uuidString,
                memberUids: SharedWishRecord.json([uid]),
                memberNames: SharedWishRecord.json([uid: name]),
                title: TogetherText.title(wish.title),
                emoji: TogetherText.emoji(wish.emoji),
                category: wish.category,
                date: wish.date,
                deadlineKind: wish.deadlineKind,
                finishedByUid: nil,
                finishedAt: nil,
                leftAt: nil,
                leftName: "",
                updatedAt: now,
                deletedAt: nil
            )
            let steps = try WishRecordStore.aliveSteps(wishId: wishId, in: db)
                .sorted { $0.order < $1.order }
                .map { Self.sharedStep(from: $0, id: UUID().uuidString, sharedWishId: copy.id, uid: uid, now: now) }
            return SharedCopy(wish: copy, steps: steps)
        }
    }

    func link(_ copy: SharedCopy, toWish wishId: String, invite: SentInvite) -> Result<Void, RepositoryError> {
        write { db, now in
            // 사본을 올리는 사이 위젯에서 단계를 체크했을 수 있다. 순서로 짝지어 지금 값을 옮긴다
            let current = try WishRecordStore.aliveSteps(wishId: wishId, in: db).sorted { $0.order < $1.order }
            try WishRecordStore.updateWish(id: wishId, now: now, in: db) { $0.sharedWishId = copy.wish.id }
            try Self.insertWithoutEcho(copy, in: db)
            if let link = try SharedWishStore.link(sharedWishId: copy.wish.id, in: db), current.count == copy.steps.count {
                for (step, shared) in zip(current, copy.steps) where step.isDone != shared.isDone {
                    try SharedWishStore.setStepDone({ _ in step.isDone }, stepId: shared.id, link: link, now: now, in: db)
                }
            }
            for var step in current {
                step.deletedAt = now
                step.updatedAt = now
                try step.update(db)
            }
            try SharedWishStore.setInvite(invite, sharedWishId: copy.wish.id, in: db)
            try SharedWishRelink.forget(wishId: wishId, in: db)
        }
    }

    func addAccepted(_ copy: SharedCopy) -> Result<String, RepositoryError> {
        write { db, now in
            // 지우고 나가기를 아직 못 보낸 채로 다시 수락했으면 나가지 않는다
            if let uid = try SharedWishStore.currentUid(in: db) {
                try SharedWishStore.removePendingLeave(uid: uid, sharedWishId: copy.wish.id, in: db)
            }
            try Self.insertWithoutEcho(copy, in: db)
            if let existing = try SharedWishStore.wishIds(sharedWishId: copy.wish.id, in: db).first { return existing }

            let category = Category(rawValue: copy.wish.category) ?? .wantToDo
            let wish = Wish(
                emoji: copy.wish.emoji,
                category: category,
                title: copy.wish.title,
                endDate: copy.wish.date,
                deadlineKind: DeadlineKind(stored: copy.wish.deadlineKind),
                manualOrder: try WishRecordStore.topManualOrder(category: category.rawValue, in: db),
                createdAt: now
            )
            try WishRecordStore.insert(wish, now: now, in: db)
            try WishRecordStore.updateWish(id: wish.id, now: now, in: db) { $0.sharedWishId = copy.wish.id }
            return wish.id
        }
    }

    func convertToSolo(sharedWishId: String) -> Result<Void, RepositoryError> {
        write { db, now in
            try SharedWishStore.convertToSolo(sharedWishId: sharedWishId, reason: .left, now: now, in: db)
        }
    }

    func copy(sharedWishId: String) -> SharedWishRecord? {
        read { try SharedWishStore.copy(id: sharedWishId, in: $0) }
    }

    func hasUnloadedLink(wishId: String) -> Bool {
        read { db in
            guard let wish = try WishRecord.fetchOne(db, key: wishId), let sharedWishId = wish.sharedWishId else { return false }
            return try SharedWishStore.copy(id: sharedWishId, in: db) == nil
        } ?? false
    }

    func stepTitles(sharedWishId: String) -> [String] {
        read { try SharedWishStore.aliveSteps(sharedWishId: sharedWishId, in: $0).map(\.title) } ?? []
    }

    func wishId(sharedWishId: String) -> String? {
        read { try SharedWishStore.wishIds(sharedWishId: sharedWishId, in: $0).first }
    }

    func sentInvite(sharedWishId: String) -> SentInvite? {
        read { try SharedWishStore.invite(sharedWishId: sharedWishId, in: $0) }
    }

    func saveInvite(_ invite: SentInvite, sharedWishId: String) {
        _ = write { db, _ in try SharedWishStore.setInvite(invite, sharedWishId: sharedWishId, in: db) }
    }

    // MARK: - Private

    private static func sharedStep(from step: WishStepRecord, id: String, sharedWishId: String, uid: String, now: Date) -> SharedWishStepRecord {
        SharedWishStepRecord(
            id: id,
            sharedWishId: sharedWishId,
            title: TogetherText.title(step.title),
            isDone: step.isDone,
            doneAt: step.doneAt,
            checkedByUid: step.isDone ? uid : nil,
            order: step.order,
            updatedAt: now,
            deletedAt: nil
        )
    }

    /// 서버에 이미 있는 값이라 아웃박스에 남기지 않고 넣는다
    private static func insertWithoutEcho(_ copy: SharedCopy, in db: Database) throws {
        let startSeq = try Int64.fetchOne(db, sql: "SELECT COALESCE(MAX(seq), 0) FROM syncOutbox") ?? 0
        try copy.wish.upsert(db)
        for step in copy.steps { try step.upsert(db) }
        try db.execute(
            sql: "DELETE FROM syncOutbox WHERE seq > ? AND tableName IN ('sharedWish', 'sharedWishStep')",
            arguments: [startSeq]
        )
    }

    private func read<T>(_ block: (Database) throws -> T?) -> T? {
        (try? database?.writer.read(block)) ?? nil
    }

    private func write<T>(_ block: (Database, Date) throws -> T) -> Result<T, RepositoryError> {
        guard let database else { return .failure(.noDatabase) }
        let now = now()
        do {
            return .success(try database.writer.write { try block($0, now) })
        } catch {
            return .failure(RepositoryError(error))
        }
    }
}
