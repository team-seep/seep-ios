import Foundation

import FirebaseFirestore

/// 서버 쪽 위시 문서 (GH-93, 설계 §4). Firestore 접근은 여기서만 한다(R11). 테스트는 메모리 목으로 바꾼다
protocol RemoteWishStore {
    /// `merge: true`로 쓴다. 구버전 앱이 모르는 필드를 지우지 않는다 (설계 §6.4)
    func push(_ documents: [SyncDocument], metadata: SyncMetadata) async throws

    /// `serverUpdatedAt`이 `cursor`보다 큰 내 문서를 오래된 순으로
    func pull(_ collection: SyncCollection, uid: String, after cursor: RemoteTimestamp?) async throws -> [SyncDocument]

    /// 공유 사본 하나와 그 단계를 한 배치로 올린다 (GH-201). 규칙이 막으면 `SharedPushError.rejected`,
    /// 연결 문제 등 다시 해 볼 만한 오류는 그대로 던진다
    func pushShared(_ documents: [SyncDocument], memberUids: [String], metadata: SyncMetadata) async throws

    /// 지금 서버의 공유 사본. 지워졌거나 내가 멤버가 아니면 nil
    func fetchSharedWish(id: String) async throws -> SyncDocument?

    /// 내 한마디를 올린다 (GH-223): 표시와 글을 한 배치로 만들고, 거뒀으면 표시에 삭제 표시를 하고 글은 지운다.
    /// 규칙이 막으면 `SharedPushError.rejected`
    func pushNote(_ document: SyncDocument, memberUids: [String], metadata: SyncMetadata) async throws

    /// 한마디의 글. 없거나 아직 볼 수 없으면(내 것이 서버에 없으면) nil
    func fetchNoteText(id: String) async throws -> String?
}

enum SharedPushError: Error {
    /// 멤버 정보가 오래됐거나 이제 멤버가 아니다
    case rejected
}

/// 앱에서 Firestore 를 여는 한 곳. 설정은 처음 쓰기 전에 한 번만 바꿀 수 있어 저장소들이 같은 인스턴스를 쓴다
enum SeepFirestore {
    static let shared: Firestore = {
        let firestore = Firestore.firestore()
        // 로컬 기준 데이터는 GRDB 다. Firestore 디스크 캐시까지 두면 같은 데이터를 두 번 저장한다 (설계 §3)
        let settings = firestore.settings
        settings.cacheSettings = MemoryCacheSettings()
        firestore.settings = settings
        return firestore
    }()
}

final class FirestoreRemoteWishStore: RemoteWishStore {
    private enum Field {
        static let ownerUid = "ownerUid"
        static let memberUids = "memberUids"
        static let serverUpdatedAt = "serverUpdatedAt"
        static let schemaVersion = "schemaVersion"
        /// TTL 정책 필드 (firestore.indexes.json `fieldOverrides`). 삭제 표시 문서에만 쓴다
        static let purgeAt = "purgeAt"
        static let serverOnly: Set<String> = [ownerUid, memberUids, serverUpdatedAt, schemaVersion, purgeAt]
    }

    /// Firestore 배치 한도(500)보다 조금 작게
    private static let batchLimit = 450
    private static let pageSize = 500

    private var firestore: Firestore { SeepFirestore.shared }

    func push(_ documents: [SyncDocument], metadata: SyncMetadata) async throws {
        for start in stride(from: 0, to: documents.count, by: Self.batchLimit) {
            let batch = firestore.batch()
            for document in documents[start..<min(start + Self.batchLimit, documents.count)] {
                var data = document.fields.mapValues(Self.firestoreValue)
                data[Field.ownerUid] = metadata.ownerUid
                data[Field.memberUids] = [metadata.ownerUid]
                data[Field.schemaVersion] = metadata.schemaVersion
                data[Field.serverUpdatedAt] = FieldValue.serverTimestamp()
                // 살아 있는 문서는 TTL 필드를 지운다. 늦게 올라온 옛 값이 삭제 표시를 잠시 덮어도 서버가 살아 있는 문서를 지우지 않게 한다
                data[Field.purgeAt] = document.isDeleted ? Timestamp(date: metadata.purgeAt) : FieldValue.delete()
                let reference = firestore.collection(document.collection.collectionName).document(document.id)
                batch.setData(data, forDocument: reference, merge: true)
            }
            try await batch.commit()
        }
    }

    func pull(_ collection: SyncCollection, uid: String, after cursor: RemoteTimestamp?) async throws -> [SyncDocument] {
        var query: Query = firestore.collection(collection.collectionName)
            .whereField(Field.memberUids, arrayContains: uid)
        if let cursor {
            query = query.whereField(Field.serverUpdatedAt, isGreaterThan: Timestamp(seconds: cursor.seconds, nanoseconds: cursor.nanoseconds))
        }
        query = query.order(by: Field.serverUpdatedAt).limit(to: Self.pageSize)

        var documents: [SyncDocument] = []
        var lastSnapshot: DocumentSnapshot?
        while true {
            // 한 배치로 쓴 문서는 serverUpdatedAt 이 같다. 페이지는 시각이 아니라 마지막 문서 다음부터 이어 받아야 빠지지 않는다
            let page = try await (lastSnapshot.map { query.start(afterDocument: $0) } ?? query).getDocuments()
            documents += page.documents.compactMap { Self.document(collection: collection, snapshot: $0) }
            guard page.documents.count == Self.pageSize, let last = page.documents.last else { break }
            lastSnapshot = last
        }
        return documents
    }

    // MARK: 공유 사본 (GH-201)

    /// 사본에서 앱이 바꿀 수 있는 필드. 멤버·카테고리는 규칙이 막는다 (설계 §4.2)
    private static let sharedContentFields = ["title", "emoji", "date", "deadlineKind", "finishedByUid", "finishedAt", "updatedAt"]

    func pushShared(_ documents: [SyncDocument], memberUids: [String], metadata: SyncMetadata) async throws {
        let batch = firestore.batch()
        for document in documents {
            let reference = firestore.collection(document.collection.collectionName).document(document.id)
            var data: [String: Any] = [
                Field.serverUpdatedAt: FieldValue.serverTimestamp(),
                Field.schemaVersion: metadata.schemaVersion
            ]
            if document.collection == .sharedWish {
                for field in Self.sharedContentFields {
                    data[field] = document.fields[field].map(Self.firestoreValue)
                }
                // 사본은 초대할 때 만든다. 서버에서 사라진 사본을 되살리지 않게 고치기만 한다
                batch.updateData(data, forDocument: reference)
            } else {
                data.merge(document.fields.mapValues(Self.firestoreValue)) { _, new in new }
                data[Field.memberUids] = memberUids
                data[Field.purgeAt] = document.isDeleted ? Timestamp(date: metadata.purgeAt) : FieldValue.delete()
                batch.setData(data, forDocument: reference, merge: true)
            }
        }
        do {
            try await batch.commit()
        } catch where Self.isRejection(error) {
            throw SharedPushError.rejected
        }
    }

    func fetchSharedWish(id: String) async throws -> SyncDocument? {
        do {
            let snapshot = try await firestore.collection(SyncCollection.sharedWish.collectionName).document(id).getDocument(source: .server)
            guard snapshot.exists else { return nil }
            return Self.document(collection: .sharedWish, snapshot: snapshot)
        } catch where Self.isRejection(error) {
            return nil
        }
    }

    // MARK: 둘의 한마디 (GH-223)

    private static let noteTexts = "sharedWishNoteTexts"

    func pushNote(_ document: SyncDocument, memberUids: [String], metadata: SyncMetadata) async throws {
        let marker = firestore.collection(document.collection.collectionName).document(document.id)
        let textReference = firestore.collection(Self.noteTexts).document(document.id)
        // 글은 표시 문서에 넣지 않는다. 표시는 잠겨 있을 때도 상대가 받는다
        var data = document.fields.filter { $0.key != "text" }.mapValues(Self.firestoreValue)
        data[Field.memberUids] = memberUids
        data[Field.schemaVersion] = metadata.schemaVersion
        data[Field.serverUpdatedAt] = FieldValue.serverTimestamp()
        data[Field.purgeAt] = document.isDeleted ? Timestamp(date: metadata.purgeAt) : FieldValue.delete()
        do {
            let batch = firestore.batch()
            batch.setData(data, forDocument: marker, merge: true)
            if document.isDeleted {
                batch.deleteDocument(textReference)
            } else if let text = document.fields["text"]?.stringValue {
                let existing = try await fetchNoteText(id: document.id)
                // 글은 고칠 수 없다(규칙). 거두고 다시 남긴 것을 한 번에 올릴 때는 옛 글을 먼저 지운다
                if existing != nil, existing != text { try await textReference.delete() }
                if existing != text {
                    batch.setData([
                        "sharedWishId": document.sharedWishId ?? "",
                        "authorUid": metadata.ownerUid,
                        "text": text
                    ], forDocument: textReference)
                }
            }
            try await batch.commit()
        } catch where Self.isRejection(error) {
            throw SharedPushError.rejected
        }
    }

    func fetchNoteText(id: String) async throws -> String? {
        do {
            return try await firestore.collection(Self.noteTexts).document(id).getDocument(source: .server).data()?["text"] as? String
        } catch where Self.isRejection(error) {
            return nil
        }
    }

    private static func isRejection(_ error: Error) -> Bool {
        let error = error as NSError
        guard error.domain == FirestoreErrorDomain else { return false }
        return [FirestoreErrorCode.permissionDenied, .notFound, .invalidArgument, .failedPrecondition]
            .contains { $0.rawValue == error.code }
    }

    private static func document(collection: SyncCollection, snapshot: DocumentSnapshot) -> SyncDocument? {
        guard let data = snapshot.data() else { return nil }
        // 쓰는 중이라 serverTimestamp 가 아직 없는 문서는 다음에 받는다
        guard let timestamp = data[Field.serverUpdatedAt] as? Timestamp else { return nil }
        var fields: [String: SyncValue] = [:]
        for (key, value) in data where !Field.serverOnly.contains(key) {
            fields[key] = syncValue(value)
        }
        if collection == .sharedWish {
            // 멤버는 배열·맵이라 로컬에는 JSON 문자열로 둔다
            fields[Field.memberUids] = .text(SharedWishRecord.json(data[Field.memberUids] as? [String] ?? []))
            fields["memberNames"] = .text(SharedWishRecord.json(data["memberNames"] as? [String: String] ?? [:]))
        }
        return SyncDocument(
            collection: collection,
            id: snapshot.documentID,
            fields: fields,
            serverUpdatedAt: RemoteTimestamp(seconds: timestamp.seconds, nanoseconds: timestamp.nanoseconds)
        )
    }

    private static func firestoreValue(_ value: SyncValue) -> Any {
        switch value {
        case .null: return NSNull()
        case .integer(let int): return int
        case .double(let double): return double
        case .text(let string): return string
        case .blob(let data): return data
        }
    }

    private static func syncValue(_ value: Any) -> SyncValue {
        switch value {
        case is NSNull:
            return .null
        case let string as String:
            return .text(string)
        case let data as Data:
            return .blob(data)
        case let number as NSNumber:
            // Firestore 는 정수·실수·불 모두 NSNumber 로 준다. 정수 컬럼은 SQLite 친화도가 맞춰 바꾼다
            return CFNumberIsFloatType(number) ? .double(number.doubleValue) : .integer(number.int64Value)
        default:
            return .null
        }
    }
}
