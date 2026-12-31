import Foundation

@testable import seep_ios

// 동기화 테스트(SyncEngineTests·PhotoSyncTests·TombstoneCleanupTests)가 같이 쓰는 대역

/// 메모리 Firestore 대역. `merge: true` 쓰기와 배치마다 같은 `serverUpdatedAt`을 흉내 낸다
final class FakeSyncServer: RemoteWishStore, @unchecked Sendable {
    struct Stored {
        var fields: [String: SyncValue]
        var serverUpdatedAt: RemoteTimestamp
        /// Firestore TTL 필드. 삭제 표시 문서에만 있다
        var purgeAt: Date?
        /// 문서를 읽을 수 있는 사람. nil 이면 테스트가 바로 넣은 문서라 누구나 받는다 (GH-201)
        var memberUids: [String]?
    }

    private(set) var documents: [SyncCollection: [String: Stored]] = [:]
    private(set) var pushCallCount = 0
    var failPush = false
    /// `sharedWishNoteTexts` (GH-223): id → 글
    var noteTexts: [String: String] = [:]
    private var tick: Int64 = 0

    func nextTimestamp() -> RemoteTimestamp {
        tick += 1
        return RemoteTimestamp(seconds: tick, nanoseconds: 0)
    }

    func store(_ collection: SyncCollection, id: String, _ stored: Stored) {
        documents[collection, default: [:]][id] = stored
    }

    struct Failure: Error {}

    func push(_ documents: [SyncDocument], metadata: SyncMetadata) async throws {
        if failPush { throw Failure() }
        pushCallCount += 1
        tick += 1
        let timestamp = RemoteTimestamp(seconds: tick, nanoseconds: 0)
        for document in documents {
            var stored = self.documents[document.collection]?[document.id]?.fields ?? [:]
            stored.merge(document.fields) { _, new in new }
            self.documents[document.collection, default: [:]][document.id] = Stored(
                fields: stored,
                serverUpdatedAt: timestamp,
                purgeAt: document.isDeleted ? metadata.purgeAt : nil,
                memberUids: [metadata.ownerUid]
            )
        }
    }

    func pull(_ collection: SyncCollection, uid: String, after cursor: RemoteTimestamp?) async throws -> [SyncDocument] {
        (documents[collection] ?? [:])
            .filter { entry in entry.value.memberUids?.contains(uid) ?? true }
            .filter { entry in cursor.map { entry.value.serverUpdatedAt > $0 } ?? true }
            .sorted { ($0.value.serverUpdatedAt, $0.key) < ($1.value.serverUpdatedAt, $1.key) }
            .map { SyncDocument(collection: collection, id: $0.key, fields: $0.value.fields, serverUpdatedAt: $0.value.serverUpdatedAt) }
    }

    /// TTL 정책이 문서를 지운 것처럼 서버에서 뺀다
    func purge(_ collection: SyncCollection, id: String) {
        documents[collection]?[id] = nil
    }

    /// 다른 앱 버전이 쓴 문서처럼 서버에 바로 넣는다
    func put(_ collection: SyncCollection, id: String, fields: [String: SyncValue]) {
        tick += 1
        documents[collection, default: [:]][id] = Stored(fields: fields, serverUpdatedAt: RemoteTimestamp(seconds: tick, nanoseconds: 0))
    }
}

// MARK: 공유 사본 (GH-201) — `firestore.rules`·`functions/index.js`와 같은 규칙만 흉내 낸다

extension FakeSyncServer {
    func pushShared(_ documents: [SyncDocument], memberUids: [String], metadata: SyncMetadata) async throws {
        if failPush { throw Failure() }
        let me = metadata.ownerUid
        for document in documents {
            guard let sharedId = document.sharedWishId, let parent = self.documents[.sharedWish]?[sharedId],
                  let members = parent.memberUids, members.contains(me) else { throw SharedPushError.rejected }
            if document.collection == .sharedWishStep {
                let stored = self.documents[.sharedWishStep]?[document.id]?.fields["checkedByUid"]
                let checker = document.fields["checkedByUid"] ?? .null
                guard memberUids == members, checker.isNull || checker.stringValue == me || checker == stored else {
                    throw SharedPushError.rejected
                }
            }
        }
        pushCallCount += 1
        let timestamp = nextTimestamp()
        for document in documents {
            var stored = self.documents[document.collection]?[document.id]?.fields ?? [:]
            var fields = document.fields
            if document.collection == .sharedWish {
                for key in ["memberUids", "memberNames", "leftAt", "leftName", "category"] { fields[key] = nil }
            }
            stored.merge(fields) { _, new in new }
            let members = document.sharedWishId.flatMap { self.documents[.sharedWish]?[$0]?.memberUids }
            store(document.collection, id: document.id, .init(fields: stored, serverUpdatedAt: timestamp, memberUids: members))
        }
    }

    func fetchSharedWish(id: String) async throws -> SyncDocument? {
        documents[.sharedWish]?[id].map {
            SyncDocument(collection: .sharedWish, id: id, fields: $0.fields, serverUpdatedAt: $0.serverUpdatedAt)
        }
    }

    /// 규칙과 같다: 두 명인 사본의 멤버가 자기 것만 쓰고, 이미 있는 글은 고칠 수 없다(앱이 지우고 다시 만든다) (GH-223)
    func pushNote(_ document: SyncDocument, memberUids: [String], metadata: SyncMetadata) async throws {
        if failPush { throw Failure() }
        let me = metadata.ownerUid
        guard let sharedId = document.sharedWishId, let members = documents[.sharedWish]?[sharedId]?.memberUids,
              members == memberUids, members.count == 2, members.contains(me), document.id == "\(sharedId)_\(me)" else {
            throw SharedPushError.rejected
        }
        pushCallCount += 1
        var fields = document.fields
        fields["text"] = nil
        store(.sharedWishNote, id: document.id, .init(
            fields: fields, serverUpdatedAt: nextTimestamp(), purgeAt: document.isDeleted ? metadata.purgeAt : nil, memberUids: members
        ))
        noteTexts[document.id] = document.isDeleted ? nil : document.fields["text"]?.stringValue
    }

    func fetchNoteText(id: String) async throws -> String? { noteTexts[id] }

    /// 규칙과 같다: 내 글은 늘, 상대 글은 내 글이 있을 때만
    func readableNoteText(id: String, uid: String) -> String? {
        guard !id.hasSuffix("_\(uid)") else { return noteTexts[id] }
        let sharedId = String(id.split(separator: "_")[0])
        guard documents[.sharedWish]?[sharedId]?.memberUids?.contains(uid) == true, noteTexts["\(sharedId)_\(uid)"] != nil else { return nil }
        return noteTexts[id]
    }

    func purgeNotes(sharedWishId: String) {
        for id in (documents[.sharedWishNote] ?? [:]).keys where id.hasPrefix(sharedWishId) { purge(.sharedWishNote, id: id) }
        noteTexts = noteTexts.filter { !$0.key.hasPrefix(sharedWishId) }
    }

    func setMembers(_ members: [String], names: [String: String], leftAt: Date?, sharedWishId: String) {
        let timestamp = nextTimestamp()
        guard var wish = documents[.sharedWish]?[sharedWishId] else { return }
        wish.memberUids = members
        wish.serverUpdatedAt = timestamp
        wish.fields["memberUids"] = .text(SharedWishRecord.json(members))
        wish.fields["memberNames"] = .text(SharedWishRecord.json(names))
        if let finisher = wish.fields["finishedByUid"]?.stringValue, !members.contains(finisher) {
            wish.fields["finishedByUid"] = .null
            wish.fields["finishedAt"] = .null
        }
        wish.fields["leftAt"] = leftAt.map { .double($0.timeIntervalSinceReferenceDate) } ?? .null
        store(.sharedWish, id: sharedWishId, wish)
        for (id, step) in documents[.sharedWishStep] ?? [:] where step.fields["sharedWishId"]?.stringValue == sharedWishId {
            var step = step
            step.memberUids = members
            step.serverUpdatedAt = timestamp
            store(.sharedWishStep, id: id, step)
        }
    }
}

/// 기기 하나가 보는 서버 (GH-223). 글 읽기 규칙은 로그인한 사람에 따라 달라 기기마다 하나씩 둔다
final class FakeDeviceRemote: RemoteWishStore, @unchecked Sendable {
    let server: FakeSyncServer
    let uid: () -> String?
    var isOffline = false
    /// 표시는 받는데 글 읽기만 실패
    var failTextFetch = false

    init(server: FakeSyncServer, uid: @escaping () -> String?) {
        self.server = server
        self.uid = uid
    }

    private func checkOnline() throws {
        if isOffline { throw FakeSyncServer.Failure() }
    }

    func push(_ documents: [SyncDocument], metadata: SyncMetadata) async throws {
        try checkOnline()
        try await server.push(documents, metadata: metadata)
    }

    func pull(_ collection: SyncCollection, uid: String, after cursor: RemoteTimestamp?) async throws -> [SyncDocument] {
        try checkOnline()
        return try await server.pull(collection, uid: uid, after: cursor)
    }

    func pushShared(_ documents: [SyncDocument], memberUids: [String], metadata: SyncMetadata) async throws {
        try checkOnline()
        try await server.pushShared(documents, memberUids: memberUids, metadata: metadata)
    }

    func fetchSharedWish(id: String) async throws -> SyncDocument? {
        try checkOnline()
        return try await server.fetchSharedWish(id: id)
    }

    func pushNote(_ document: SyncDocument, memberUids: [String], metadata: SyncMetadata) async throws {
        try checkOnline()
        try await server.pushNote(document, memberUids: memberUids, metadata: metadata)
    }

    func fetchNoteText(id: String) async throws -> String? {
        try checkOnline()
        if failTextFetch { throw FakeSyncServer.Failure() }
        return uid().flatMap { server.readableNoteText(id: id, uid: $0) }
    }
}

/// 로그인한 사람 하나가 보는 초대·멤버 함수. 데이터는 `FakeSyncServer`에 같이 둔다
final class FakeTogetherStore: RemoteTogetherStore, @unchecked Sendable {
    /// 초대·차단은 두 사람이 같이 본다
    final class Shared: @unchecked Sendable {
        var invites: [String: TogetherInvite] = [:]
        var blocks: Set<String> = []
        var isOffline = false
    }

    let server: FakeSyncServer
    let shared: Shared
    let uid: String
    let now: () -> Date
    private(set) var leaveCallCount = 0

    init(server: FakeSyncServer, shared: Shared, uid: String, now: @escaping () -> Date) {
        self.server = server
        self.shared = shared
        self.uid = uid
        self.now = now
    }

    func create(_ copy: SharedCopy, invite: TogetherInvite, uid: String, schemaVersion: String) async throws {
        try checkOnline()
        let timestamp = server.nextTimestamp()
        server.store(.sharedWish, id: copy.wish.id, .init(fields: Self.fields(copy.wish), serverUpdatedAt: timestamp, memberUids: copy.wish.members))
        for step in copy.steps {
            server.store(.sharedWishStep, id: step.id, .init(fields: Self.fields(step), serverUpdatedAt: timestamp, memberUids: copy.wish.members))
        }
        shared.invites[invite.token] = invite
    }

    func createInvite(_ invite: TogetherInvite) async throws {
        try checkOnline()
        guard members(of: invite.sharedWishId) == [uid] else { throw TogetherError.failed }
        shared.invites[invite.token] = invite
    }

    func fetchInvite(token: String) async throws -> TogetherInvite {
        try checkOnline()
        guard let invite = shared.invites[token] else { throw TogetherError.notFound }
        return invite
    }

    func join(token: String, name: String) async throws -> SharedCopy {
        try checkOnline()
        guard var invite = shared.invites[token] else { throw TogetherError.notFound }
        guard let members = members(of: invite.sharedWishId) else { throw TogetherError.notFound }
        if !members.contains(uid) {
            guard invite.inviterUid != uid else { throw TogetherError.ownInvite }
            guard !invite.isUsed else { throw TogetherError.used }
            guard invite.expiresAt > now() else { throw TogetherError.expired }
            guard members.count == 1 else { throw TogetherError.full }
            guard shared.blocks.isDisjoint(with: ["\(uid)_\(members[0])", "\(members[0])_\(uid)"]) else { throw TogetherError.notFound }
            invite.isUsed = true
            shared.invites[token] = invite
            var names = self.names(of: invite.sharedWishId)
            names[uid] = name
            server.setMembers(members + [uid], names: names, leftAt: nil, sharedWishId: invite.sharedWishId)
        }
        return try copy(invite.sharedWishId)
    }

    func leave(sharedWishId: String, onlyIfAlone: Bool) async throws {
        try checkOnline()
        leaveCallCount += 1
        guard let members = members(of: sharedWishId), members.contains(uid) else { return }
        if onlyIfAlone, members.count > 1 { throw TogetherError.full }
        shared.invites = shared.invites.filter { $0.value.sharedWishId != sharedWishId }
        server.purgeNotes(sharedWishId: sharedWishId)
        let rest = members.filter { $0 != uid }
        if rest.isEmpty {
            for (id, step) in server.documents[.sharedWishStep] ?? [:] where step.fields["sharedWishId"]?.stringValue == sharedWishId {
                server.purge(.sharedWishStep, id: id)
            }
            server.purge(.sharedWish, id: sharedWishId)
        } else {
            let names = self.names(of: sharedWishId).filter { $0.key != uid }
            server.setMembers(rest, names: names, leftAt: now(), sharedWishId: sharedWishId)
        }
    }

    func block(partnerUid: String, uid: String) async throws {
        try checkOnline()
        shared.blocks.insert("\(uid)_\(partnerUid)")
    }

    private func checkOnline() throws {
        if shared.isOffline { throw TogetherError.offline }
    }

    private func members(of id: String) -> [String]? { server.documents[.sharedWish]?[id]?.memberUids }

    private func names(of id: String) -> [String: String] {
        let json = server.documents[.sharedWish]?[id]?.fields["memberNames"]?.stringValue ?? "{}"
        return (try? JSONDecoder().decode([String: String].self, from: Data(json.utf8))) ?? [:]
    }

    private func copy(_ id: String) throws -> SharedCopy {
        guard let wish = server.documents[.sharedWish]?[id]?.fields else { throw TogetherError.notFound }
        func date(_ value: SyncValue?) -> Date? { value?.doubleValue.map(Date.init(timeIntervalSinceReferenceDate:)) }
        let record = SharedWishRecord(
            id: id,
            memberUids: wish["memberUids"]?.stringValue ?? "[]",
            memberNames: wish["memberNames"]?.stringValue ?? "{}",
            title: wish["title"]?.stringValue ?? "",
            emoji: wish["emoji"]?.stringValue ?? "",
            category: wish["category"]?.stringValue ?? "",
            date: date(wish["date"]),
            deadlineKind: wish["deadlineKind"]?.stringValue ?? "",
            finishedByUid: wish["finishedByUid"]?.stringValue,
            finishedAt: date(wish["finishedAt"]),
            leftAt: nil,
            leftName: "",
            updatedAt: date(wish["updatedAt"]) ?? now(),
            deletedAt: nil
        )
        let steps = (server.documents[.sharedWishStep] ?? [:])
            .filter { $0.value.fields["sharedWishId"]?.stringValue == id && $0.value.fields["deletedAt"]?.isNull != false }
            .map { stepId, stored in
                SharedWishStepRecord(
                    id: stepId,
                    sharedWishId: id,
                    title: stored.fields["title"]?.stringValue ?? "",
                    isDone: stored.fields["isDone"]?.doubleValue == 1,
                    doneAt: date(stored.fields["doneAt"]),
                    checkedByUid: stored.fields["checkedByUid"]?.stringValue,
                    order: Int(stored.fields["order"]?.doubleValue ?? 0),
                    updatedAt: date(stored.fields["updatedAt"]) ?? now(),
                    deletedAt: nil
                )
            }
        return SharedCopy(wish: record, steps: steps)
    }

    private static func value(_ date: Date?) -> SyncValue { date.map { .double($0.timeIntervalSinceReferenceDate) } ?? .null }

    private static func fields(_ wish: SharedWishRecord) -> [String: SyncValue] {
        [
            "memberUids": .text(wish.memberUids), "memberNames": .text(wish.memberNames),
            "title": .text(wish.title), "emoji": .text(wish.emoji), "category": .text(wish.category),
            "date": value(wish.date), "deadlineKind": .text(wish.deadlineKind),
            "finishedByUid": .null, "finishedAt": .null, "leftAt": .null,
            "updatedAt": value(wish.updatedAt), "deletedAt": .null
        ]
    }

    private static func fields(_ step: SharedWishStepRecord) -> [String: SyncValue] {
        [
            "sharedWishId": .text(step.sharedWishId), "title": .text(step.title), "isDone": .integer(step.isDone ? 1 : 0),
            "doneAt": value(step.doneAt), "checkedByUid": step.checkedByUid.map(SyncValue.text) ?? .null,
            "order": .integer(Int64(step.order)), "updatedAt": value(step.updatedAt), "deletedAt": .null
        ]
    }
}

/// Storage 대역. 경로 `wishPhotos/{uid}/{fileName}`를 키로 바이트를 둔다
final class FakePhotoServer: RemotePhotoStore, @unchecked Sendable {
    private(set) var files: [String: Data] = [:]
    private(set) var uploadCallCount = 0
    private(set) var downloadRequests: [String] = []
    var failUpload = false

    func upload(fileURL: URL, fileName: String, uid: String) async throws {
        uploadCallCount += 1
        if failUpload { throw FakeSyncServer.Failure() }
        files["wishPhotos/\(uid)/\(fileName)"] = Data(fileName.utf8)
    }

    func download(fileName: String, uid: String) async throws -> Data {
        downloadRequests.append(fileName)
        guard let data = files["wishPhotos/\(uid)/\(fileName)"] else { throw RemotePhotoError.notFound }
        return data
    }
}

/// 기기 한 대: 메모리 DB + 실제 저장소·엔진
final class SyncTestDevice {
    let database: AppDatabase
    let repository: WishRepositoryImpl
    let store: SyncStore
    let engine: SyncEngine
    let remote: FakeDeviceRemote
    let notifications = MockNotificationManager()
    let logManager = MockLogManager()
    let photoStorage = MockWishPhotoStorage()
    let onThisDay = MockOnThisDayNotificationRefreshing()
    private(set) var widgetReloadCount = 0
    private(set) var photosDidDownloadCount = 0
    var clock: Date

    /// - Parameter makeNotificationManager: 엔진이 쓸 알림 관리자. nil 이면 `notifications`(목). 근처 알림 예약까지 보려면 실제 `NotificationManager`를 넘긴다 (GH-126 TC-13)
    init(
        server: FakeSyncServer,
        photoServer: FakePhotoServer = FakePhotoServer(),
        clock: Date,
        makeNotificationManager: ((WishRepository) -> NotificationManagerProtocol)? = nil,
        together: RemoteTogetherStore? = nil
    ) throws {
        self.clock = clock
        database = try AppDatabase.makeInMemory()
        store = SyncStore(database: database)
        remote = FakeDeviceRemote(server: server) { [store] in store.currentUid() }
        var nowBox: (() -> Date)?
        repository = WishRepositoryImpl(database: database, now: { nowBox?() ?? Date() })
        var reload: (() -> Void)?
        var photosDownloaded: (() -> Void)?
        engine = SyncEngine(dependency: .init(
            store: store,
            remote: remote,
            photos: photoServer,
            photoStorage: photoStorage,
            photosDidDownload: { photosDownloaded?() },
            isEnabled: { true },
            wishRepository: repository,
            notificationManager: makeNotificationManager?(repository) ?? notifications,
            reloadWidgets: { reload?() },
            logManager: logManager,
            now: { nowBox?() ?? Date() },
            onThisDay: onThisDay,
            together: together ?? FakeTogetherStore(server: server, shared: .init(), uid: "", now: Date.init)
        ))
        nowBox = { [unowned self] in self.clock }
        reload = { [unowned self] in self.widgetReloadCount += 1 }
        photosDownloaded = { [unowned self] in self.photosDidDownloadCount += 1 }
    }

    /// 사진을 붙인 위시를 저장한다(파일은 이미 저장된 것으로 본다)
    func addWishWithPhoto(id: String, fileName: String) throws {
        photoStorage.existingFileNames.insert(fileName)
        _ = try repository.addWish(Wish(id: id, title: "사진 \(id)", photoFileName: fileName)).get()
    }

    func tick(_ seconds: TimeInterval = 60) {
        clock = clock.addingTimeInterval(seconds)
    }

    /// 아웃박스에 쌓인 줄의 테이블 (같은 줄은 한 번)
    func outboxTables() -> Set<String> {
        Set(store.pendingDocuments(limit: 100)?.documents.map(\.collection.tableName) ?? [])
    }
}
