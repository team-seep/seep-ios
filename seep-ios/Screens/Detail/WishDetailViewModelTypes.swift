import Foundation

// WishDetailViewModel 의 Action/State/Route/Config/Dependency (R9). 본문과 나눠 파일 길이를 지킨다 (R7)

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
        /// 예산 섹션 "변경" → 수정 문서 (GH-181 R-4)
        case tapEditBudget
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
        /// 보내주기 시트가 닫혔다(버튼·끌어내림 모두). 보냈으면 상세를 닫고, "그냥 지울게요"였으면 삭제 확인을 띄운다 (GH-132)
        case letGoSheetDismissed
        /// 보낸 뒤 토스트 "되돌리기" (GH-132 R-8)
        case undoLetGo
        /// 상대가 먼저 이뤘을 때 "나도 이뤘어요" (GH-201)
        case tapFinishToo
        /// 이룬 싶 "엔딩 크레딧 보기" 줄 (GH-212 R-1)
        case tapEndingCredits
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
        /// 보내주기 시트 (GH-132 R-3)
        case letGoSheet(LetGoSheetPresentation)
        /// 보냈다: "되돌리기" 토스트를 띄우고 상세를 닫는다 (GH-132 R-8)
        case letGoClose(toast: String)
        /// 다시 꺼냈다: 토스트를 띄우고 상세를 닫은 뒤 싶 탭의 그 카테고리로 간다 (GH-132 R-7)
        case restoredClose(toast: String, category: Category)
        /// 보내준 싶 "완전히 지우기" 확인 (GH-132 R-7)
        case confirmDeleteForever
        /// 상세를 닫고 홈에서 평소 이루기 흐름을 연다 (GH-201)
        case requestFinish(Wish)
        /// 엔딩 크레딧 풀스크린 (GH-212 R-6)
        case endingCredits(Wish)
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
        /// 이룬 싶의 "엔딩 크레딧 보기" 줄. nil 이면 그리지 않는다 (GH-212 R-1)
        var endingCredits: EndingCreditsEntry?
        /// 제자리에서 고치는 중. 그동안 "수정"이 또 와도 편집을 새로 열지 않는다 (GH-171)
        var isEditing = false
    }

    /// "엔딩 크레딧 보기" 줄 (GH-212 R-1)
    struct EndingCreditsEntry: Equatable {
        /// "담은 날부터 이룬 날까지, n일". 이룬 날이 없는 옛 싶은 nil
        let caption: String?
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
        let togetherManager: TogetherManagerProtocol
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
            togetherManager: TogetherManagerProtocol = TogetherManager.shared,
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
            self.togetherManager = togetherManager
            self.now = now
            self.calendar = calendar
        }
    }
}

// MARK: 위시 읽기 — 뷰모델 본문이 400줄을 넘지 않게 나눴다 (R7)
extension WishDetailViewModel.Dependency {
    /// 저장소에서 위시를 읽는다. 구버전 앱이 가고·하고 위시의 목표 금액을 0 으로 덮었으면 예산 합계로 맞춘 뒤 돌려준다 (GH-181 R-11)
    func fetchAlignedWish(id: String) -> Wish? {
        guard let wish = wishRepository.fetchWish(id: id) else { return nil }
        guard wish.needsBudgetTargetAlignment,
              case .success(let aligned) = wishRepository.alignBudgetTarget(wishId: wish.id) else { return wish }
        // 목표 금액이 0 이면 적금 계획 알림이 꺼져 있다. 되찾은 목표로 다시 맞춘다
        if aligned.savingPlan != nil {
            notificationManager.updateSavingPlanNotification(wish: aligned)
        }
        return aligned
    }
}
