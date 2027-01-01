import Foundation

import FirebaseFirestore

/// 친구가 보는 페이지에 나가는 값 전부 (GH-196, 설계 §4.3). 메모·사진·장소·금액·편지·단계 이름은 여기에 자리가 없다.
/// 필드는 `firestore.rules`의 `cheerLinkFields()`와 같아야 한다
struct CheerLinkCopy: Equatable {
    let wishId: String
    let emoji: String
    let title: String
    let category: String
    let ddayDate: String?
    let softDeadline: String
    let startedDate: String?
    let finishedDate: String?
    let timeZone: String
    let stepsDone: Int
    let stepsTotal: Int

    /// - Parameter timeZone: 날짜는 이 시간대의 하루로 적는다. 친구가 다른 나라에 있어도 주인과 같은 D-day 를 본다
    init(wish: Wish, now: Date, timeZone: TimeZone = .current) {
        // 기기 달력이 일본력 등이어도 페이지는 그레고리력 날짜를 읽는다
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        func day(_ date: Date) -> String {
            let parts = calendar.dateComponents([.year, .month, .day], from: date)
            return String(format: "%04d-%02d-%02d", locale: Locale(identifier: "en_US_POSIX"), parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
        }
        wishId = wish.id
        emoji = TogetherText.emoji(wish.emoji)
        title = TogetherText.title(wish.title)
        category = wish.category.rawValue
        ddayDate = wish.endDate.map(day)
        softDeadline = wish.deadlineKind.rawValue
        startedDate = wish.startedAt.map(day)
        finishedDate = wish.isSuccess ? day(wish.finishDate ?? now) : nil
        self.timeZone = timeZone.identifier
        stepsDone = wish.steps.filter(\.isDone).count
        stepsTotal = wish.steps.count
    }
}

/// 서버에서 읽은 링크 하나
struct RemoteCheerLink: Equatable {
    var summary: CheerSummary
    /// 내 다른 기기나 운영자가 껐다
    var isRevoked: Bool
}

/// 응원 링크의 서버 쪽 (GH-196). 앱은 공개용 사본만 쓰고, 응원 수는 함수(`cheerPage`)만 올린다. 던지는 오류는 `TogetherError`다
protocol RemoteCheerStore {
    /// 사본을 새로 만들거나 지금 값으로 바꾼다. 꺼진 링크를 다시 켜지는 않는다
    func publish(_ copy: CheerLinkCopy, linkId: String, uid: String) async throws
    func revoke(linkId: String) async throws
    func fetch(linkId: String) async throws -> RemoteCheerLink
}

final class FirebaseRemoteCheerStore: RemoteCheerStore {
    private var links: CollectionReference { SeepFirestore.shared.collection("cheerLinks") }

    func publish(_ copy: CheerLinkCopy, linkId: String, uid: String) async throws {
        let reference = links.document(linkId)
        let data: [String: Any] = [
            "ownerUid": uid,
            "wishId": copy.wishId,
            "emoji": copy.emoji,
            "title": copy.title,
            "category": copy.category,
            "ddayDate": copy.ddayDate ?? NSNull(),
            "softDeadline": copy.softDeadline,
            "startedDate": copy.startedDate ?? NSNull(),
            "finishedDate": copy.finishedDate ?? NSNull(),
            "timeZone": copy.timeZone,
            "stepsDone": copy.stepsDone,
            "stepsTotal": copy.stepsTotal,
            "updatedAt": FieldValue.serverTimestamp()
        ]
        try await FirebaseRemoteTogetherStore.write { try await reference.setData(data, merge: true) }
    }

    func revoke(linkId: String) async throws {
        let reference = links.document(linkId)
        try await FirebaseRemoteTogetherStore.write {
            try await reference.updateData(["revokedAt": FieldValue.serverTimestamp(), "updatedAt": FieldValue.serverTimestamp()])
        }
    }

    func fetch(linkId: String) async throws -> RemoteCheerLink {
        let reference = links.document(linkId)
        let snapshot = try await FirebaseRemoteTogetherStore.mapped { try await reference.getDocument(source: .server) }
        guard let data = snapshot.data() else { throw TogetherError.notFound }
        let counts = (data["cheers"] as? [String: Any] ?? [:]).compactMapValues { ($0 as? NSNumber)?.intValue }
        return RemoteCheerLink(
            summary: CheerSummary(counts: counts, lastCheerAt: (data["lastCheerAt"] as? Timestamp)?.dateValue()),
            isRevoked: data["revokedAt"] is Timestamp
        )
    }
}
