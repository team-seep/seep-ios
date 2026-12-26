import Foundation

import GRDB

/// 새해 챌린지에 담긴 위시 읽기·넣고 빼기 (GH-166, GH-178). 저장소 본체가 400줄을 넘지 않게 나눴다 (R7)
extension WishRepositoryImpl {
    func fetchWishesCreated(from: Date, to: Date) -> [Wish] {
        let wishes = read { try WishRecordStore.fetchWishes(WishRecordStore.activeWishes(), in: $0) } ?? []
        return wishes
            .filter { $0.createdAt >= from && $0.createdAt < to }
            .sorted { $0.createdAt < $1.createdAt }
    }

    func fetchChallengeWishes(challengeId: String, from: Date, to: Date) -> [Wish] {
        let wishes = read { try WishRecordStore.fetchWishes(WishRecordStore.activeWishes(), in: $0) } ?? []
        return wishes
            .compactMap { wish in wish.challengeJoinedAt(challengeId: challengeId, from: from, to: to).map { (wish, $0) } }
            // 같은 때 가져온 위시끼리는 만든 순으로 가른다(정렬이 안정적이지 않아 순서가 흔들리지 않게)
            .sorted { ($0.1, $0.0.createdAt, $0.0.id) < ($1.1, $1.0.createdAt, $1.0.id) }
            .map(\.0)
    }

    func updateChallengeMembership(wishIds: [String], challengeId: String, state: WishChallengeMembership.State) -> Result<Void, RepositoryError> {
        return write { db, now in
            for id in wishIds {
                // updatedAt 이 바뀌어 wish 아웃박스 트리거가 로그인 사용자의 Firestore 위시 문서에도 올린다
                try WishRecordStore.updateWish(id: id, now: now, in: db) { record in
                    record.challengeId = challengeId
                    record.challengeState = state.rawValue
                    record.challengeChangedAt = now
                }
            }
        }
    }
}
