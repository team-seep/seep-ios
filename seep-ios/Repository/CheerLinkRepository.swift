import Foundation

import GRDB

/// 응원 링크의 로컬 쪽 (GH-196): 서버가 받아들인 링크를 위시와 잇고, 끊는다. 사본은 동기화 엔진이 따라가며 올린다
protocol CheerLinkRepository {
    func currentUid() -> String?
    func wish(id: String) -> Wish?
    /// 켜 둔 링크 id 모두
    func linkIds() -> [String]
    /// 링크를 잇고 실제로 쓰는 id 를 돌려준다. 그사이 다른 기기에서 켠 링크를 받았으면 그 링크가 남는다
    func attach(linkId: String, toWish wishId: String) -> Result<String, RepositoryError>
    /// 링크를 끄고 서버에서도 끊도록 적어 둔다. 오프라인에서도 된다
    func stop(wishId: String) -> Result<Void, RepositoryError>
    /// 서버에서 이미 꺼진 링크를 이 기기에서도 뗀다
    func detach(linkId: String)
}

final class CheerLinkRepositoryImpl: CheerLinkRepository {
    private let database: AppDatabase?
    private let now: () -> Date

    init(database: AppDatabase? = AppDatabase.shared, now: @escaping () -> Date = Date.init) {
        self.database = database
        self.now = now
    }

    func currentUid() -> String? {
        read { try SharedWishStore.currentUid(in: $0) }
    }

    func wish(id: String) -> Wish? {
        read { try WishRecordStore.fetchWish(id: id, in: $0) }
    }

    func linkIds() -> [String] {
        read { try CheerLinkStore.links(in: $0).values.sorted() } ?? []
    }

    func attach(linkId: String, toWish wishId: String) -> Result<String, RepositoryError> {
        write { db, now in
            // 만드는 사이 지우거나 보내준 싶이면 잇지 않는다
            guard let wish = try WishRecordStore.fetchWish(id: wishId, in: db), !wish.isLetGo else {
                throw WishRecordStore.StoreError.targetNotFound
            }
            if let existing = wish.cheerLinkId { return existing }
            try WishRecordStore.updateWish(id: wishId, now: now, in: db) {
                $0.cheerLinkId = CheerLinkMark.turningOn(linkId, after: $0.cheerLinkId)
            }
            return linkId
        }
    }

    func stop(wishId: String) -> Result<Void, RepositoryError> {
        write { db, now in
            guard let linkId = try CheerLinkStore.linkId(wishId: wishId, in: db) else { return }
            try CheerLinkStore.scheduleRevoke(linkId: linkId, in: db)
            try WishRecordStore.updateWish(id: wishId, now: now, in: db) { $0.cheerLinkId = CheerLinkMark.off($0.cheerLinkId) }
        }
    }

    func detach(linkId: String) {
        _ = write { db, now in
            for (wishId, id) in try CheerLinkStore.links(in: db) where id == linkId {
                try WishRecordStore.updateWish(id: wishId, now: now, in: db) { $0.cheerLinkId = CheerLinkMark.off($0.cheerLinkId) }
            }
        }
    }

    // MARK: - Private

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
