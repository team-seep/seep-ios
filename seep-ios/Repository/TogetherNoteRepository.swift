import Foundation

import GRDB

/// 같이 이룬 싶의 한마디를 남기고 거둔다 (GH-223). 서버에는 동기화가 올린다 — 오프라인이어도 바로 저장된다
protocol TogetherNoteRepository {
    /// 소감 원본(`finishNote`)을 이 글로 바꾸고 상대와 바꿔 볼 사본을 만든다.
    /// 그사이 상대가 나갔으면 소감만 저장한다. 이미 남겼으면 아무것도 바꾸지 않는다
    func leave(wishId: String, text: String) -> Result<Void, RepositoryError>
    func withdraw(wishId: String) -> Result<Void, RepositoryError>
}

final class TogetherNoteRepositoryImpl: TogetherNoteRepository {
    private let database: AppDatabase?
    private let now: () -> Date

    init(database: AppDatabase? = AppDatabase.shared, now: @escaping () -> Date = Date.init) {
        self.database = database
        self.now = now
    }

    func leave(wishId: String, text: String) -> Result<Void, RepositoryError> {
        write { db, now in
            let link = try SharedWishStore.link(wishId: wishId, in: db)
            if let link, try SharedWishNoteStore.aliveNote(sharedWishId: link.copy.id, uid: link.uid, in: db) != nil { return }
            try WishRecordStore.updateWish(id: wishId, now: now, in: db) { $0.finishNote = text }
            if let link { try SharedWishNoteStore.leave(text: text, link: link, now: now, in: db) }
        }
    }

    func withdraw(wishId: String) -> Result<Void, RepositoryError> {
        write { db, now in
            guard let link = try SharedWishStore.link(wishId: wishId, in: db) else { return }
            try SharedWishNoteStore.withdraw(link: link, now: now, in: db)
        }
    }

    private func write(_ block: (Database, Date) throws -> Void) -> Result<Void, RepositoryError> {
        guard let database else { return .failure(.noDatabase) }
        let now = now()
        do {
            return .success(try database.writer.write { try block($0, now) })
        } catch {
            return .failure(RepositoryError(error))
        }
    }
}
