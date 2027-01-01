import Foundation

/// 응원 링크 (GH-196): 켜기·끄기, 받은 응원 수 읽기, 새 응원 확인. 던지는 오류는 모두 `TogetherError`다.
/// 사본을 위시에 맞춰 올리는 일은 동기화 엔진(`CheerLinkSync`)이 한다
protocol CheerManagerProtocol: AnyObject {
    /// 동기화가 꺼져 있으면(Remote Config) 사본이 따라가지 못하므로 응원도 받지 않는다
    var isAvailable: Bool { get }
    var isSignedIn: Bool { get }

    /// 링크를 만들고 보낼 주소를 돌려준다. 이미 켜 둔 싶이면 그 링크의 주소
    func createLink(wishId: String) async throws -> URL
    func url(linkId: String) -> URL?
    /// 오프라인에서도 된다. 서버에서는 다음 동기화 때 끊는다
    func stop(wishId: String) -> Result<Void, RepositoryError>

    /// 이 기기가 마지막으로 읽은 응원 수. 읽은 적 없으면 nil
    func cachedSummary(linkId: String) -> CheerSummary?
    /// 응원 수를 다시 읽는다. 서버에서 꺼졌으면 이 기기에서도 끄고 nil 을 돌려준다
    func refresh(linkId: String) async throws -> CheerSummary?
    /// 켜 둔 링크를 모두 다시 읽고, 아직 보지 않은 응원을 찾는다
    func checkNews() async -> CheerNews
    /// 지금까지 읽은 응원을 본 것으로 한다. 같은 응원으로 토스트를 다시 띄우지 않는다 (R-2)
    func markSeen(linkIds: [String])
}

/// 앱이 없는 동안 온 응원 (GH-196)
struct CheerNews: Equatable {
    /// 새 응원 수. 링크 여러 개면 합친다
    var count = 0
    var linkIds: [String] = []
    /// 서버에서 꺼진 링크가 있어 이 기기에서도 껐다 (R-4)
    var hasStoppedLink = false
}

/// 링크 하나를 마지막으로 읽은 값과 이미 본 응원 수
struct CheerRecord: Codable, Equatable {
    var summary: CheerSummary
    var seenTotal: Int
}

protocol CheerRecordStoring: AnyObject {
    var cheerRecords: [String: CheerRecord] { get set }
}

extension Preference: CheerRecordStoring {}

final class CheerManager: CheerManagerProtocol {
    static let shared = CheerManager()

    struct Dependency {
        let repository: CheerLinkRepository
        let remote: RemoteCheerStore
        let recordStore: CheerRecordStoring
        let remoteConfigRepository: RemoteConfigRepository
        let network: NetworkStatusProviding
        let now: () -> Date
        let makeLinkId: () -> String

        init(
            repository: CheerLinkRepository = CheerLinkRepositoryImpl(),
            remote: RemoteCheerStore = FirebaseRemoteCheerStore(),
            recordStore: CheerRecordStoring = Preference.shared,
            remoteConfigRepository: RemoteConfigRepository = RemoteConfigRepositoryImpl(),
            network: NetworkStatusProviding = NetworkMonitor.shared,
            now: @escaping () -> Date = Date.init,
            makeLinkId: @escaping () -> String = TogetherLink.makeToken
        ) {
            self.repository = repository
            self.remote = remote
            self.recordStore = recordStore
            self.remoteConfigRepository = remoteConfigRepository
            self.network = network
            self.now = now
            self.makeLinkId = makeLinkId
        }
    }

    private let dependency: Dependency
    private var repository: CheerLinkRepository { dependency.repository }
    /// 상세와 앱 시작 확인이 같이 읽고 쓴다
    private let lock = NSLock()

    init(dependency: Dependency = Dependency()) {
        self.dependency = dependency
    }

    var isAvailable: Bool { dependency.remoteConfigRepository.fetchSyncEnabled() }
    var isSignedIn: Bool { repository.currentUid() != nil }

    // MARK: - 켜기·끄기

    func createLink(wishId: String) async throws -> URL {
        guard let uid = repository.currentUid() else { throw TogetherError.notSignedIn }
        guard let wish = repository.wish(id: wishId) else { throw TogetherError.failed }
        if let linkId = wish.cheerLinkId { return try requiredURL(linkId: linkId) }
        guard dependency.network.isConnected else { throw TogetherError.offline }

        let newId = dependency.makeLinkId()
        do {
            try await dependency.remote.publish(CheerLinkCopy(wish: wish, now: dependency.now()), linkId: newId, uid: uid)
        } catch TogetherError.offline {
            // 못 만들었다고 알린 뒤 연결이 돌아와 만들어질 수 있다. 주소를 아는 사람이 없는 링크지만 끊어 둔다
            revokeLater(newId)
            throw TogetherError.offline
        }
        guard case .success(let linkId) = repository.attach(linkId: newId, toWish: wishId) else {
            revokeLater(newId)
            throw TogetherError.failed
        }
        if linkId == newId {
            // 이 기기에서 만든 링크는 첫 응원부터 새 응원이다
            updateRecords { $0[newId] = CheerRecord(summary: CheerSummary(), seenTotal: 0) }
        } else {
            revokeLater(newId)
        }
        return try requiredURL(linkId: linkId)
    }

    func url(linkId: String) -> URL? {
        URL(string: "https://\(TogetherLink.host)/c/\(linkId)")
    }

    func stop(wishId: String) -> Result<Void, RepositoryError> {
        repository.stop(wishId: wishId)
    }

    // MARK: - 응원 수

    func cachedSummary(linkId: String) -> CheerSummary? {
        lock.withLock { dependency.recordStore.cheerRecords[linkId]?.summary }
    }

    func refresh(linkId: String) async throws -> CheerSummary? {
        let link = try await dependency.remote.fetch(linkId: linkId)
        guard !link.isRevoked else {
            repository.detach(linkId: linkId)
            updateRecords { $0[linkId] = nil }
            return nil
        }
        updateRecords { records in
            // 이 기기가 처음 읽는 링크면 지금까지의 응원은 본 것으로 친다 (R-2)
            let seenTotal = records[linkId]?.seenTotal ?? link.summary.total
            records[linkId] = CheerRecord(summary: link.summary, seenTotal: seenTotal)
        }
        return link.summary
    }

    func checkNews() async -> CheerNews {
        var news = CheerNews()
        guard isAvailable, isSignedIn else { return news }
        let linkIds = repository.linkIds()
        updateRecords { $0 = $0.filter { linkIds.contains($0.key) } }
        for linkId in linkIds {
            do {
                guard let summary = try await refresh(linkId: linkId) else {
                    news.hasStoppedLink = true
                    continue
                }
                let seenTotal = lock.withLock { dependency.recordStore.cheerRecords[linkId]?.seenTotal } ?? summary.total
                if summary.total > seenTotal {
                    news.count += summary.total - seenTotal
                    news.linkIds.append(linkId)
                }
            } catch TogetherError.offline {
                break
            } catch {
                // 읽지 못한 링크 하나가 나머지를 막지 않게 한다
                continue
            }
        }
        return news
    }

    func markSeen(linkIds: [String]) {
        updateRecords { records in
            for linkId in linkIds {
                guard let total = records[linkId]?.summary.total else { continue }
                records[linkId]?.seenTotal = total
            }
        }
    }

    // MARK: - Private

    /// 아직 아무 싶과도 잇지 않은 링크를 끊는다. 실패해도 주소가 밖으로 나가지 않아 아무도 열 수 없다
    private func revokeLater(_ linkId: String) {
        let remote = dependency.remote
        Task { try? await remote.revoke(linkId: linkId) }
    }

    private func requiredURL(linkId: String) throws -> URL {
        guard let url = url(linkId: linkId) else { throw TogetherError.failed }
        return url
    }

    /// 바뀐 것이 없으면 쓰지 않는다. 대부분의 사용자는 링크가 없다
    private func updateRecords(_ change: (inout [String: CheerRecord]) -> Void) {
        lock.withLock {
            let before = dependency.recordStore.cheerRecords
            var records = before
            change(&records)
            if records != before { dependency.recordStore.cheerRecords = records }
        }
    }
}
