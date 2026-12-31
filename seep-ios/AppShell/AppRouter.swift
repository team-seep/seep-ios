import Foundation
import Observation

/// 탭 선택·탭별 내비게이션 path·작성 화면 표시를 한 곳에서 들고, 위젯·컨트롤 링크를 화면 이동으로 바꾼다 (GH-64 A-4, R-30).
/// 로그는 이동을 결정한 쪽(`handle`의 반환값을 받은 곳)이 남긴다
@Observable
final class AppRouter {
    struct Dependency {
        let wishRepository: WishRepository
        let deepLinkStore: ReservedDeepLinkStoring
        /// 지금 켜져 있는 새해 챌린지. 링크를 받을 때만 읽는다 (GH-166 R-15)
        let activeNewYearChallenge: () -> NewYearChallenge?

        init(
            wishRepository: WishRepository = WishRepositoryImpl(),
            deepLinkStore: ReservedDeepLinkStoring = Preference.shared,
            activeNewYearChallenge: @escaping () -> NewYearChallenge? = {
                NewYearChallenge.active(remoteConfigRepository: RemoteConfigRepositoryImpl(), now: Date(), calendar: .current)
            }
        ) {
            self.wishRepository = wishRepository
            self.deepLinkStore = deepLinkStore
            self.activeNewYearChallenge = activeNewYearChallenge
        }
    }

    var selectedTab: MainTab = .wish
    var wishPath: [AppDestination] = []
    var finishedPath: [AppDestination] = []
    var settingsPath: [AppDestination] = []
    /// 작성 화면을 띄울 카테고리. nil 이면 닫혀 있다
    var writeCategory: Category? {
        didSet {
            if writeCategory == nil {
                writePreviousWishId = nil
                writeCompanion = nil
                writeDeadline = nil
                writeKeepsCurrentScreen = false
            }
        }
    }
    /// 새해 챌린지 "직접 적기"로 연 작성 화면인지. 저장해도 홈으로 돌아가지 않고 챌린지 화면에 남는다 (GH-166 R-9)
    private(set) var writeKeepsCurrentScreen = false
    /// "이어서 적기"로 연 작성 화면의 앞 위시 id. 작성 화면이 닫히면 비운다 (GH-84 R-2)
    private(set) var writePreviousWishId: String?
    /// 사람별 모아보기 "…랑 하고 싶은 것 적기"로 연 작성 화면에 미리 넣을 사람. 작성 화면이 닫히면 비운다 (GH-122 R-6)
    private(set) var writeCompanion: WishCompanion?
    /// 싶 달력에서 연 작성 화면에 미리 넣을 날. 작성 화면이 닫히면 비운다 (GH-207 R-8)
    private(set) var writeDeadline: Date?
    /// 스플래시가 끝나 메인 탭이 보이는지. 그 전에 온 링크는 맡아 뒀다가 메인이 뜰 때 처리한다
    private(set) var isMainReady = false
    /// `seepSheet`로 띄운 시트 수. 시트가 떠 있으면 위젯 링크를 무시한다
    private(set) var presentedModalCount = 0
    /// 싶 탭에서 마지막으로 고른 카테고리. 적기 시트가 기본 선택으로 쓴다 (R-8).
    /// 앱을 켤 때는 설정의 시작 카테고리(없으면 마지막으로 본 카테고리)로 시작한다 (GH-86 R-2)
    var homeCategory: Category = .wantToDo {
        didSet {
            categoryStore?.lastHomeCategory = homeCategory
            // 아이패드에서는 사이드바가 카테고리를 고른다. 작성을 마치고 카테고리가 바뀌면 사이드바도 따라간다 (GH-99 R-4)
            if isRegularLayout, case .category(let current) = padSection, current != homeCategory {
                padSection = .category(homeCategory)
                padSelection = nil
            }
        }
    }
    /// 싶 탭에서 완료한 뒤 이룬 싶 탭 아이콘에 붙는 점 (R-14)
    var showsFinishedDot = false
    /// 값이 바뀌면 떠 있는 `seepSheet`·풀스크린이 모두 닫힌다 (단축어로 작성 화면을 맨 위에 띄울 때)
    private(set) var dismissAllModalsToken = 0
    /// 지금 탭을 다시 누르면 올라가는 값. 각 탭 루트 목록이 맨 위로 스크롤한다 (R-4)
    private(set) var scrollToTopToken: [MainTab: Int] = [:]
    /// 작성·수정으로 위시가 바뀌면 올라가는 값. 풀스크린이 닫혀도 onAppear 가 다시 오지 않아 목록이 이 값으로 다시 읽는다
    private(set) var wishesChangedToken = 0

    /// 떠 있는 같이 이루기 수락 화면. nil 이면 닫혀 있다 (GH-201)
    var togetherInvite: TogetherInvitePresentation?
    /// 시트·작성 화면이 떠 있어 미뤄 둔 초대. 다 닫히면 띄운다. 메신저에서 직접 누른 링크라 위젯 링크처럼 버리지 않는다 (GH-201)
    var waitingTogetherToken: String?
    /// 상세에서 바로 수정하는 중이다. 초대·소식이 화면을 바꿔 적던 글을 버리지 않게 한다 (GH-201)
    var isEditingDetail = false {
        didSet { if oldValue, !isEditingDetail { presentWaitingTogetherInvite() } }
    }
    /// "나도 이뤘어요"로 홈에 맡긴 이루기. 홈이 보이면 평소 완료 흐름을 연다 (GH-201)
    var pendingFinishWishId: String?

    // MARK: 아이패드 (GH-99)

    /// 화면 폭이 regular 인지. `setRegularLayout(_:)`으로만 바꾼다 (R-2)
    private(set) var isRegularLayout = false
    /// 사이드바에서 고른 항목 (R-4)
    private(set) var padSection: PadSection = .category(.wantToDo)
    /// 홈·이룬 싶 목록 옆 상세 열의 위시. nil 이면 빈 상세 (R-5, R-7)
    var padSelection: PadWishSelection? {
        didSet {
            if padSelection != nil { padShowsNewYearChallenge = false }
        }
    }
    /// 싶 섹션 상세 열에 새해 챌린지 화면을 보이는지 (GH-166 R-16)
    private(set) var padShowsNewYearChallenge = false
    /// 챌린지 링크가 왔는데 Remote Config 가 아직 적용 전이라 꺼져 보였다. 적용되면 한 번 다시 본다 (GH-166 R-14)
    private var pendingChallengeLink = false
    /// 설정 오른쪽 열의 하위 화면 (R-11)
    var padSettingsDetail: AppDestination?
    /// 배지·지도 열에 쌓는 화면. 이 두 항목은 상세 열이 없어 지금처럼 쌓는다
    var padSectionPath: [AppDestination] = []
    /// 아이패드 지도 항목을 열 때 맞출 핀 (GH-134 R-6). 사이드바에서 고르면 비운다
    private(set) var padPlaceMapFocusWishId: String?
    /// 아이패드 지도 항목을 열 때 고를 필터. 도장첩 '지도로 보기'만 '다녀온 곳'이고 사이드바에서 고르면 '가고 싶은 곳'이다 (GH-170 R-10, R-12)
    private(set) var padPlaceMapFilter: PlaceMapFilter = .want
    /// 지도 항목을 핀에 맞춰 열라는 요청마다 오른다. 같은 핀을 다시 요청해도 지도를 새로 열어 그 핀으로 옮긴다
    private(set) var padPlaceMapRequestId = 0
    /// 홈이 그리드 보기인지. 그리드는 고른 위시가 없으면 상세 열을 닫고 넓게 쓴다 (R-5, TC-7)
    var padHomeUsesGrid = false
    /// regular 동안 DB 변경을 듣는다. 상세 열에서 바꾼 내용을 목록 열에 반영한다 (TC-4)
    private var wishChangeObservation: WishChangeObservation?

    let dependency: Dependency

    /// 링크를 맡아 두는 `Preference`가 카테고리도 기억한다. 테스트 스텁이면 nil (GH-86)
    private var categoryStore: HomeCategoryStoring? {
        dependency.deepLinkStore as? HomeCategoryStoring
    }

    init(dependency: Dependency = Dependency()) {
        self.dependency = dependency
        if let store = dependency.deepLinkStore as? HomeCategoryStoring {
            homeCategory = store.startCategory ?? store.lastHomeCategory
        }
    }

    /// 탭 루트 위에 무언가 떠 있는지(어느 탭의 push 든, 시트·작성 화면이든)
    var isShowingAboveRoot: Bool {
        presentedModalCount > 0
            || writeCategory != nil
            || !wishPath.isEmpty
            || !finishedPath.isEmpty
            || !settingsPath.isEmpty
            || !padSectionPath.isEmpty
    }

    func wishesDidChange() {
        wishesChangedToken += 1
    }

    func modalDidAppear() {
        presentedModalCount += 1
    }

    func modalDidDisappear() {
        presentedModalCount = max(0, presentedModalCount - 1)
        presentPendingIntentIfPossible()
        presentWaitingTogetherInvite()
    }

    func select(_ tab: MainTab) {
        if tab == selectedTab {
            // 지금 탭을 다시 누르면 루트로 돌아가고, 이미 루트면 맨 위로 스크롤한다 (R-4)
            if path(for: tab).isEmpty {
                scrollToTopToken[tab, default: 0] += 1
            } else {
                setPath([], for: tab)
            }
        } else {
            selectedTab = tab
        }
        if tab == .finished {
            showsFinishedDot = false
        }
    }

    func path(for tab: MainTab) -> [AppDestination] {
        switch tab {
        case .wish: return wishPath
        case .finished: return finishedPath
        case .settings: return settingsPath
        }
    }

    func setPath(_ path: [AppDestination], for tab: MainTab) {
        switch tab {
        case .wish: wishPath = path
        case .finished: finishedPath = path
        case .settings: settingsPath = path
        }
    }

    /// 지금 탭에 화면을 쌓는다. 아이패드에서는 상세를 옆 열에, 배지·지도를 사이드바 항목으로 연다 (GH-99 R-5)
    func push(_ destination: AppDestination) {
        if isRegularLayout, routePadPush(destination) { return }
        var current = path(for: selectedTab)
        current.append(destination)
        setPath(current, for: selectedTab)
    }

    /// 싶 적기 컨트롤·단축어(GH-49). 위젯 링크와 달리 다른 화면이 떠 있어도 작성 화면을 맨 위에 띄운다 (GH-49 R-5, R-12).
    /// 시트가 떠 있으면 먼저 모두 닫고, 닫히는 애니메이션이 끝난 뒤 작성 화면을 띄운다
    @discardableResult
    func openFromIntent(_ deepLink: WidgetDeepLink) -> WidgetDeepLink? {
        guard case .add(let category, _) = deepLink, let url = deepLink.url else {
            return deepLink.url.flatMap { open(url: $0) }
        }
        guard isMainReady else {
            dependency.deepLinkStore.reservedDeepLink = url.absoluteString
            return nil
        }
        // 단축어로 연 작성에는 모아보기에서 미뤄 둔 사람·달력에서 미뤄 둔 날을 싣지 않는다
        writeCompanion = nil
        writeDeadline = nil
        writeKeepsCurrentScreen = false
        if writeCategory != nil {
            writeCategory = category
            return deepLink
        }
        if presentedModalCount > 0 {
            dismissAllModalsToken += 1
            pendingIntentCategory = category
            return deepLink
        }
        writeCategory = category
        return deepLink
    }

    /// 적금 계획 알림을 눌렀을 때 (GH-121 R-6). 위젯 링크와 달리 탭에 쌓인 화면(다른 위시 상세 등)이 있어도 비우고 그 위시 상세를 연다.
    /// 시트·작성 화면이 떠 있거나 상세를 고치는 중이면 입력을 잃을 수 있어 위젯 링크처럼 버린다. 메인이 뜨기 전이면 맡아 둔다
    @discardableResult
    func openFromNotification(url: URL) -> WidgetDeepLink? {
        if isMainReady, presentedModalCount == 0, writeCategory == nil, !isEditingDetail,
           case .wish(let id, _) = WidgetDeepLink(string: url.absoluteString),
           dependency.wishRepository.fetchWish(id: id) != nil {
            wishPath = []
            finishedPath = []
            settingsPath = []
            padSectionPath = []
        }
        return open(url: url)
    }

    /// 새해 챌린지 "직접 적기". 저장하면 챌린지 화면으로 돌아온다 (GH-166 R-9)
    func openWriteKeepingCurrentScreen(category: Category) {
        guard writeCategory == nil else { return }
        writeCategory = category
        writeKeepsCurrentScreen = true
    }

    /// 싶 달력 "새로 적기". 그 날짜가 들어간 작성 화면을 열고, 저장하면 달력으로 돌아온다 (GH-207 R-8)
    func openWrite(on day: Date) {
        guard writeCategory == nil else { return }
        writePreviousWishId = nil
        writeCompanion = nil
        writeDeadline = day
        writeKeepsCurrentScreen = true
        if presentedModalCount > 0 {
            pendingIntentCategory = homeCategory
            return
        }
        writeCategory = homeCategory
    }

    /// 이룬 위시에 이어서 같은 카테고리의 작성 화면을 연다. 닫히는 시트가 있으면 다 닫힌 뒤 연다 (GH-84 R-1~R-3)
    func openChainedWrite(from wish: Wish) {
        guard writeCategory == nil else { return }
        writeCompanion = nil
        writePreviousWishId = wish.id
        if presentedModalCount > 0 {
            pendingIntentCategory = wish.category
            return
        }
        writeCategory = wish.category
    }

    /// 그 사람이 들어간 작성 화면을 연다. 카테고리는 홈에서 마지막으로 본 것이고 문서에서 바꿀 수 있다 (GH-122 R-6)
    func openCompanionWrite(with companion: WishCompanion) {
        guard writeCategory == nil else { return }
        writePreviousWishId = nil
        writeCompanion = companion
        if presentedModalCount > 0 {
            pendingIntentCategory = homeCategory
            return
        }
        writeCategory = homeCategory
    }

    /// 시트가 모두 닫힌 뒤(`modalDidDisappear`로 0이 되면) 미뤄 둔 작성 화면을 띄운다
    private var pendingIntentCategory: Category? {
        didSet { presentPendingIntentIfPossible() }
    }

    private func presentPendingIntentIfPossible() {
        guard let category = pendingIntentCategory, presentedModalCount == 0 else { return }
        pendingIntentCategory = nil
        writeCategory = category
    }

    /// `.onOpenURL`로 받은 위젯 링크. 메인이 아직 없으면 맡아 두고, 있으면 바로 처리한다
    @discardableResult
    func open(url: URL) -> WidgetDeepLink? {
        guard WidgetDeepLink(string: url.absoluteString) != nil else { return nil }
        dependency.deepLinkStore.reservedDeepLink = url.absoluteString
        guard isMainReady else { return nil }
        return consumeReservedDeepLink()
    }

    /// 스플래시가 끝나고 메인 탭이 처음 보일 때 부른다
    @discardableResult
    func mainDidAppear() -> WidgetDeepLink? {
        isMainReady = true
        return consumeReservedDeepLink()
    }

    /// 맡아 둔 링크를 한 번 처리하고 지운다. 실제로 화면을 옮겼으면 그 링크를 돌려준다
    @discardableResult
    func consumeReservedDeepLink() -> WidgetDeepLink? {
        let reserved = dependency.deepLinkStore.reservedDeepLink
        guard !reserved.isEmpty else { return nil }
        dependency.deepLinkStore.reservedDeepLink = ""

        guard let deepLink = WidgetDeepLink(string: reserved) else { return nil }
        return handle(deepLink) ? deepLink : nil
    }

    /// 링크를 화면 이동으로 바꾼다. 옮겼으면 true
    @discardableResult
    func handle(_ deepLink: WidgetDeepLink) -> Bool {
        // 작성 화면이 떠 있을 때 다시 적기 링크가 오면 카테고리만 바꾼다 (GH-49 R-5)
        if case .add(let category, _) = deepLink, writeCategory != nil {
            writeCategory = category
            return true
        }
        if case .together(let token) = deepLink {
            openTogetherInvite(token: token)
            return true
        }
        // 다른 화면이 떠 있으면 링크를 버린다. 남기면 다음 실행 때 엉뚱한 화면이 열린다 (GH-50)
        guard !isShowingAboveRoot || closeWidgetGuide(for: deepLink) else { return false }

        switch deepLink {
        case .add(let category, _):
            writeCategory = category
            return true

        case .wish(let id, let source):
            // 위젯이 갱신되기 전에 위시가 지워졌으면 홈만 보여준다 (GH-47 R-10, GH-48 R-9)
            guard let wish = dependency.wishRepository.fetchWish(id: id) else {
                // 근처 알림은 눌렀다는 것 자체가 앱을 연 이유라 홈을 보여 준다 (GH-126 R-8)
                return source == .nearbyAlert ? handle(.home(source: source)) : false
            }
            // 근처 알림이 남아 있던 사이에 이뤘으면 상세 대신 홈을 연다 (GH-126 R-8)
            if source == .nearbyAlert, wish.isSuccess {
                return handle(.home(source: source))
            }
            showDetail(of: wish)
            return true

        case .home:
            showHome()
            return true

        case .challenge:
            // 기간 밖이거나 Remote Config 가 꺼져 있으면 홈만 연다. 남은 캐시·공유된 링크 대비 (GH-166 R-15).
            // 처음 설치 직후처럼 아직 적용 전이라 꺼져 보일 수 있어, 적용을 마치면 한 번 더 본다 (R-14)
            showHome()
            if dependency.activeNewYearChallenge() != nil {
                push(.newYearChallenge)
            } else {
                pendingChallengeLink = true
            }
            return true

        case .together:
            return false // 위에서 처리했다
        }
    }

    /// Remote Config 적용을 마쳤다. 홈 카드를 다시 읽고, 꺼져 보여 홈만 연 챌린지 링크가 있으면 이제 켜졌는지 본다 (GH-166 R-14)
    func remoteConfigDidActivate() {
        wishesDidChange()
        guard pendingChallengeLink else { return }
        pendingChallengeLink = false
        // 그사이 다른 화면으로 옮겼으면 끼어들지 않는다 (GH-50)
        guard !isShowingAboveRoot, !padShowsNewYearChallenge, padSelection == nil,
              dependency.activeNewYearChallenge() != nil else { return }
        if isRegularLayout {
            guard case .category = padSection else { return }
        } else {
            guard selectedTab == .wish else { return }
        }
        push(.newYearChallenge)
    }

    /// 싶 탭 홈 목록이 맨 위에 보이는지(다른 탭·쌓인 화면·시트가 없음). 홈 카드 노출·완료 화면 판단용 (GH-166)
    var isHomeVisible: Bool {
        if isRegularLayout {
            guard case .category = padSection else { return false }
        } else {
            guard selectedTab == .wish else { return false }
        }
        return wishPath.isEmpty && presentedModalCount == 0 && writeCategory == nil
    }

    private func showHome() {
        if isRegularLayout {
            if case .category = padSection {} else { selectPadSection(.category(homeCategory)) }
        } else {
            selectedTab = .wish
        }
    }
}

// MARK: - 아이패드 (GH-99)

extension AppRouter {
    /// 화면 폭이 바뀔 때 루트가 부른다. compact ↔ regular 로 바뀌어도 보던 카테고리·위시를 잇는다 (R-2, TC-5)
    func setRegularLayout(_ isRegular: Bool) {
        guard isRegular != isRegularLayout else { return }
        if isRegular {
            moveToPadLayout()
            wishChangeObservation = dependency.wishRepository.observeChanges { [weak self] in
                self?.wishesDidChange()
            }
        } else {
            moveToPhoneLayout()
            wishChangeObservation?.cancel()
            wishChangeObservation = nil
        }
        isRegularLayout = isRegular
    }

    /// 사이드바 항목을 고른다. 다른 항목으로 옮기면 그 열에 쌓인 화면·상세는 닫는다 (R-4)
    func selectPadSection(_ section: PadSection) {
        padSection = section
        padPlaceMapFocusWishId = nil
        padPlaceMapFilter = .want
        padSelection = nil
        padShowsNewYearChallenge = false
        padSettingsDetail = nil
        padSectionPath = []
        // 보이지 않는 열의 스택도 비운다. 남아 있으면 `isShowingAboveRoot`가 위젯 링크를 막는다
        wishPath = []
        finishedPath = []
        settingsPath = []
        switch section {
        case .category(let category):
            selectedTab = .wish
            if homeCategory != category { homeCategory = category }
        case .finished:
            selectedTab = .finished
            showsFinishedDot = false
        case .badges:
            selectedTab = .finished
        case .placeMap:
            selectedTab = .wish
        case .settings:
            selectedTab = .settings
        }
    }

    /// 상세 열을 비운다(상세에서 지우기·완료 취소를 마쳤을 때)
    func closePadDetail() {
        padSelection = nil
        padShowsNewYearChallenge = false
    }

    /// 보던 섹션의 목록 열에 쌓는다(상세 ⋯ "홈 화면에 두는 법" 등, GH-216 R-16). 맨 위에 이미 있으면 그대로 두고, 설정에는 쌓을 목록이 없다
    private func pushOntoPadList(_ destination: AppDestination) -> Bool {
        if [wishPath, finishedPath, padSectionPath].contains(where: { $0.last == destination }) { return true }
        switch padSection {
        case .category:
            wishPath.append(destination)
        case .finished:
            finishedPath.append(destination)
        case .badges, .placeMap:
            padSectionPath.append(destination)
        case .settings: return false
        }
        return true
    }

    /// 아이패드에서 다르게 여는 화면이면 열고 true. false 면 지금 탭에 쌓는다
    private func routePadPush(_ destination: AppDestination) -> Bool {
        switch destination {
        case .wishDetail(let id, let isFinished):
            switch padSection {
            case .category, .finished:
                padSelection = PadWishSelection(id: id, isFinished: isFinished)
                return true
            case .badges, .placeMap:
                padSectionPath.append(destination)
                return true
            case .settings:
                return false
            }
        case .newYearChallenge:
            // 싶 섹션을 고르고 상세 열에 연다 (GH-166 R-16)
            if case .category = padSection {} else { selectPadSection(.category(homeCategory)) }
            padSelection = nil
            padShowsNewYearChallenge = true
            return true
        case .badgeCollection:
            selectPadSection(.badges)
            return true
        case .placeMap(let focusWishId, let filter):
            selectPadSection(.placeMap)
            padPlaceMapFocusWishId = focusWishId
            padPlaceMapFilter = filter
            padPlaceMapRequestId += 1
            return true
        case .widgetGuide, .controlGuide, .license:
            guard padSection == .settings else { return pushOntoPadList(destination) }
            padSettingsDetail = destination
            return true
        case .companionWishes:
            // 상세 열에서 눌러도 목록 열에 쌓는다. 모아보기에서 고른 위시는 다시 상세 열에 열린다
            return pushOntoPadList(destination)
        case .search, .yearReviewList, .visitedStamps, .wishCalendar:
            switch padSection {
            case .badges, .placeMap:
                padSectionPath.append(destination)
                return true
            case .category, .finished, .settings:
                return false
            }
        }
    }

    private static func isPlaceMap(_ destination: AppDestination) -> Bool {
        if case .placeMap = destination { return true }
        return false
    }

    /// 탭 + 쌓인 화면 → 사이드바 항목 + 상세 열
    private func moveToPadLayout() {
        var tabPath = path(for: selectedTab)
        // 상세 "가는 김에"(싶 탭)·도장첩 '지도로 보기'(이룬 싶 탭)에서 연 지도는 다른 화면 위에 쌓여 있다.
        // 마지막 지도부터 위를 지도 항목으로 옮긴다 (GH-134, GH-170 R-10)
        if selectedTab != .settings, let mapIndex = tabPath.lastIndex(where: Self.isPlaceMap) {
            if case .placeMap(let focusWishId, let filter) = tabPath[mapIndex] {
                padPlaceMapFocusWishId = focusWishId
                padPlaceMapFilter = filter
            }
            padSection = .placeMap
            padSectionPath = Array(tabPath[tabPath.index(after: mapIndex)...])
            setPath([], for: selectedTab)
            selectedTab = .wish
            setPath([], for: .wish)
            return
        }
        switch selectedTab {
        case .wish:
            padSection = .category(homeCategory)
        case .finished:
            if tabPath.first == .badgeCollection {
                padSection = .badges
                padSectionPath = Array(tabPath.dropFirst())
                tabPath = []
            } else {
                padSection = .finished
            }
        case .settings:
            padSection = .settings
            if let last = tabPath.last, [.widgetGuide, .controlGuide, .license].contains(last) {
                padSettingsDetail = last
                tabPath.removeLast()
            }
        }
        if case .wishDetail(let id, let isFinished) = tabPath.last {
            padSelection = PadWishSelection(id: id, isFinished: isFinished)
            tabPath.removeLast()
        } else if selectedTab == .wish, tabPath.last == .newYearChallenge {
            padShowsNewYearChallenge = true
            tabPath.removeLast()
        }
        setPath(tabPath, for: selectedTab)
    }

    /// 사이드바 항목 + 상세 열 → 탭 + 쌓인 화면
    private func moveToPhoneLayout() {
        switch padSection {
        case .placeMap:
            selectedTab = .wish
            wishPath = [.placeMap(focusWishId: padPlaceMapFocusWishId, filter: padPlaceMapFilter)] + padSectionPath
        case .badges:
            selectedTab = .finished
            finishedPath = [.badgeCollection] + padSectionPath
        case .category, .finished:
            if let selection = padSelection {
                setPath(path(for: selectedTab) + [.wishDetail(id: selection.id, isFinished: selection.isFinished)], for: selectedTab)
            } else if padShowsNewYearChallenge {
                setPath(path(for: selectedTab) + [.newYearChallenge], for: selectedTab)
            }
        case .settings:
            if let detail = padSettingsDetail {
                settingsPath.append(detail)
            }
        }
        padSelection = nil
        padShowsNewYearChallenge = false
        padSettingsDetail = nil
        padSectionPath = []
    }
}
