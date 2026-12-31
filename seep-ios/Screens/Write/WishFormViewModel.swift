// swiftlint:disable file_length - 작성·수정 문서 하나의 블록·검증·저장 규칙(사진 파일 커밋 포함)을 한 ViewModel 에 둔다
import Foundation
import Observation

/// 위시 작성·수정 문서 (GH-64 P2, GH-70). 레거시 `WriteReactor`·`WishEditReactor`와 단계·링크·장소 섹션 ViewModel 의
/// 작성·수정 동작을 하나로 옮겼다. 저장 규칙(카테고리별로 버리는 값, 고정 해제 등)은 레거시와 같다
@Observable
// swiftlint:disable:next type_body_length - 작성·수정 문서 하나의 입력·검증·저장 규칙을 한 곳에 둔다(블록·링크·단계가 서로 상태를 공유)
final class WishFormViewModel {
    static let titleMaxLength = 18
    static let memoMaxLength = 300
    static let customHashtagMaxLength = WishTagSelection.customMaxLength
    /// 태그 시트에 보일 '전에 쓴 태그' 수
    static let recentTagLimit = 8

    private(set) var state: State
    private(set) var route: Route?

    let screenName: ScreenName
    private let config: Config
    private let dependency: Dependency
    private var hasSentLinkPreviewImpression = false
    private var hasSentReceivedHowToImpression = false
    private var linkPreviewTask: Task<Void, Never>?
    /// 고른 사진을 파일로 쓰는 중. 두 번 눌러 위시가 두 개 생기지 않게 한다
    private var isSaving = false
    /// 끝냈다(.finish 를 보냈다). 편집기가 키보드·확인창이 내려가길 기다리는 동안 저장·닫기를 또 눌러도 무시한다 (GH-171)
    private var hasFinished = false
    /// 열었을 때의 입력값. 닫을 때 바뀐 게 있는지 본다 (GH-70 R-18)
    private var initialDraft: WishFormDraft?
    /// 사진 고르기를 "사진 더하기"로 열었다. 고르기를 마치면 `add_more_photos`를 보낸다 (GH-206 트래킹)
    private var isAddingMorePhotos = false
    /// 글자·AI 로 읽은 사진. 이 사진을 빼면 찾은 칩도 지운다 (GH-144 R-6)
    private var recognizedPhotoId: String?
    /// 사진 속 글자 읽기 차례. 사진을 빼거나 바꾸면 늘려서 앞 사진의 늦은 결과를 버린다 (GH-144 R-6)
    private var photoTextRequestId = 0
    /// 칩 줄 노출 로그는 사진마다 한 번 (GH-144 트래킹)
    private var hasSentPhotoTextImpression = false
    /// 기기 안 AI 사진 알아보기. 사진을 빼거나 바꾸면 취소한다 (GH-197 R-11)
    @ObservationIgnored private var photoAITask: Task<Void, Never>?
    /// 저장 로그 `ai_title`·`ai_category`용. AI 제안이 온 사진이 있었을 때만 있다 (GH-197 트래킹)
    private var photoAISaveLog: PhotoAISaveLog?

    init(config: Config, dependency: Dependency = Dependency()) {
        self.config = config
        self.dependency = dependency
        switch config.mode {
        case .add(let category):
            screenName = .write
            // 날짜·알림은 칩으로 꺼낼 때만 켠다 (GH-70 R-7)
            state = State(
                category: category,
                // 싶 달력에서 열었으면 고른 날을 넣어 둔다. 알림은 켜지 않는다 (GH-207 R-8, R-9)
                deadline: config.deadline?.endOfDay,
                isDeadlineEnabled: config.deadline != nil,
                isNotificationEnabled: false,
                currency: dependency.defaultCurrency(),
                companions: config.companions,
                saveButtonState: .initial
            )
            if let howTo = config.howTo {
                state.fill(with: howTo)
                updateButtonState()
            }
        case .edit(let wish):
            screenName = .wishEdit
            state = State(
                emoji: wish.emoji,
                category: wish.category,
                title: wish.title,
                deadline: wish.endDate,
                deadlineKind: Self.editingDeadlineKind(of: wish, now: dependency.now()),
                isDeadlineEnabled: wish.endDate != nil,
                notifications: wish.notifications.isEmpty ? [SeepNotification()] : wish.notifications,
                isNotificationEnabled: !wish.notifications.isEmpty,
                memo: wish.memo,
                steps: wish.steps,
                targetAmount: wish.targetAmount,
                targetAmountText: AmountFormatter.inputText(from: wish.targetAmount, currency: wish.currency),
                currency: wish.currency,
                isCurrencyLocked: !wish.savings.isEmpty,
                linkText: wish.link,
                link: WishLinkInput(text: wish.link),
                place: wish.place,
                photos: WishPhotoDraft(fileNames: wish.photoFileNames),
                letter: wish.hasFutureLetter
                    ? WishFormLetter(text: wish.futureLetter, sealedAt: wish.futureLetterSealedAt) : nil,
                tagSelection: WishTagSelection(tags: wish.tags),
                companions: wish.companions,
                budgetItems: wish.budgetItems.map { WishFormBudgetItem(item: $0, currency: wish.currency) },
                saveButtonState: .active
            )
            state.saveButtonState = validatedButtonState()
            // 값이 있는 블록만 펼친 채 시작한다 (GH-70 R-15)
            var revealed: Set<WishDocumentBlock> = []
            if !wish.memo.isEmpty { revealed.insert(.memo) }
            if !wish.steps.isEmpty { revealed.insert(.steps) }
            if !wish.link.isEmpty { revealed.insert(.link) }
            // 목표 금액·예산은 같은 값이라 둘 다 펼쳐 두고, 카테고리가 고른다 (GH-181 R-10)
            if wish.targetAmount > 0 || !wish.budgetItems.isEmpty { revealed.formUnion([.targetAmount, .budget]) }
            // 이 기기에 파일이 하나도 없으면(내려받기 전·백업 복원) 사진이 없는 것으로 보인다 (GH-36 R-7).
            // 이름은 남겨 둔다 — 비우고 저장하면 다른 기기의 사진까지 사라진다 (GH-93 R-41)
            if wish.photoFileNames.contains(where: { dependency.photoStorage.photoURL(fileName: $0) != nil }) {
                revealed.insert(.photo)
            }
            state.revealedBlocks = revealed
        }
        initialDraft = draft
    }

    deinit {
        photoAITask?.cancel()
    }

    /// 수정 문서에서 고른 상태로 보일 기한 종류. "내년까지"로 정했어도 마감 해가 올해면 "올해 안에"다 — 시트 선택·문구가 맞게 (GH-118 R-4)
    private static func editingDeadlineKind(of wish: Wish, now: Date, calendar: Calendar = .current) -> DeadlineKind {
        guard let endDate = wish.endDate else { return .date }
        if wish.deadlineKind == .nextYear, calendar.isDate(endDate, equalTo: now, toGranularity: .year) {
            return .year
        }
        return wish.deadlineKind
    }

    private var isEditMode: Bool {
        if case .edit = config.mode { return true }
        return false
    }

    /// 장소는 작성 화면에서만 고른다. 수정 화면은 상세에서 바꾼다 (GH-31 R-10)
    var isPlaceVisible: Bool {
        !isEditMode && state.category == .wantToGo
    }

    var isEditing: Bool { isEditMode }

    /// 친구가 보낸 방법으로 채워 열었다 (GH-221 R-12)
    var isReceivedHowTo: Bool { !isEditMode && config.howTo != nil }

    /// "캡처 여러 장으로 한 번에 담기" 줄. 새로 적기에서 제목이 비어 있을 때만 — 이어서 적기·사람별 모아보기·싶 달력(고른 날이 사라진다)에서 연 적기는 뺀다 (GH-183 R-1).
    /// 제목 말고도 사진·메모·기한 등을 적었으면 숨긴다 — 담으면 이 문서는 묻지 않고 닫히므로 적은 게 사라진다
    var isCaptureBatchEntryVisible: Bool {
        !isEditMode && state.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && config.previousWishId == nil && config.companions.isEmpty && config.deadline == nil && config.howTo == nil && !hasDocumentContent
    }

    // MARK: 문서 블록 (GH-70)

    /// 지금 카테고리·날짜에서 쓸 수 있는 칸인지 (R-6, R-8)
    func isAvailable(_ block: WishDocumentBlock) -> Bool {
        switch block {
        case .date, .memo, .steps, .photo, .letter, .companion: return true
        case .notification: return state.isDeadlineEnabled && state.deadline != nil
        case .link, .targetAmount: return state.category == .wantToGet
        // 가고·하고 싶은 것은 목표 금액 대신 예산 (GH-181 R-1)
        case .budget: return state.category != .wantToGet
        case .place: return isPlaceVisible
        }
    }

    func isRevealed(_ block: WishDocumentBlock) -> Bool {
        switch block {
        case .date: return state.isDeadlineEnabled
        case .notification: return state.isNotificationEnabled
        case .place: return state.place != nil
        case .photo: return state.revealedBlocks.contains(.photo) && !state.photos.isEmpty
        case .letter: return state.letter != nil
        case .companion: return !state.companions.isEmpty
        case .memo, .steps, .link, .targetAmount, .budget: return state.revealedBlocks.contains(block)
        }
    }

    /// 문서에 보이는 블록, 놓는 순서대로 (R-5)
    var visibleBlocks: [WishDocumentBlock] {
        WishDocumentBlock.documentOrder.filter { isAvailable($0) && isRevealed($0) }
    }

    /// 하단 더하기 칩. 아직 안 꺼냈고 쓸 수 있는 칸만 (R-6)
    var chips: [WishDocumentBlock] {
        WishDocumentBlock.allCases.filter { isAvailable($0) && !isRevealed($0) }
    }

    /// 사진 블록의 썸네일 줄 (GH-206 R-1)
    var photoTrayItems: [WishPhotoTrayItem] {
        WishPhotoTrayItem.items(state.photos, photoStorage: dependency.photoStorage)
    }

    /// 봉인 카드 캡션. 이번에 봉인한 편지는 오늘 날짜로 보인다 (GH-61 R-10)
    var letterCaption: String? {
        guard let letter = state.letter else { return nil }
        return DetailLetter.sealedCaption(sealedAt: letter.sealedAt ?? dependency.now(), length: letter.text.count)
    }

    /// 언제까지 시트 항목. 오른쪽 마감은 지금 고르면 저장될 날짜다 (GH-118 R-3)
    var deadlineOptionRows: [WishDeadlineOptionRow] {
        WishDeadlineOptionRow.rows(
            selected: selectedDeadlineOption,
            deadline: state.deadline,
            now: dependency.now()
        )
    }

    /// 시트에 체크할 항목. 임시로 켠 기한은 아직 고른 게 아니라 체크하지 않는다
    private var selectedDeadlineOption: WishDeadlineOption? {
        guard !state.isDeadlineTentative else { return nil }
        return state.isDeadlineEnabled ? WishDeadlineOption(kind: state.deadlineKind) : .someday
    }

    /// 열었을 때와 입력이 달라졌는지 (R-18)
    var hasChanges: Bool {
        draft != initialDraft
    }

    /// 제목·카테고리 말고 문서에 적거나 고른 게 있다(이모지 포함). 캡처로 담으면 이 문서는 묻지 않고 닫으므로 그때는 진입 줄을 숨긴다
    private var hasDocumentContent: Bool {
        guard let initialDraft else { return false }
        return draft.content != initialDraft.content
    }

    func send(_ action: Action) {
        switch action {
        case .onAppear:
            handleAppear()
        case .hideTooltip:
            state.isTooltipVisible = false
        case .tapEmoji:
            state.sheet = .emoji
        case .selectEmoji(let emoji):
            state.emoji = emoji
            state.sheet = nil
        case .tapRandomEmoji:
            state.emoji = dependency.randomEmoji()
        case .selectCategory(let category):
            state.category = category
            // 가고·하고로 돌아오면 숨겨 둔 항목 합계가 다시 목표 금액이 된다 (GH-181 R-6)
            syncBudgetTotal()
            updateButtonState()
            // 갖고 싶어요로 바꾸면 금액 칩이 처음 보일 수 있다 (GH-144 R-5)
            sendPhotoTextImpressionIfNeeded()
        case .inputTitle(let title):
            inputTitle(title)
        case .tapDate:
            // 날짜가 꺼져 있으면 켜면서 연다 (GH-70 R-6 날짜 칩과 같음)
            state.isDeadlineEnabled = true
            if state.deadline == nil {
                state.deadline = dependency.now().endOfDay
                state.deadlineKind = .date
                state.isDeadlineTentative = true
            }
            state.deadlineError = nil
            state.sheet = .date
        case .inputDeadline(let date):
            state.deadline = date.endOfDay
            state.deadlineKind = .date
            state.isDeadlineTentative = false
            state.deadlineError = nil
        case .selectDeadlineOption(let option):
            selectDeadlineOption(option)
        case .toggleDeadline(let isEnabled):
            state.isDeadlineEnabled = isEnabled
            state.deadlineError = nil
            state.isNotificationEnabled = isEnabled
        case .toggleNotification(let isEnabled):
            toggleNotification(isEnabled)
        case .tapAddNotification:
            guard state.isNotificationEnabled else { return }
            state.sheet = .notification(NotificationEditorConfig(notifications: state.notifications, selectedIndex: nil))
        case .tapNotification(let index):
            guard state.isNotificationEnabled, state.notifications.indices.contains(index) else { return }
            state.sheet = .notification(NotificationEditorConfig(notifications: state.notifications, selectedIndex: index))
        case .saveNotification(let notification, let index):
            if let index, state.notifications.indices.contains(index) {
                state.notifications[index] = notification
            } else {
                state.notifications.append(notification)
            }
            state.sheet = nil
        case .deleteNotification(let index):
            if state.notifications.indices.contains(index) {
                state.notifications.remove(at: index)
            }
            state.sheet = nil
        case .inputMemo(let memo):
            if memo.count > Self.memoMaxLength {
                state.memo = String(memo.prefix(Self.memoMaxLength))
            } else {
                state.memo = memo
            }
            state.memoError = memo.count >= Self.memoMaxLength ? Strings.writeErrorMaxLengthMemo : nil
        case .tapAddStep:
            guard state.isAddStepEnabled else {
                route = .toast(Strings.Detail.Step.Toast.maxCount)
                return
            }
            route = .addStepAlert
        case .addStep(let title):
            addStep(title: title)
        case .deleteStep(let index):
            deleteStep(index: index)
        case .inputTargetAmount(let text):
            // 항목이 있으면 합계는 항목 합이다 (GH-181 R-2)
            guard !state.isBudgetTotalAuto else { return }
            let input = AmountFormatter.input(text, currency: state.currency)
            state.targetAmountText = input.text
            state.targetAmount = input.amount
        case .selectCurrency(let currency):
            selectCurrency(currency)
        case .inputLink(let text):
            updateLink(text: text)
        case .pasteLink(let text):
            sendClickLog(objectType: .button, objectId: .pasteWishLink)
            updateLink(text: text.trimmingCharacters(in: .whitespacesAndNewlines))
        case .tapPlace:
            sendClickLog(objectType: .button, objectId: .addPlace)
            state.sheet = .placeSearch
        case .selectPlace(let place):
            state.place = place
            state.sheet = nil
        case .deletePlace:
            state.place = nil
        case .selectHashtag(let hashtag):
            let didChange = state.tagSelection.toggle(hashtag)
            state.tagError = didChange ? nil : Strings.WishDocument.HashtagSheet.maxCountFormat(WishTagSelection.maxCount)
        case .inputCustomHashtag(let text):
            inputCustomHashtag(text)
        case .submitCustomHashtag:
            commitCustomTagInput()
        case .removeTag(let tag):
            state.tagSelection.remove(tag)
            state.tagError = nil
        case .selectRecentTag(let tag):
            addTag(tag)
        case .tapSave:
            guard !hasFinished else { return }
            save()
        case .tapClose:
            // 고른 사진을 쓰는 중이면 곧 저장으로 끝난다. 그사이 닫기·버리기는 받지 않는다
            guard !hasFinished, !isSaving else { return }
            guard !hasChanges else {
                route = .confirmDiscard
                return
            }
            finish(nil)
        case .confirmDiscard:
            guard !hasFinished, !isSaving else { return }
            sendClickLog(objectType: .button, objectId: .discardWrite)
            finish(nil)
        case .dismissSheet:
            // 태그 시트를 '확인'·끌어내리기로 닫으면 치다 만 직접 입력도 태그로 넣는다 (GH-136 R-2)
            // 끝난 뒤 편집기가 시트를 닫을 때는 저장한 값과 어긋나지 않게 넣지 않는다 (GH-171)
            if state.sheet == .hashtag, !hasFinished {
                commitCustomTagInput()
            }
            // 언제까지 시트에서 아무것도 고르지 않고 닫으면 열 때 임시로 켠 기한을 되돌린다 (GH-118 R-3)
            if state.sheet == .date, state.isDeadlineTentative {
                removeBlock(.date)
            }
            state.sheet = nil
        case .routeHandled:
            route = nil
        case .tapChip(let block):
            tapChip(block)
        case .removeBlock(let block):
            removeBlock(block)
        case .tapHashtag:
            state.recentCustomTags = Array(dependency.wishRepository.fetchRecentCustomTags().prefix(Self.recentTagLimit))
            state.sheet = .hashtag
        case .pickPhotos(let images):
            addPhotos(images)
        case .pickPhotoFailed:
            route = .toast(WishPhotoStorageError.invalidImage.localizedDescription)
        case .loadingPhotos(let isLoading):
            state.isLoadingPhotos = isLoading
        case .tapAddPhoto:
            presentPhotoPicker(isAddingMore: true)
        case .removePhoto(let id):
            removePhoto(id: id)
        case .movePhoto(let id, let targetId):
            guard !isSaving, !hasFinished else { return }
            state.photos.move(id: id, to: targetId)
        case .sealLetter(let text):
            state.letter = WishFormLetter(text: text, sealedAt: nil)
            state.sheet = nil
        case .tapLetter:
            route = .rewriteLetterAlert
        case .confirmRewriteLetter:
            presentLetterSheet()
        case .tapPhotoTextTitle(let title):
            fillTitleFromPhotoText(title)
        case .tapPhotoAICategory:
            applyPhotoAICategory()
        case .tapCaptureBatch:
            guard isCaptureBatchEntryVisible, !hasFinished else { return }
            sendClickLog(objectType: .button, objectId: .captureBatchEntry)
            route = .captureBatchPicker
        case .pickCaptureBatchPhotos(let images):
            presentCaptureBatchSheet(images: images)
        case .finishCaptureBatch(let saved):
            finishCaptureBatch(saved: saved)
        case .tapCompanions:
            presentCompanionSheet()
        case .setCompanions(let companions):
            state.companions = companions
        case .tapPhotoTextAmount:
            fillAmountFromPhotoText()
        case .tapAddBudgetItem:
            addBudgetItem()
        case .inputBudgetItemTitle(let id, let title):
            updateBudgetItem(id: id) { $0.title = String(title.prefix(WishBudgetItem.titleMaxLength)) }
        case .inputBudgetItemAmount(let id, let text):
            let input = AmountFormatter.input(text, currency: state.currency)
            updateBudgetItem(id: id) { item in
                item.amountText = input.text
                item.amount = input.amount
            }
        case .deleteBudgetItem(let id):
            state.budgetItems.removeAll { $0.id == id }
            syncBudgetTotal()
        }
    }

    // MARK: 캡처 여러 장 (GH-183)

    private func presentCaptureBatchSheet(images: [Data]) {
        // 원본을 읽는 사이 제목을 적었거나 다른 시트를 열었으면 늦게 온 사진은 버린다
        guard !hasFinished, isCaptureBatchEntryVisible, state.sheet == nil else { return }
        guard !images.isEmpty else {
            route = .toast(WishPhotoStorageError.invalidImage.localizedDescription)
            return
        }
        let sheet = CaptureBatchViewModel(
            config: .init(images: images, category: state.category, currency: state.currency),
            dependency: .init(
                wishRepository: dependency.wishRepository,
                photoStorage: dependency.photoStorage,
                photoTextRecognizer: dependency.photoTextRecognizer,
                photoWishRecognizer: dependency.photoWishRecognizer,
                photoAITimeout: dependency.photoAITimeout,
                logManager: dependency.logManager,
                randomEmoji: dependency.randomEmoji,
                now: dependency.now
            )
        )
        sheet.onFinish = { [weak self] saved in
            self?.send(.finishCaptureBatch(saved))
        }
        state.sheet = .captureBatch(sheet)
    }

    /// 닫았으면 문서로 돌아오고, 담았으면 적던 문서는 두고 화면을 닫는다 (R-6, R-7)
    private func finishCaptureBatch(saved: [Wish]) {
        state.sheet = nil
        guard !hasFinished, let summary = CaptureBatchSummary(saved: saved, writeCategory: state.category) else { return }
        hasFinished = true
        linkPreviewTask?.cancel()
        photoAITask?.cancel()
        route = .finishCaptureBatch(summary)
    }

    // MARK: 블록 (GH-70)

    private func tapChip(_ block: WishDocumentBlock) {
        guard isAvailable(block) else { return }
        dependency.logManager.sendEvent(event: ClickEvent(
            screen: screenName,
            objectType: .button,
            objectId: .addBlock,
            extraParameters: [.block: block.rawValue]
        ))
        switch block {
        case .date:
            send(.tapDate)
        case .notification:
            state.isNotificationEnabled = true
            if state.notifications.isEmpty {
                state.notifications = [SeepNotification()]
            }
        case .memo:
            state.revealedBlocks.insert(.memo)
            route = .focus(.memo)
        case .link:
            state.revealedBlocks.insert(.link)
            route = .focus(.link)
        case .targetAmount:
            state.revealedBlocks.formUnion([.targetAmount, .budget])
            route = .focus(.targetAmount)
        case .budget:
            // 빈 항목 한 줄을 펼치고 이름 칸에 커서를 둔다 (GH-181 R-2)
            state.revealedBlocks.formUnion([.targetAmount, .budget])
            if state.budgetItems.isEmpty {
                let row = WishFormBudgetItem()
                state.budgetItems = [row]
                route = .focus(.budgetItemTitle(row.id))
            }
        case .steps:
            state.revealedBlocks.insert(.steps)
            send(.tapAddStep)
        case .place:
            send(.tapPlace)
        case .photo:
            presentPhotoPicker(isAddingMore: false)
        case .letter:
            presentLetterSheet()
        case .companion:
            presentCompanionSheet()
        }
    }

    private func presentCompanionSheet() {
        let sheet = CompanionSheetViewModel(
            config: .init(selected: state.companions),
            dependency: .init(wishRepository: dependency.wishRepository, logManager: dependency.logManager)
        )
        sheet.onFinish = { [weak self] companions in
            self?.send(.setCompanions(companions))
        }
        state.sheet = .companion(sheet)
    }

    /// 다시 쓰기도 빈 칸에서 시작한다 (GH-61 R-4)
    private func presentLetterSheet() {
        let sheet = FutureLetterViewModel(dependency: .init(logManager: dependency.logManager))
        sheet.onSeal = { [weak self] text in
            self?.send(.sealLetter(text))
        }
        state.sheet = .letter(sheet)
    }

    private func removeBlock(_ block: WishDocumentBlock) {
        switch block {
        case .date:
            // 알림은 날짜가 있어야 한다 — 같이 끈다 (R-7)
            state.isDeadlineEnabled = false
            state.deadline = nil
            state.deadlineKind = .date
            state.isDeadlineTentative = false
            state.deadlineError = nil
            state.isNotificationEnabled = false
            state.sheet = nil
        case .notification:
            state.isNotificationEnabled = false
            state.notifications = [SeepNotification()]
        case .memo:
            state.memo = ""
            state.memoError = nil
        case .steps:
            state.steps = []
        case .link:
            updateLink(text: "")
        case .targetAmount, .budget:
            // 목표 금액·예산은 같은 값이다. 지우면 항목 전부와 목표 금액을 지운다 — 모은 돈 기록은 남는다 (GH-181 R-3)
            state.targetAmount = 0
            state.targetAmountText = ""
            // 갖고 싶어요에서 목표 금액을 지울 때는 숨겨 둔 예산 항목을 남긴다 — 보이지 않는 것을 지우지 않는다 (R-6)
            if block == .budget || state.category != .wantToGet {
                state.budgetItems = []
            }
            state.revealedBlocks.subtract([.targetAmount, .budget])
        case .place:
            state.place = nil
        case .photo:
            state.photos.removeAll()
            // 칩만 지우고 이미 채운 값은 그대로 둔다 (GH-144 R-6)
            clearPhotoText()
        case .letter:
            state.letter = nil
        case .companion:
            state.companions = []
        }
        state.revealedBlocks.remove(block)
    }

    // MARK: 사진 (GH-206)

    private func presentPhotoPicker(isAddingMore: Bool) {
        guard !state.isLoadingPhotos else {
            route = .toast(Strings.PhotoAlbum.loading)
            return
        }
        // 이름만 10개 있고 이 기기에 파일이 없어 블록이 숨어 있다. 못 받은 사진을 지울 수 있게 줄을 꺼낸다
        if state.photos.isFull, !isRevealed(.photo) {
            state.revealedBlocks.insert(.photo)
            return
        }
        guard !state.photos.isFull else {
            route = .toast(WishPhotoEditViewModel.limitMessage)
            return
        }
        isAddingMorePhotos = isAddingMore
        route = .photoPicker
    }

    /// 고른 순서대로 뒤에 붙인다. 남은 장수를 넘으면 들어가는 만큼만 붙이고 안내한다 (R-2)
    private func addPhotos(_ images: [Data]) {
        // 사진을 읽는 사이 저장·닫기를 눌렀으면 늦게 온 사진은 버린다
        guard !isSaving, !hasFinished else { return }
        let isFirst = !isRevealed(.photo)
        let added = state.photos.add(images, atFront: isFirst)
        if !added.isEmpty {
            state.revealedBlocks.insert(.photo)
        }
        if isAddingMorePhotos, !added.isEmpty {
            dependency.logManager.sendEvent(event: ClickEvent(
                screen: screenName,
                objectType: .button,
                objectId: .addMorePhotos,
                extraParameters: [.count: added.count]
            ))
        }
        isAddingMorePhotos = false
        // 글자·AI 는 사진이 없던 문서에 처음 붙인 사진 한 장만 읽는다. 더한 사진마다 제목·금액 제안이 바뀌지 않게
        if isFirst, let photo = added.first, case .picked(let data) = photo.source {
            recognizePhotoText(data)
            recognizedPhotoId = photo.id
        }
        if added.count < images.count {
            route = .toast(WishPhotoEditViewModel.limitMessage)
        }
    }

    private func removePhoto(id: String) {
        guard !isSaving, !hasFinished else { return }
        state.photos.remove(id: id)
        if id == recognizedPhotoId { clearPhotoText() }
        if state.photos.isEmpty { state.revealedBlocks.remove(.photo) }
    }

    /// 저금 기록이 있으면 통화를 바꾸지 않는다. 기록 금액의 뜻이 바뀌기 때문이다 (GH-103 R-18)
    private func selectCurrency(_ currency: String) {
        guard !state.isCurrencyLocked else {
            route = .toast(Strings.Write.TargetAmount.currencyLocked)
            return
        }
        guard currency != state.currency, AmountFormatter.supportedCurrencies.contains(currency) else { return }
        state.currency = currency
        // 소수 자릿수가 달라지므로 칸의 글자를 새 통화로 다시 읽는다
        let input = AmountFormatter.input(state.targetAmountText, currency: currency)
        state.targetAmountText = input.text
        state.targetAmount = input.amount
        rereadBudgetItems(currency: currency)
        syncBudgetTotal()
    }

    // MARK: 예산 (GH-181)

    /// 통화가 바뀌면 항목 금액 글자도 새 통화의 소수 자릿수로 다시 읽는다. 갖고 싶어요에서 숨겨 둔 항목도 같은 통화로 저장되므로 같이 맞춘다
    private func rereadBudgetItems(currency: String) {
        for index in state.budgetItems.indices {
            let itemInput = AmountFormatter.input(state.budgetItems[index].amountText, currency: currency)
            state.budgetItems[index].amountText = itemInput.text
            state.budgetItems[index].amount = itemInput.amount
        }
    }

    private func addBudgetItem() {
        guard state.isAddBudgetItemEnabled else { return }
        dependency.logManager.sendEvent(event: ClickEvent(
            screen: screenName,
            objectType: .button,
            objectId: .addBudgetItem,
            extraParameters: [.category: state.category.rawValue]
        ))
        let row = WishFormBudgetItem()
        state.budgetItems.append(row)
        route = .focus(.budgetItemTitle(row.id))
    }

    private func updateBudgetItem(id: String, _ change: (inout WishFormBudgetItem) -> Void) {
        guard let index = state.budgetItems.firstIndex(where: { $0.id == id }) else { return }
        change(&state.budgetItems[index])
        syncBudgetTotal()
    }

    /// 저장할 항목이 있으면 합계 칸(목표 금액)을 항목 합으로 맞춘다. 항목이 모두 빠지면 마지막 합계를 남겨 직접 고치게 한다 (R-2)
    private func syncBudgetTotal() {
        guard state.isBudgetTotalAuto else { return }
        // 항목이 있으면 그 합계가 저장되므로 블록도 보인다 — 갖고 싶어요에서 목표 금액만 지우고 돌아온 경우 (R-6)
        state.revealedBlocks.formUnion([.targetAmount, .budget])
        let total = WishBudgetItem.total(state.savableBudgetItems)
        state.targetAmount = total
        state.targetAmountText = AmountFormatter.inputText(from: total, currency: state.currency)
    }

    /// 저장할 목표 금액. 가고·하고는 항목이 있으면 항목 합계, 없으면 직접 적은 합계 (GH-181 R-2, R-6)
    private var targetAmountToSave: Int {
        state.isBudgetTotalAuto ? WishBudgetItem.total(state.savableBudgetItems) : state.targetAmount
    }

    private var draft: WishFormDraft {
        WishFormDraft(
            emoji: state.emoji,
            category: state.category,
            title: state.title,
            deadline: state.isDeadlineEnabled ? state.deadline : nil,
            deadlineKind: state.isDeadlineEnabled ? state.deadlineKind : .date,
            notifications: state.isNotificationEnabled ? state.notifications : [],
            memo: state.memo,
            steps: state.steps,
            targetAmount: state.targetAmount,
            currency: state.currency,
            linkText: state.linkText,
            place: state.place,
            photos: state.photos.photos,
            letter: state.letter,
            tags: state.tagSelection.tags,
            companions: state.companions,
            budgetItems: state.budgetItems
        )
    }

    // MARK: 입력

    private func handleAppear() {
        if !isEditMode, !dependency.userDefaults.getRandomEmojiTooltipIsShow() {
            state.isTooltipVisible = true
            dependency.userDefaults.setRandomEmojiTooltipIsShow(isShown: true)
        }
        if isReceivedHowTo, !hasSentReceivedHowToImpression {
            hasSentReceivedHowToImpression = true
            dependency.logManager.sendEvent(event: ImpressionEvent(screen: screenName, objectType: .card, objectId: .receivedHowTo))
        }
        // 수정: 저장된 링크의 미리보기를 캐시에서 먼저 찾는다 (GH-29 R-5)
        if case .edit(let wish) = config.mode, let link = state.link.link {
            loadStoredPreview(wishId: wish.id, link: link)
        }
    }

    private func inputTitle(_ title: String) {
        // 18자를 넘게 들어오면 자르고, 18자에 닿으면 안내한다 (레거시 shouldChangeCharacters)
        // 친구가 보낸 더 긴 제목은 한 글자만 고쳐도 뒤가 잘리지 않게 그 길이까지 둔다 (GH-221)
        let maxLength = max(Self.titleMaxLength, config.howTo?.title.count ?? 0)
        let limited = String(title.prefix(maxLength))
        state.title = limited
        state.titleError = title.count >= maxLength ? Strings.writeErrorMaxLengthTitle : nil
        updateButtonState()
    }

    /// 기간을 고르면 그 기간의 마지막 날을 마감으로 넣고 시트를 닫는다. 날짜 정하기는 달력을 연다 (GH-118 R-2, R-3)
    private func selectDeadlineOption(_ option: WishDeadlineOption) {
        dependency.logManager.sendEvent(event: ClickEvent(
            screen: screenName,
            objectType: .button,
            objectId: .selectDeadlineKind,
            extraParameters: [.type: option.rawValue]
        ))
        state.isDeadlineTentative = false
        switch option {
        case .date:
            // 종류는 달력에서 날짜를 실제로 고를 때(inputDeadline) 날짜로 바뀐다 — 달력을 열고 닫기만 하면 기간 기한이 그대로다
            state.isDeadlineEnabled = true
            if state.deadline == nil {
                state.deadline = dependency.now().endOfDay
            }
            state.deadlineError = nil
            state.sheet = .datePicker
        case .month, .year, .nextYear:
            state.isDeadlineEnabled = true
            state.deadline = option.deadlineKind.periodEnd(from: dependency.now())
            state.deadlineKind = option.deadlineKind
            state.deadlineError = nil
            state.sheet = nil
        case .someday:
            // 날짜 없애기와 같다 — 알림도 같이 꺼진다 (GH-70 R-7)
            removeBlock(.date)
        }
    }

    private func toggleNotification(_ isEnabled: Bool) {
        guard state.isDeadlineEnabled else {
            state.isNotificationEnabled = false
            route = .toast(Strings.WishForm.notificationRequiresDate)
            return
        }
        state.isNotificationEnabled = isEnabled
    }

    private func inputCustomHashtag(_ text: String) {
        state.customTagInput = String(text.prefix(Self.customHashtagMaxLength))
        state.tagError = text.count >= Self.customHashtagMaxLength ? Strings.writeErrorMaxLengthHashtag : nil
    }

    /// 친 글자를 태그 칩으로 넣는다. 최대 개수면 글자를 남기고 안내한다 (GH-136 R-2)
    private func commitCustomTagInput() {
        guard !state.customTagInput.isEmpty else { return }
        if addTag(state.customTagInput) {
            state.customTagInput = ""
        }
    }

    /// 직접 입력·추천 태그를 넣는다. 최대 개수라 못 넣었으면 false
    @discardableResult
    private func addTag(_ text: String) -> Bool {
        switch state.tagSelection.addCustom(text) {
        case .added, .duplicate, .empty:
            state.tagError = nil
            return true
        case .full:
            state.tagError = Strings.WishDocument.HashtagSheet.maxCountFormat(WishTagSelection.maxCount)
            return false
        }
    }

    // MARK: 단계 (GH-5)

    private func addStep(title: String) {
        guard state.isAddStepEnabled else {
            route = .toast(Strings.Detail.Step.Toast.maxCount)
            return
        }
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return }
        guard trimmedTitle.count <= WishStep.maxTitleLength else {
            route = .toast(Strings.Detail.Step.Toast.maxLength)
            return
        }
        state.steps.append(WishStep(title: trimmedTitle, order: state.steps.count))
        sendClickLog(objectType: .button, objectId: .addStep)
    }

    private func deleteStep(index: Int) {
        guard state.steps.indices.contains(index) else { return }
        let removedId = state.steps[index].id
        state.steps = state.steps
            .filter { $0.id != removedId }
            .enumerated()
            .map { order, step in WishStep(id: step.id, title: step.title, isDone: step.isDone, order: order) }
    }

    // MARK: 링크 (GH-29)

    private func updateLink(text: String) {
        let previousLink = state.link.link
        let link = WishLinkInput(text: text)
        state.linkText = text
        state.link = link
        state.linkError = link == .invalid ? Strings.Write.Link.errorInvalid : nil
        updateButtonState()

        guard let validLink = link.link else {
            linkPreviewTask?.cancel()
            state.linkPreview = .hidden
            return
        }
        // 같은 링크에 공백만 붙었다 지워진 경우는 다시 부르지 않는다
        guard validLink != previousLink || state.linkPreview == .hidden else { return }
        state.linkPreview = .loading(domain: WishLinkInput.domain(of: validLink))
        schedulePreview(link: validLink)
    }

    private func schedulePreview(link: String) {
        linkPreviewTask?.cancel()
        guard let delay = dependency.linkPreviewDelay else {
            fetchPreview(link: link)
            return
        }
        linkPreviewTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self, self.state.link.link == link else { return }
            self.fetchPreview(link: link)
        }
    }

    /// 수정: 캐시에 같은 링크가 있으면 네트워크 없이 보여준다 (GH-29 R-5)
    private func loadStoredPreview(wishId: String, link: String) {
        if let cached = dependency.linkPreviewCache.preview(wishId: wishId), cached.link == link {
            showPreview(.loaded(cached))
            return
        }
        state.linkPreview = .loading(domain: WishLinkInput.domain(of: link))
        fetchPreview(link: link)
    }

    private func fetchPreview(link: String) {
        dependency.linkMetadataProvider.fetchPreview(link: link) { [weak self] preview in
            guard let self else { return }
            // 응답이 오기 전에 링크가 바뀌었으면 버린다 (GH-29 R-3)
            guard self.state.link.link == link else { return }
            if let preview {
                self.showPreview(.loaded(preview))
            } else {
                self.showPreview(.failed(domain: WishLinkInput.domain(of: link)))
            }
        }
    }

    private func showPreview(_ preview: WishFormLinkPreview) {
        state.linkPreview = preview
        // 작성·수정 중 미리보기 카드가 처음 뜰 때 한 번만 (GH-29 TC-11)
        guard !hasSentLinkPreviewImpression else { return }
        hasSentLinkPreviewImpression = true
        dependency.logManager.sendEvent(event: ImpressionEvent(
            screen: screenName,
            objectType: .card,
            objectId: .wishLinkPreview
        ))
    }

    // MARK: 사진 속 글자 (GH-144)

    /// 새로 고른 사진만 읽는다. 저장된 사진을 열 때는 읽지 않는다 (R-1).
    /// 기기 안 AI 를 쓸 수 있으면 글자를 읽지 않고 모델이 사진을 본다 — 판정은 사진을 고를 때마다 다시 한다 (GH-197 R-1, R-2)
    private func recognizePhotoText(_ data: Data) {
        clearPhotoText()
        let requestId = photoTextRequestId
        if dependency.photoWishRecognizer.isAvailable {
            analyzePhotoWithAI(data, requestId: requestId)
            return
        }
        dependency.photoTextRecognizer.recognizeText(imageData: data) { [weak self] lines in
            guard let self, self.photoTextRequestId == requestId else { return }
            let suggestion = PhotoTextSuggester.suggest(lines: lines, currentCurrency: self.state.currency)
            self.state.photoTextTitles = Self.photoTextChipTitles(suggestion.titles)
            self.state.photoTextAmount = suggestion.amount
            self.sendPhotoTextImpressionIfNeeded()
        }
    }

    /// 칩 글자 = 채울 글자. 제목 칸이 18자까지라 칩도 앞 18자로 보여 준다 (TC-12)
    private static func photoTextChipTitles(_ titles: [String]) -> [String] {
        var chips: [String] = []
        for title in titles {
            let chip = String(title.prefix(titleMaxLength)).trimmingCharacters(in: .whitespaces)
            if !chip.isEmpty, !chips.contains(chip) { chips.append(chip) }
        }
        return chips
    }

    private func clearPhotoText() {
        photoTextRequestId += 1
        recognizedPhotoId = nil
        hasSentPhotoTextImpression = false
        state.photoTextTitles = []
        state.photoTextAmount = nil
        photoAITask?.cancel()
        photoAITask = nil
        state.isPhotoAIAnalyzing = false
        state.isPhotoAISuggestion = false
        state.photoAICategory = nil
        // 사진을 빼거나 바꾸면 앞 사진의 AI 제안은 저장 로그에서도 뺀다
        photoAISaveLog = nil
    }

    // MARK: 기기 안 AI 사진 알아보기 (GH-197)

    /// 화면을 막지 않는다. 제목 칸 옆 진행 표시만 두고 그사이 직접 적어도 된다 (R-9)
    private func analyzePhotoWithAI(_ data: Data, requestId: Int) {
        state.isPhotoAIAnalyzing = true
        let recognizer = dependency.photoWishRecognizer
        let timeout = dependency.photoAITimeout
        let category = state.category
        let currency = state.currency
        photoAITask = Task { @MainActor [weak self] in
            let outcome = await PhotoWishAnalysis.run(
                recognizer: recognizer,
                imageData: data,
                timeout: timeout,
                fallbackCategory: category,
                currency: currency,
                titleMaxLength: Self.titleMaxLength
            )
            self?.applyPhotoAI(outcome, requestId: requestId)
        }
    }

    /// 제목이 비어 있으면 1순위로 채우고, 적고 있으면 덮지 않고 칩으로만 (R-10). 실패면 진행 표시만 사라진다 (R-5)
    private func applyPhotoAI(_ outcome: PhotoWishAnalysisOutcome, requestId: Int) {
        sendPhotoAIAnalyzeLog(outcome)
        // 사진을 빼거나 바꿨으면 늦게 온 결과는 버린다 (R-11)
        guard photoTextRequestId == requestId, !hasFinished else { return }
        state.isPhotoAIAnalyzing = false
        guard let suggestion = outcome.suggestion else { return }
        state.isPhotoAISuggestion = true
        state.photoAICategory = suggestion.category
        state.photoTextAmount = suggestion.amount
        var saveLog = PhotoAISaveLog(category: suggestion.category)
        if state.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            inputTitle(suggestion.titles[0])
            state.titleError = nil
            saveLog.filledTitle = state.title
        } else {
            state.photoTextTitles = suggestion.titles
        }
        photoAISaveLog = saveLog
        sendPhotoTextImpressionIfNeeded()
    }

    /// 사진을 보고 고른 카테고리로 바꾼다. 갖고 싶어요가 아니게 되면 금액 칩은 GH-144 규칙대로 숨는다 (R-10)
    private func applyPhotoAICategory() {
        guard let category = state.photoAICategoryChip else { return }
        send(.selectCategory(category))
    }

    private func sendPhotoAIAnalyzeLog(_ outcome: PhotoWishAnalysisOutcome) {
        dependency.logManager.sendEvent(event: CustomEvent(
            screen: screenName,
            name: .photoAiAnalyze,
            extraParameters: [
                .result: outcome.result.rawValue,
                .durationMs: outcome.durationMs,
                .hasPrice: outcome.suggestion?.amount != nil
            ]
        ))
    }

    /// 저장 클릭에 붙일 `ai_title`·`ai_category`. AI 제안이 없었으면 빈 값 (GH-197 트래킹)
    private var photoAISaveParameters: [ParameterName: Any] {
        guard let log = photoAISaveLog else { return [:] }
        return [.aiTitle: log.titleValue(current: state.title), .aiCategory: log.categoryValue(current: state.category)]
    }

    /// 제목이 비어 있지 않아도 바꾼다 — 사용자가 눌렀으니까 (R-4)
    private func fillTitleFromPhotoText(_ title: String) {
        guard state.photoTextTitles.contains(title) else { return }
        inputTitle(title)
        // 칩은 이미 18자 안으로 잘라 두었다 — 직접 치다 닿은 게 아니라 최대 길이 안내는 띄우지 않는다
        state.titleError = nil
        state.photoTextTitles = []
        if state.isPhotoAISuggestion { photoAISaveLog?.filledTitle = state.title }
        didFillFromPhotoText(kind: "title")
    }

    /// 목표 금액 블록을 열고(열려 있으면 값만) 금액·통화를 넣는다 (R-5)
    private func fillAmountFromPhotoText() {
        guard let found = state.photoTextAmountChip else { return }
        // 예산 블록과 같은 목표 금액을 쓰므로 같이 펼친다 — 가고·하고로 바꿔도 넣은 금액이 보이게 (GH-181 R-10)
        state.revealedBlocks.formUnion([.targetAmount, .budget])
        if found.currency != state.currency {
            state.currency = found.currency
            rereadBudgetItems(currency: found.currency)
        }
        state.targetAmount = found.amount
        state.targetAmountText = AmountFormatter.inputText(from: found.amount, currency: found.currency)
        state.photoTextAmount = nil
        didFillFromPhotoText(kind: "amount")
    }

    private func didFillFromPhotoText(kind: String) {
        dependency.logManager.sendEvent(event: ClickEvent(
            screen: screenName,
            objectType: .button,
            objectId: .fillFromPhotoText,
            extraParameters: [.kind: kind]
        ))
        route = .toast(Strings.WishDocument.PhotoText.filled)
    }

    private func sendPhotoTextImpressionIfNeeded() {
        guard !hasSentPhotoTextImpression, state.isPhotoTextSuggestionVisible else { return }
        hasSentPhotoTextImpression = true
        dependency.logManager.sendEvent(event: ImpressionEvent(
            screen: screenName,
            objectType: .card,
            objectId: .photoTextSuggestion,
            extraParameters: [.titleCount: state.photoTextTitles.count, .hasAmount: state.photoTextAmountChip != nil]
        ))
    }

    // MARK: 저장

    private func updateButtonState() {
        state.saveButtonState = validatedButtonState()
    }

    private func validatedButtonState() -> WishFormSaveButtonState {
        let isBlocked = state.title.isEmpty || state.link.blocksSave(category: state.category)
        guard isBlocked else { return .active }
        return isEditMode ? .more : .initial
    }

    private func save() {
        // 고른 사진을 쓰는 중에 또 누르면 아무것도 바꾸지 않는다
        guard !isSaving else { return }
        guard !state.isLoadingPhotos else {
            route = .toast(Strings.PhotoAlbum.loading)
            return
        }
        // 시트를 거치지 않고 저장해도 치다 만 태그를 잃지 않게 넣는다 (GH-136 R-2)
        commitCustomTagInput()
        guard validate() else { return }

        let wishId: String
        switch config.mode {
        case .add: wishId = UUID().uuidString
        case .edit(let original): wishId = original.id
        }
        // 고른 사진은 파일로 먼저 쓰고 그 이름으로 위시를 저장한다 (GH-61 R-11, GH-36 R-3)
        let writer = WishPhotoFileWriter(photoStorage: dependency.photoStorage)
        isSaving = true
        writer.write(state.photos.photos, wishId: wishId) { [weak self] result in
            guard let self else {
                if case .success(let output) = result { writer.delete(output.newFileNames) }
                return
            }
            isSaving = false
            switch result {
            case .success(var output):
                // 여러 장을 쓰는 사이 제목을 지웠을 수 있다. 그대로 저장하지 않고 다시 확인한다
                guard validate() else {
                    writer.delete(output.newFileNames)
                    return
                }
                output.fileNames = mergedWithLatest(output.fileNames)
                finishSave(wishId: wishId, photos: output, writer: writer)
            case .failure(let error):
                route = .toast(error.localizedDescription)
            }
        }
    }

    /// 저장할 수 있는 입력인지. 아니면 칸마다 안내를 띄우고 키보드를 내린다
    private func validate() -> Bool {
        var hasError = false
        if state.title.isEmpty {
            state.titleError = Strings.writeErrorTitleEmpty
            hasError = true
        }
        if state.isDeadlineEnabled && state.deadline == nil {
            state.deadlineError = Strings.writeErrorDateEmpty
            hasError = true
        }
        // 링크 형식 안내는 링크 칸이 이미 보여준다 (GH-29 R-2)
        guard !hasError, !state.link.blocksSave(category: state.category) else {
            route = .dismissKeyboard
            return false
        }

        // 같이 이루는 싶의 제목·단계는 상대에게 보인다. 저장하기 전에 거른다 (GH-201)
        if case .edit(let original) = config.mode, original.together?.isSharing == true,
           ([state.title] + state.steps.map(\.title)).contains(where: TogetherText.hasForbiddenWord) {
            route = .toast(Strings.Together.Error.forbiddenText)
            return false
        }
        return true
    }

    /// 고치는 사이 다른 기기의 사진이 동기화됐을 수 있어 지금 저장돼 있는 이름과 합친다 (GH-206 TC-12)
    private func mergedWithLatest(_ fileNames: [String]) -> [String] {
        guard case .edit(let original) = config.mode else { return fileNames }
        return WishPhotoMerge.merge(
            edited: fileNames,
            initial: original.photoFileNames,
            latest: dependency.wishRepository.fetchWish(id: original.id)?.photoFileNames
        )
    }

    private func finishSave(wishId: String, photos: WishPhotoFileWriter.Output, writer: WishPhotoFileWriter) {
        let saved: Wish?
        switch config.mode {
        case .add:
            saved = addWish(id: wishId, photoFileNames: photos.fileNames)
        case .edit(let original):
            saved = updateWish(original: original, photoFileNames: photos.fileNames)
        }
        guard let saved else {
            // 위시에 붙이지 못한 파일은 남기지 않는다 (GH-36 R-3)
            writer.delete(photos.newFileNames)
            return
        }
        if !photos.newFileNames.isEmpty {
            dependency.logManager.sendEvent(event: CustomEvent(screen: screenName, name: .savePhoto))
        }
        // 뺀 사진 파일은 저장이 끝난 뒤 지운다 (GH-61 R-11)
        if case .edit(let original) = config.mode {
            writer.delete(original.photoFileNames.filter { !photos.fileNames.contains($0) })
        }
        finish(saved)
    }

    private func finish(_ wish: Wish?) {
        guard !hasFinished else { return }
        hasFinished = true
        linkPreviewTask?.cancel()
        photoAITask?.cancel()
        route = .finish(wish)
    }

    /// 편지 저장 값. 이번에 봉인한 편지는 저장 시각이 봉인일이다 (GH-61 R-11)
    private var letterToSave: (text: String, sealedAt: Date?) {
        guard let letter = state.letter else { return ("", nil) }
        return (letter.text, letter.sealedAt ?? dependency.now())
    }

    private func addWish(id: String, photoFileNames: [String]) -> Wish? {
        let letter = letterToSave
        let wish = Wish(
            id: id,
            emoji: state.emoji.isEmpty ? dependency.randomEmoji() : state.emoji,
            category: state.category,
            title: state.title,
            endDate: state.isDeadlineEnabled ? state.deadline : nil,
            deadlineKind: state.isDeadlineEnabled ? state.deadlineKind : .date,
            notifications: state.isNotificationEnabled ? state.notifications : [],
            steps: state.steps,
            // 세 카테고리 모두 목표 금액을 쓴다. 가고·하고는 예산 합계 (GH-181 R-1)
            targetAmount: targetAmountToSave,
            currency: state.currency,
            memo: state.memo,
            tags: state.tagSelection.tags,
            companions: state.companions,
            // 새로 적다가 갖고 싶어요로 바꿨으면 적던 항목은 저장하지 않는다 (GH-181 R-10)
            budgetItems: state.category == .wantToGet ? [] : state.savableBudgetItems,
            // 다른 카테고리로 바꿨으면 링크도 버린다 (GH-29 R-1)
            link: state.link.storedLink(category: state.category),
            // 다른 카테고리로 바꿨으면 골랐던 장소는 버린다 (GH-31 R-1)
            place: state.category == .wantToGo ? state.place : nil,
            photoFileName: photoFileNames.first ?? "",
            morePhotoFileNames: Array(photoFileNames.dropFirst()),
            futureLetter: letter.text,
            futureLetterSealedAt: letter.sealedAt,
            previousWishId: config.previousWishId,
            createdAt: dependency.now()
        )

        switch dependency.wishRepository.addWish(wish) {
        case .success(let saved):
            dependency.notificationManager.reserveNotifications(wish: saved)
            dependency.logManager.sendEvent(event: ClickEvent(
                screen: .write,
                objectType: .button,
                objectId: .write,
                extraParameters: [.hasTargetAmount: saved.targetAmount > 0, .tagCount: saved.tags.count]
                    .merging(photoAISaveParameters) { $1 }
            ))
            if config.previousWishId != nil {
                sendClickLog(objectType: .button, objectId: .saveChainedWish)
            }
            if isReceivedHowTo {
                dependency.logManager.sendEvent(event: ClickEvent(
                    screen: screenName,
                    objectType: .button,
                    objectId: .saveReceivedHowTo,
                    extraParameters: [.count: saved.steps.count]
                ))
            }
            return saved
        case .failure(let error):
            route = .toast(error.localizedDescription)
            return nil
        }
    }

    private func updateWish(original: Wish, photoFileNames: [String]) -> Wish? {
        let letter = letterToSave
        let wish = Wish(
            id: original.id,
            emoji: state.emoji.isEmpty ? dependency.randomEmoji() : state.emoji,
            category: state.category,
            title: state.title,
            endDate: state.isDeadlineEnabled ? state.deadline : nil,
            deadlineKind: state.isDeadlineEnabled ? state.deadlineKind : .date,
            finishDate: original.finishDate,
            notifications: state.isNotificationEnabled ? state.notifications : [],
            steps: state.steps,
            // 카테고리를 바꿔도 목표 금액·모은 돈은 남는다 (GH-181 R-6)
            targetAmount: targetAmountToSave,
            currency: state.currency,
            savings: original.savings,
            memo: state.memo,
            tags: state.tagSelection.tags,
            companions: state.companions,
            // 갖고 싶어요로 바꿔도 항목은 지우지 않고 숨긴다 (GH-181 R-6)
            budgetItems: state.savableBudgetItems,
            isSuccess: original.isSuccess,
            finishNote: original.finishNote,
            finishFeeling: original.finishFeeling,
            // 옮겨 간 카테고리의 고정 3개 제한을 넘지 않도록, 카테고리를 바꾸면 고정을 푼다 (GH-33 R-9)
            pinnedAt: state.category == original.category ? original.pinnedAt : nil,
            // 다른 카테고리로 바꿨으면 링크는 빈 문자열로 저장한다 (GH-29 R-1)
            link: state.link.storedLink(category: state.category),
            // 홈이 돌려받은 위시로 잠든 위시 카드를 다시 판단한다 (GH-30 R-2)
            lastCheckedAt: dependency.now(),
            // 수정 폼은 장소를 바꾸지 않는다 (GH-31 R-10). 사진·편지는 문서 블록 값 (GH-61 R-11)
            place: original.place,
            photoFileName: photoFileNames.first ?? "",
            morePhotoFileNames: Array(photoFileNames.dropFirst()),
            futureLetter: letter.text,
            futureLetterSealedAt: letter.sealedAt,
            previousWishId: original.previousWishId,
            // 수정 폼은 시작 상태를 바꾸지 않는다. 카테고리를 바꿔도 하는 중으로 남는다 (GH-143 R-7)
            startedAt: original.startedAt,
            // 적금 계획은 상세에서만 고친다. 저장소도 수정 폼 저장에서 계획 컬럼을 건드리지 않는다 (GH-121)
            savingPlan: original.savingPlan,
            createdAt: original.createdAt
        )

        switch dependency.wishRepository.updateWish(wish, original: original) {
        case .success(let saved):
            // 지운 알림까지 지우도록 수정 전 위시의 알림을 지우고 새로 예약한다
            dependency.notificationManager.cancelNotifications(wish: original)
            dependency.notificationManager.reserveNotifications(wish: saved)
            return saved
        case .failure(let error):
            route = .toast(error.localizedDescription)
            return nil
        }
    }

    private func sendClickLog(objectType: LogObjectType, objectId: LogObjectId) {
        dependency.logManager.sendEvent(event: ClickEvent(
            screen: screenName,
            objectType: objectType,
            objectId: objectId
        ))
    }
}

/// 버리기 확인에 쓰는 입력값 묶음
struct WishFormDraft: Equatable {
    /// 제목·카테고리·통화를 뺀 문서 내용 (GH-183 진입 줄 — 제목은 공백을 빼고 따로 본다)
    var content: WishFormDraft {
        WishFormDraft(
            emoji: emoji, category: .wantToDo, title: "", deadline: deadline, deadlineKind: deadlineKind,
            notifications: notifications, memo: memo, steps: steps, targetAmount: targetAmount, currency: "",
            linkText: linkText, place: place, photos: photos, letter: letter, tags: tags, companions: companions,
            budgetItems: budgetItems
        )
    }

    let emoji: String
    let category: Category
    let title: String
    let deadline: Date?
    let deadlineKind: DeadlineKind
    let notifications: [SeepNotification]
    let memo: String
    let steps: [WishStep]
    let targetAmount: Int
    let currency: String
    let linkText: String
    let place: WishPlace?
    let photos: [WishFormPhoto]
    let letter: WishFormLetter?
    let tags: [String]
    let companions: [WishCompanion]
    let budgetItems: [WishFormBudgetItem]
}
