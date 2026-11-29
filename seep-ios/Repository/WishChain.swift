import Foundation

/// 상세 "이어지는 싶" 섹션에 보일 체인 (GH-84 R-4, R-6~R-8)
struct WishChain: Equatable {
    /// 앞 위시 최대 개수. 지금 위시까지 10개를 넘으면 맨 앞을 접는다 (R-7)
    static let maxPreviousCount = 9

    /// 앞 → 뒤 순서. 지금 위시는 빠진다
    let previous: [Wish]
    let current: Wish
    /// 지금 위시 바로 다음으로 이어 적은 위시들(갈래 허용, 만든 순서)
    let next: [Wish]
    /// 접어 둔 앞선 싶 수
    let hiddenPreviousCount: Int

    /// 지금 위시가 체인에서 몇 번째인지
    var position: Int { hiddenPreviousCount + previous.count + 1 }
    /// 지금 위시 하나만 남으면 섹션을 숨긴다 (R-6)
    var isEmpty: Bool { previous.isEmpty && next.isEmpty }

    init(previous: [Wish], current: Wish, next: [Wish], hiddenPreviousCount: Int = 0) {
        self.previous = previous
        self.current = current
        self.next = next
        self.hiddenPreviousCount = hiddenPreviousCount
    }

    /// 지운 위시는 건너뛰고 앞뒤를 바로 잇는다(R-6). 한 번 본 id 를 다시 만나면 멈춘다(R-7 순환 참조)
    init?(records: [WishRecord], currentId: String) {
        let byId = Dictionary(records.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        guard let currentRecord = byId[currentId], currentRecord.deletedAt == nil else { return nil }

        func alivePrevious(of id: String) -> String? {
            var candidate = byId[id]?.previousWishId
            var visited: Set<String> = [id]
            while let candidateId = candidate, let record = byId[candidateId], !visited.contains(candidateId) {
                guard record.deletedAt != nil else { return candidateId }
                visited.insert(candidateId)
                candidate = record.previousWishId
            }
            return nil
        }

        var chain: [WishRecord] = []
        var seen: Set<String> = [currentId]
        var cursor = alivePrevious(of: currentId)
        while let id = cursor, !seen.contains(id), let record = byId[id] {
            chain.insert(record, at: 0)
            seen.insert(id)
            cursor = alivePrevious(of: id)
        }
        let nextRecords = records
            .filter { $0.deletedAt == nil && !seen.contains($0.id) && alivePrevious(of: $0.id) == currentId }
            .sorted { $0.createdAt < $1.createdAt }

        func wish(_ record: WishRecord) -> Wish {
            Wish(record: record, steps: [], savings: [], notifications: [])
        }
        let shown = chain.suffix(Self.maxPreviousCount)
        self.init(
            previous: shown.map(wish),
            current: wish(currentRecord),
            next: nextRecords.map(wish),
            hiddenPreviousCount: chain.count - shown.count
        )
    }
}
