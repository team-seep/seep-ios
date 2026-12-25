import Foundation

/// 같이 이루기 (GH-201): 초대·다시 보내기·취소·수락·그만 같이 하기. 서버가 받아들인 뒤에만 이 기기를 바꾼다.
/// 던지는 오류는 모두 `TogetherError`다
protocol TogetherManagerProtocol: AnyObject {
    /// 같이 하기를 쓸 수 있는 앱인지. 동기화가 꺼져 있으면(Remote Config) 로그인도 할 수 없다
    var isAvailable: Bool { get }
    var isSignedIn: Bool { get }
    /// 마지막에 쓴 "상대에게 보일 내 이름"
    var savedName: String { get }

    func invite(wishId: String, name: String) async throws -> URL
    /// 아직 쓸 수 있는 링크면 같은 링크, 아니면 새 링크. 상대가 나간 뒤 "다시 초대"도 이 길이다
    func resendInvite(sharedWishId: String) async throws -> URL
    /// 수락 전에 취소한다. 그사이 상대가 들어왔으면 취소하지 않고 `full`을 던진다
    func cancelInvite(sharedWishId: String) async throws
    func leave(sharedWishId: String, blocksPartner: Bool) async throws

    func fetchInvite(token: String) async throws -> TogetherInvite
    /// 이 초대의 싶이 이미 내 목록에 있으면 그 위시 id
    func linkedWishId(invite: TogetherInvite) -> String?
    /// 이미 쓴 초대인데 이 기기에 싶이 없을 때: 서버가 수락을 받아들였지만 응답을 못 받았거나 다른 기기에서 수락한 것이면
    /// 그 싶을 만들고(또는 받아와) id 를 돌려준다. 내가 멤버가 아니면 nil
    func recoverAccepted(invite: TogetherInvite) async throws -> String?
    /// 수락하고 새로 생긴(또는 이미 있던) 위시 id 를 돌려준다
    func accept(token: String, name: String) async throws -> String
}

final class TogetherManager: TogetherManagerProtocol {
    static let shared = TogetherManager()

    struct Dependency {
        let repository: TogetherRepository
        let remote: RemoteTogetherStore
        let syncEngine: SyncEngineProtocol
        let remoteConfigRepository: RemoteConfigRepository
        let nameStore: TogetherNameStoring
        let network: NetworkStatusProviding
        let now: () -> Date
        let makeToken: () -> String

        init(
            repository: TogetherRepository = TogetherRepositoryImpl(),
            remote: RemoteTogetherStore = FirebaseRemoteTogetherStore(),
            syncEngine: SyncEngineProtocol = SyncEngine.shared,
            remoteConfigRepository: RemoteConfigRepository = RemoteConfigRepositoryImpl(),
            nameStore: TogetherNameStoring = Preference.shared,
            network: NetworkStatusProviding = NetworkMonitor.shared,
            now: @escaping () -> Date = Date.init,
            makeToken: @escaping () -> String = TogetherLink.makeToken
        ) {
            self.repository = repository
            self.remote = remote
            self.syncEngine = syncEngine
            self.remoteConfigRepository = remoteConfigRepository
            self.nameStore = nameStore
            self.network = network
            self.now = now
            self.makeToken = makeToken
        }
    }

    static let inviteLifetime: TimeInterval = 7 * 24 * 60 * 60

    private let dependency: Dependency
    private var repository: TogetherRepository { dependency.repository }

    init(dependency: Dependency = Dependency()) {
        self.dependency = dependency
    }

    var isAvailable: Bool { dependency.remoteConfigRepository.fetchSyncEnabled() }
    var isSignedIn: Bool { repository.currentUid() != nil }
    var savedName: String { dependency.nameStore.togetherName }

    func invite(wishId: String, name: String) async throws -> URL {
        let uid = try signedInUid()
        let name = try validName(name)
        try checkConnection()
        // 다시 로그인하고 아직 못 받은 같이 하는 싶이다. 새로 초대하면 함께하던 상대와 끊긴다
        if repository.hasUnloadedLink(wishId: wishId) {
            guard await dependency.syncEngine.sync(trigger: .manual).failedStage == nil else { throw TogetherError.offline }
            guard repository.hasUnloadedLink(wishId: wishId) else { throw TogetherError.full }
        }
        guard let copy = repository.draftCopy(wishId: wishId, name: name, now: dependency.now()) else { throw TogetherError.failed }
        // 이미 적어 둔 단계·제목도 상대에게 보이므로 여기서 한 번 거른다
        guard !([copy.wish.title] + copy.steps.map(\.title)).contains(where: TogetherText.hasForbiddenWord) else {
            throw TogetherError.forbiddenWord
        }
        let invite = makeInvite(copy: copy.wish, name: name, stepCount: copy.steps.count, uid: uid)
        try await dependency.remote.create(copy, invite: invite, uid: uid, schemaVersion: repository.schemaVersion)
        guard case .success = repository.link(copy, toWish: wishId, invite: SentInvite(token: invite.token, expiresAt: invite.expiresAt)) else {
            // 만드는 사이 위시를 지웠다. 서버에 남은 사본을 치운다
            try? await dependency.remote.leave(sharedWishId: copy.wish.id)
            throw TogetherError.failed
        }
        dependency.nameStore.togetherName = name
        return try url(token: invite.token)
    }

    func resendInvite(sharedWishId: String) async throws -> URL {
        let uid = try signedInUid()
        guard let copy = repository.copy(sharedWishId: sharedWishId) else { throw TogetherError.notFound }
        try checkConnection()
        // 상대가 나간 동안 고친 글은 수정 문서가 거르지 않는다
        let stepTitles = repository.stepTitles(sharedWishId: sharedWishId)
        guard !([copy.title] + stepTitles).contains(where: TogetherText.hasForbiddenWord) else { throw TogetherError.forbiddenWord }
        if let sent = repository.sentInvite(sharedWishId: sharedWishId), sent.expiresAt > dependency.now() {
            do {
                let old = try await dependency.remote.fetchInvite(token: sent.token)
                // 초대에는 만들 때의 제목·D-day 가 들어 있다. 그사이 고쳤으면 새로 만든다
                if !old.isUsed, old.shows(copy, stepCount: stepTitles.count) { return try url(token: sent.token) }
            } catch TogetherError.notFound {
                // 상대가 나가거나 취소돼 지워진 초대다. 아래에서 새로 만든다
            }
        }
        let invite = makeInvite(
            copy: copy,
            name: copy.names[uid] ?? "",
            stepCount: stepTitles.count,
            uid: uid
        )
        do {
            try await dependency.remote.createInvite(invite)
        } catch TogetherError.failed {
            // 그사이 누가 들어왔으면 규칙이 막는다. 받아와 화면을 맞춘다
            await dependency.syncEngine.sync(trigger: .manual)
            throw repository.copy(sharedWishId: sharedWishId)?.partnerUid(me: uid) == nil ? TogetherError.failed : TogetherError.full
        }
        repository.saveInvite(SentInvite(token: invite.token, expiresAt: invite.expiresAt), sharedWishId: sharedWishId)
        return try url(token: invite.token)
    }

    func cancelInvite(sharedWishId: String) async throws {
        _ = try signedInUid()
        try checkConnection()
        do {
            try await dependency.remote.leave(sharedWishId: sharedWishId, onlyIfAlone: true)
        } catch TogetherError.full {
            // 그사이 상대가 수락했다. 받아와 화면을 맞춘다
            await dependency.syncEngine.sync(trigger: .manual)
            throw TogetherError.full
        }
        try finishLeaving(sharedWishId: sharedWishId)
    }

    func leave(sharedWishId: String, blocksPartner: Bool) async throws {
        let uid = try signedInUid()
        try checkConnection()
        if blocksPartner, let partnerUid = repository.copy(sharedWishId: sharedWishId)?.partnerUid(me: uid) {
            // 차단을 먼저 쓴다. 나간 뒤에는 상대 uid 를 알 수 없다
            try await dependency.remote.block(partnerUid: partnerUid, uid: uid)
        }
        // 못 올린 내 체크가 상대에게 남게 한 번 올리고 나간다. 실패해도 나가기는 막지 않는다
        let engine = dependency.syncEngine
        _ = try? await Deadline.wait(seconds: 5) { await engine.sync(trigger: .localChange) }
        try await dependency.remote.leave(sharedWishId: sharedWishId)
        try finishLeaving(sharedWishId: sharedWishId)
    }

    func fetchInvite(token: String) async throws -> TogetherInvite {
        try await dependency.remote.fetchInvite(token: token)
    }

    func linkedWishId(invite: TogetherInvite) -> String? {
        isSignedIn ? repository.wishId(sharedWishId: invite.sharedWishId) : nil
    }

    func accept(token: String, name: String) async throws -> String {
        _ = try signedInUid()
        let name = try validName(name)
        let copy = try await dependency.remote.join(token: token, name: name)
        guard case .success(let wishId) = repository.addAccepted(copy) else { throw TogetherError.failed }
        dependency.nameStore.togetherName = name
        return wishId
    }

    func recoverAccepted(invite: TogetherInvite) async throws -> String? {
        guard isSignedIn else { return nil }
        // 다른 기기에서 수락했으면 그 싶을 먼저 받는다. 바로 만들면 같은 싶이 둘이 된다
        guard await dependency.syncEngine.sync(trigger: .manual).failedStage == nil else { throw TogetherError.offline }
        if let wishId = repository.wishId(sharedWishId: invite.sharedWishId) { return wishId }
        do {
            // 쓴 초대로는 새로 들어갈 수 없다. 이미 멤버일 때만 사본을 돌려받으므로 이름은 쓰이지 않는다
            let copy = try await dependency.remote.join(token: invite.token, name: savedName.isEmpty ? "-" : savedName)
            guard case .success(let wishId) = repository.addAccepted(copy) else { throw TogetherError.failed }
            return wishId
        } catch let error as TogetherError where [.used, .full, .expired, .notFound, .ownInvite].contains(error) {
            return nil
        }
    }

    // MARK: - Private

    private func signedInUid() throws -> String {
        guard let uid = repository.currentUid() else { throw TogetherError.notSignedIn }
        return uid
    }

    private func checkConnection() throws {
        guard dependency.network.isConnected else { throw TogetherError.offline }
    }

    private func validName(_ name: String) throws -> String {
        guard let name = TogetherText.cleanedName(name) else { throw TogetherError.invalidName }
        guard !TogetherText.hasForbiddenWord(name) else { throw TogetherError.forbiddenWord }
        return name
    }

    private func finishLeaving(sharedWishId: String) throws {
        guard case .success = repository.convertToSolo(sharedWishId: sharedWishId) else { throw TogetherError.failed }
    }

    private func makeInvite(copy: SharedWishRecord, name: String, stepCount: Int, uid: String) -> TogetherInvite {
        TogetherInvite(
            token: dependency.makeToken(),
            sharedWishId: copy.id,
            inviterUid: uid,
            inviterName: name,
            title: copy.title,
            emoji: copy.emoji,
            category: Category(rawValue: copy.category) ?? .wantToDo,
            endDate: copy.date,
            deadlineKind: DeadlineKind(stored: copy.deadlineKind),
            stepCount: stepCount,
            expiresAt: dependency.now().addingTimeInterval(Self.inviteLifetime)
        )
    }

    private func url(token: String) throws -> URL {
        guard let url = TogetherLink.url(token: token) else { throw TogetherError.failed }
        return url
    }
}

private extension TogetherInvite {
    /// 초대에 담긴 내용이 지금 사본과 같은지
    func shows(_ copy: SharedWishRecord, stepCount: Int) -> Bool {
        title == copy.title && emoji == copy.emoji && endDate == copy.date
            && deadlineKind == DeadlineKind(stored: copy.deadlineKind) && self.stepCount == stepCount
    }
}

/// "상대에게 보일 내 이름"을 기억한다. 이 기기에서만 쓴다
protocol TogetherNameStoring: AnyObject {
    var togetherName: String { get set }
}

extension Preference: TogetherNameStoring {}

/// 로그인하지 않고 연 초대를 기억한다. 로그인하면 수락 화면을 다시 띄운다
protocol TogetherTokenStoring: AnyObject {
    var pendingTogetherToken: String { get set }
}

extension Preference: TogetherTokenStoring {}
