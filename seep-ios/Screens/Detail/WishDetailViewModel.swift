// swiftlint:disable file_length - 개발 빌드 통합(temp/dev-20261129): 리뷰 중 PR 11개를 합쳐 길어짐. develop에는 PR별로 들어가며 그때 나눈다
import Foundation
import Observation

/// 상세를 어디서 열었는지. 이룬 싶 탭(완료 목록)에서 열면 수정 버튼이 없고 ⋯ 메뉴가 달라진다 (GH-59 R-8, R-9)
enum DetailMode: Equatable {
    case fromHome
    case fromFinish
}

extension WishDetailViewModel {
    enum Action: Equatable {
        /// 화면이 보일 때마다 저장소에서 위시를 다시 읽는다 (다른 화면·위젯에서 바뀌었을 수 있다)
        case onAppear
        /// 다른 곳에서 위시가 바뀌었다(`AppRouter.wishesChangedToken`). 아이패드 목록 열은 상세 onAppear 를 다시 부르지 않는다 (GH-134 R-7)
        case wishesChanged
        /// 상단 바 "수정" (R-8)
        case tapEdit
        /// 상단 바 ⋯ (R-9)
        case tapMore
        case selectMoreItem(DetailMoreMenu.Item)
        /// 삭제 확인 알럿에서 "삭제"
        case confirmDelete
        /// 완료 취소 확인 알럿에서 "취소할게요"
        case confirmCancelFinish
        /// 수정 화면에서 저장하고 돌아왔다 (R-11)
        case editFinished(Wish)
        /// 수정을 저장하지 않고 닫았다(취소·버리기) (GH-171)
        case editCancelled
        /// "이어지는 싶"의 다른 싶 줄 (GH-84 R-5)
        case tapChainWish(id: String)
        /// "누구랑" 사람 칩 → 사람별 모아보기 (GH-122 R-5)
        case tapCompanion(WishCompanion)
        /// 상태 줄 "시작했어요" (GH-143 R-2)
        case tapStart
        /// 상태 줄 "되돌리기" (GH-143 R-2)
        case tapUnstart
        /// 자동 시작 토스트의 "되돌리기". 시작 시각만 지우고 단계·저금은 그대로 둔다 (GH-143 R-3)
        case undoAutoStart
        /// 기간 지난 카드 "다음 기간으로 미루기" (GH-118 R-6, R-7)
        case tapPostponeDeadline
        /// 기간 지난 카드 "기한 없애기" (GH-118 R-6)
        case tapClearDeadline
        case routeHandled
    }

    enum Route: Equatable {
        case edit(Wish)
        case moreMenu([DetailMoreMenu.Item])
        case confirmDelete
        /// 이룬 날 사진이 있으면 확인 문구에 "이룬 날 사진도 지워져요"를 넣는다 (GH-153 R-9)
        case confirmCancelFinish(deletesFinishPhoto: Bool)
        case sharePhoto(Wish)
        /// 이룬 위시에 이어서 작성 화면을 연다 (GH-84 R-3)
        case chainedWrite(Wish)
        /// 체인의 다른 위시 상세로 간다 (GH-84 R-5)
        case wishDetail(id: String, isFinished: Bool)
        /// 사람별 모아보기로 간다 (GH-122 R-5)
        case companionWishes(WishCompanion)
        case errorAlert(String)
        /// 단계 체크·저금 기록으로 자동 시작했다. "되돌리기" 버튼이 있는 토스트를 띄운다 (GH-143 R-3)
        case autoStartToast(String)
        /// 미루기 결과 등 버튼 없는 토스트 (GH-118 R-7)
        case toast(String)
        /// 삭제·완료 취소 뒤, 또는 위시가 지워져 있으면 상세를 닫는다
        case close
    }

    /// 자동 시작을 부른 동작 (`auto_start_wish` 의 `trigger`)
    enum AutoStartTrigger: String {
        case step
        case saving
    }

    struct Config {
        let wishId: String
        let mode: DetailMode
    }

    struct State: Equatable {
        var wish: Wish?
        var summary: WishDetailSummary?
        var sections: [DetailSection] = []
        var letter: DetailLetter = .hidden
        /// 이어진 싶이 있을 때만 (GH-84 R-4, R-6)
        var chain: WishChain?
        /// 메타 줄 아래 상태 줄. nil 이면 그리지 않는다(시작 기록 없는 이룬 싶) (GH-143 R-2, R-6)
        var startStatus: WishStartStatus?
        /// 기간 기한이 지난 안 이룬 싶의 "아직 하고 싶어요?" 카드. nil 이면 그리지 않는다 (GH-118 R-6)
        var deadlineOver: DeadlineOverCard?
        /// 제자리에서 고치는 중. 그동안 "수정"이 또 와도 편집을 새로 열지 않는다 (GH-171)
        var isEditing = false
    }

    /// "아직 하고 싶어요?" 카드 (GH-118 R-6)
    struct DeadlineOverCard: Equatable {
        /// "이번 달 안으로 미루기" · "올해 안으로 미루기"
        let postponeTitle: String
    }

    struct Dependency {
        let wishRepository: WishRepository
        let notificationManager: NotificationManagerProtocol
        let logManager: LogManagerProtocol
        let preference: Preference
        let photoStorage: WishPhotoStorage
        let linkMetadataProvider: LinkMetadataProviding
        let linkPreviewCache: LinkPreviewCaching
        let calendarManager: CalendarManagerProtocol
        let nearbyAlertScheduler: NearbyAlertSchedulerProtocol
        let now: () -> Date
        let calendar: Calendar

        init(
            wishRepository: WishRepository = WishRepositoryImpl(),
            notificationManager: NotificationManagerProtocol = NotificationManager.shared,
            logManager: LogManagerProtocol = LogManager.shared,
            preference: Preference = .shared,
            photoStorage: WishPhotoStorage = WishPhotoStorageImpl.shared,
            linkMetadataProvider: LinkMetadataProviding = LinkMetadataProvider(),
            linkPreviewCache: LinkPreviewCaching = LinkPreviewCache.shared,
            calendarManager: CalendarManagerProtocol = CalendarManager.shared,
            nearbyAlertScheduler: NearbyAlertSchedulerProtocol = NearbyAlertScheduler.shared,
            now: @escaping () -> Date = Date.init,
            calendar: Calendar = .current
        ) {
            self.wishRepository = wishRepository
            self.notificationManager = notificationManager
            self.logManager = logManager
            self.preference = preference
            self.photoStorage = photoStorage
            self.linkMetadataProvider = linkMetadataProvider
            self.linkPreviewCache = linkPreviewCache
            self.calendarManager = calendarManager
            self.nearbyAlertScheduler = nearbyAlertScheduler
            self.now = now
            self.calendar = calendar
        }
    }
}

/// 위시 상세 = 읽는 문서 (GH-59 D2, GH-64 P2).
/// 문서 머리(제목·D-day·메타·메모)와 섹션 구성·상단 바·⋯ 메뉴·삭제·완료 취소를 맡고,
/// 섹션별 동작(단계 체크·모은 돈·링크·장소·사진·캘린더)은 섹션 ViewModel 이 맡아 바뀐 값을 돌려준다.
@Observable
// swiftlint:disable:next type_body_length - 개발 빌드 통합(temp/dev-20261129): 리뷰 중 PR 11개를 합쳐 길어짐. develop에는 PR별로 들어가며 그때 나눈다
final class WishDetailViewModel {
    let screenName: ScreenName = .wishDetail
    private(set) var state = State()
    private(set) var route: Route?

    private(set) var steps: DetailStepsViewModel?
    private(set) var savings: WishSavingsViewModel?
    private(set) var journal: WishJournalViewModel?
    private(set) var calendar: WishCalendarViewModel?
    private(set) var link: DetailLinkViewModel?
    private(set) var place: DetailPlaceViewModel?
    private(set) var photo: WishPhotoViewModel?
    private(set) var finishPhoto: WishFinishPhotoViewModel?
    private(set) var nearby: DetailNearbyViewModel?

    private let config: Config
    private let dependency: Dependency
    /// 자동 시작이 저장한 시작 시각. 토스트 "되돌리기"는 이 시작만 되돌린다(그사이 직접 다시 시작했으면 두기) (R-3)
    private var autoStartedAt: Date?
    /// 기간 지난 카드 노출 로그는 화면마다 한 번 (GH-118 트래킹)
    private var hasSentDeadlineOverImpression = false

    /// 홈에서 연 상세에서만 "수정"이 보인다 (R-8)
    var isEditVisible: Bool {
        config.mode == .fromHome
    }

    /// 홈에서 연 상세에서만 "시작했어요"·"되돌리기"를 누를 수 있다 (GH-143 R-2)
    var isStartEditable: Bool {
        config.mode == .fromHome
    }

    init(config: Config, dependency: Dependency = Dependency()) {
        self.config = config
        self.dependency = dependency
        if let wish = dependency.wishRepository.fetchWish(id: config.wishId) {
            reloadChain()
            // "가는 김에" 섹션을 그릴지 알려면 섹션 ViewModel 이 먼저 있어야 한다 (GH-134)
            makeSectionViewModels(wish: wish)
            apply(wish: wish)
        }
    }

    func send(_ action: Action) {
        switch action {
        case .onAppear:
            reload()
        case .wishesChanged:
            nearby?.send(.refresh)
            if let wish = state.wish {
                apply(wish: wish)
            }
        case .tapEdit:
            pushEdit()
        case .tapMore:
            showMoreMenu()
        case .selectMoreItem(let item):
            handleMoreMenu(item: item)
        case .confirmDelete:
            deleteWish()
        case .confirmCancelFinish:
            cancelFinish()
        case .editFinished(let wish):
            state.isEditing = false
            apply(wish: wish)
            reloadSections(wish: wish)
        case .editCancelled:
            state.isEditing = false
        case .tapChainWish(let id):
            openChainWish(id: id)
        case .tapCompanion(let person):
            // 이름은 개인정보라 로그에 넣지 않는다 (GH-122 트래킹)
            sendClickLog(objectId: .companionChip)
            route = .companionWishes(person)
        case .tapStart:
            start()
        case .tapUnstart:
            unstart()
        case .undoAutoStart:
            undoAutoStart()
        case .tapPostponeDeadline:
            postponeDeadline()
        case .tapClearDeadline:
            clearDeadline()
        case .routeHandled:
            route = nil
        }
    }

    // MARK: 상단 바

    private func pushEdit() {
        guard isEditVisible, !state.isEditing, let wish = state.wish else { return }
        sendClickLog(objectId: .detailEdit)
        state.isEditing = true
        route = .edit(wish)
    }

    private func showMoreMenu() {
        sendClickLog(objectId: .detailMore)
        let items = DetailMoreMenu.items(context: .init(
            mode: config.mode,
            isCalendarVisible: calendar?.state.isVisible ?? false,
            isCalendarAdded: calendar?.state.isAdded ?? false,
            hasPhoto: photo?.hasPhoto ?? false
        ))
        route = .moreMenu(items)
    }

    private func handleMoreMenu(item: DetailMoreMenu.Item) {
        switch item {
        case .addCalendar:
            calendar?.send(.tapButton)
        case .share:
            guard let wish = state.wish else { return }
            route = .sharePhoto(wish)
        case .deletePhoto:
            photo?.send(.tapDelete)
        case .chainNext:
            guard let wish = state.wish else { return }
            sendClickLog(objectId: .chainNextWish)
            route = .chainedWrite(wish)
        case .delete:
            route = .confirmDelete
        case .cancelFinish:
            route = .confirmCancelFinish(deletesFinishPhoto: finishPhoto?.hasFinishPhoto ?? false)
        }
    }

    // MARK: 삭제 · 완료 취소

    private func deleteWish() {
        guard let wish = state.wish else { return }
        dependency.wishRepository.deleteWish(id: wish.id)
        // 지운 위시의 알림이 남아 울리지 않게 한다 (홈 삭제와 같음, GH-64 TC-106·604)
        dependency.notificationManager.cancelNotifications(wish: wish)
        WishDeletionCleanup(
            preference: dependency.preference,
            linkPreviewCache: dependency.linkPreviewCache,
            photoStorage: dependency.photoStorage
        ).run(wish: wish)
        route = .close
    }

    private func cancelFinish() {
        guard let wish = state.wish else { return }
        switch dependency.wishRepository.cancelFinish(wishId: wish.id) {
        case .success(let restoredWish):
            // 저장소는 이룬 날 사진 이름만 지운다. 파일은 여기서 지운다 (GH-153 R-9)
            if !wish.finishPhotoFileName.isEmpty {
                dependency.photoStorage.deletePhoto(fileName: wish.finishPhotoFileName)
            }
            // 완료하면서 취소한 D-day 알림을 다시 예약한다 (GH-64 TC-605)
            dependency.notificationManager.reserveNotifications(wish: restoredWish)
            apply(wish: restoredWish)
            route = .close
        case .failure(let error):
            route = .errorAlert(error.localizedDescription)
        }
    }

    // MARK: 시작했어요 (GH-143)

    private func start() {
        guard isStartEditable, let wish = state.wish, !wish.isSuccess, wish.startedAt == nil else { return }
        sendClickLog(objectId: .startWish)
        updateStarted(true, showsError: true)
    }

    private func unstart() {
        guard let wish = state.wish, !wish.isSuccess, wish.startedAt != nil else { return }
        sendClickLog(objectId: .unstartWish)
        updateStarted(false, showsError: true)
    }

    /// 토스트는 상세를 떠난 뒤에도 눌릴 수 있다. 그사이 다른 화면에서 이뤘거나 지웠을 수 있어 저장소에서 다시 읽고 판단한다
    private func undoAutoStart() {
        guard let autoStartedAt, let latest = dependency.wishRepository.fetchWish(id: config.wishId) else { return }
        self.autoStartedAt = nil
        apply(wish: latest)
        guard latest.startedAt == autoStartedAt else { return }
        unstart()
    }

    /// 시작 전 싶에서 단계를 체크하거나 저금을 기록하면 시작한 것으로 본다. 이미 하는 중이면 아무것도 바꾸지 않는다 (R-3)
    private func autoStartIfNeeded(trigger: AutoStartTrigger) {
        guard let wish = state.wish, !wish.isSuccess, wish.startedAt == nil else { return }
        // 단계·저금은 이미 저장됐다. 자동 시작만 실패하면 사용자에게 알릴 것 없이 시작 전으로 둔다
        guard updateStarted(true, showsError: false) else { return }
        autoStartedAt = state.wish?.startedAt
        route = .autoStartToast(Strings.Detail.Start.autoToast)
        dependency.logManager.sendEvent(event: ImpressionEvent(
            screen: screenName,
            objectType: .banner,
            objectId: .autoStartWish,
            extraParameters: [.trigger: trigger.rawValue]
        ))
    }

    @discardableResult
    private func updateStarted(_ isStarted: Bool, showsError: Bool) -> Bool {
        guard let wish = state.wish else { return false }
        switch dependency.wishRepository.updateStarted(wishId: wish.id, isStarted: isStarted) {
        case .success(let saved):
            // 저장소가 돌려준 위시는 다른 섹션 값이 오래됐을 수 있어 시작 시각만 옮긴다
            update { $0.startedAt = saved.startedAt }
            return true
        case .failure(let error):
            if showsError {
                route = .errorAlert(error.localizedDescription)
            }
            return false
        }
    }

    // MARK: 기간 지난 기한 (GH-118)

    /// 다음 기간 마지막 날로 미루고, 알림을 새 날짜로 다시 예약한다 (R-6, R-7)
    private func postponeDeadline() {
        guard state.deadlineOver != nil, let wish = state.wish, let endDate = wish.endDate,
              let newEnd = wish.deadlineKind.postponedEnd(from: endDate, now: dependency.now(), calendar: dependency.calendar)
        else { return }
        sendClickLog(objectId: .postponeDeadline, type: wish.deadlineKind.rawValue)
        // 미루면 오늘이 든 해의 12월 31일이라 "내년까지"는 "올해 안"이 된다 (버튼 "올해 안으로 미루기")
        let newKind: DeadlineKind = wish.deadlineKind == .nextYear ? .year : wish.deadlineKind
        guard let saved = saveDeadline(wish: wish, endDate: newEnd, kind: newKind) else { return }
        dependency.notificationManager.reserveNotifications(wish: saved)
        let dateText = DisplayDate.yearMonthDay(newEnd, calendar: dependency.calendar)
        route = .toast(Strings.Deadline.postponedToastFormat(dateText))
    }

    /// 언젠가(기한 없음)로 바꾼다. 알림은 날짜가 있어야 해서 같이 지운다 (R-6)
    private func clearDeadline() {
        guard state.deadlineOver != nil, let wish = state.wish else { return }
        sendClickLog(objectId: .clearDeadline, type: wish.deadlineKind.rawValue)
        _ = saveDeadline(wish: wish, endDate: nil, kind: .date)
    }

    /// 기한을 저장하고 예전 날짜로 예약한 알림을 지운다. 실패하면 알리고 nil
    private func saveDeadline(wish: Wish, endDate: Date?, kind: DeadlineKind) -> Wish? {
        switch dependency.wishRepository.updateDeadline(wishId: wish.id, endDate: endDate, kind: kind) {
        case .success(let saved):
            dependency.notificationManager.cancelNotifications(wish: wish)
            // 저장소가 돌려준 위시는 다른 섹션 값이 오래됐을 수 있어 기한·알림만 옮긴다
            update {
                $0.endDate = saved.endDate
                $0.deadlineKind = saved.deadlineKind
                $0.notifications = saved.notifications
            }
            // 캘린더 추가 등 마감을 쓰는 섹션도 새 날짜를 보게 한다
            if let updated = state.wish { reloadSections(wish: updated) }
            return saved
        case .failure(let error):
            route = .errorAlert(error.localizedDescription)
            return nil
        }
    }

    // MARK: 위시 반영

    private func reload() {
        guard let wish = dependency.wishRepository.fetchWish(id: config.wishId) else {
            // 다른 곳(위젯 등)에서 지워졌다
            if state.wish != nil {
                route = .close
            }
            return
        }
        // `Wish ==`는 id 만 비교하므로 값이 같은지 따지지 않고 다시 반영한다
        reloadChain()
        let isFirstLoad = steps == nil
        if isFirstLoad {
            makeSectionViewModels(wish: wish)
        }
        // 다른 위시를 완료·삭제하고 돌아왔을 수 있어 근처 싶을 다시 읽는다 (GH-134 R-7)
        nearby?.send(.appear(wish))
        apply(wish: wish)
        if !isFirstLoad {
            reloadSections(wish: wish)
        }
    }

    private func openChainWish(id: String) {
        guard let chain = state.chain, id != chain.current.id,
              let wish = (chain.previous + chain.next).first(where: { $0.id == id }) else { return }
        sendClickLog(objectId: .chainWishRow)
        route = .wishDetail(id: id, isFinished: wish.isSuccess)
    }

    /// 체인은 다른 위시가 바뀔 때도 달라지므로 화면이 보일 때마다 다시 읽는다 (GH-84 R-6)
    private func reloadChain() {
        let chain = dependency.wishRepository.fetchWishChain(wishId: config.wishId).flatMap { $0.isEmpty ? nil : $0 }
        if chain != state.chain {
            state.chain = chain
        }
    }

    private func apply(wish: Wish) {
        state.wish = wish
        // 장소를 바꾸거나 지우면 "가는 김에"를 바로 다시 계산한다 (GH-134 R-7)
        nearby?.send(.reload(wish))
        let summary = WishDetailSummary(wish: wish, now: dependency.now(), calendar: dependency.calendar)
        if summary != state.summary {
            state.summary = summary
        }
        let sections = DetailSectionBuilder.sections(
            for: wish,
            hasPhoto: dependency.photoStorage.photoURL(fileName: wish.photoFileName) != nil,
            isPhotoEditable: config.mode == .fromFinish,
            hasChain: state.chain != nil,
            isJournalEditable: config.mode == .fromHome,
            hasNearby: nearby?.state.isVisible ?? false
        )
        if sections != state.sections {
            state.sections = sections
        }
        let letter = DetailLetter(wish: wish)
        if letter != state.letter {
            state.letter = letter
        }
        let startStatus = WishStartStatus(wish: wish, now: dependency.now(), calendar: dependency.calendar)
        if startStatus != state.startStatus {
            state.startStatus = startStatus
        }
        applyDeadlineOver(wish: wish)
    }

    /// 기간 기한이 지난 안 이룬 싶이면 미루기 카드를 보이고, 처음 보일 때 노출 로그를 남긴다 (R-6)
    private func applyDeadlineOver(wish: Wish) {
        let soft = SoftDeadline(wish: wish, now: dependency.now(), calendar: dependency.calendar)
        let card = (!wish.isSuccess && soft?.isOver == true) ? soft.map { DeadlineOverCard(postponeTitle: $0.postponeTitle) } : nil
        if card != state.deadlineOver {
            state.deadlineOver = card
        }
        guard card != nil, !hasSentDeadlineOverImpression else { return }
        hasSentDeadlineOverImpression = true
        dependency.logManager.sendEvent(event: ImpressionEvent(
            screen: screenName,
            objectType: .card,
            objectId: .deadlineOverCard,
            extraParameters: [.type: wish.deadlineKind.rawValue]
        ))
    }

    /// 섹션이 저장한 값을 상세가 들고 있는 위시에 반영해, 수정 화면·공유로 넘길 위시가 최신이게 한다
    private func update(_ change: (inout Wish) -> Void) {
        guard var wish = state.wish else { return }
        change(&wish)
        apply(wish: wish)
    }

    private func makeSectionViewModels(wish: Wish) {
        let steps = DetailStepsViewModel(
            config: .init(wish: wish),
            dependency: .init(wishRepository: dependency.wishRepository, logManager: dependency.logManager)
        )
        steps.onUpdate = { [weak self] steps in
            guard let self else { return }
            let doneBefore = state.wish?.steps.filter(\.isDone).count ?? 0
            update { $0.steps = steps }
            // 체크를 풀면 시작 상태를 그대로 둔다 (R-3)
            if steps.filter(\.isDone).count > doneBefore {
                autoStartIfNeeded(trigger: .step)
            }
        }
        self.steps = steps

        let savings = WishSavingsViewModel(
            config: .init(wish: wish),
            dependency: .init(
                wishRepository: dependency.wishRepository,
                notificationManager: dependency.notificationManager,
                logManager: dependency.logManager,
                now: dependency.now,
                calendar: dependency.calendar
            )
        )
        savings.onUpdate = { [weak self] savings in
            guard let self else { return }
            let countBefore = state.wish?.savings.count ?? 0
            update { $0.savings = savings }
            // 기록을 지우면 시작 상태를 그대로 둔다 (R-3)
            if savings.count > countBefore {
                autoStartIfNeeded(trigger: .saving)
            }
        }
        // 수정 문서·공유로 넘길 위시가 지금 계획을 갖게 한다 (GH-121)
        savings.onPlanUpdate = { [weak self] plan in
            self?.update { $0.savingPlan = plan }
        }
        self.savings = savings

        let journal = WishJournalViewModel(
            config: .init(wish: wish, isEditable: config.mode == .fromHome),
            dependency: .init(wishRepository: dependency.wishRepository, logManager: dependency.logManager, now: dependency.now)
        )
        // 일지를 남기면 점검 시각도 바뀌므로(GH-95 R-6) 위시를 다시 읽어 수정 문서로 넘길 값을 맞춘다
        journal.onUpdate = { [weak self] in
            guard let self, let wish = dependency.wishRepository.fetchWish(id: config.wishId) else { return }
            apply(wish: wish)
        }
        self.journal = journal

        calendar = WishCalendarViewModel(
            config: .init(wish: wish, isAddable: config.mode == .fromHome),
            dependency: .init(
                calendarManager: dependency.calendarManager,
                preference: dependency.preference,
                logManager: dependency.logManager
            )
        )

        link = DetailLinkViewModel(
            config: .init(wish: wish),
            dependency: .init(
                linkMetadataProvider: dependency.linkMetadataProvider,
                linkPreviewCache: dependency.linkPreviewCache,
                logManager: dependency.logManager
            )
        )

        let place = DetailPlaceViewModel(
            // 근처 알림 토글은 홈에서 연 상세에만 (GH-126 R-2)
            config: .init(wish: wish, isNearbyAlertEditable: config.mode == .fromHome),
            dependency: .init(
                wishRepository: dependency.wishRepository,
                nearbyAlertScheduler: dependency.nearbyAlertScheduler,
                logManager: dependency.logManager
            )
        )
        place.onUpdate = { [weak self] place in
            self?.update { $0.place = place }
        }
        place.onNearbyAlertUpdate = { [weak self] isOn in
            self?.update { $0.nearbyAlertOn = isOn }
        }
        self.place = place

        let photo = WishPhotoViewModel(
            config: .init(wish: wish, isEditable: config.mode == .fromFinish),
            dependency: .init(
                wishRepository: dependency.wishRepository,
                photoStorage: dependency.photoStorage,
                logManager: dependency.logManager
            )
        )
        photo.onUpdate = { [weak self] fileName in
            guard let self else { return }
            update { $0.photoFileName = fileName }
            // 왼쪽 "담을 때" 칸도 같은 사진이다
            if let wish = state.wish { self.finishPhoto?.send(.reload(wish)) }
        }
        self.photo = photo

        let finishPhoto = WishFinishPhotoViewModel(
            config: .init(wish: wish),
            dependency: .init(
                wishRepository: dependency.wishRepository,
                photoStorage: dependency.photoStorage,
                logManager: dependency.logManager,
                calendar: dependency.calendar
            )
        )
        finishPhoto.onUpdate = { [weak self] fileName in
            self?.update { $0.finishPhotoFileName = fileName }
        }
        self.finishPhoto = finishPhoto

        nearby = DetailNearbyViewModel(
            config: .init(wish: wish),
            dependency: .init(
                wishRepository: dependency.wishRepository,
                photoStorage: dependency.photoStorage,
                logManager: dependency.logManager
            )
        )
    }

    private func reloadSections(wish: Wish) {
        steps?.send(.reload(wish.steps))
        savings?.send(.reload(wish))
        journal?.send(.reload(wish))
        calendar?.send(.reload(wish))
        link?.send(.reload(wish))
        place?.send(.reload(wish))
        photo?.send(.reload(wish))
        finishPhoto?.send(.reload(wish))
    }

    private func sendClickLog(objectId: LogObjectId, type: String? = nil) {
        dependency.logManager.sendEvent(event: ClickEvent(
            screen: screenName,
            objectType: .button,
            objectId: objectId,
            extraParameters: type.map { [ParameterName.type: $0 as Any] }
        ))
    }
}
