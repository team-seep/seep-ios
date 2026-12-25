import Foundation

import FirebaseFirestore
import FirebaseFunctions

/// 같이 이루기가 안 된 이유 (GH-201). `Strings.Together.Error`로 화면에 보인다
enum TogetherError: String, Error {
    case offline
    case notSignedIn = "not-signed-in"
    /// 초대가 없거나 취소됐다. 차단된 경우도 서버가 이 값으로 돌려준다(상대가 나를 막았다는 것을 알리지 않는다)
    case notFound = "not-found"
    case expired
    case used
    case full
    case ownInvite = "own-invite"
    case invalidName = "invalid-name"
    case forbiddenWord = "forbidden-word"
    case failed
}

/// 링크로 받은 초대. 초대 문서에 있는 값만 보인다(설계 §4.2)
struct TogetherInvite: Equatable {
    let token: String
    let sharedWishId: String
    let inviterUid: String
    let inviterName: String
    let title: String
    let emoji: String
    let category: Category
    let endDate: Date?
    let deadlineKind: DeadlineKind
    let stepCount: Int
    let expiresAt: Date
    var isUsed = false
}

/// 같이 이루기의 서버 쪽 (GH-201, 설계 §4.2). 초대 문서는 앱이 쓰고, 멤버 변경(수락·나가기)은 함수가 한다
protocol RemoteTogetherStore {
    /// 사본·단계·초대를 한 배치로 만든다
    func create(_ copy: SharedCopy, invite: TogetherInvite, uid: String, schemaVersion: String) async throws
    /// 이미 있는 사본에 새 초대만 만든다(다시 보내기·다시 초대)
    func createInvite(_ invite: TogetherInvite) async throws
    /// 로그인하지 않아도 읽을 수 있다. 없으면 `notFound`
    func fetchInvite(token: String) async throws -> TogetherInvite
    func join(token: String, name: String) async throws -> SharedCopy
    /// 이미 멤버가 아니거나 사본이 없으면 성공으로 본다
    /// `onlyIfAlone`(초대 취소)이면 그사이 상대가 들어왔을 때 나가지 않고 `full`을 던진다. 서버가 한 트랜잭션에서 본다
    func leave(sharedWishId: String, onlyIfAlone: Bool) async throws
    /// "이 사람의 초대 다시 받지 않기"
    func block(partnerUid: String, uid: String) async throws
}

extension RemoteTogetherStore {
    func leave(sharedWishId: String) async throws {
        try await leave(sharedWishId: sharedWishId, onlyIfAlone: false)
    }
}

final class FirebaseRemoteTogetherStore: RemoteTogetherStore {
    private static let invites = "togetherInvites"
    private static let blocks = "togetherBlocks"

    private var firestore: Firestore { SeepFirestore.shared }
    private var functions: Functions { Functions.functions(region: "us-central1") }

    func create(_ copy: SharedCopy, invite: TogetherInvite, uid: String, schemaVersion: String) async throws {
        let batch = firestore.batch()
        let wish = copy.wish
        batch.setData([
            "ownerUid": uid,
            "memberUids": wish.members,
            "memberNames": wish.names,
            "title": wish.title,
            "emoji": wish.emoji,
            "category": wish.category,
            "date": Self.value(wish.date),
            "deadlineKind": wish.deadlineKind,
            "finishedByUid": NSNull(),
            "finishedAt": NSNull(),
            "leftAt": NSNull(),
            "updatedAt": wish.updatedAt.timeIntervalSinceReferenceDate,
            "deletedAt": NSNull(),
            "serverUpdatedAt": FieldValue.serverTimestamp(),
            "schemaVersion": schemaVersion
        ], forDocument: firestore.collection(SyncCollection.sharedWish.collectionName).document(wish.id))
        for step in copy.steps {
            batch.setData([
                "sharedWishId": wish.id,
                "memberUids": wish.members,
                "title": step.title,
                "isDone": step.isDone ? 1 : 0,
                "doneAt": Self.value(step.doneAt),
                "checkedByUid": step.checkedByUid ?? NSNull(),
                "order": step.order,
                "updatedAt": step.updatedAt.timeIntervalSinceReferenceDate,
                "deletedAt": NSNull(),
                "serverUpdatedAt": FieldValue.serverTimestamp(),
                "schemaVersion": schemaVersion
            ], forDocument: firestore.collection(SyncCollection.sharedWishStep.collectionName).document(step.id))
        }
        batch.setData(Self.data(of: invite), forDocument: firestore.collection(Self.invites).document(invite.token))
        // 못 만들었다고 알린 뒤 연결이 돌아와 만들어지면 아무 싶과도 이어지지 않은 사본이 서버에 남는다. 치운다
        try await Self.write(onLateSuccess: { try? await self.leave(sharedWishId: wish.id) }, { try await batch.commit() })
    }

    func createInvite(_ invite: TogetherInvite) async throws {
        let reference = firestore.collection(Self.invites).document(invite.token)
        try await Self.write { try await reference.setData(Self.data(of: invite)) }
    }

    func fetchInvite(token: String) async throws -> TogetherInvite {
        let reference = firestore.collection(Self.invites).document(token)
        let snapshot = try await Self.mapped { try await reference.getDocument(source: .server) }
        guard let data = snapshot.data(),
              let sharedWishId = data["sharedWishId"] as? String,
              let inviterUid = data["inviterUid"] as? String,
              let expiresAt = data["expiresAt"] as? Timestamp else { throw TogetherError.notFound }
        return TogetherInvite(
            token: token,
            sharedWishId: sharedWishId,
            inviterUid: inviterUid,
            inviterName: data["inviterName"] as? String ?? "",
            title: data["title"] as? String ?? "",
            emoji: data["emoji"] as? String ?? "",
            category: (data["category"] as? String).flatMap(Category.init(rawValue:)) ?? .wantToDo,
            endDate: Self.date(data["date"]),
            deadlineKind: DeadlineKind(stored: data["deadlineKind"] as? String ?? ""),
            stepCount: (data["stepCount"] as? NSNumber)?.intValue ?? 0,
            expiresAt: expiresAt.dateValue(),
            isUsed: data["usedAt"] is Timestamp
        )
    }

    func join(token: String, name: String) async throws -> SharedCopy {
        let result = try await Self.mapped {
            try await self.functions.httpsCallable("joinTogether").call(["token": token, "name": name])
        }
        guard let data = result.data as? [String: Any], let copy = Self.copy(from: data) else { throw TogetherError.failed }
        return copy
    }

    func leave(sharedWishId: String, onlyIfAlone: Bool) async throws {
        _ = try await Self.mapped {
            try await self.functions.httpsCallable("leaveTogether").call(["sharedWishId": sharedWishId, "onlyIfAlone": onlyIfAlone])
        }
    }

    func block(partnerUid: String, uid: String) async throws {
        let reference = firestore.collection(Self.blocks).document("\(uid)_\(partnerUid)")
        try await Self.mapped {
            try await reference.setData([
                "blockerUid": uid,
                "blockedUid": partnerUid,
                "createdAt": FieldValue.serverTimestamp()
            ])
        }
    }

    // MARK: - 변환

    private static func data(of invite: TogetherInvite) -> [String: Any] {
        [
            "sharedWishId": invite.sharedWishId,
            "inviterUid": invite.inviterUid,
            "inviterName": invite.inviterName,
            "title": invite.title,
            "emoji": invite.emoji,
            "category": invite.category.rawValue,
            "date": value(invite.endDate),
            "deadlineKind": invite.deadlineKind.rawValue,
            "stepCount": invite.stepCount,
            "expiresAt": Timestamp(date: invite.expiresAt),
            "usedAt": NSNull()
        ]
    }

    /// `joinTogether`의 응답 → 로컬 줄
    static func copy(from data: [String: Any]) -> SharedCopy? {
        guard let wish = data["sharedWish"] as? [String: Any], let id = wish["id"] as? String,
              let updatedAt = date(wish["updatedAt"]) else { return nil }
        let record = SharedWishRecord(
            id: id,
            memberUids: SharedWishRecord.json(wish["memberUids"] as? [String] ?? []),
            memberNames: SharedWishRecord.json(wish["memberNames"] as? [String: String] ?? [:]),
            title: wish["title"] as? String ?? "",
            emoji: wish["emoji"] as? String ?? "",
            category: wish["category"] as? String ?? "",
            date: date(wish["date"]),
            deadlineKind: wish["deadlineKind"] as? String ?? "",
            finishedByUid: wish["finishedByUid"] as? String,
            finishedAt: date(wish["finishedAt"]),
            leftAt: date(wish["leftAt"]),
            leftName: "",
            updatedAt: updatedAt,
            deletedAt: nil
        )
        let steps = (data["steps"] as? [[String: Any]] ?? []).compactMap { step -> SharedWishStepRecord? in
            guard let stepId = step["id"] as? String, let updatedAt = date(step["updatedAt"]) else { return nil }
            return SharedWishStepRecord(
                id: stepId,
                sharedWishId: id,
                title: step["title"] as? String ?? "",
                isDone: (step["isDone"] as? NSNumber)?.boolValue ?? false,
                doneAt: date(step["doneAt"]),
                checkedByUid: step["checkedByUid"] as? String,
                order: (step["order"] as? NSNumber)?.intValue ?? 0,
                updatedAt: updatedAt,
                deletedAt: date(step["deletedAt"])
            )
        }
        return SharedCopy(wish: record, steps: steps)
    }

    /// 날짜는 다른 동기화 문서처럼 2001-01-01 부터의 초로 주고받는다
    private static func value(_ date: Date?) -> Any {
        date.map(\.timeIntervalSinceReferenceDate) ?? NSNull()
    }

    private static func date(_ value: Any?) -> Date? {
        (value as? NSNumber).map { Date(timeIntervalSinceReferenceDate: $0.doubleValue) }
    }

    // MARK: - 오류

    private static let writeTimeout: TimeInterval = 15

    /// Firestore 쓰기는 연결이 끊겨도 실패하지 않고 기다린다. 시트가 멈추지 않게 정한 시간까지만 기다린다
    private static func write(
        onLateSuccess: @escaping () async -> Void = {}, _ operation: @escaping () async throws -> Void
    ) async throws {
        try await mapped {
            guard try await Deadline.wait(seconds: writeTimeout, onLateSuccess: onLateSuccess, operation) != nil else { throw TogetherError.offline }
        }
    }

    @discardableResult
    private static func mapped<T>(_ operation: () async throws -> T) async throws -> T {
        do {
            return try await operation()
        } catch {
            throw togetherError(error)
        }
    }

    static func togetherError(_ error: Error) -> TogetherError {
        if let error = error as? TogetherError { return error }
        let error = error as NSError
        switch error.domain {
        case NSURLErrorDomain:
            return .offline
        case FunctionsErrorDomain:
            if let details = error.userInfo[FunctionsErrorDetailsKey] as? [String: Any],
               let reason = (details["reason"] as? String).flatMap(TogetherError.init(rawValue:)) {
                return reason
            }
            switch FunctionsErrorCode(rawValue: error.code) {
            case .unavailable, .deadlineExceeded: return .offline
            case .unauthenticated: return .notSignedIn
            default: return .failed
            }
        case FirestoreErrorDomain:
            return error.code == FirestoreErrorCode.unavailable.rawValue ? .offline : .failed
        default:
            return .failed
        }
    }
}
