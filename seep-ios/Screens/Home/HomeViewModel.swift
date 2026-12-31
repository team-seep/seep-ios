// swiftlint:disable file_length - 홈 한 화면에 고정·잠든 위시·회고 배너·배지·체크 위젯·완료 흐름이 함께 있다. 기능별 extension 으로 나눴다
import CoreGraphics
import Foundation
import Observation

extension HomeViewModel {
    enum Action: Equatable {
        /// 화면이 나타날 때마다. 처음이면 배지 초기화까지 하고, 다시 나타나면 상세·검색·지도에서 바뀐 것을 반영한다 (TC-113)
        case onAppear
        /// 다른 곳(작성·상세·아이패드 상세 열·Remote Config 적용)에서 위시가 바뀌어 다시 읽는다. 화면이 새로 나타난 것은 아니다
        case wishesChanged
        case selectCategory(Category)
        /// 태그 필터 칩. nil 이면 '전체' (GH-136 R-3)
        case selectTag(String?)
        /// "하는 중 n" 칩 (GH-143 R-4)
        case selectInProgressFilter
        case tapSortOrder
        case selectSortOrder(HomeSortOrder)
        /// 필터 바 "순서 바꾸기" → 순서 바꾸기 모드 (GH-73 R-4)
        case tapReorder
        /// 순서 바꾸기 모드 "완료" (R-7)
        case finishReorder
        /// 순서 바꾸기 모드에서 옮길 수 있는 위시(고정 제외) 안의 이동 (R-5~R-7)
        case moveWish(from: IndexSet, to: Int)
        case toggleViewType
        /// 필터 바 "선택" → 여러 개 골라 지우기 (GH-86 R-3)
        case tapSelect
        case cancelSelection
        case selectAll
        /// 선택 모드 [삭제] → 확인 알럿 (GH-86 R-4, GH-125 R-1)
        case tapDeleteSelected
        case confirmDeleteSelected
        case cancelDeleteSelected
        /// 선택 모드 "{n}개 보내기" → 미리보기 풀스크린 (GH-125 R-1, R-2)
        case tapShareSelected
        /// 미리보기를 ✕로 닫았다. 선택 모드·선택은 그대로 (R-7, TC-8)
        case shareWishListDismissed
        case tapWish(Wish)
        case tapFinish(Wish)
        /// 셀의 다음 단계 칩 — 상세에 들어가지 않고 그 단계만 체크 (GH-142 R-3)
        case tapNextStep(Wish)
        case tapPinMenu(Wish)
        /// 길게 눌러 삭제. 같이 이루는 싶이면 확인을 먼저 띄운다 (GH-201)
        case delete(Wish)
        case confirmDeleteTogether(Wish)
        case cancelDeleteTogether
        /// 상세 "나도 이뤘어요"가 맡긴 이루기 (GH-201)
        case takePendingFinish
        case tapSearch
        case tapPlaceMap
        /// 필터 바 달력 버튼 (GH-207 R-1)
        case tapWishCalendar
        case loadThumbnail(wishId: String, maxPixelSize: Int)

        // 잠든 위시 카드 (GH-30)
        case keepSleepingWish(Wish)
        /// "이제 됐어요" → 지우지 않고 보내주기 시트 (GH-132 R-3, TC-4)
        case tapReleaseSleepingWish(Wish)
        /// 보내주기 시트 "그냥 지울게요" 뒤 삭제 확인 알럿에서 "지우기" (GH-132 R-4)
        case confirmReleaseSleepingWish(Wish)
        case cancelReleaseSleepingWish
        /// 보낸 뒤 토스트 "되돌리기" — 다시 꺼낸다 (GH-132 R-8)
        case undoLetGo(wishId: String)

        // 연말 회고 배너 (GH-34)
        case tapYearReviewBanner
        case closeYearReviewBanner
        case yearReviewDismissed

        // 새해 챌린지 카드 (GH-166)
        /// 카드 본문(›) 탭. 다 채웠어도 챌린지 화면 — 완료 뒤에도 위시를 고칠 수 있다 (R-4, GH-178 R-10)
        case tapNewYearChallengeCard
        /// 완료 카드의 '공유하기' → 완료·공유 화면 (R-5, GH-178 R-10)
        case tapNewYearChallengeShare
        /// "오늘 하루 보지 않기" (GH-178 R-8)
        case closeNewYearChallengeCard
        /// 앱이 켜진 채 자정을 넘겼거나 다시 활성화됐다. 날짜가 바뀌었을 수 있어 챌린지 카드를 다시 계산한다 (GH-178 R-8)
        case calendarDayChanged
        case newYearChallengeCompleteDismissed
        /// 완료·공유 화면의 '위시 고치기' → 완료 화면을 닫고 챌린지 화면을 연다 (GH-178 R-10)
        case newYearChallengeCompleteEditWishes
        /// 시트·작성 화면이 모두 닫혔다. 홈에서 적다가 목표에 닿았으면 그때 완료 화면을 띄운다 (R-11)
        case modalsCleared

        // 엔딩 크레딧 (GH-212)
        /// 소감을 저장한 뒤 토스트 "보기" (R-2)
        case openEndingCredits(wishId: String)
        case endingCreditsDismissed

        // 다 합치면 카드 (GH-148)
        /// 카드를 눌러 펼치기·접기 (R-6)
        case toggleWishTotal
        /// 펼친 카드의 싶 한 줄 → 상세 (R-6)
        case tapWishTotalItem(id: String)

        /// 체크 위젯이 남긴 기록 처리. 싶 탭이 보일 때 첫 로드 직후·앱 활성화마다 (GH-48 R-7, R-8)
        case syncWidgetChanges
        /// 떠 있던 시트가 닫혔다(버튼·끌어내리기 모두)
        case sheetDismissed
        case errorAlertDismissed
    }

    struct State: Equatable {
        var category: Category = .wantToDo
        var sortOrder: HomeSortOrder
        var viewType: ViewType
        /// 순서 바꾸기 모드. 리스트 셀 + 손잡이, 탭 바·배너·잠든 위시 카드를 숨긴다 (GH-73 R-5)
        var isReordering = false
        /// 여러 개 골라 지우기 모드. 리스트 셀 + 체크, 탭 바를 숨긴다 (GH-86 R-3)
        var isSelecting = false
        var selectedIds: Set<String> = []
        /// 일괄 삭제 확인 알럿에 보일 개수. nil 이면 알럿 없음 (R-4)
        var deleteConfirmCount: Int?
        /// 골라서 보내기 미리보기. nil 이면 닫힘 (GH-125 R-2)
        var shareWishList: ShareWishListPresentation?
        /// 헤드라인의 남은 개수. 첫 로드 전에는 nil
        var notFinishedCount: Int?
        /// 태그 필터 칩 줄의 태그(저장 값), 많이 쓴 순. 비면 칩 줄을 숨긴다 (GH-136 R-3)
        var tagChips: [String] = []
        /// 칩 줄에서 고른 것. '전체'·'하는 중'·태그 중 하나만 (GH-136 R-3, GH-143 R-4)
        var filter: HomeListFilter = .all
        /// 지금 카테고리의 하는 중(시작했고 안 이룬) 싶 수. 0 이면 "하는 중" 칩을 숨긴다 (GH-143 R-4)
        var inProgressCount = 0
        var items: [HomeWishItem] = []
        /// 리스트 맨 위 잠든 위시 카드. 없으면 그리지 않는다 (GH-30 R-4)
        var sleepingWishCard: SleepingWishCard?
        var yearReviewBanner: YearReviewEligibility?
        /// 새해 챌린지 카드. 기간 밖·꺼짐·이 기기에서 오늘 숨김이면 nil (GH-166 R-2, GH-178 R-8)
        var newYearChallengeCard: HomeNewYearChallengeCard?
        /// 새해 챌린지 완료·공유 풀스크린 (GH-166 R-5, R-11)
        var newYearChallengeComplete: NewYearChallengeCompletePresentation?
        /// 갖고 싶어요 탭 "다 합치면" 카드. 목표 금액이 있는 미완료 싶이 없으면 nil (GH-148 R-1)
        var wishTotal: WishTotalSummary?
        /// 카드를 펼쳤는지. 카테고리·태그를 바꾸면 접힌다 (R-6)
        var isWishTotalExpanded = false
        var badges: [Badge] = []
        var sheet: HomeSheet?
        var yearReviewPresentation: YearReviewPresentation?
        /// 엔딩 크레딧 풀스크린 (GH-212)
        var endingCredits: EndingCreditsPresentation?
        /// 보내주기 시트 "그냥 지울게요" 뒤 삭제 확인 알럿 대상 (GH-30 R-7, GH-132 R-4)
        var releaseAlertWish: Wish?
        /// 같이 이루는 싶을 지울 때 확인 알럿 대상 (GH-201)
        var togetherDeleteWish: Wish?
        var errorMessage: String?
        var toast: HomeToast?

        /// 여러 개 지우기로 고른 것 중 같이 이루는 싶이 있는지. 확인 문구에 한 줄을 덧붙인다 (GH-201)
        var deletesTogetherWish: Bool {
            items.contains { selectedIds.contains($0.id) && $0.isTogether }
        }

        /// 고른 태그 칩. 태그가 아니면('전체'·'하는 중') nil (GH-136 R-3)
        var selectedTag: String? {
            if case .tag(let tag) = filter { return tag }
            return nil
        }

        /// 가고 싶어요 탭에서만 지도 버튼을 보인다 (GH-31 R-5)
        var isPlaceMapVisible: Bool {
            category == .wantToGo
        }

        /// 순서 바꾸기·선택 모드에서는 다른 상단 카드처럼 숨긴다 (GH-148 R-8)
        var visibleWishTotal: WishTotalSummary? {
            isReordering || isSelecting ? nil : wishTotal
        }

        /// 리스트·그리드 모두 비었으면 빈 상태를 그린다
        var isEmpty: Bool {
            items.isEmpty && sleepingWishCard == nil
        }

        /// 순서 바꾸기 모드에서 맨 위에 흐리게 고정된 위시 (끌 수 없다, R-6)
        var pinnedItems: [HomeWishItem] {
            items.filter { $0.isPinned && !$0.wish.isSuccess }
        }

        /// 순서 바꾸기 모드에서 옮길 수 있는 위시. 방금 완료해 흐린 위시는 뺀다 (R-6)
        var movableItems: [HomeWishItem] {
            items.filter { !$0.isPinned && !$0.wish.isSuccess }
        }

        /// 선택 모드에서 고를 수 있는 위시. 방금 완료해 흐린 위시는 뺀다 (GH-86 R-5)
        var selectableItems: [HomeWishItem] {
            items.filter { !$0.wish.isSuccess }
        }

        /// 하나라도 골랐을 때만 하단 [삭제]·[n개 보내기]가 켜진다 (GH-125 R-1, TC-1)
        var canActOnSelection: Bool {
            isSelecting && !selectedIds.isEmpty
        }

        /// 위시가 하나라도 있고 다른 모드가 아닐 때 "선택"이 보인다 (GH-86 R-3)
        var isSelectButtonVisible: Bool {
            !selectableItems.isEmpty && !isReordering && !isSelecting
        }

        /// "내가 정한 순서"이고 옮길 위시가 2개 이상일 때만 "순서 바꾸기"가 보인다 (R-4, TC-11).
        /// 태그·하는 중으로 거른 목록에서 옮기면 숨은 위시 사이 순서가 꼬이므로 '전체'에서만 (GH-136 R-4, GH-143 R-4)
        var isReorderButtonVisible: Bool {
            sortOrder == .manualOrder && movableItems.count >= 2 && !isReordering && filter == .all
        }

        /// 순서 바꾸기·선택 모드가 아니고 태그나 하는 중 싶이 하나라도 있으면 칩 줄을 보인다 (GH-136 R-3, GH-143 R-4)
        var isTagFilterVisible: Bool {
            (!tagChips.isEmpty || inProgressCount > 0) && !isReordering && !isSelecting
        }
    }

    struct Dependency {
        let wishRepository: WishRepository
        let preference: Preference
        let notificationManager: NotificationManagerProtocol
        let logManager: LogManagerProtocol
        /// 오늘. 회고 배너 노출 기간 판정용 (GH-34 R-8)
        let now: () -> Date
        let calendar: Calendar
        /// 회고 배너 노출 기간 (GH-34 R-9)
        let remoteConfigRepository: RemoteConfigRepository
        let linkPreviewCache: LinkPreviewCaching
        /// 잠든 위시 판정의 "오늘". 테스트에서 날짜를 고정한다 (GH-30 R-10)
        let dateProvider: () -> Date
        let photoStorage: WishPhotoStorage
        /// 체크 위젯이 App Group 에 남긴 기록 (GH-48)
        let widgetCheckStore: WidgetCheckStore
        /// 화면 이동·이룬 싶 탭 점·적기 시트의 기본 카테고리. 테스트에서는 없어도 된다
        let router: AppRouter?
        /// 합계 카드에서 싶 수가 같은 통화 중 먼저 둘 통화(앱 언어 기본 통화, GH-148 R-3)
        let defaultCurrency: () -> String

        init(
            wishRepository: WishRepository = WishRepositoryImpl(),
            preference: Preference = .shared,
            notificationManager: NotificationManagerProtocol = NotificationManager.shared,
            logManager: LogManagerProtocol = LogManager.shared,
            now: @escaping () -> Date = Date.init,
            calendar: Calendar = .current,
            remoteConfigRepository: RemoteConfigRepository = RemoteConfigRepositoryImpl(),
            linkPreviewCache: LinkPreviewCaching = LinkPreviewCache.shared,
            dateProvider: @escaping () -> Date = Date.init,
            photoStorage: WishPhotoStorage = WishPhotoStorageImpl.shared,
            widgetCheckStore: WidgetCheckStore = .shared,
            router: AppRouter? = nil,
            defaultCurrency: @escaping () -> String = { AmountFormatter.defaultCurrency() }
        ) {
            self.wishRepository = wishRepository
            self.preference = preference
            self.notificationManager = notificationManager
            self.logManager = logManager
            self.now = now
            self.calendar = calendar
            self.remoteConfigRepository = remoteConfigRepository
            self.linkPreviewCache = linkPreviewCache
            self.dateProvider = dateProvider
            self.photoStorage = photoStorage
            self.widgetCheckStore = widgetCheckStore
            self.router = router
            self.defaultCurrency = defaultCurrency
        }
    }
}

/// 홈 위에 뜨는 시트 (모두 `seepSheet`로 띄운다)
enum HomeSheet: Identifiable, Equatable {
    case sortOrder
    case finishNote(FinishNoteViewModel)
    case badgeCelebration(BadgeCelebrationViewModel)
    /// 잠든 위시 "이제 됐어요" → 보내주기 시트 (GH-132 R-3)
    case letGo(LetGoSheetViewModel)

    var id: String {
        switch self {
        case .sortOrder:
            return "sort-order"
        case .finishNote(let viewModel):
            return "finish-note-\(viewModel.wish.id)"
        case .badgeCelebration(let viewModel):
            return "badge-celebration-\(viewModel.badges.map(\.type.rawValue).joined(separator: ","))"
        case .letGo(let viewModel):
            return "let-go-\(viewModel.wish.id)"
        }
    }

    static func == (lhs: HomeSheet, rhs: HomeSheet) -> Bool {
        lhs.id == rhs.id
    }
}

/// 골라서 보내기 미리보기 풀스크린 (GH-125 R-2). 홈 순서 그대로의 고른 싶 (R-4)
struct ShareWishListPresentation: Identifiable, Equatable {
    let category: Category
    let wishes: [Wish]

    var id: String {
        wishes.map(\.id).joined(separator: ",")
    }
}

/// 연말 회고 풀스크린 (GH-34)
struct YearReviewPresentation: Identifiable, Equatable {
    let year: Int
    var id: Int { year }
}

/// 싶 탭(홈). 진행 중인 위시만 보이고, 완료하면 소감·배지 축하가 끝난 뒤 목록에서 빠진다 (GH-64 R-12 ~ R-16)
@Observable
final class HomeViewModel {
    let screenName: ScreenName = .home
    private(set) var state: State
    /// 그리드 셀 사진 썸네일. 위시 id → 이미지 (GH-36 R-8)
    private(set) var thumbnails: [String: CGImage] = [:]

    private let dependency: Dependency
    private var didFirstLoad = false
    /// 홈에서 완료해 소감·배지 흐름이 끝날 때까지 흐리게 남겨 두는 위시 (R-14)
    private var finishingWishIds: Set<String> = []
    /// 이번 완료 흐름이 홈 체크에서 시작했는지. 위젯에서 완료한 위시의 소감은 토스트·점을 붙이지 않는다
    private var isHomeFinishFlow = false
    /// 소감 시트에서 "이어서 적기"를 고른 앞 위시. 시트가 닫히면 작성 화면을 연다 (GH-84)
    private var pendingChainWish: Wish?
    /// 소감을 "저장할게요"로 저장한 위시. 완료 흐름이 끝나면 엔딩 크레딧 토스트를 띄운다 (GH-212 R-2)
    private var endingCreditsReadyWishId: String?
    /// 다른 시트가 떠 있을 때 "보기"를 눌렀으면 그 시트가 닫힌 뒤 연다 (GH-212)
    private var pendingEndingCredits: EndingCreditsPresentation?
    private var toastId = 0
    private var didSendYearReviewImpression = false
    /// 이번 화면 진입에서 새해 챌린지 카드 노출을 보냈는지. 화면이 나타날 때마다 다시 보낸다 (GH-166 TC-21)
    private var didSendNewYearChallengeImpression = false
    /// 이번 실행에서 목표 전 진행도를 본 챌린지 id. 켤 때부터 다 채운 상태면 완료 화면을 저절로 띄우지 않는다 (R-11)
    private var newYearChallengeSeenIncompleteIds: Set<String> = []
    private var newYearChallengeProgress: NewYearChallengeProgress?
    /// 이번 화면 진입에서 합계 카드 노출을 보냈는지. 화면이 나타날 때마다 다시 보낸다 (GH-148 TC-14)
    private var didSendWishTotalImpression = false
    /// 이번 화면 진입에서 경과 뱃지 노출을 보냈는지. 화면이 실제로 나타날 때만 다시 센다 (GH-133 TC-9)
    private var didSendWaitingSinceImpression = false
    /// 이번 실행에서 카테고리별로 카드에 올리기로 고른 위시 id — 실행당 카테고리별 1번만 고른다
    private var sleepingWishIds: [Category: String] = [:]
    /// 이번 실행에서 카드를 처리한 카테고리 — 다음 잠든 위시를 이어서 띄우지 않는다
    private var resolvedSleepingCategories: Set<Category> = []
    /// 홈이 위젯 변경을 마지막으로 반영한 시각 (GH-48 R-8)
    private var widgetSyncedAt: Date?
    /// 홈 목록 원본(완료 흐름 중인 위시 포함)
    private var wishes: [Wish] = []
    /// 보내주기 시트에서 "그냥 지울게요"를 고른 위시. 시트가 닫힌 뒤 삭제 확인을 띄운다 (GH-132 R-4)
    private var pendingReleaseWish: Wish?

    init(dependency: Dependency = Dependency()) {
        self.dependency = dependency
        self.state = State(sortOrder: dependency.preference.homeSortOrder, viewType: dependency.preference.viewType)
        if let router = dependency.router {
            state.category = router.homeCategory
        }
    }

    func send(_ action: Action) {
        switch action {
        case .onAppear, .wishesChanged:
            if !didFirstLoad {
                didFirstLoad = true
                initializeBadgesIfNeeded()
                widgetSyncedAt = dependency.now()
            }
            didSendWishTotalImpression = false
            // 챌린지 카드 노출은 화면이 실제로 나타날 때만 다시 센다 (GH-166 TC-21)
            if action == .onAppear {
                didSendNewYearChallengeImpression = false
                didSendWaitingSinceImpression = false
            }
            fetchWishes()
            // 홈이 숨어 있을 때도 .wishesChanged 로 다시 읽으므로, 경과 뱃지 노출은 화면이 나타날 때만 센다 (GH-133 TC-9)
            if action == .onAppear { sendWaitingSinceImpressionIfNeeded() }

        case .selectCategory(let category):
            state.category = category
            // 다른 카테고리의 선택은 이어가지 않는다 (GH-86)
            state.selectedIds = []
            // 고른 태그·하는 중은 카테고리를 옮기면 '전체'로 돌아간다 (GH-136 R-4, GH-143 R-4)
            state.filter = .all
            state.isWishTotalExpanded = false
            dependency.router?.homeCategory = category
            fetchWishes()

        case .selectTag(let tag):
            selectTag(tag)

        case .selectInProgressFilter:
            selectInProgressFilter()

        case .tapSortOrder:
            state.sheet = .sortOrder

        case .selectSortOrder(let sortOrder):
            selectSortOrder(sortOrder)

        case .tapReorder:
            guard state.isReorderButtonVisible else { return }
            sendClickLog(objectId: .reorderWishes)
            state.isReordering = true
            // 숨겼다 다시 보일 때는 접힌 채로 (GH-148 R-8)
            state.isWishTotalExpanded = false

        case .finishReorder:
            state.isReordering = false
            sendWishTotalImpressionIfNeeded()

        case .moveWish(let source, let destination):
            moveWish(from: source, to: destination)

        case .toggleViewType:
            let viewType = state.viewType.toggle()
            state.viewType = viewType
            dependency.preference.viewType = viewType

        case .tapSelect:
            guard state.isSelectButtonVisible else { return }
            sendClickLog(objectId: .selectWishes)
            state.selectedIds = []
            state.isSelecting = true
            state.isWishTotalExpanded = false

        case .cancelSelection:
            state.isSelecting = false
            state.selectedIds = []
            sendWishTotalImpressionIfNeeded()

        case .selectAll:
            let all = Set(state.selectableItems.map(\.id))
            state.selectedIds = state.selectedIds == all ? [] : all

        case .tapDeleteSelected:
            guard !state.selectedIds.isEmpty else { return }
            state.deleteConfirmCount = state.selectedIds.count

        case .confirmDeleteSelected:
            state.deleteConfirmCount = nil
            deleteSelected()

        case .cancelDeleteSelected:
            state.deleteConfirmCount = nil

        case .tapShareSelected:
            presentShareWishList()

        case .shareWishListDismissed:
            state.shareWishList = nil

        case .tapWish(let wish):
            // 선택 모드에서는 상세 대신 선택/해제 (GH-86 R-5, TC-7)
            if state.isSelecting {
                toggleSelection(wish)
                return
            }
            sendWaitingSinceClickIfNeeded(wishId: wish.id)
            // 잠든 위시 카드는 상세로 가지 않는다(카드에는 버튼만 있다)
            dependency.router?.push(.wishDetail(id: wish.id, isFinished: wish.isSuccess))

        case .tapFinish(let wish):
            guard !wish.isSuccess else { return }
            sendClickLog(objectId: .finish, extraParameters: [.category: state.category.rawValue])
            finish(wish)

        case .tapNextStep(let wish):
            checkNextStep(of: wish)

        case .tapPinMenu(let wish):
            togglePin(wish: wish)

        case .delete(let wish):
            if wish.together?.isWithPartner == true {
                state.togetherDeleteWish = wish
            } else {
                delete(wish)
            }

        case .confirmDeleteTogether(let wish):
            state.togetherDeleteWish = nil
            delete(wish)

        case .cancelDeleteTogether:
            state.togetherDeleteWish = nil

        case .takePendingFinish:
            guard let wishId = dependency.router?.takePendingFinish(),
                  let wish = wishes.first(where: { $0.id == wishId }) else { return }
            send(.tapFinish(wish))

        case .tapSearch:
            sendClickLog(objectId: .search)
            dependency.router?.push(.search(finishedOnly: false))

        case .tapPlaceMap:
            sendClickLog(objectId: .placeMap)
            dependency.router?.push(.placeMap())

        case .tapWishCalendar:
            sendClickLog(objectId: .openWishCalendar)
            dependency.router?.push(.wishCalendar)

        case .loadThumbnail(let wishId, let maxPixelSize):
            loadThumbnail(wishId: wishId, maxPixelSize: maxPixelSize)

        case .keepSleepingWish(let wish):
            keepSleepingWish(wish)

        case .tapReleaseSleepingWish(let wish):
            presentLetGoSheet(wish)

        case .confirmReleaseSleepingWish(let wish):
            state.releaseAlertWish = nil
            releaseSleepingWish(wish)

        case .cancelReleaseSleepingWish:
            state.releaseAlertWish = nil

        case .undoLetGo(let wishId):
            undoLetGo(wishId: wishId)

        case .tapYearReviewBanner:
            presentYearReview()

        case .closeYearReviewBanner:
            closeYearReviewBanner()

        case .yearReviewDismissed:
            state.yearReviewPresentation = nil
            // 회고·목록에서 상세로 들어가 완료 취소·삭제했을 수 있어 다시 읽는다 (GH-34 R-7)
            fetchWishes()

        case .tapNewYearChallengeCard:
            tapNewYearChallengeCard()

        case .tapNewYearChallengeShare:
            tapNewYearChallengeShare()

        case .closeNewYearChallengeCard:
            closeNewYearChallengeCard()

        case .calendarDayChanged:
            // 오늘 숨긴 챌린지 카드가 다음 날 다시 보이게 다시 계산한다 (GH-178 R-8)
            refreshNewYearChallengeCard()

        case .newYearChallengeCompleteDismissed:
            state.newYearChallengeComplete = nil

        case .newYearChallengeCompleteEditWishes:
            state.newYearChallengeComplete = nil
            dependency.router?.push(.newYearChallenge)

        case .modalsCleared:
            if let pending = pendingEndingCredits {
                pendingEndingCredits = nil
                state.endingCredits = pending
            } else {
                presentNewYearChallengeCompletionIfNeeded()
            }

        case .openEndingCredits(let wishId):
            openEndingCredits(wishId: wishId)

        case .endingCreditsDismissed:
            state.endingCredits = nil

        case .toggleWishTotal:
            toggleWishTotal()

        case .tapWishTotalItem(let id):
            tapWishTotalItem(id: id)

        case .syncWidgetChanges:
            syncWidgetChanges()

        case .sheetDismissed:
            handleSheetDismissed()

        case .errorAlertDismissed:
            state.errorMessage = nil
        }
    }

    private func fetchWishes() {
        state.notFinishedCount = dependency.wishRepository.fetchNotFinishCount(category: state.category)
        // 싶 탭에는 완료하지 않은 위시만. 방금 완료해 소감을 묻는 중인 위시는 흐리게 남긴다 (R-14)
        wishes = dependency.wishRepository
            .fetchWishes(category: state.category, sort: state.sortOrder, isOnlyFinished: false)
            .filter { !$0.isSuccess || finishingWishIds.contains($0.id) }
        state.yearReviewBanner = makeYearReviewBanner()
        refreshNewYearChallengeCard()
        state.badges = calculateBadges()
        rebuildItems()
    }

    private func rebuildItems() {
        refreshSleepingWish()
        let openWishes = wishes.filter { !$0.isSuccess }
        state.tagChips = Self.tagChips(of: openWishes)
        state.inProgressCount = openWishes.filter(\.isInProgress).count
        // 고른 태그가 사라졌거나(그 태그 위시를 다 지움·이룸) 하는 중 싶이 0개가 되면 '전체'로 돌아간다 (GH-143 R-4)
        switch state.filter {
        case .tag(let tag) where !state.tagChips.contains(tag):
            state.filter = .all
        case .inProgress where state.inProgressCount == 0:
            state.filter = .all
        default:
            break
        }
        let visibleWishes: [Wish]
        switch state.filter {
        case .all:
            visibleWishes = wishes
        case .inProgress:
            // 다른 하는 중 싶이 남아 있으면, 방금 이뤄 흐리게 남은 싶도 같은 자리에 둔다.
            // 마지막 하는 중 싶을 이루면 위에서 '전체'로 돌아간다 (TC-8)
            visibleWishes = wishes.filter { $0.startedAt != nil }
        case .tag(let tag):
            visibleWishes = wishes.filter { $0.tags.contains(tag) }
        }
        let now = dependency.now()
        state.items = visibleWishes.map {
            HomeWishItem(wish: $0, photoStorage: dependency.photoStorage, now: now, calendar: dependency.calendar)
        }
        // 새로고침으로 지워지거나 이뤄진 싶은 선택에서도 뺀다 — 버튼의 n과 카드 수가 어긋나지 않게 (GH-125 R-1)
        if state.isSelecting {
            state.selectedIds.formIntersection(state.selectableItems.map(\.id))
        }
        refreshWishTotal(visibleWishes: visibleWishes)
        if let banner = state.yearReviewBanner {
            sendYearReviewImpressionIfNeeded(banner: banner)
        }
    }

    private func selectTag(_ tag: String?) {
        guard !state.isReordering, !state.isSelecting else { return }
        let tagType = tag.map { HashtagType(rawValue: $0) != nil ? $0 : "custom" } ?? "all"
        sendClickLog(objectId: .tagFilter, extraParameters: [.tagType: tagType])
        state.filter = tag.map { .tag($0) } ?? .all
        state.isWishTotalExpanded = false
        rebuildItems()
    }

    private func selectInProgressFilter() {
        guard !state.isReordering, !state.isSelecting, state.inProgressCount > 0, state.filter != .inProgress else { return }
        sendClickLog(objectId: .inProgressFilter)
        state.filter = .inProgress
        state.isWishTotalExpanded = false
        rebuildItems()
    }

    /// 지금 카테고리 진행 중 위시의 태그, 많이 쓴 순. 같으면 목록에 먼저 나온 순 (GH-136 R-3)
    static func tagChips(of wishes: [Wish]) -> [String] {
        var counts: [String: Int] = [:]
        var firstSeen: [String] = []
        for tag in wishes.flatMap(\.tags) {
            if counts[tag] == nil { firstSeen.append(tag) }
            counts[tag, default: 0] += 1
        }
        return firstSeen.enumerated()
            .sorted { lhs, rhs in
                let lhsCount = counts[lhs.element] ?? 0
                let rhsCount = counts[rhs.element] ?? 0
                return lhsCount != rhsCount ? lhsCount > rhsCount : lhs.offset < rhs.offset
            }
            .map(\.element)
    }

    private func sendClickLog(objectId: LogObjectId, extraParameters: [ParameterName: Any]? = nil) {
        dependency.logManager.sendEvent(event: ClickEvent(
            screen: screenName,
            objectType: .button,
            objectId: objectId,
            extraParameters: extraParameters
        ))
    }

    private func showToast(_ message: String) {
        toastId += 1
        state.toast = HomeToast(id: toastId, message: message)
    }

    private func showError(_ error: Error) {
        if let localizedError = error as? LocalizedError, let description = localizedError.errorDescription {
            state.errorMessage = description
        } else {
            state.errorMessage = error.localizedDescription
        }
    }

    private func loadThumbnail(wishId: String, maxPixelSize: Int) {
        guard maxPixelSize > 0,
              thumbnails[wishId] == nil,
              let fileName = state.items.first(where: { $0.id == wishId })?.photoFileName else { return }

        dependency.photoStorage.loadThumbnail(fileName: fileName, maxPixelSize: maxPixelSize) { [weak self] image in
            guard let self else { return }
            if let image {
                thumbnails[wishId] = image
            }
        }
    }
}

// MARK: 고정·삭제 (GH-33, GH-28, GH-29, GH-36)
extension HomeViewModel {
    private func togglePin(wish: Wish) {
        guard !wish.isSuccess else { return }
        let category = state.category
        let shouldPin = !wish.isPinned
        // 메뉴는 완료 아닌 위시에만 뜨므로 목록에 이 카테고리의 고정 위시가 모두 있다
        let otherPinnedCount = wishes.filter { $0.isPinned && $0.id != wish.id }.count

        if shouldPin, otherPinnedCount >= Wish.maxPinCountPerCategory {
            showToast(Strings.Home.Pin.limitToast)
            dependency.logManager.sendEvent(event: ImpressionEvent(
                screen: screenName,
                objectType: .banner,
                objectId: .pinLimitToast,
                extraParameters: [.category: category.rawValue]
            ))
            return
        }

        switch dependency.wishRepository.updatePin(wishId: wish.id, isPinned: shouldPin) {
        case .success:
            if shouldPin {
                sendClickLog(objectId: .pinWish, extraParameters: [
                    .category: category.rawValue,
                    .count: otherPinnedCount + 1
                ])
            } else {
                sendClickLog(objectId: .unpinWish, extraParameters: [.category: category.rawValue])
            }
            // 고정 순서가 바뀌므로 정렬을 다시 적용한다 (GH-33 R-4)
            fetchWishes()
        case .failure(let error):
            showError(error)
        }
    }

    private func toggleSelection(_ wish: Wish) {
        guard !wish.isSuccess else { return }
        if state.selectedIds.contains(wish.id) {
            state.selectedIds.remove(wish.id)
        } else {
            state.selectedIds.insert(wish.id)
        }
    }

    /// 고른 싶을 홈에서 보이던 순서 그대로 미리보기에 넘긴다. 완료 흐름 중인 싶은 뺀다 (GH-125 R-4, R-9)
    private func presentShareWishList() {
        guard state.canActOnSelection else { return }
        let wishes = state.selectableItems.map(\.wish).filter { state.selectedIds.contains($0.id) }
        guard !wishes.isEmpty else { return }
        sendClickLog(objectId: .shareSelectedWishes, extraParameters: [
            .count: wishes.count,
            .category: state.category.rawValue
        ])
        state.shareWishList = ShareWishListPresentation(category: state.category, wishes: wishes)
    }

    /// 한 트랜잭션으로 지우고, 성공하면 알림·사진·링크 캐시를 정리한다. 실패하면 아무것도 지우지 않는다 (GH-86 R-4)
    private func deleteSelected() {
        let targets = wishes.filter { state.selectedIds.contains($0.id) }
        guard !targets.isEmpty else { return }
        switch dependency.wishRepository.deleteWishes(ids: targets.map(\.id)) {
        case .success:
            sendClickLog(objectId: .deleteSelectedWishes, extraParameters: [.count: targets.count])
            for wish in targets {
                dependency.notificationManager.cancelNotifications(wish: wish)
                cleanUpDeleted(wish)
            }
            state.isSelecting = false
            state.selectedIds = []
            sendWishTotalImpressionIfNeeded()
        case .failure(let error):
            showError(error)
        }
    }

    private func delete(_ wish: Wish) {
        dependency.wishRepository.deleteWish(id: wish.id)
        // 지운 위시의 예약 알림이 남아 울리지 않게 같이 취소한다 (TC-106)
        dependency.notificationManager.cancelNotifications(wish: wish)
        cleanUpDeleted(wish)
    }

    private func cleanUpDeleted(_ wish: Wish) {
        WishDeletionCleanup(
            preference: dependency.preference,
            linkPreviewCache: dependency.linkPreviewCache,
            photoStorage: dependency.photoStorage
        ).run(wish: wish)
        thumbnails[wish.id] = nil
        wishes.removeAll { $0.id == wish.id }
        state.notFinishedCount = dependency.wishRepository.fetchNotFinishCount(category: state.category)
        state.yearReviewBanner = makeYearReviewBanner()
        refreshNewYearChallengeCard()
        state.badges = calculateBadges()
        rebuildItems()
    }
}

// MARK: 완료 흐름 — 소감 → 배지 축하 → 목록에서 빠짐 (GH-25, GH-35, GH-64 R-14)
extension HomeViewModel {
    private var finisher: WishFinisher {
        WishFinisher(
            wishRepository: dependency.wishRepository,
            notificationManager: dependency.notificationManager,
            photoStorage: dependency.photoStorage,
            preference: dependency.preference,
            logManager: dependency.logManager,
            now: dependency.now,
            calendar: dependency.calendar
        )
    }

    private func finish(_ wish: Wish) {
        guard let targetIndex = wishes.firstIndex(where: { $0.id == wish.id }) else { return }
        switch finisher.finish(wish) {
        case .success(let finishedWish):
            finishingWishIds.insert(finishedWish.id)
            isHomeFinishFlow = true
            wishes[targetIndex] = finishedWish
            state.notFinishedCount = dependency.wishRepository.fetchNotFinishCount(category: state.category)
            state.yearReviewBanner = makeYearReviewBanner()
            state.badges = calculateBadges()
            rebuildItems()
            presentFinishNote(wish: finishedWish)
        case .failure(let error):
            showError(error)
        }
    }

    private func presentFinishNote(wish: Wish) {
        let viewModel = finisher.makeFinishNote(wish: wish)
        viewModel.onSave = { [weak self] savedWish in
            self?.updateWish(savedWish)
        }
        viewModel.onSaveAndClose = { [weak self] in
            self?.endingCreditsReadyWishId = wish.id
        }
        viewModel.onChainNext = { [weak self] previous in
            self?.pendingChainWish = previous
        }
        state.sheet = .finishNote(viewModel)
    }

    private func updateWish(_ wish: Wish) {
        guard let index = wishes.firstIndex(where: { $0.id == wish.id }) else { return }
        wishes[index] = wish
        rebuildItems()
    }

    private func handleSheetDismissed() {
        let dismissedSheet = state.sheet
        state.sheet = nil
        switch dismissedSheet {
        case .finishNote:
            // 이어서 적기를 골랐으면 배지 축하 대신 작성 화면을 연다. 배지는 다음 완료 때 축하한다 (GH-84 R-1)
            if let previous = pendingChainWish {
                pendingChainWish = nil
                completeFinishFlow()
                dependency.router?.openChainedWrite(from: previous)
            } else if !presentBadgeCelebrationIfNeeded() {
                // 소감 시트가 닫힌 뒤에만 배지 축하를 띄운다 (GH-35 R-7)
                completeFinishFlow()
            }
        case .badgeCelebration:
            completeFinishFlow()
        case .letGo:
            // 시트가 다 내려간 뒤에 알럿을 띄운다(시트와 같이 뜨면 알럿이 빠진다)
            if let wish = pendingReleaseWish {
                pendingReleaseWish = nil
                state.releaseAlertWish = wish
            }
        case .sortOrder, .none:
            break
        }
    }

    /// 완료 흐름이 끝났다: 완료한 위시를 목록에서 빼고, 토스트와 이룬 싶 탭 점을 붙인다 (R-14, TC-6)
    private func completeFinishFlow() {
        let wasHomeFinish = isHomeFinishFlow
        isHomeFinishFlow = false
        let readyWishId = endingCreditsReadyWishId
        endingCreditsReadyWishId = nil
        finishingWishIds.removeAll()
        fetchWishes()
        guard wasHomeFinish else { return }

        if let readyWishId {
            toastId += 1
            state.toast = HomeToast(
                id: toastId,
                message: Strings.Home.Toast.endingCreditsReady,
                endingCreditsWishId: readyWishId,
                followUp: Strings.Home.Toast.addedToFinished
            )
        } else {
            showToast(Strings.Home.Toast.addedToFinished)
        }
        if let router = dependency.router, !router.showsFinishedDot {
            router.showsFinishedDot = true
            dependency.logManager.sendEvent(event: ImpressionEvent(
                screen: screenName,
                objectType: .banner,
                objectId: .finishedTabDot
            ))
        }
    }
}

// MARK: 다음 단계 칩 (GH-142)
extension HomeViewModel {
    /// 다음 단계를 체크한다. 남은 단계가 그것뿐이면 체크하고 완료 흐름으로 이어간다 (R-3, R-4, R-5)
    private func checkNextStep(of wish: Wish) {
        guard !state.isReordering, !state.isSelecting,
              let index = wishes.firstIndex(where: { $0.id == wish.id }),
              !wishes[index].isSuccess,
              let step = WishStep.next(in: wishes[index].steps) else { return }
        sendClickLog(objectId: .checkNextStep, extraParameters: [.category: state.category.rawValue])

        switch dependency.wishRepository.toggleStep(wishId: wish.id, stepId: step.id) {
        case .success(let steps):
            wishes[index].steps = steps
            // 완료에 실패해도 셀이 저장된 단계(다 함)를 보이도록 먼저 다시 그린다 (R-5)
            rebuildItems()
            // 아이패드에서 옆 상세 열이 이 위시면 단계를 다시 읽게 한다. 안 그러면 거기서 누를 때 체크가 되돌려진다
            if dependency.router?.padSelection?.id == wish.id {
                dependency.router?.wishesDidChange()
            }
            if let next = WishStep.next(in: steps) {
                showToast(Strings.Home.NextStep.toastFormat(step.title, next.title))
            } else {
                // 마지막 단계였다: 위젯(GH-48 finishWish(lastStepId:))처럼 바로 완료 흐름으로 (R-4)
                finish(wishes[index])
            }
        case .failure(let error):
            showError(error)
        }
    }
}

// MARK: 잠든 위시 (GH-30)
extension HomeViewModel {
    /// 현재 카테고리에 보여줄 잠든 위시를 정한다 (GH-30 R-4, R-5)
    private func refreshSleepingWish() {
        let category = state.category
        guard !resolvedSleepingCategories.contains(category) else {
            state.sleepingWishCard = nil
            return
        }

        let today = dependency.dateProvider()
        let candidates = wishes.filter { !$0.isSuccess }
        if let wishId = sleepingWishIds[category] {
            if let wish = candidates.first(where: { $0.id == wishId }),
               SleepingWishPolicy.isSleeping(wish, today: today) {
                state.sleepingWishCard = makeSleepingCard(wish: wish, today: today)
            } else {
                // 수정·완료·삭제로 더 이상 잠든 위시가 아니면 이번 실행에서는 처리한 것으로 본다
                resolvedSleepingCategories.insert(category)
                state.sleepingWishCard = nil
            }
            return
        }

        guard let wish = SleepingWishPolicy.oldestSleepingWish(in: candidates, today: today) else {
            state.sleepingWishCard = nil
            return
        }
        sleepingWishIds[category] = wish.id
        state.sleepingWishCard = makeSleepingCard(wish: wish, today: today)
        dependency.logManager.sendEvent(event: ImpressionEvent(
            screen: screenName,
            objectType: .card,
            objectId: .sleepingWishCard,
            extraParameters: [.category: category.rawValue]
        ))
    }

    private func makeSleepingCard(wish: Wish, today: Date) -> SleepingWishCard {
        SleepingWishCard(wish: wish, daysSinceTouched: SleepingWishPolicy.daysSinceTouched(wish, today: today))
    }

    private func keepSleepingWish(_ wish: Wish) {
        switch dependency.wishRepository.markChecked(wishId: wish.id) {
        case .success(let checkedWish):
            if let index = wishes.firstIndex(where: { $0.id == wish.id }) {
                wishes[index].lastCheckedAt = checkedWish.lastCheckedAt
            }
            resolvedSleepingCategories.insert(wish.category)
            rebuildItems()
            sendClickLog(objectId: .keepSleepingWish, extraParameters: [.category: wish.category.rawValue])
            showToast(Strings.Home.SleepingWish.Toast.keep)
        case .failure(let error):
            showError(error)
        }
    }

    /// "그냥 지울게요" → 확인 뒤 지운다. `release_sleeping_wish`는 지웠을 때만 보낸다 (GH-132 트래킹)
    private func releaseSleepingWish(_ wish: Wish) {
        dependency.wishRepository.deleteWish(id: wish.id)
        dependency.notificationManager.cancelNotifications(wish: wish)
        resolvedSleepingCategories.insert(wish.category)
        cleanUpDeleted(wish)
        sendClickLog(objectId: .releaseSleepingWish, extraParameters: [.category: wish.category.rawValue])
        showToast(Strings.LetGo.Toast.deleted)
    }
}

// MARK: 보내주기 (GH-132)
extension HomeViewModel {
    private func presentLetGoSheet(_ wish: Wish) {
        let sheet = LetGoSheetViewModel(
            config: .init(wish: wish, screenName: screenName),
            dependency: .init(
                wishRepository: dependency.wishRepository,
                notificationManager: dependency.notificationManager,
                logManager: dependency.logManager
            )
        )
        sheet.onLetGo = { [weak self] saved in
            self?.didLetGo(saved)
        }
        sheet.onDelete = { [weak self] wish in
            self?.pendingReleaseWish = wish
        }
        sheet.onAlreadyLetGo = { [weak self] _ in
            self?.fetchWishes()
            self?.dependency.router?.wishesDidChange()
        }
        pendingReleaseWish = nil
        state.sheet = .letGo(sheet)
    }

    /// 보낸 위시를 목록에서 빼고 "되돌리기" 토스트를 띄운다. 이번 실행에서 그 카테고리의 잠든 위시 카드는 다시 띄우지 않는다 (R-8)
    private func didLetGo(_ wish: Wish) {
        resolvedSleepingCategories.insert(wish.category)
        fetchWishes()
        // 이미 떠 있는 이룬 싶 탭·아이패드 옆 열도 보내준 싶 개수를 다시 읽게 한다
        dependency.router?.wishesDidChange()
        toastId += 1
        state.toast = HomeToast(id: toastId, message: Strings.LetGo.Toast.letGo, undoLetGoWishId: wish.id)
    }

    private func undoLetGo(wishId: String) {
        let restorer = LetGoRestorer(
            wishRepository: dependency.wishRepository,
            notificationManager: dependency.notificationManager,
            logManager: dependency.logManager
        )
        guard case .success = restorer.restore(wishId: wishId, screen: screenName) else { return }
        fetchWishes()
        // 아이패드 옆 열·이룬 싶 탭도 다시 읽게 한다
        dependency.router?.wishesDidChange()
    }
}

// MARK: 연말 회고 배너 (GH-34)
extension HomeViewModel {
    private func makeYearReviewBanner() -> YearReviewEligibility? {
        YearReviewEligibility.make(
            remoteConfigRepository: dependency.remoteConfigRepository,
            wishRepository: dependency.wishRepository,
            now: dependency.now(),
            calendar: dependency.calendar,
            closedYears: dependency.preference.closedYearReviewYears
        )
    }

    private func sendYearReviewImpressionIfNeeded(banner: YearReviewEligibility) {
        guard !didSendYearReviewImpression else { return }
        didSendYearReviewImpression = true
        dependency.logManager.sendEvent(event: ImpressionEvent(
            screen: screenName,
            objectType: .banner,
            objectId: .yearReviewBanner,
            extraParameters: [.year: banner.year]
        ))
    }

    private func presentYearReview() {
        guard let banner = state.yearReviewBanner else { return }
        dependency.logManager.sendEvent(event: ClickEvent(
            screen: screenName,
            objectType: .banner,
            objectId: .yearReviewBanner,
            extraParameters: [.year: banner.year]
        ))
        state.yearReviewPresentation = YearReviewPresentation(year: banner.year)
    }

    private func closeYearReviewBanner() {
        guard let banner = state.yearReviewBanner else { return }
        sendClickLog(objectId: .closeYearReviewBanner, extraParameters: [.year: banner.year])
        dependency.preference.closedYearReviewYears.append(banner.year)
        state.yearReviewBanner = nil
    }
}

// MARK: 새해 챌린지 카드 (GH-166)
extension HomeViewModel {
    /// 기간 안이고 이 기기에서 오늘 숨기지 않았으면 카드를 그린다. 진행도는 전체 카테고리 합 (R-2, R-3, GH-178 R-8)
    private func refreshNewYearChallengeCard() {
        let now = dependency.now()
        guard let challenge = NewYearChallenge.active(
            remoteConfigRepository: dependency.remoteConfigRepository,
            now: now,
            calendar: dependency.calendar
        ), !challenge.isCardHiddenToday(store: dependency.preference, now: now, calendar: dependency.calendar) else {
            state.newYearChallengeCard = nil
            newYearChallengeProgress = nil
            return
        }
        let progress = NewYearChallengeProgress.make(
            challenge: challenge,
            wishRepository: dependency.wishRepository,
            calendar: dependency.calendar
        )
        newYearChallengeProgress = progress
        if !progress.isCompleted { newYearChallengeSeenIncompleteIds.insert(challenge.id) }
        state.newYearChallengeCard = HomeNewYearChallengeCard(
            challenge: challenge,
            endDate: challenge.endDate(calendar: dependency.calendar),
            displayCount: progress.displayCount,
            isCompleted: progress.isCompleted
        )
        presentNewYearChallengeCompletionIfNeeded()
        sendNewYearChallengeImpressionIfNeeded()
    }

    /// 홈에서 적다가 목표에 닿았으면 완료 화면을 띄운다(이번 실행에서 목표 전을 봤을 때만, R-11).
    /// 홈이 맨 위에 보이고 시트·작성 화면이 없을 때만 — 가려져 있으면 챌린지 화면이나 모달이 닫힌 뒤(`modalsCleared`)에 맡긴다.
    /// 기록은 완료 화면이 보일 때 한다
    private func presentNewYearChallengeCompletionIfNeeded() {
        guard state.newYearChallengeComplete == nil,
              let card = state.newYearChallengeCard,
              let progress = newYearChallengeProgress,
              newYearChallengeSeenIncompleteIds.contains(card.challenge.id),
              card.challenge.needsCompletion(progress: progress, store: dependency.preference),
              isHomeOnTop,
              dependency.router?.padShowsNewYearChallenge != true else { return }
        state.newYearChallengeComplete = NewYearChallengeCompletePresentation(challenge: card.challenge)
    }

    private func sendNewYearChallengeImpressionIfNeeded() {
        // 다른 탭·쌓인 화면(챌린지 화면 등)에 가려져 다시 읽을 때는 카드가 안 보인다
        guard !didSendNewYearChallengeImpression, isHomeOnTop else { return }
        didSendNewYearChallengeImpression = true
        dependency.logManager.sendEvent(event: ImpressionEvent(
            screen: screenName,
            objectType: .card,
            objectId: .newyearChallengeCard
        ))
    }

    /// 라우터가 없으면(테스트·미리보기) 보이는 것으로 본다
    private var isHomeOnTop: Bool {
        dependency.router?.isHomeVisible ?? true
    }

    private func tapNewYearChallengeCard() {
        guard state.newYearChallengeCard != nil else { return }
        sendNewYearChallengeCardClick(type: "challenge")
        dependency.router?.push(.newYearChallenge)
    }

    private func tapNewYearChallengeShare() {
        guard let card = state.newYearChallengeCard, card.isCompleted else { return }
        sendNewYearChallengeCardClick(type: "share")
        state.newYearChallengeComplete = NewYearChallengeCompletePresentation(challenge: card.challenge)
    }

    /// 카드 클릭은 GH-166 때처럼 한 이벤트에 `type`(challenge/share)으로 나눈다
    private func sendNewYearChallengeCardClick(type: String) {
        dependency.logManager.sendEvent(event: ClickEvent(
            screen: screenName,
            objectType: .card,
            objectId: .newyearChallengeCard,
            extraParameters: [.type: type]
        ))
    }

    /// "오늘 하루 보지 않기": 이 기기에서 오늘(기기 시간대 자정까지)만 숨긴다. 완료 카드도 같다.
    /// 다음 날 기간 안이면 다시 보이고, 딥링크로는 계속 들어올 수 있다 (R-4, GH-178 R-8)
    private func closeNewYearChallengeCard() {
        guard let card = state.newYearChallengeCard else { return }
        sendClickLog(objectId: .closeNewyearChallengeCard)
        card.challenge.hideCardForToday(store: dependency.preference, now: dependency.now(), calendar: dependency.calendar)
        state.newYearChallengeCard = nil
    }
}

// MARK: 엔딩 크레딧 (GH-212)
extension HomeViewModel {
    private func openEndingCredits(wishId: String) {
        // 토스트가 떠 있는 사이 완료를 취소했거나 지웠을 수 있어 다시 읽는다
        guard let wish = dependency.wishRepository.fetchWish(id: wishId), wish.isSuccess else { return }
        sendClickLog(objectId: .openEndingCredits)
        let presentation = EndingCreditsPresentation(wish: wish)
        if let router = dependency.router, router.presentedModalCount > 0 || router.writeCategory != nil {
            pendingEndingCredits = presentation
        } else {
            state.endingCredits = presentation
        }
    }
}

// MARK: 배지 (GH-35)
extension HomeViewModel {
    private func calculateBadges() -> [Badge] {
        BadgeCalculator.calculate(finishedWishes: dependency.wishRepository.fetchAllFinishedWishes())
    }

    /// 업데이트 직후 첫 진입: 이미 얻은 배지는 축하 없이 축하함으로 넘긴다 (R-8)
    private func initializeBadgesIfNeeded() {
        guard !dependency.preference.isBadgeInitialized else { return }
        let earnedIds = calculateBadges().filter(\.isEarned).map(\.type.rawValue)
        dependency.preference.celebratedBadgeIds.formUnion(earnedIds)
        dependency.preference.isBadgeInitialized = true
    }

    /// 아직 축하하지 않은 배지가 있으면 축하 시트를 띄우고 바로 축하함에 넣는다 (R-6, R-7, R-9). 띄웠으면 true
    private func presentBadgeCelebrationIfNeeded() -> Bool {
        let badges = calculateBadges()
        state.badges = badges
        guard let viewModel = finisher.makeBadgeCelebration(badges: badges) else { return false }
        viewModel.onViewBadges = { [weak self] in
            guard let self else { return }
            state.sheet = nil
            dependency.router?.push(.badgeCollection)
            completeFinishFlow()
        }
        state.sheet = .badgeCelebration(viewModel)
        return true
    }
}

// MARK: 다 합치면 카드 (GH-148)
extension HomeViewModel {
    /// 갖고 싶어요 탭에서만, 보이는 목록(태그 필터 적용 후)으로 합친다 (R-1, R-5)
    private func refreshWishTotal(visibleWishes: [Wish]) {
        let summary = state.category == .wantToGet
            ? WishTotalSummary.make(wishes: visibleWishes, tag: state.selectedTag, preferredCurrency: dependency.defaultCurrency())
            : nil
        state.wishTotal = summary
        if summary == nil { state.isWishTotalExpanded = false }
        sendWishTotalImpressionIfNeeded()
    }

    /// 화면에 실제로 보일 때만 보낸다. 순서 바꾸기·선택 모드에서 숨어 있었으면 모드를 나올 때 보낸다 (TC-14)
    private func sendWishTotalImpressionIfNeeded() {
        guard let summary = state.visibleWishTotal, !didSendWishTotalImpression else { return }
        didSendWishTotalImpression = true
        dependency.logManager.sendEvent(event: ImpressionEvent(
            screen: screenName,
            objectType: .card,
            objectId: .wishTotalSummary,
            extraParameters: [.count: summary.includedCount]
        ))
    }

    private func toggleWishTotal() {
        guard state.visibleWishTotal != nil else { return }
        state.isWishTotalExpanded.toggle()
        guard state.isWishTotalExpanded else { return }
        dependency.logManager.sendEvent(event: ClickEvent(
            screen: screenName,
            objectType: .card,
            objectId: .expandWishTotal
        ))
    }

    private func tapWishTotalItem(id: String) {
        guard state.isWishTotalExpanded,
              let summary = state.visibleWishTotal,
              summary.groups.contains(where: { $0.items.contains { $0.id == id } }) else { return }
        sendClickLog(objectId: .wishTotalItem)
        // 합계에는 미완료 싶만 들어간다
        dependency.router?.push(.wishDetail(id: id, isFinished: false))
    }
}

// MARK: 담은 지 얼마나 됐는지 뱃지 (GH-133)
extension HomeViewModel {
    /// 홈이 나타날 때 경과 뱃지가 1개 이상 보이면 화면 진입당 한 번 (TC-9, TC-10)
    private func sendWaitingSinceImpressionIfNeeded() {
        guard !didSendWaitingSinceImpression else { return }
        let count = state.items.filter { $0.waitingSince != nil }.count
        guard count > 0 else { return }
        didSendWaitingSinceImpression = true
        dependency.logManager.sendEvent(event: ImpressionEvent(
            screen: screenName,
            objectType: .card,
            objectId: .waitingSinceBadge,
            extraParameters: [.count: count]
        ))
    }

    /// 경과 뱃지가 달린 싶을 눌러 상세로 갈 때 (TC-11)
    private func sendWaitingSinceClickIfNeeded(wishId: String) {
        guard state.items.first(where: { $0.id == wishId })?.waitingSince != nil else { return }
        dependency.logManager.sendEvent(event: ClickEvent(
            screen: screenName,
            objectType: .card,
            objectId: .waitingSinceWish
        ))
    }
}

// MARK: 체크 위젯 (GH-48)
extension HomeViewModel {
    /// 위젯에서 완료한 위시의 알림을 지우고, 홈을 다시 읽고, 가장 최근 하나로 소감 시트를 띄운다 (R-7, R-8)
    private func syncWidgetChanges() {
        let sync = HomeWidgetCheckSync(
            store: dependency.widgetCheckStore,
            wishRepository: dependency.wishRepository,
            notificationManager: dependency.notificationManager,
            logManager: dependency.logManager
        )
        let result = sync.consume(lastSyncedAt: widgetSyncedAt)
        widgetSyncedAt = dependency.now()

        if result.needsReload {
            fetchWishes()
        }
        if let wish = result.finishNoteWish, state.sheet == nil {
            presentFinishNote(wish: wish)
        }
    }
}

// MARK: 내가 정한 순서 (GH-73)
extension HomeViewModel {
    private func selectSortOrder(_ sortOrder: HomeSortOrder) {
        sendClickLog(objectId: .sortOrder, extraParameters: [.type: sortOrder.rawValue])
        state.sortOrder = sortOrder
        dependency.preference.homeSortOrder = sortOrder
        state.sheet = nil
        fetchWishes()
    }

    private func moveWish(from source: IndexSet, to destination: Int) {
        guard state.isReordering, let sourceIndex = source.first else { return }
        var ids = state.movableItems.map(\.id)
        guard ids.indices.contains(sourceIndex) else { return }
        let movedId = ids[sourceIndex]
        ids.move(fromOffsets: source, toOffset: destination)
        guard ids != state.movableItems.map(\.id) else { return }

        switch dependency.wishRepository.moveWish(wishId: movedId, orderedIds: ids) {
        case .success:
            dependency.logManager.sendEvent(event: ClickEvent(
                screen: screenName,
                objectType: .card,
                objectId: .moveWish
            ))
            fetchWishes()
        case .failure(let error):
            showError(error)
        }
    }
}
