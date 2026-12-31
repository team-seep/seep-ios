import Foundation

@testable import seep_ios

// 같이 이루기 테스트가 같이 쓰는 대역 (GH-201)

/// `sync_enabled`만 정하는 Remote Config 대역
struct TogetherRemoteConfig: RemoteConfigRepository {
    var isSyncEnabled = true

    func fetchForceUpdateVersion() async -> Result<String, Error> { .success("") }
    func fetchAndActivate() async {}
    func fetchYearReviewPeriod() -> YearReviewPeriod? { nil }
    func fetchNewYearChallenge() -> NewYearChallenge? { nil }
    func fetchLegacyRealmReimportToken() -> String { "" }
    func fetchSyncEnabled() -> Bool { isSyncEnabled }
}

final class StubTogetherNameStore: TogetherNameStoring, TogetherTokenStoring, ReservedDeepLinkStoring {
    var togetherName = ""
    var pendingTogetherToken = ""
    var reservedDeepLink = ""
}

final class StubTogetherNetwork: NetworkStatusProviding {
    var isConnected = true
}

/// 한 사람의 기기: 메모리 DB·실제 저장소·엔진·매니저. 서버와 초대는 상대와 같이 쓴다
final class TogetherTestDevice {
    let uid: String
    let device: SyncTestDevice
    let remote: FakeTogetherStore
    let repository: TogetherRepositoryImpl
    let notes: TogetherNoteRepositoryImpl
    let manager: TogetherManager
    let nameStore = StubTogetherNameStore()
    let network = StubTogetherNetwork()

    init(uid: String, server: FakeSyncServer, shared: FakeTogetherStore.Shared, clock: Date) throws {
        self.uid = uid
        var nowBox: (() -> Date)?
        remote = FakeTogetherStore(server: server, shared: shared, uid: uid, now: { nowBox?() ?? Date() })
        device = try SyncTestDevice(server: server, clock: clock, together: remote)
        repository = TogetherRepositoryImpl(database: device.database, now: { nowBox?() ?? Date() })
        notes = TogetherNoteRepositoryImpl(database: device.database, now: { nowBox?() ?? Date() })
        manager = TogetherManager(dependency: .init(
            repository: repository,
            remote: remote,
            syncEngine: device.engine,
            remoteConfigRepository: TogetherRemoteConfig(),
            nameStore: nameStore,
            network: network,
            now: { nowBox?() ?? Date() }
        ))
        nowBox = { [unowned device] in device.clock }
    }

    func signIn() async {
        _ = await device.engine.startSession(uid: uid) { _, _ in }
    }

    @discardableResult
    func sync(_ trigger: SyncTrigger = .foreground) async -> SyncReport {
        await device.engine.sync(trigger: trigger)
    }

    func wish(_ id: String) -> Wish? { device.repository.fetchWish(id: id) }

    var allWishes: [Wish] {
        [seep_ios.Category.wantToDo, .wantToGet, .wantToGo]
            .flatMap { device.repository.fetchWishes(category: $0, sort: .latestOrder, isOnlyFinished: false) }
    }
}

/// 한마디 저장소 대역 (GH-223). 부른 것만 적는다
final class MockTogetherNoteRepository: TogetherNoteRepository {
    var result: Result<Void, RepositoryError> = .success(())
    private(set) var calls: [String] = []
    var onLeave: ((String) -> Void)?
    var onWithdraw: (() -> Void)?

    func leave(wishId: String, text: String) -> Result<Void, RepositoryError> {
        calls.append("leave:\(wishId):\(text)")
        if case .success = result { onLeave?(text) }
        return result
    }

    func withdraw(wishId: String) -> Result<Void, RepositoryError> {
        calls.append("withdraw:\(wishId)")
        if case .success = result { onWithdraw?() }
        return result
    }
}

final class MockTogetherManager: TogetherManagerProtocol {
    var isAvailable = true
    var isSignedIn = true
    var savedName = "민준"
    var linkedWishId: String?
    var urlResult: Result<URL, TogetherError> = .success(URL(string: "https://seep-dev.web.app/t/abcdefghijklmnopqrstuv")!)
    var voidResult: Result<Void, TogetherError> = .success(())
    var inviteResult: Result<TogetherInvite, TogetherError> = .failure(.notFound)
    var acceptResult: Result<String, TogetherError> = .success("wish-new")
    var recoverResult: Result<String?, TogetherError> = .success(nil)
    private(set) var calls: [String] = []

    func invite(wishId: String, name: String) async throws -> URL {
        calls.append("invite:\(wishId):\(name)")
        return try urlResult.get()
    }

    func resendInvite(sharedWishId: String) async throws -> URL {
        calls.append("resend:\(sharedWishId)")
        return try urlResult.get()
    }

    func cancelInvite(sharedWishId: String) async throws {
        calls.append("cancel:\(sharedWishId)")
        try voidResult.get()
    }

    func leave(sharedWishId: String, blocksPartner: Bool) async throws {
        calls.append("leave:\(sharedWishId):\(blocksPartner)")
        try voidResult.get()
    }

    func fetchInvite(token: String) async throws -> TogetherInvite {
        try inviteResult.get()
    }

    func linkedWishId(invite: TogetherInvite) -> String? { linkedWishId }

    func recoverAccepted(invite: TogetherInvite) async throws -> String? { try recoverResult.get() }

    func accept(token: String, name: String) async throws -> String {
        calls.append("accept:\(token):\(name)")
        return try acceptResult.get()
    }
}
