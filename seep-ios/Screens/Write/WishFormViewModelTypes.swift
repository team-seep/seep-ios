import Foundation

/// 작성·수정 완료 버튼 모양. 작성은 initial/active, 수정은 more/active (레거시 `WriteButton`·`EditButton`)
enum WishFormSaveButtonState: Equatable {
    case initial
    case more
    case active
}

/// 문서에 꺼내 쓰는 칸 (GH-70 R-5, R-6). rawValue 는 `add_block` 로그의 `block` 값
enum WishDocumentBlock: String, CaseIterable, Hashable {
    case date
    case memo
    /// 함께할 사람 (GH-122 R-1)
    case companion
    case steps
    case notification
    case link
    case targetAmount = "target_amount"
    /// 가고·하고 싶은 것의 예산(항목 + 합계·목표 금액). 갖고 싶은 것의 목표 금액과 같은 값을 쓴다 (GH-181 R-1, R-10)
    case budget
    case place
    /// 사진 한 장 (GH-61 R-10)
    case photo
    /// "미래의 나에게" 봉인 편지 — 문서 맨 아래 (GH-61 R-10)
    case letter = "future_letter"

    /// 문서에 놓는 순서. 날짜는 머리의 D-day 줄이라 블록 목록에 없다 (R-5)
    static let documentOrder: [WishDocumentBlock] = [.memo, .companion, .steps, .notification, .link, .targetAmount, .budget, .place, .photo, .letter]
}

/// 예산 블록의 항목 한 줄 입력값 (GH-181 R-2). 이름이나 금액이 빈 줄도 문서에는 남지만 저장·합계에서는 뺀다 (R-3, R-9)
struct WishFormBudgetItem: Equatable, Identifiable {
    let id: String
    var title: String
    /// 금액 칸에 보일 문자열. 소수가 있는 통화는 치는 중인 소수점을 남긴다 (GH-103 R-17)
    var amountText: String
    /// 통화의 최소 단위 정수
    var amount: Int

    init(id: String = UUID().uuidString, title: String = "", amountText: String = "", amount: Int = 0) {
        self.id = id
        self.title = title
        self.amountText = amountText
        self.amount = amount
    }

    init(item: WishBudgetItem, currency: String) {
        self.init(
            id: item.id,
            title: item.title,
            amountText: AmountFormatter.inputText(from: item.amount, currency: currency),
            amount: item.amount
        )
    }

    /// 저장할 항목들, 적은 순서대로. 이름·금액이 모두 있는 줄만 (R-3)
    static func savable(_ rows: [WishFormBudgetItem]) -> [WishBudgetItem] {
        rows.map { WishBudgetItem(id: $0.id, title: $0.title.trimmingCharacters(in: .whitespacesAndNewlines), amount: $0.amount, order: 0) }
            .filter(\.isComplete)
            .enumerated()
            .map { order, item in WishBudgetItem(id: item.id, title: item.title, amount: item.amount, order: order) }
    }
}

/// 문서의 편지 블록 값. `sealedAt`이 nil 이면 이번에 봉인한 편지 — 저장 시각이 봉인일이 된다 (GH-61 R-11)
struct WishFormLetter: Equatable {
    let text: String
    let sealedAt: Date?
}

/// 폼이 띄우는 시트
enum WishFormSheet: Identifiable, Equatable {
    case emoji
    /// 언제까지 시트 — 날짜 정하기 · 이번 달 안에 · 올해 안에 · 내년까지 · 언젠가 (GH-118 R-3)
    case date
    /// 언제까지 시트의 "날짜 정하기"에서 여는 달력 (GH-118 R-3)
    case datePicker
    case notification(NotificationEditorConfig)
    case placeSearch
    case hashtag
    /// 편지 쓰기 시트 (GH-61 R-3, R-10)
    case letter(FutureLetterViewModel)
    /// "누구랑 하고 싶어요?" 시트 (GH-122 R-1)
    case companion(CompanionSheetViewModel)
    /// 캡처 여러 장으로 한 번에 담기 확인 시트 (GH-183 R-4)
    case captureBatch(CaptureBatchViewModel)

    static let captureBatchId = "captureBatch"

    var id: String {
        switch self {
        case .emoji: return "emoji"
        case .date: return "date"
        case .datePicker: return "datePicker"
        case .notification(let config): return "notification-\(config.selectedIndex.map(String.init) ?? "new")"
        case .placeSearch: return "placeSearch"
        case .hashtag: return "hashtag"
        case .letter: return "letter"
        case .companion: return "companion"
        case .captureBatch: return Self.captureBatchId
        }
    }
}

extension WishFormViewModel {
    enum Action: Equatable {
        case onAppear
        case hideTooltip
        case tapEmoji
        case selectEmoji(String)
        case tapRandomEmoji
        case selectCategory(Category)
        case inputTitle(String)
        case tapDate
        case inputDeadline(Date)
        /// 언제까지 시트에서 항목을 골랐다 (GH-118 R-3)
        case selectDeadlineOption(WishDeadlineOption)
        case toggleDeadline(Bool)
        case toggleNotification(Bool)
        case tapAddNotification
        case tapNotification(index: Int)
        case saveNotification(SeepNotification, index: Int?)
        case deleteNotification(index: Int)
        case inputMemo(String)
        case tapAddStep
        case addStep(String)
        case deleteStep(index: Int)
        case inputTargetAmount(String)
        /// 목표 금액 통화 고르기 (GH-103 R-15). 저금 기록이 있으면 바뀌지 않고 안내한다 (R-18)
        case selectCurrency(String)
        case inputLink(String)
        case pasteLink(String)
        case tapPlace
        case selectPlace(WishPlace)
        case deletePlace
        /// 태그 시트 기본 태그 칩 켜기·끄기. 시트는 닫지 않는다 (GH-136 R-2)
        case selectHashtag(HashtagType)
        case inputCustomHashtag(String)
        /// 직접 입력 칸에서 완료 — 친 글자를 태그 칩으로 넣는다 (GH-136 R-2)
        case submitCustomHashtag
        /// 직접 입력 태그 칩의 x (GH-136 R-2)
        case removeTag(String)
        /// '전에 쓴 태그' 칩 (GH-136 R-2)
        case selectRecentTag(String)
        case tapSave
        case tapClose
        case dismissSheet
        case routeHandled
        /// 하단 더하기 칩 (GH-70 R-6)
        case tapChip(WishDocumentBlock)
        /// 블록 "지우기", 날짜 시트 "날짜 없애기" (GH-70 R-7, R-8)
        case removeBlock(WishDocumentBlock)
        case tapHashtag
        /// 버리기 확인에서 "버리기" (GH-70 R-18)
        case confirmDiscard
        /// 사진 고르기에서 고른 이미지 원본들, 고른 순서대로 / 읽지 못함 (GH-61 R-10, GH-206 R-2)
        case pickPhotos([Data])
        case pickPhotoFailed
        /// 고른 사진 원본을 읽기 시작했다/끝냈다. iCloud 사진은 몇 초 걸린다
        case loadingPhotos(Bool)
        /// 사진 블록 "사진 더하기"·"＋ n장 더" 타일 (GH-206 R-1)
        case tapAddPhoto
        /// 썸네일의 ✕ (GH-206 R-1)
        case removePhoto(id: String)
        /// 썸네일을 끌어 `to` 사진 자리로 옮긴다 (GH-206 R-3)
        case movePhoto(id: String, to: String)
        /// 편지 시트에서 봉인했다
        case sealLetter(String)
        /// 봉인 카드를 눌렀다 → 다시 쓸지 묻는다 (R-4)
        case tapLetter
        case confirmRewriteLetter
        /// 사진에서 찾은 제목 칩 (GH-144 R-4)
        case tapPhotoTextTitle(String)
        /// 사진을 보고 고른 카테고리 칩 "{카테고리}로 바꾸기" (GH-197 R-10)
        case tapPhotoAICategory
        /// "캡처 여러 장으로 한 번에 담기" 줄 (GH-183 R-1)
        case tapCaptureBatch
        /// 여러 장 고르기에서 고른 사진 원본, 고른 순서대로 (GH-183 R-2)
        case pickCaptureBatchPhotos([Data])
        /// 확인 시트가 끝났다. 저장한 위시(닫기면 빈 배열) (GH-183 R-6, R-7)
        case finishCaptureBatch([Wish])
        /// 사진에서 찾은 금액 칩 (GH-144 R-5)
        case tapPhotoTextAmount
        /// 문서 "누구랑" 블록·변경 → 시트 (GH-122 R-1)
        case tapCompanions
        /// 시트에서 정한 사람 (GH-122 R-1)
        case setCompanions([WishCompanion])
        /// 예산 블록 "＋ 항목 추가" (GH-181 R-2)
        case tapAddBudgetItem
        /// 예산 항목 이름·금액 칸 입력 (GH-181 R-2)
        case inputBudgetItemTitle(id: String, String)
        case inputBudgetItemAmount(id: String, String)
        /// 예산 항목 줄의 x (GH-181 R-3)
        case deleteBudgetItem(id: String)
    }

    enum Route: Equatable {
        case toast(String)
        case addStepAlert
        /// 저장한 위시(닫기면 nil)를 띄운 쪽에 넘긴다. 화면 닫기는 띄운 쪽이 한다
        case finish(Wish?)
        /// 칩으로 꺼낸 칸에 커서를 둔다 (GH-70 R-6)
        case focus(WishFormField)
        /// 바뀐 게 있을 때 닫으면 버릴지 묻는다 (GH-70 R-18)
        case confirmDiscard
        case photoPicker
        /// "봉인한 편지를 새로 쓸까요?" (GH-61 R-4)
        case rewriteLetterAlert
        /// 저장을 못 했다(제목·날짜·링크 안내). 안내가 키보드에 가리지 않게 키보드를 내린다 (GH-171)
        case dismissKeyboard
        /// 사진 여러 장 고르기 (GH-183 R-2)
        case captureBatchPicker
        /// 캡처로 한 번에 담았다 — 토스트를 띄우고 적기 화면을 닫는다 (GH-183 R-7)
        case finishCaptureBatch(CaptureBatchSummary)
    }

    struct State: Equatable {
        var isTooltipVisible = false
        var emoji = ""
        var category: Category
        var title = ""
        var titleError: String?
        var deadline: Date?
        /// 기간 기한이면 `deadline`이 그 기간의 마지막 날이다 (GH-118 R-1, R-2)
        var deadlineKind: DeadlineKind = .date
        /// 기한 없이 언제까지 시트를 열어 오늘로 임시로 켠 상태. 항목을 고르지 않고 닫으면 기한을 되돌린다 (GH-118 R-3)
        var isDeadlineTentative = false
        var deadlineError: String?
        var isDeadlineEnabled = true
        var notifications: [SeepNotification] = [SeepNotification()]
        var isNotificationEnabled = true
        var memo = ""
        var memoError: String?
        var steps: [WishStep] = []
        /// 목표 금액(통화의 최소 단위). 갖고 싶어요일 때만 저장한다 (GH-16 R-1)
        var targetAmount = 0
        /// 목표 금액 칸에 보일 문자열. 소수가 있는 통화는 치는 중인 소수점을 남긴다 (GH-103 R-17)
        var targetAmountText = ""
        /// 목표 금액 통화(ISO 4217) (GH-103 R-15)
        var currency = AmountFormatter.krw
        /// 저금 기록이 있어 통화를 바꿀 수 없다 (GH-103 R-18)
        var isCurrencyLocked = false
        var linkText = ""
        var link: WishLinkInput = .empty
        var linkError: String?
        var linkPreview: WishFormLinkPreview = .hidden
        /// 붙인 장소. 작성의 가고 싶어요에서만 고르고 저장한다 (GH-31 R-1)
        var place: WishPlace?
        /// 붙인 사진들, 대표가 맨 앞 (GH-206). 아직 이 기기에 파일이 없는 것도 들어 있다
        var photos = WishPhotoDraft()
        /// 고른 사진을 읽는 중. 그사이 저장하면 사진이 빠지므로 막는다 (GH-206)
        var isLoadingPhotos = false
        var letter: WishFormLetter?
        /// 고른 태그, 단 순서대로 (GH-136)
        var tagSelection = WishTagSelection()
        /// 태그 시트 직접 입력 칸에 친 글자. 완료하면 태그 칩이 된다
        var customTagInput = ""
        /// 태그 시트 안내(7자 넘음·최대 개수)
        var tagError: String?
        /// 전에 쓴 직접 입력 태그, 최근 것부터. 태그 시트를 열 때 읽는다 (GH-136 R-2)
        var recentCustomTags: [String] = []
        /// 함께할 사람, 고른 순서대로 (GH-122)
        var companions: [WishCompanion] = []
        /// 예산 항목 줄, 적은 순서대로. 갖고 싶어요에서는 숨기기만 한다 (GH-181 R-6)
        var budgetItems: [WishFormBudgetItem] = []
        var saveButtonState: WishFormSaveButtonState
        var sheet: WishFormSheet?
        /// 칩으로 꺼낸 메모·단계·링크·목표 금액 블록과 사진이 보이는 블록. 날짜·알림·장소는 값 자체로 펼침을 정한다
        var revealedBlocks: Set<WishDocumentBlock> = []
        /// 사진에서 찾은 제목 칩. 제목 최대 길이로 자른 글자 (GH-144 R-3, R-4)
        var photoTextTitles: [String] = []
        /// 사진에서 찾은 금액. 칩으로 보일지는 `photoTextAmountChip`이 정한다 (GH-144 R-5)
        var photoTextAmount: PhotoTextAmount?
        /// 기기 안 AI 가 고른 사진을 알아보는 중 — 제목 칸 옆 진행 표시 (GH-197 R-9)
        var isPhotoAIAnalyzing = false
        /// 칩 줄이 AI 제안이다 — 캡션 "사진을 보고 고른 제안" (GH-197 R-10)
        var isPhotoAISuggestion = false
        /// 사진을 보고 고른 카테고리. 지금 카테고리와 다를 때만 칩으로 보인다 (GH-197 R-10)
        var photoAICategory: Category?

        var isLinkVisible: Bool { category == .wantToGet }
        var isTargetAmountVisible: Bool { category == .wantToGet }
        var titlePlaceholder: String {
            switch category {
            case .wantToDo: return Strings.writePlaceholderTitleCategoryWantToDo
            case .wantToGet: return Strings.writePlaceholderTitleCategoryWantToGet
            case .wantToGo: return Strings.writePlaceholderTitleCategoryWantToGo
            }
        }
        var isAddStepEnabled: Bool { steps.count < WishStep.maxCount }
        /// 저장할 예산 항목(이름·금액이 모두 있는 줄) (GH-181 R-3)
        var savableBudgetItems: [WishBudgetItem] { WishFormBudgetItem.savable(budgetItems) }
        /// 저장할 항목이 있으면 합계 칸은 항목 합이고 직접 고칠 수 없다 (R-2, R-9)
        var isBudgetTotalAuto: Bool { category != .wantToGet && !savableBudgetItems.isEmpty }
        var isAddBudgetItemEnabled: Bool { budgetItems.count < WishBudgetItem.maxCount }
        /// '전에 쓴 태그'에 보일 칩 — 이미 고른 태그는 뺀다
        var suggestedTags: [String] { recentCustomTags.filter { !tagSelection.tags.contains($0) } }
        /// 금액 칩: 갖고 싶어요에서만, 저금 기록이 있어 통화를 못 바꾸면 통화가 같을 때만 (GH-144 R-5)
        var photoTextAmountChip: PhotoTextAmount? {
            guard category == .wantToGet, let amount = photoTextAmount else { return nil }
            guard !isCurrencyLocked || amount.currency == currency else { return nil }
            return amount
        }
        /// 남은 칩이 없으면 캡션까지 숨긴다 (GH-144 R-3, R-6)
        var isPhotoTextSuggestionVisible: Bool {
            !photoTextTitles.isEmpty || photoTextAmountChip != nil || photoAICategoryChip != nil
        }
        /// "{카테고리}로 바꾸기" 칩 (GH-197 R-10)
        var photoAICategoryChip: Category? {
            guard let photoAICategory, photoAICategory != category else { return nil }
            return photoAICategory
        }
    }

    struct Config {
        let mode: WishFormMode
        /// "이어서 적기"로 연 작성의 앞 위시 id. 저장하면 새 위시의 `previousWishId`가 된다 (GH-84 R-2)
        var previousWishId: String?
        /// 새로 적을 때 미리 넣어 둘 함께할 사람. 사람별 모아보기 "…랑 하고 싶은 것 적기"에서 연다 (GH-122 R-6)
        var companions: [WishCompanion] = []
        /// 새로 적을 때 미리 넣어 둘 날짜 기한. 싶 달력의 고른 날에서 연다 (GH-207 R-8)
        var deadline: Date?
        /// 친구가 보낸 방법 링크로 열었으면 그 내용. 새로 적기에서만 쓴다 (GH-221 R-12)
        var howTo: HowToPlan?
    }

    struct Dependency {
        let wishRepository: WishRepository
        let notificationManager: NotificationManagerProtocol
        let logManager: LogManagerProtocol
        let userDefaults: UserDefaultsUtils
        let linkMetadataProvider: LinkMetadataProviding
        let linkPreviewCache: LinkPreviewCaching
        let photoStorage: WishPhotoStorage
        /// 고른 사진 속 글자 읽기 (GH-144 R-8)
        let photoTextRecognizer: PhotoTextRecognizing
        /// 기기 안 AI 사진 알아보기. 지원되면 글자 읽기 대신 쓴다 (GH-197 R-1, R-2)
        let photoWishRecognizer: PhotoWishRecognizing
        /// 사진 한 장을 기다리는 최대 시간 (GH-197 R-5)
        let photoAITimeout: Duration
        /// 링크 입력이 멈추고 이만큼 지나면 미리보기를 불러온다. nil 이면 바로 (테스트)
        let linkPreviewDelay: Duration?
        let randomEmoji: () -> String
        let now: () -> Date
        /// 새로 적는 위시의 통화. 기기 지역 통화 (GH-103 R-15)
        let defaultCurrency: () -> String

        init(
            wishRepository: WishRepository = WishRepositoryImpl(),
            notificationManager: NotificationManagerProtocol = NotificationManager.shared,
            logManager: LogManagerProtocol = LogManager.shared,
            userDefaults: UserDefaultsUtils = UserDefaultsUtils(),
            linkMetadataProvider: LinkMetadataProviding = LinkMetadataProvider(),
            linkPreviewCache: LinkPreviewCaching = LinkPreviewCache.shared,
            photoStorage: WishPhotoStorage = WishPhotoStorageImpl.shared,
            photoTextRecognizer: PhotoTextRecognizing = PhotoTextRecognizer(),
            photoWishRecognizer: PhotoWishRecognizing = PhotoWishRecognizerFactory.make(),
            photoAITimeout: Duration = PhotoWishAnalysis.defaultTimeout,
            linkPreviewDelay: Duration? = .milliseconds(500),
            randomEmoji: @escaping () -> String = EmojiCatalog.randomEmoji,
            now: @escaping () -> Date = Date.init,
            defaultCurrency: @escaping () -> String = { AmountFormatter.defaultCurrency() }
        ) {
            self.wishRepository = wishRepository
            self.notificationManager = notificationManager
            self.logManager = logManager
            self.userDefaults = userDefaults
            self.linkMetadataProvider = linkMetadataProvider
            self.linkPreviewCache = linkPreviewCache
            self.photoStorage = photoStorage
            self.photoTextRecognizer = photoTextRecognizer
            self.photoWishRecognizer = photoWishRecognizer
            self.photoAITimeout = photoAITimeout
            self.linkPreviewDelay = linkPreviewDelay
            self.randomEmoji = randomEmoji
            self.now = now
            self.defaultCurrency = defaultCurrency
        }
    }
}
