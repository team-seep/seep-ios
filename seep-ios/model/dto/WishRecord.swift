import Foundation

import GRDB

/// `wish` 테이블 한 줄 (GH-79 R-2). 위시가 최상위 레코드이고 단계·저금·알림은 `wishId`로 이 줄을 가리킨다 (R-8).
/// 동기화를 붙일 수 있게 PK 는 UUID 문자열, 모든 쓰기는 `updatedAt`을 갱신하고 삭제는 `deletedAt`만 남긴다 (R-3~R-5).
/// 저장 프로퍼티를 바꾸면 `AppDatabase.migrator`에 새 마이그레이션을 추가한다 (RULES R4).
struct WishRecord: Codable, Equatable, FetchableRecord, PersistableRecord, TableRecord {
    static let databaseTableName = "wish"

    var id: String
    var category: String
    var emoji: String
    var title: String
    /// 마감 기한
    var date: Date?
    var finishDate: Date?
    /// 목표 금액. 통화의 최소 단위 정수. 0 이면 저금통 없음 (GH-16)
    var targetAmount: Int
    /// 목표 금액·저금 기록의 통화(ISO 4217). 예전 위시는 KRW (GH-103, 마이그레이션 v6)
    var currency: String
    var memo: String
    var hashtag: String
    var isSuccess: Bool
    /// 완료 소감 한 줄. 비어 있으면 소감 없음 (GH-25)
    var finishNote: String
    /// 기대 비교 `FinishFeeling` rawValue. 비어 있으면 기록 없음 (GH-139, 마이그레이션 v13)
    var finishFeeling: String
    /// 홈 맨 위에 고정한 시각. nil 이면 고정 아님 (GH-33)
    var pinnedAt: Date?
    /// 갖고 싶어요의 상품 링크. 비어 있으면 링크 없음 (GH-29)
    var link: String
    /// 마지막으로 점검한 시각. nil 이면 createdAt 기준으로 잠든 위시를 판정한다 (GH-30)
    var lastCheckedAt: Date?
    /// 붙인 장소 이름. 비어 있으면 장소 없음 (GH-31)
    var placeName: String
    var placeAddress: String
    var latitude: Double
    var longitude: Double
    /// 도장첩에서 묶는 지역 이름(시·도 짧은 이름 또는 나라 이름). 비어 있으면 아직 모름 (GH-170 R-2, 마이그레이션 v21)
    var placeRegion: String
    /// 붙인 사진 파일 이름(`Application Support/WishPhotos/` 안). 비어 있으면 사진 없음 (GH-36)
    var photoFileName: String
    /// "미래의 나에게" 편지. 비어 있으면 편지 없음 (GH-61, 마이그레이션 v2)
    var futureLetter: String
    var futureLetterSealedAt: Date?
    /// "내가 정한 순서" 값. 카테고리 안에서 작을수록 위. UNIQUE 를 두지 않고 같으면 createdAt 으로 가른다 (GH-73, 마이그레이션 v3)
    var manualOrder: Double
    /// 이어서 적은 앞 위시 id. nil 이면 처음 싶. 동기화 대비로 FK·UNIQUE 를 두지 않는다 (GH-84, 마이그레이션 v4)
    var previousWishId: String?
    /// "시작했어요"를 누른(또는 단계 체크·저금으로 자동 시작한) 시각. nil 이면 시작 전. 이뤄도 남긴다 (GH-143, 마이그레이션 v12)
    var startedAt: Date?
    /// 기한 종류. "" · "date" = 날짜, "month" · "year" · "next_year" = 기간이고 `date`가 그 기간의 마지막 날 (GH-118, 마이그레이션 v14)
    var deadlineKind: String
    /// 적금 계획 주기. "" 없음 / "weekly" / "monthly" (GH-121, 마이그레이션 v15)
    var savingPlanCycle: String
    /// 매주면 요일(`Calendar` weekday 1=일요일 … 7=토요일), 매달이면 날짜(1~31). 계획이 없으면 0
    var savingPlanDay: Int
    /// 한 번 넣는 금액(통화의 최소 단위). 0 이면 계획 없음
    var savingPlanAmount: Int
    /// "근처에 가면 알려줘요"를 켰는지. 완료·삭제·장소 지우기·카테고리 변경이면 끈다 (GH-126, 마이그레이션 v16)
    var nearbyAlertOn: Bool
    /// 이룬 날 사진 파일 이름(`Application Support/WishPhotos/` 안, 위시 사진과 같은 꼴). 비어 있으면 없음 (GH-153, 마이그레이션 v18)
    var finishPhotoFileName: String
    /// 새해 챌린지 소속 기록의 챌린지 id. 비어 있으면 기록 없음 — 기간 안에 만들었는지로만 센다 (GH-178 R-11, 마이그레이션 v19)
    var challengeId: String
    /// `WishChallengeMembership.State` rawValue("added"·"removed"). 비어 있으면 기록 없음
    var challengeState: String
    /// 넣거나 뺀 시각
    var challengeChangedAt: Date?
    /// 지우지 않고 보내준 시각. nil 이면 보내지 않음. 완료(`isSuccess`)와 겹치면 완료가 이긴다 (GH-132 R-1, 마이그레이션 v20)
    var letGoAt: Date?
    /// 보낸 이유 칩 `LetGoReason` rawValue. 비어 있으면 칩 없음 — 문구는 화면이 앱 언어로 바꾼다 (R-5)
    var letGoReason: String
    /// 보낼 때 남긴 한 줄(최대 50자). 비어 있으면 없음
    var letGoNote: String
    /// 대표 다음 사진 파일 이름들, 순서대로 줄바꿈으로 이은 값. 비어 있으면 한 장 이하 (GH-206, 마이그레이션 v23)
    var morePhotoFileNames: String
    /// 같이 이루는 공유 사본(`sharedWish`) id. nil 이면 혼자 싶. 로그아웃해도 남겨 다시 로그인하면 이어진다 (GH-201, 마이그레이션 v24)
    var sharedWishId: String?
    /// 응원 링크 (`CheerLinkMark`): 켜 둔 링크 `{id}`·`{순번}:{id}`, 끈 링크는 앞에 `off:`, 링크를 모르면 nil (GH-196, 마이그레이션 v26)
    var cheerLinkId: String?
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?

    enum Columns {
        static let id = Column(CodingKeys.id)
        static let category = Column(CodingKeys.category)
        static let isSuccess = Column(CodingKeys.isSuccess)
        static let finishDate = Column(CodingKeys.finishDate)
        static let manualOrder = Column(CodingKeys.manualOrder)
        static let previousWishId = Column(CodingKeys.previousWishId)
        static let nearbyAlertOn = Column(CodingKeys.nearbyAlertOn)
        static let letGoAt = Column(CodingKeys.letGoAt)
        static let sharedWishId = Column(CodingKeys.sharedWishId)
        static let cheerLinkId = Column(CodingKeys.cheerLinkId)
        static let deletedAt = Column(CodingKeys.deletedAt)
    }
}

/// `wishStep` 테이블 한 줄. 위시의 단계(체크리스트 한 줄)
struct WishStepRecord: Codable, Equatable, FetchableRecord, PersistableRecord, TableRecord {
    static let databaseTableName = "wishStep"

    var id: String
    var wishId: String
    var title: String
    var isDone: Bool
    /// 체크한 시각. 체크를 풀면 nil. v11 전에 체크한 단계는 nil 로 남는다 — 지난 날짜는 추정하지 않는다 (GH-146 R-2, R-7)
    var doneAt: Date?
    var order: Int
    var updatedAt: Date
    var deletedAt: Date?

    enum Columns {
        static let wishId = Column(CodingKeys.wishId)
        static let doneAt = Column(CodingKeys.doneAt)
        static let deletedAt = Column(CodingKeys.deletedAt)
    }

    /// 체크 여부를 바꾸고 체크한 시각을 같이 맞춘다. 이미 체크된 단계를 다시 체크해도 처음 시각을 지킨다 (GH-146 R-2)
    mutating func setDone(_ isDone: Bool, at now: Date) {
        if isDone {
            if !self.isDone { doneAt = now }
        } else {
            doneAt = nil
        }
        self.isDone = isDone
    }
}

/// `wishSaving` 테이블 한 줄. "갖고 싶어요" 위시에 모은 돈 기록 한 건 (GH-16)
struct WishSavingRecord: Codable, Equatable, FetchableRecord, PersistableRecord, TableRecord {
    static let databaseTableName = "wishSaving"

    var id: String
    var wishId: String
    var amount: Int
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?

    enum Columns {
        static let wishId = Column(CodingKeys.wishId)
        static let deletedAt = Column(CodingKeys.deletedAt)
    }
}

/// `wishJournal` 테이블 한 줄. 이루는 동안 남긴 일지 (GH-95, 마이그레이션 v5).
/// 동기화 대비로 `wishId`에 FK 를 두지 않는다 — 다른 기기의 일지가 위시보다 먼저 와도 들어갈 수 있게 (R-1)
struct WishJournalRecord: Codable, Equatable, FetchableRecord, PersistableRecord, TableRecord {
    static let databaseTableName = "wishJournal"

    var id: String
    var wishId: String
    var text: String
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?

    enum Columns {
        static let id = Column(CodingKeys.id)
        static let wishId = Column(CodingKeys.wishId)
        static let deletedAt = Column(CodingKeys.deletedAt)
    }
}

/// `wishTag` 테이블 한 줄. 위시에 붙인 태그 하나 (GH-136, 마이그레이션 v9).
/// 일지처럼 동기화 대비로 `wishId`에 FK 를 두지 않고, 같은 이름도 UNIQUE 로 막지 않는다 — 중복은 쓰기에서 막는다 (R4)
struct WishTagRecord: Codable, Equatable, FetchableRecord, PersistableRecord, TableRecord {
    static let databaseTableName = "wishTag"

    var id: String
    var wishId: String
    /// 기본 태그는 `HashtagType` rawValue, 직접 입력은 글자 그대로
    var name: String
    /// 위시 안에서 보여 주는 순서. 첫 태그가 대표 태그다
    var order: Int
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?

    enum Columns {
        static let wishId = Column(CodingKeys.wishId)
        static let name = Column(CodingKeys.name)
        static let updatedAt = Column(CodingKeys.updatedAt)
        static let deletedAt = Column(CodingKeys.deletedAt)
    }
}

/// `wishCompanion` 테이블 한 줄. 위시에 붙인 함께할 사람 한 명 (GH-122, 마이그레이션 v17).
/// 태그처럼 동기화 대비로 `wishId`에 FK 를 두지 않고 UNIQUE 도 두지 않는다 — 같은 위시에 같은 사람은 쓰기에서 막는다 (R4).
/// `personId`는 같은 사람이면 위시가 달라도 같다(R-11). `linkedUid`는 나중에 친구 계정과 이을 자리로, 지금은 늘 nil 이다(R-12)
struct WishCompanionRecord: Codable, Equatable, FetchableRecord, PersistableRecord, TableRecord {
    static let databaseTableName = "wishCompanion"

    var id: String
    var wishId: String
    var personId: String
    /// 적은 이름 그대로(앞뒤 공백만 지움)
    var name: String
    /// 연결한 친구 계정 uid. 이번 구현은 쓰지도 읽지도 않는다 (R-12)
    var linkedUid: String?
    /// 위시 안에서 보여 주는 순서 (TC-1)
    var order: Int
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?

    enum Columns {
        static let wishId = Column(CodingKeys.wishId)
        static let personId = Column(CodingKeys.personId)
        static let deletedAt = Column(CodingKeys.deletedAt)
    }
}

/// `wishBudgetItem` 테이블 한 줄. 위시의 예산 항목 하나 (GH-181, 마이그레이션 v22).
/// 함께할 사람처럼 동기화 대비로 `wishId`에 FK 를 두지 않고 UNIQUE 도 두지 않는다 (R4). 금액은 위시 통화의 최소 단위 정수
struct WishBudgetItemRecord: Codable, Equatable, FetchableRecord, PersistableRecord, TableRecord {
    static let databaseTableName = "wishBudgetItem"

    var id: String
    var wishId: String
    var title: String
    var amount: Int
    /// 위시 안에서 보여 주는 순서 (R-3)
    var order: Int
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?

    enum Columns {
        static let wishId = Column(CodingKeys.wishId)
        static let deletedAt = Column(CodingKeys.deletedAt)
    }
}

/// `wishNotification` 테이블 한 줄. id 는 예약한 로컬 알림의 identifier 와 같다 (GH-48)
struct WishNotificationRecord: Codable, Equatable, FetchableRecord, PersistableRecord, TableRecord {
    static let databaseTableName = "wishNotification"

    var id: String
    var wishId: String
    var type: String
    var time: Date
    /// 위시 안에서 보여 주는 순서. Realm List 순서를 그대로 옮긴다
    var order: Int
    var updatedAt: Date
    var deletedAt: Date?

    enum Columns {
        static let wishId = Column(CodingKeys.wishId)
        static let deletedAt = Column(CodingKeys.deletedAt)
    }
}

extension WishRecord {
    /// 보낸 기록(시각·이유·한 줄)을 비운다. 다시 꺼내기·완료 취소가 쓴다 (GH-132)
    mutating func clearLetGo() {
        letGoAt = nil
        letGoReason = ""
        letGoNote = ""
    }

    init(wish: Wish, updatedAt: Date) {
        self.id = wish.id
        self.category = wish.category.rawValue
        self.emoji = wish.emoji
        self.title = wish.title
        self.date = wish.endDate
        self.finishDate = wish.finishDate
        self.targetAmount = wish.targetAmount
        self.currency = wish.currency
        self.memo = wish.memo
        self.hashtag = wish.hashtag
        self.isSuccess = wish.isSuccess
        self.finishNote = wish.finishNote
        self.finishFeeling = wish.finishFeeling?.rawValue ?? ""
        self.pinnedAt = wish.pinnedAt
        self.link = wish.link
        self.lastCheckedAt = wish.lastCheckedAt
        self.placeName = wish.place?.name ?? ""
        self.placeAddress = wish.place?.address ?? ""
        self.latitude = wish.place?.latitude ?? 0
        self.longitude = wish.place?.longitude ?? 0
        self.placeRegion = wish.place?.region ?? ""
        self.photoFileName = wish.photoFileName
        self.futureLetter = wish.futureLetter
        self.futureLetterSealedAt = wish.futureLetterSealedAt
        self.manualOrder = wish.manualOrder
        self.previousWishId = wish.previousWishId
        self.startedAt = wish.startedAt
        self.deadlineKind = wish.deadlineKind.rawValue
        self.savingPlanCycle = wish.savingPlan?.cycle.rawValue ?? ""
        self.savingPlanDay = wish.savingPlan?.day ?? 0
        self.savingPlanAmount = wish.savingPlan?.amount ?? 0
        self.nearbyAlertOn = wish.nearbyAlertOn
        self.finishPhotoFileName = wish.finishPhotoFileName
        self.challengeId = wish.challengeMembership?.challengeId ?? ""
        self.challengeState = wish.challengeMembership?.state.rawValue ?? ""
        self.challengeChangedAt = wish.challengeMembership?.changedAt
        self.letGoAt = wish.letGo?.at
        self.letGoReason = wish.letGo?.reason?.rawValue ?? ""
        self.letGoNote = wish.letGo?.note ?? ""
        self.morePhotoFileNames = WishPhotoNames.stored(wish.morePhotoFileNames)
        // 새로 담는 싶은 늘 혼자 싶이다. 같이 이루기는 `TogetherRepository`가 잇는다 (GH-201)
        self.sharedWishId = nil
        // 응원 링크도 서버가 받아들인 뒤 `CheerLinkRepository`가 잇는다 (GH-196)
        self.cheerLinkId = nil
        self.createdAt = wish.createdAt
        self.updatedAt = updatedAt
        self.deletedAt = nil
    }
}

extension WishStepRecord {
    /// - Parameter doneAt: 체크한 시각. 새 단계·이전 데이터는 nil (GH-146 R-7)
    init(step: WishStep, wishId: String, updatedAt: Date, doneAt: Date? = nil) {
        self.id = step.id
        self.wishId = wishId
        self.title = step.title
        self.isDone = step.isDone
        self.doneAt = step.isDone ? doneAt : nil
        self.order = step.order
        self.updatedAt = updatedAt
        self.deletedAt = nil
    }
}

extension WishSavingRecord {
    init(saving: WishSaving, wishId: String, updatedAt: Date) {
        self.id = saving.id
        self.wishId = wishId
        self.amount = saving.amount
        self.createdAt = saving.createdAt
        self.updatedAt = updatedAt
        self.deletedAt = nil
    }
}

extension WishJournalRecord {
    init(journal: WishJournal, wishId: String, updatedAt: Date) {
        self.id = journal.id
        self.wishId = wishId
        self.text = journal.text
        self.createdAt = journal.createdAt
        self.updatedAt = updatedAt
        self.deletedAt = nil
    }
}

extension WishTagRecord {
    init(name: String, wishId: String, order: Int, now: Date) {
        self.id = UUID().uuidString
        self.wishId = wishId
        self.name = name
        self.order = order
        self.createdAt = now
        self.updatedAt = now
        self.deletedAt = nil
    }
}

extension WishCompanionRecord {
    init(companion: WishCompanion, wishId: String, order: Int, now: Date) {
        self.id = UUID().uuidString
        self.wishId = wishId
        self.personId = companion.personId
        self.name = companion.name
        self.linkedUid = nil
        self.order = order
        self.createdAt = now
        self.updatedAt = now
        self.deletedAt = nil
    }
}

extension WishBudgetItemRecord {
    init(item: WishBudgetItem, wishId: String, order: Int, now: Date) {
        self.id = item.id
        self.wishId = wishId
        self.title = item.title
        self.amount = item.amount
        self.order = order
        self.createdAt = now
        self.updatedAt = now
        self.deletedAt = nil
    }
}

extension WishNotificationRecord {
    init(notification: SeepNotification, wishId: String, order: Int, updatedAt: Date) {
        self.id = notification.id
        self.wishId = wishId
        self.type = notification.type.rawValue
        self.time = notification.time
        self.order = order
        self.updatedAt = updatedAt
        self.deletedAt = nil
    }
}

// Date 를 기준 시각부터의 초(Double)로 저장한다. 문자열(기본값)은 밀리초에서 잘려 저장 전후 값이 달라진다
extension WishRecord {
    static func databaseDateEncodingStrategy(for column: String) -> DatabaseDateEncodingStrategy { .timeIntervalSinceReferenceDate }
    static func databaseDateDecodingStrategy(for column: String) -> DatabaseDateDecodingStrategy { .timeIntervalSinceReferenceDate }
}

extension WishStepRecord {
    static func databaseDateEncodingStrategy(for column: String) -> DatabaseDateEncodingStrategy { .timeIntervalSinceReferenceDate }
    static func databaseDateDecodingStrategy(for column: String) -> DatabaseDateDecodingStrategy { .timeIntervalSinceReferenceDate }
}

extension WishSavingRecord {
    static func databaseDateEncodingStrategy(for column: String) -> DatabaseDateEncodingStrategy { .timeIntervalSinceReferenceDate }
    static func databaseDateDecodingStrategy(for column: String) -> DatabaseDateDecodingStrategy { .timeIntervalSinceReferenceDate }
}

extension WishJournalRecord {
    static func databaseDateEncodingStrategy(for column: String) -> DatabaseDateEncodingStrategy { .timeIntervalSinceReferenceDate }
    static func databaseDateDecodingStrategy(for column: String) -> DatabaseDateDecodingStrategy { .timeIntervalSinceReferenceDate }
}

extension WishTagRecord {
    static func databaseDateEncodingStrategy(for column: String) -> DatabaseDateEncodingStrategy { .timeIntervalSinceReferenceDate }
    static func databaseDateDecodingStrategy(for column: String) -> DatabaseDateDecodingStrategy { .timeIntervalSinceReferenceDate }
}

extension WishCompanionRecord {
    static func databaseDateEncodingStrategy(for column: String) -> DatabaseDateEncodingStrategy { .timeIntervalSinceReferenceDate }
    static func databaseDateDecodingStrategy(for column: String) -> DatabaseDateDecodingStrategy { .timeIntervalSinceReferenceDate }
}

extension WishBudgetItemRecord {
    static func databaseDateEncodingStrategy(for column: String) -> DatabaseDateEncodingStrategy { .timeIntervalSinceReferenceDate }
    static func databaseDateDecodingStrategy(for column: String) -> DatabaseDateDecodingStrategy { .timeIntervalSinceReferenceDate }
}

extension WishNotificationRecord {
    static func databaseDateEncodingStrategy(for column: String) -> DatabaseDateEncodingStrategy { .timeIntervalSinceReferenceDate }
    static func databaseDateDecodingStrategy(for column: String) -> DatabaseDateDecodingStrategy { .timeIntervalSinceReferenceDate }
}

extension Wish {
    /// 위시 안 사람, 순서대로 한 번씩. 두 기기가 오프라인에서 같은 사람을 같은 위시에 따로 붙이면 줄이 둘이 될 수 있어(UNIQUE 없음, R4)
    /// 같은 id·같은 이름은 앞 줄만 남긴다 (GH-122 R-11)
    static func uniqueCompanions(_ records: [WishCompanionRecord]) -> [WishCompanion] {
        var result: [WishCompanion] = []
        for record in records.sorted(by: { ($0.order, $0.createdAt, $0.id) < ($1.order, $1.createdAt, $1.id) }) {
            let key = WishCompanion.matchKey(record.name)
            guard !result.contains(where: { $0.personId == record.personId || WishCompanion.matchKey($0.name) == key }) else { continue }
            result.append(WishCompanion(personId: record.personId, name: record.name))
        }
        return result
    }

    /// 레코드에서 위시를 만든다. 하위 레코드는 이 위시의 살아 있는 줄(deletedAt == nil)만 넘긴다
    init(
        record: WishRecord,
        steps: [WishStepRecord],
        savings: [WishSavingRecord],
        notifications: [WishNotificationRecord],
        journals: [WishJournalRecord] = [],
        tags: [WishTagRecord] = [],
        companions: [WishCompanionRecord] = [],
        budgetItems: [WishBudgetItemRecord] = []
    ) {
        // 기기 달력(Calendar.current)으로 맞춘다. 화면(SoftDeadline 등)도 실제 앱에서는 같은 달력을 쓴다
        let deadline = Self.deadline(stored: record.deadlineKind, endDate: record.date)
        // v23 전 앱이 대표만 지우면 목록만 남는다. 목록의 첫 사진을 대표로 본다 (GH-206)
        let photoNames = ([record.photoFileName] + WishPhotoNames.names(stored: record.morePhotoFileNames)).filter { !$0.isEmpty }
        self.init(
            id: record.id,
            emoji: record.emoji,
            category: Category(rawValue: record.category) ?? .wantToDo,
            title: record.title,
            endDate: deadline.endDate,
            deadlineKind: deadline.kind,
            finishDate: record.finishDate,
            notifications: notifications
                .sorted { $0.order < $1.order }
                .map { SeepNotification(id: $0.id, type: .init(rawValue: $0.type) ?? .targetDay, time: $0.time) },
            steps: steps
                .map { WishStep(id: $0.id, title: $0.title, isDone: $0.isDone, order: $0.order) }
                .sorted { $0.order < $1.order },
            targetAmount: record.targetAmount,
            currency: record.currency,
            savings: WishSaving.latestFirst(savings.map { WishSaving(id: $0.id, amount: $0.amount, createdAt: $0.createdAt) }),
            journals: WishJournal.latestFirst(journals.map { WishJournal(id: $0.id, text: $0.text, createdAt: $0.createdAt) }),
            memo: record.memo,
            // 태그는 v9 부터 wishTag 가 원본이다. wish.hashtag 컬럼은 대표 태그를 같이 적어 두기만 한다
            tags: tags.sorted { $0.order < $1.order }.map(\.name),
            companions: Self.uniqueCompanions(companions),
            budgetItems: budgetItems
                .sorted { ($0.order, $0.createdAt, $0.id) < ($1.order, $1.createdAt, $1.id) }
                .map { WishBudgetItem(id: $0.id, title: $0.title, amount: $0.amount, order: $0.order) },
            isSuccess: record.isSuccess,
            finishNote: record.finishNote,
            finishFeeling: FinishFeeling(rawValue: record.finishFeeling),
            pinnedAt: record.pinnedAt,
            link: record.link,
            lastCheckedAt: record.lastCheckedAt,
            place: WishPlace.stored(
                name: record.placeName,
                address: record.placeAddress,
                latitude: record.latitude,
                longitude: record.longitude,
                region: record.placeRegion
            ),
            photoFileName: photoNames.first ?? "",
            morePhotoFileNames: Array(photoNames.dropFirst()),
            futureLetter: record.futureLetter,
            futureLetterSealedAt: record.futureLetterSealedAt,
            manualOrder: record.manualOrder,
            previousWishId: record.previousWishId,
            startedAt: record.startedAt,
            savingPlan: SavingPlan(storedCycle: record.savingPlanCycle, day: record.savingPlanDay, amount: record.savingPlanAmount),
            nearbyAlertOn: record.nearbyAlertOn,
            finishPhotoFileName: record.finishPhotoFileName,
            challengeMembership: WishChallengeMembership(
                storedId: record.challengeId,
                storedState: record.challengeState,
                changedAt: record.challengeChangedAt
            ),
            letGo: WishLetGo(at: record.letGoAt, storedReason: record.letGoReason, note: record.letGoNote),
            createdAt: record.createdAt
        )
        cheerLinkId = CheerLinkMark.liveId(record.cheerLinkId)
    }
}

extension Wish {
    /// 기간 기한은 이 기기의 기간 마지막 날로 맞추고, 기간 마지막 날이 아닌 마감은 날짜 기한으로 읽는다 (GH-118 R-11)
    fileprivate static func deadline(stored: String, endDate: Date?) -> (endDate: Date?, kind: DeadlineKind) {
        let kind = DeadlineKind(stored: stored)
        guard kind.isPeriod, let normalized = kind.normalizedEnd(endDate) else { return (endDate, .date) }
        return (normalized, kind)
    }
}
