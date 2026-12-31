import Foundation

import GRDB

/// 지우지 않고 보내주기 (GH-132). `WishRepository`가 이어받는다 — 본문 파일 길이를 지키려고 나눴다 (R7)
protocol WishLetGoRepository {
    /// 지우지 않고 보내준다: 보낸 시각·이유·한 줄을 남기고 고정·근처 알림을 끈다. 알림 취소는 부르는 쪽이 한다 (GH-132 R-1, R-2).
    /// 이룬 위시는 `targetNotFound`, 이미 보낸 위시는 바꾸지 않고 그대로 돌려준다 (R-9)
    func letGoWish(wishId: String, reason: LetGoReason?, note: String) -> Result<Wish, RepositoryError>

    /// 보내준 위시를 다시 꺼낸다: 보낸 기록을 비우고 점검 시각을 지금으로(잠든 위시 카드에 바로 다시 뜨지 않게). 알림 재예약은 부르는 쪽이 한다 (R-7)
    func restoreLetGoWish(wishId: String) -> Result<Wish, RepositoryError>

    /// 살아 있는 보내준 위시, 최근에 보낸 순 (R-6)
    func fetchLetGoWishes() -> [Wish]
}

extension WishRepositoryImpl {
    func letGoWish(wishId: String, reason: LetGoReason?, note: String) -> Result<Wish, RepositoryError> {
        let note = WishLetGo.cleanedNote(note)
        return write { db, now in
            let current = try Self.fetchExisting(id: wishId, in: db)
            // 화면이 들고 있던 값이 오래돼(다른 기기에서 먼저 이룸·보냄) 불려도 겹치지 않게 저장소에서 다시 본다 (R-9)
            guard !current.isSuccess else { throw WishRecordStore.StoreError.targetNotFound }
            guard !current.isLetGo else { return current }
            // 보내준 싶은 더 응원받지 않는다. 다시 꺼내도 링크는 돌아오지 않는다 (GH-196 R-3)
            if let linkId = current.cheerLinkId {
                try CheerLinkStore.scheduleRevoke(linkId: linkId, in: db)
            }
            // updatedAt 이 바뀌어 wish 아웃박스 트리거가 로그인 사용자의 Firestore 위시 문서에도 올린다 (R-10)
            try WishRecordStore.updateWish(id: wishId, now: now, in: db) { record in
                record.letGoAt = now
                record.letGoReason = reason?.rawValue ?? ""
                record.letGoNote = note
                // 다시 꺼내도 고정·근처 알림은 돌아오지 않는다(완료와 같은 규칙, GH-33 R-6, GH-126 R-7)
                record.pinnedAt = nil
                record.nearbyAlertOn = false
                record.cheerLinkId = CheerLinkMark.off(record.cheerLinkId)
            }
            return try Self.fetchExisting(id: wishId, in: db)
        }
    }

    func restoreLetGoWish(wishId: String) -> Result<Wish, RepositoryError> {
        return write { db, now in
            // 확인과 쓰기를 한 트랜잭션에서: 그사이 다른 경로에서 꺼냈거나 이뤘으면 점검 시각을 덮어쓰지 않는다
            guard try Self.fetchExisting(id: wishId, in: db).isLetGo else { throw WishRecordStore.StoreError.targetNotFound }
            try WishRecordStore.updateWish(id: wishId, now: now, in: db) { record in
                record.clearLetGo()
                // 다시 꺼낸 싶이 잠든 위시 카드에 바로 다시 뜨지 않게 점검한 것으로 본다 (R-7)
                record.lastCheckedAt = now
            }
            return try Self.fetchExisting(id: wishId, in: db)
        }
    }

    func fetchLetGoWishes() -> [Wish] {
        let wishes = read { try WishRecordStore.fetchWishes(WishRecordStore.letGoWishes(), in: $0) } ?? []
        return wishes.sorted { ($0.letGo?.at ?? .distantPast, $0.id) > ($1.letGo?.at ?? .distantPast, $1.id) }
    }
}
