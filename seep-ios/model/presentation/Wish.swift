import Foundation

struct Wish: Equatable, Hashable {
    let id: String
    var emoji: String
    var category: Category
    var title: String
    var endDate: Date?
    /// 날짜 기한인지 기간 기한(이번 달 안·올해 안·내년까지)인지. 기간이면 `endDate`가 그 기간의 마지막 날이다 (GH-118 R-1, R-2)
    var deadlineKind: DeadlineKind
    var finishDate: Date?
    var notifications: [SeepNotification]
    /// 추가한 순서(order) 오름차순
    var steps: [WishStep]
    /// 목표 금액. 통화의 최소 단위(원·센트·엔) 정수. 0 이면 저금통 없음 (GH-16, GH-103 R-14)
    var targetAmount: Int
    /// 목표 금액·저금 기록의 통화(ISO 4217). 예전 위시는 KRW (GH-103 R-13)
    var currency: String
    /// 모은 돈 기록, 최신순
    var savings: [WishSaving]
    /// 이루는 동안 남긴 일지, 최신순 (GH-95)
    var journals: [WishJournal]
    var memo: String
    /// 붙인 태그, 단 순서대로. 기본 태그는 `HashtagType` rawValue, 직접 입력은 글자 그대로 (GH-136)
    var tags: [String]
    /// 함께할 사람, 고른 순서대로 (GH-122)
    var companions: [WishCompanion]
    /// 예산 항목, 적은 순서(order)대로. 갖고 싶어요에서는 숨긴다 (GH-181)
    var budgetItems: [WishBudgetItem]
    var isSuccess: Bool
    /// 완료 소감 한 줄. 비어 있으면 소감 없음 (GH-25)
    var finishNote: String
    /// 이룬 순간 기대와 비교한 결과. nil 이면 기록 없음. 완료를 취소하면 지운다 (GH-139)
    var finishFeeling: FinishFeeling?
    /// 홈 맨 위에 고정한 시각. nil 이면 고정 아님 (GH-33)
    var pinnedAt: Date?
    /// 상품 링크(http/https). 비어 있으면 링크 없음 (GH-29)
    var link: String
    /// 마지막으로 점검(여전히 하고 싶어요·수정 저장)한 시각. nil 이면 점검한 적 없음 (GH-30)
    var lastCheckedAt: Date?
    /// 붙인 장소. 가고 싶어요 위시에서만 입력받는다 (GH-31)
    var place: WishPlace?
    /// 붙인 사진 파일 이름. 비어 있으면 사진 없음 (GH-36)
    var photoFileName: String
    /// 대표 다음 사진들의 파일 이름, 보여 줄 순서대로 (최대 9장, GH-206)
    var morePhotoFileNames: [String]
    /// "미래의 나에게" 편지(최대 300자). 비어 있으면 편지 없음. 이루기 전에는 보여주지 않는다 (GH-61)
    var futureLetter: String
    /// 편지를 봉인한 시각. 편지가 없으면 nil (GH-61)
    var futureLetterSealedAt: Date?
    /// "내가 정한 순서" 값. 카테고리 안에서 작을수록 위다 (GH-73)
    var manualOrder: Double
    /// 이어서 적은 앞 위시 id. nil 이면 처음 싶 (GH-84)
    var previousWishId: String?
    /// "시작했어요" 시각. nil 이면 시작 전, 값이 있고 안 이뤘으면 하는 중. 이뤄도 남는다 (GH-143)
    var startedAt: Date?
    /// 적금 계획(넣는 주기·한 번 금액). nil 이면 계획 없음 (GH-121)
    var savingPlan: SavingPlan?
    /// "근처에 가면 알려줘요"를 켰는지. 장소 300m 안에 들어오면 로컬 알림 한 번 (GH-126)
    var nearbyAlertOn: Bool
    /// 이룬 날 사진 파일 이름. 비어 있으면 없음. 위시 사진(`photoFileName`)과 따로 둔다 (GH-153)
    var finishPhotoFileName: String
    /// 새해 챌린지에 직접 넣거나 뺀 기록. nil 이면 기간 안에 만들었는지로만 센다 (GH-178 R-11)
    var challengeMembership: WishChallengeMembership?
    /// 지우지 않고 보내준 기록. nil 이면 보내지 않음 (GH-132)
    var letGo: WishLetGo?
    /// 같이 이루는 중이면 그 상태. nil 이면 혼자 싶 (GH-201)
    var together: WishTogether?
    /// 켜 둔 응원 링크 id. nil 이면 응원을 받지 않는다 (GH-196)
    var cheerLinkId: String?
    let createdAt: Date
    
    /// 카테고리마다 고정할 수 있는 최대 개수 (GH-33 R-3)
    static let maxPinCountPerCategory = 3
    
    var isPinned: Bool {
        return pinnedAt != nil
    }

    /// 시작했고 아직 안 이룬 싶 = '하는 중' (GH-143 R-4)
    var isInProgress: Bool {
        return startedAt != nil && !isSuccess
    }

    /// 보내준 싶 = 싶 탭·위젯·알림에서 빠지고 이룬 싶 탭 "보내준 싶"에 모인다.
    /// 동기화로 완료와 겹치면(구버전 기기가 완료) 완료가 이긴다 (GH-132 R-1, R-9)
    var isLetGo: Bool {
        return letGo != nil && !isSuccess
    }

    /// 대표 태그(첫 태그). 태그가 하나뿐이던 화면·`wish.hashtag` 컬럼과 맞춘다 (GH-136)
    var hashtag: String {
        return tags.first ?? ""
    }

    /// 봉인한 편지가 있는지 (GH-61)
    var hasFutureLetter: Bool {
        return !futureLetter.isEmpty
    }
    
    static func == (lhs: Self, rhs: Self) -> Bool {
        return lhs.id == rhs.id
    }
    
    static func deadlineOrder(wish1: Wish, wish2: Wish) -> Bool {
        if let endDate1 = wish1.endDate,
           let endDate2 = wish2.endDate {
            return endDate1 < endDate2
        } else {
            if wish1.endDate == nil && wish2.endDate == nil {
                return true
            } else if wish1.endDate == nil && wish2.endDate != nil {
                return false
            } else {
                return true
            }
        }
    }
    
    static func finishOrder(wish1: Wish, wish2: Wish) -> Bool {
        return wish1.finishDate! > wish2.finishDate!
    }
    
    static let mockData: Wish = {
        let wish = Wish(
            emoji: "🤔",
            title: "단양가서 패러글라이딩 하기",
            endDate: Date()
        )
        
        return wish
    }()
    
    init(
        id: String = UUID().uuidString,
        emoji: String = "",
        category: Category = .wantToDo,
        title: String = "",
        endDate: Date? = nil,
        deadlineKind: DeadlineKind = .date,
        finishDate: Date? = nil,
        notifications: [SeepNotification] = [],
        steps: [WishStep] = [],
        targetAmount: Int = 0,
        currency: String = "KRW",
        savings: [WishSaving] = [],
        journals: [WishJournal] = [],
        memo: String = "",
        hashtag: String = "",
        tags: [String] = [],
        companions: [WishCompanion] = [],
        budgetItems: [WishBudgetItem] = [],
        isSuccess: Bool = false,
        finishNote: String = "",
        finishFeeling: FinishFeeling? = nil,
        pinnedAt: Date? = nil,
        link: String = "",
        lastCheckedAt: Date? = nil,
        place: WishPlace? = nil,
        photoFileName: String = "",
        morePhotoFileNames: [String] = [],
        futureLetter: String = "",
        futureLetterSealedAt: Date? = nil,
        manualOrder: Double = 0,
        previousWishId: String? = nil,
        startedAt: Date? = nil,
        savingPlan: SavingPlan? = nil,
        nearbyAlertOn: Bool = false,
        finishPhotoFileName: String = "",
        challengeMembership: WishChallengeMembership? = nil,
        letGo: WishLetGo? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.emoji = emoji
        self.category = category
        self.title = title
        self.endDate = endDate
        self.deadlineKind = deadlineKind
        self.finishDate = finishDate
        self.notifications = notifications
        self.steps = steps
        self.targetAmount = targetAmount
        self.currency = currency
        self.savings = savings
        self.journals = journals
        self.memo = memo
        // 태그 하나만 넘기던 호출(이전·테스트)은 그 태그 하나로 본다
        self.tags = tags.isEmpty && !hashtag.isEmpty ? [hashtag] : tags
        self.companions = companions
        self.budgetItems = budgetItems
        self.isSuccess = isSuccess
        self.finishNote = finishNote
        self.finishFeeling = finishFeeling
        self.pinnedAt = pinnedAt
        self.link = link
        self.lastCheckedAt = lastCheckedAt
        self.place = place
        self.photoFileName = photoFileName
        self.morePhotoFileNames = morePhotoFileNames
        self.futureLetter = futureLetter
        self.futureLetterSealedAt = futureLetterSealedAt
        self.manualOrder = manualOrder
        self.previousWishId = previousWishId
        self.startedAt = startedAt
        self.savingPlan = savingPlan
        self.nearbyAlertOn = nearbyAlertOn
        self.finishPhotoFileName = finishPhotoFileName
        self.challengeMembership = challengeMembership
        self.letGo = letGo
        self.createdAt = createdAt
    }
}

/// 위시 사진 이름 목록 (GH-206). 맨 앞이 대표(`photoFileName`)이고 나머지는 `morePhotoFileNames`에 순서대로 둔다
enum WishPhotoNames {
    static let maxCount = 10

    /// 저장 값(`wish.morePhotoFileNames`): 순서대로 줄바꿈으로 이은 파일 이름. 없으면 빈 문자열
    static func stored(_ names: [String]) -> String {
        names.filter { !$0.isEmpty }.joined(separator: "\n")
    }

    static func names(stored: String) -> [String] {
        stored.split(separator: "\n").map(String.init)
    }
}

extension Wish {
    /// 위시 사진 전부, 대표가 맨 앞 (GH-206 R-3)
    var photoFileNames: [String] {
        get { ([photoFileName] + morePhotoFileNames).filter { !$0.isEmpty } }
        set {
            photoFileName = newValue.first ?? ""
            morePhotoFileNames = Array(newValue.dropFirst())
        }
    }
}

/// 위시의 새해 챌린지 소속 기록 (GH-178 R-11). 기간 안에 만든 위시는 기록 없이도 들어가고,
/// 기존 위시를 가져오면 `added`, 챌린지에서 빼면 `removed`를 그 챌린지 id 와 함께 남긴다. 다른 챌린지 id 의 기록은 무시한다
struct WishChallengeMembership: Hashable {
    enum State: String {
        case added
        case removed
    }

    let challengeId: String
    let state: State
    /// 넣거나 뺀 시각. 가져온 위시는 이 시각에 담은 것으로 센다
    let changedAt: Date

    /// 저장 값(`wish.challengeId`·`challengeState`·`challengeChangedAt`)에서 읽는다. 비었거나 모르는 값이면 nil
    init?(storedId: String, storedState: String, changedAt: Date?) {
        guard !storedId.isEmpty, let state = State(rawValue: storedState), let changedAt else { return nil }
        self.init(challengeId: storedId, state: state, changedAt: changedAt)
    }

    init(challengeId: String, state: State, changedAt: Date) {
        self.challengeId = challengeId
        self.state = state
        self.changedAt = changedAt
    }
}

extension Wish {
    /// 이 챌린지에 담긴 시각. 안 담겼으면 nil (GH-178 R-11).
    /// 직접 넣었으면 넣은 시각, 뺐으면 nil, 기록이 없으면 [from, to) 안에 만든 시각
    func challengeJoinedAt(challengeId: String, from: Date, to: Date) -> Date? {
        if let membership = challengeMembership, membership.challengeId == challengeId {
            switch membership.state {
            case .added: return membership.changedAt
            case .removed: return nil
            }
        }
        return createdAt >= from && createdAt < to ? createdAt : nil
    }
}

/// 이룬 순간 "기대했던 것과 비교하면 어땠어요?" 세 칸 (GH-139 R-1). rawValue 가 `wish.finishFeeling` 컬럼·로그 `expectation` 값이다
enum FinishFeeling: String, CaseIterable {
    case worse
    case same
    case better

    /// 칸·목록에 쓰는 한 줄 문구 ("기대보다 좋았어요")
    var title: String {
        switch self {
        case .worse: return Strings.FinishFeeling.worse
        case .same: return Strings.FinishFeeling.same
        case .better: return Strings.FinishFeeling.better
        }
    }

    /// 시트 칸 안에서 두 줄로 보이는 문구 ("기대보다\n좋았어요")
    var buttonTitle: String {
        switch self {
        case .worse: return Strings.FinishFeeling.Button.worse
        case .same: return Strings.FinishFeeling.Button.same
        case .better: return Strings.FinishFeeling.Button.better
        }
    }

    /// 목록·상세 소감 자리 문구: 기대 비교만 / 기대 비교 · “소감” / 소감만(“소감”). 둘 다 없으면 nil (R-8)
    static func noteText(feeling: FinishFeeling?, note: String) -> String? {
        let note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        switch (feeling, note.isEmpty) {
        case (nil, true): return nil
        case (nil, false): return Strings.Finished.Row.noteFormat(note)
        case (let feeling?, true): return feeling.title
        case (let feeling?, false): return Strings.FinishFeeling.withNoteFormat(feeling.title, note)
        }
    }
}
