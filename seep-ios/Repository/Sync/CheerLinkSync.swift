import Foundation

/// 동기화 엔진이 응원 링크를 따라가게 하는 부분 (GH-196): 바뀐 위시의 사본을 올리고, 끄기로 한 링크를 서버에서 끊는다.
/// 켜 둔 링크가 없는 사용자는 로컬 질의 한 번으로 끝난다
struct CheerLinkSync {
    let store: SyncStore
    let remote: RemoteCheerStore
    let wishRepository: WishRepository
    let now: () -> Date

    /// 방금 올린 문서가 건드린 위시의 사본. 연결이 끊겼으면 던져 다음 동기화에서 다시 올리게 한다
    func publish(changedBy documents: [SyncDocument], uid: String) async throws {
        let links = store.cheerLinks()
        guard !links.isEmpty else { return }
        let sharedWishIds = Set(documents.filter(\.collection.isShared).compactMap(\.sharedWishId))
        let wishIds = Set(documents.filter { !$0.collection.isShared }.compactMap(\.wishId) + store.wishIds(sharedWishIds: sharedWishIds))
        try await publish(links.filter { wishIds.contains($0.key) }, uid: uid)
    }

    /// 처음 로그인처럼 전체를 올렸을 때
    func publishAll(uid: String) async throws {
        try await publish(store.cheerLinks(), uid: uid)
    }

    /// 받은 위시의 사본. 응원 링크를 모르는 구버전 앱이나 같이 이루는 상대가 바꾼 값도 페이지가 따라간다.
    /// 실패해도 다음에 바뀔 때 다시 올라가므로 받기를 막지 않는다
    func publish(received wishIds: Set<String>, uid: String) async {
        try? await publish(store.cheerLinks().filter { wishIds.contains($0.key) }, uid: uid)
    }

    /// 끄기로 한 링크를 끊는다. 모두 끊었으면 true. 실패하면 적어 둔 채로 다음 동기화 때 다시 보낸다
    func sendPendingRevokes(uid: String) async -> Bool {
        var isDone = true
        for linkId in store.pendingCheerRevokes(uid: uid) {
            do {
                try await remote.revoke(linkId: linkId)
                store.removePendingCheerRevoke(uid: uid, linkId: linkId)
            } catch {
                isDone = false
            }
        }
        return isDone
    }

    private func publish(_ links: [String: String], uid: String) async throws {
        for (wishId, linkId) in links.sorted(by: { $0.key < $1.key }) {
            guard let wish = wishRepository.fetchWish(id: wishId) else { continue }
            do {
                try await remote.publish(CheerLinkCopy(wish: wish, now: now()), linkId: linkId, uid: uid)
            } catch TogetherError.offline {
                throw TogetherError.offline
            } catch {
                // 서버가 거부한 링크 하나가 내 싶 동기화를 막지 않게 한다
            }
        }
    }
}
