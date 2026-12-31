import Foundation

@testable import seep_ios

// 응원 링크 테스트가 같이 쓰는 대역 (GH-196)

/// `cheerLinks` 대역. 규칙(`firestore.rules`)처럼 남의 링크는 거부하고, 꺼진 링크에 써도 켜지지 않는다
final class FakeCheerStore: RemoteCheerStore, @unchecked Sendable {
    struct Stored {
        let ownerUid: String
        var copy: CheerLinkCopy
        var cheers: [CheerKind: Int] = [:]
        var lastCheerAt: Date?
        var isRevoked = false
    }

    private(set) var links: [String: Stored] = [:]
    private(set) var publishCount = 0
    private(set) var fetchCount = 0
    var isOffline = false
    /// 서버가 거부할 링크 (App Check·규칙)
    var rejectedLinkIds: Set<String> = []
    /// 서버가 받아들인 직후에 할 일. 만드는 사이 생긴 일을 흉내 낸다
    var didPublish: (() -> Void)?

    func publish(_ copy: CheerLinkCopy, linkId: String, uid: String) async throws {
        try check(linkId)
        publishCount += 1
        if links[linkId] == nil {
            links[linkId] = Stored(ownerUid: uid, copy: copy)
        } else {
            guard links[linkId]?.ownerUid == uid else { throw TogetherError.failed }
            links[linkId]?.copy = copy
        }
        didPublish?()
    }

    func revoke(linkId: String) async throws {
        try check(linkId)
        guard links[linkId] != nil else { throw TogetherError.failed }
        links[linkId]?.isRevoked = true
    }

    func fetch(linkId: String) async throws -> RemoteCheerLink {
        try check(linkId)
        fetchCount += 1
        guard let link = links[linkId] else { throw TogetherError.failed }
        let counts = Dictionary(uniqueKeysWithValues: link.cheers.map { ($0.key.rawValue, $0.value) })
        return RemoteCheerLink(summary: CheerSummary(counts: counts, lastCheerAt: link.lastCheerAt), isRevoked: link.isRevoked)
    }

    /// 친구가 페이지에서 눌렀다
    func cheer(_ linkId: String, _ kind: CheerKind, count: Int = 1, at date: Date = Date(timeIntervalSinceReferenceDate: 800_000_000)) {
        links[linkId]?.cheers[kind, default: 0] += count
        links[linkId]?.lastCheerAt = date
    }

    /// 운영자가 신고를 받고 껐다
    func revokeByOperator(_ linkId: String) {
        links[linkId]?.isRevoked = true
    }

    private func check(_ linkId: String) throws {
        if isOffline { throw TogetherError.offline }
        if rejectedLinkIds.contains(linkId) { throw TogetherError.failed }
    }
}

final class StubCheerRecordStore: CheerRecordStoring {
    var cheerRecords: [String: CheerRecord] = [:]
}

/// 한 기기: 메모리 DB·실제 저장소·엔진·매니저. 서버와 링크는 내 다른 기기와 같이 쓴다
final class CheerTestDevice {
    let device: SyncTestDevice
    let manager: CheerManager
    let links: CheerLinkRepositoryImpl
    let network = StubTogetherNetwork()
    let records = StubCheerRecordStore()

    init(server: FakeSyncServer, cheer: FakeCheerStore, clock: Date, linkIds: [String]) throws {
        device = try SyncTestDevice(server: server, clock: clock, cheer: cheer)
        let device = device
        links = CheerLinkRepositoryImpl(database: device.database, now: { device.clock })
        var remaining = linkIds
        manager = CheerManager(dependency: .init(
            repository: links,
            remote: cheer,
            recordStore: records,
            remoteConfigRepository: TogetherRemoteConfig(),
            network: network,
            now: { device.clock },
            makeLinkId: { remaining.isEmpty ? "none" : remaining.removeFirst() }
        ))
    }

    func signIn(uid: String = "alice") async {
        _ = await device.engine.startSession(uid: uid) { _, _ in }
    }

    @discardableResult
    func sync(_ trigger: SyncTrigger = .foreground) async -> SyncReport {
        device.tick()
        return await device.engine.sync(trigger: trigger)
    }

    func wish(_ id: String) -> Wish? { device.repository.fetchWish(id: id) }
}

final class MockCheerManager: CheerManagerProtocol {
    var isAvailable = true
    var isSignedIn = true
    var createResult: Result<URL, TogetherError> = .success(URL(string: "https://seep-dev.web.app/c/abcdefghijklmnopqrstuv")!)
    var stopResult: Result<Void, RepositoryError> = .success(())
    var cached: CheerSummary?
    var refreshResult: Result<CheerSummary?, TogetherError> = .failure(.offline)
    var news = CheerNews()
    private(set) var createdWishIds: [String] = []
    private(set) var stoppedWishIds: [String] = []
    private(set) var seenLinkIds: [String] = []
    private(set) var refreshCount = 0

    func createLink(wishId: String) async throws -> URL {
        createdWishIds.append(wishId)
        return try createResult.get()
    }

    func url(linkId: String) -> URL? { URL(string: "https://seep-dev.web.app/c/\(linkId)") }

    func stop(wishId: String) -> Result<Void, RepositoryError> {
        stoppedWishIds.append(wishId)
        return stopResult
    }

    func cachedSummary(linkId: String) -> CheerSummary? { cached }

    func refresh(linkId: String) async throws -> CheerSummary? {
        refreshCount += 1
        return try refreshResult.get()
    }

    func checkNews() async -> CheerNews { news }

    func markSeen(linkIds: [String]) { seenLinkIds += linkIds }
}
