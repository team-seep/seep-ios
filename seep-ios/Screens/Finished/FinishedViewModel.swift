import CoreGraphics
import Foundation
import Observation

extension FinishedViewModel {
    enum Action: Equatable {
        /// 탭이 보일 때마다. 다른 곳(위젯·상세)에서 바뀐 완료 상태를 다시 읽는다 (TC-203)
        case onAppear
        case selectFilter(Category?)
        case tapWish(id: String)
        case tapSearch
        case tapBadgeCollection
        case tapYearReview
        /// 잔디 카드가 화면에 나타남. 노출 로그는 화면당 한 번 (GH-146 TC-13)
        case grassAppeared
        /// 잔디 칸을 누름 → 그날 시트 (GH-146 R-5)
        case tapGrassDay(Date)
        /// 그날 시트의 줄을 누름 → 시트를 닫고 위시 상세 (GH-146 TC-7)
        case tapActivityWish(WishActivity)
        case activityDayDismissed
        /// "기대보다 좋았어요" 요약 카드가 화면에 나타남. 노출 로그는 화면당 한 번 (GH-139 TC-12)
        case expectationSummaryAppeared
        /// 요약 카드 "모아 보기"/"전체 보기" — 목록을 기대보다 좋았던 싶만으로 거르거나 푼다 (GH-139 R-7)
        case tapExpectationBetterFilter
        /// [이룬 싶 | 보내준 싶] 전환 (GH-132 R-6)
        case selectList(FinishedList)
        /// 보내준 싶 줄 → 보기 전용 상세 (R-7)
        case tapLetGoWish(id: String)
        /// 보내준 싶 길게 누르기 "다시 꺼내기" (R-7)
        case restoreLetGoWish(id: String)
        /// 보내준 싶 길게 누르기 "완전히 지우기" → 확인 알럿 (R-7)
        case tapDeleteLetGoWish(id: String)
        case confirmDeleteLetGoWish
        case cancelDeleteLetGoWish
        /// '다녀온 곳' 카드 → 도장첩 (GH-170 R-3)
        case tapVisitedStamps
        /// "1년 전 오늘" 카드가 화면에 나타남. 노출 로그는 화면당 한 번 (GH-131 TC-10)
        case onThisDayAppeared
        /// 카드의 줄을 누름 → 그 위시 상세(이룬 싶) (GH-131 R-4)
        case tapOnThisDayWish(id: String)
        /// 카드 줄의 사진 썸네일이 필요함 (GH-131 R-2)
        case loadOnThisDayThumbnail(wishId: String, maxPixelSize: Int)
        case routeHandled
    }

    struct State: Equatable {
        /// 세 카테고리를 합친 이룬 싶 수 (R-17)
        var totalCount = 0
        var filter: Category?
        var sections: [FinishedSection] = []
        var earnedBadgeCount = 0
        /// 최근에 얻은 배지부터 최대 5개 (R-18)
        var recentBadges: [BadgeType] = []
        var yearReview: YearReviewEligibility?
        /// 조회 범위 안에 행동이 없으면 nil 이고 카드를 숨긴다 (GH-146 R-6)
        var grass: ActivityGrass?
        /// 열려 있는 그날 시트 (GH-146 R-5)
        var activityDay: ActivityDay?
        /// 기대 비교를 남긴 싶이 3개 미만이면 nil 이고 카드를 숨긴다 (GH-139 R-6)
        var expectationSummary: ExpectationSummary?
        /// "모아 보기"로 기대보다 좋았던 싶만 보는 중. 카테고리 필터와 함께 걸린다 (GH-139 R-7)
        var isBetterFilterOn = false
        /// 보고 있는 목록. 보내준 싶이 0개가 되면 이룬 싶으로 돌아간다 (GH-132 R-6)
        var list: FinishedList = .finished
        var letGoCount = 0
        var letGoSections: [LetGoSection] = []
        /// "완전히 지우기" 확인 알럿 대상 (R-7)
        var deleteLetGoWish: Wish?
        /// 도장이 0개면 nil (GH-170 R-3)
        var visitedStamps: VisitedStampsSummary?
        /// 오늘이 기념일인 이룬 싶이 없으면 nil 이고 카드를 숨긴다 (GH-131 R-1)
        var onThisDay: OnThisDayCard?

        /// 보내준 싶이 하나라도 있을 때만 전환을 보인다 (TC-7)
        var isListSwitchVisible: Bool { letGoCount > 0 }
        var isEmpty: Bool { totalCount == 0 }
        /// 이룬 싶은 있는데 고른 카테고리에만 없을 때 (R-22)
        var isFilteredEmpty: Bool { totalCount > 0 && sections.isEmpty }
        /// '다녀온 곳' 카드: 도장이 있고 필터가 전체·가고 싶어요일 때만 (GH-170 R-3, TC-9)
        var visibleVisitedStamps: VisitedStampsSummary? {
            filter == nil || filter == .wantToGo ? visitedStamps : nil
        }
    }

    enum Route: Equatable {
        case push(AppDestination)
        case yearReview(year: Int)
        /// 다시 꺼냈다: 토스트를 띄우고 싶 탭의 그 카테고리로 간다 (GH-132 R-7)
        case restored(toast: String, category: Category)
        /// 보내준 싶을 완전히 지웠다: 아이패드 상세 열에 그 위시가 떠 있으면 닫는다
        case deleted(wishId: String)
        case errorAlert(String)
    }

    struct Dependency {
        let wishRepository: WishRepository
        let remoteConfigRepository: RemoteConfigRepository
        let logManager: LogManagerProtocol
        let notificationManager: NotificationManagerProtocol
        /// 보내준 싶 "완전히 지우기" 뒤 정리 (상세 삭제와 같음)
        let preference: Preference
        let linkPreviewCache: LinkPreviewCaching
        let photoStorage: WishPhotoStorage
        let now: () -> Date
        let calendar: Calendar

        init(
            wishRepository: WishRepository = WishRepositoryImpl(),
            remoteConfigRepository: RemoteConfigRepository = RemoteConfigRepositoryImpl(),
            logManager: LogManagerProtocol = LogManager.shared,
            notificationManager: NotificationManagerProtocol = NotificationManager.shared,
            preference: Preference = .shared,
            linkPreviewCache: LinkPreviewCaching = LinkPreviewCache.shared,
            photoStorage: WishPhotoStorage = WishPhotoStorageImpl.shared,
            now: @escaping () -> Date = Date.init,
            calendar: Calendar = .current
        ) {
            self.wishRepository = wishRepository
            self.remoteConfigRepository = remoteConfigRepository
            self.logManager = logManager
            self.notificationManager = notificationManager
            self.preference = preference
            self.linkPreviewCache = linkPreviewCache
            self.photoStorage = photoStorage
            self.now = now
            self.calendar = calendar
        }
    }
}

/// 이룬 싶 탭 "1년 전 오늘 이룬 싶" 카드 (GH-131 R-1 ~ R-3)
struct OnThisDayCard: Equatable {
    /// 최근 해부터 최대 3줄 (R-3)
    let rows: [OnThisDayEntry]
    /// 오늘이 기념일인 이룬 싶 전체 수. 2 이상이면 "예전 오늘 이룬 싶 n개"로 묶는다
    let totalCount: Int

    var isGrouped: Bool { totalCount > 1 }
}

/// 잔디 칸을 눌러 여는 그날 시트 (GH-146 R-5)
struct ActivityDay: Equatable, Identifiable {
    /// 그날 0시
    let date: Date
    /// 시간순 (`WishActivity.chronological`)
    let activities: [WishActivity]

    var id: Date { date }
}

/// 이룬 싶 탭 (GH-64 R-17 ~ R-22, GH-146 잔디, GH-139 기대 비교 요약, GH-131 1년 전 오늘)
@Observable
final class FinishedViewModel {
    static let recentBadgeLimit = 5

    let screenName: ScreenName = .finished
    private(set) var state = State()
    private(set) var route: Route?
    /// "1년 전 오늘" 카드 줄의 사진 썸네일 (파일 이름 → 이미지). 사진을 바꾸면 파일 이름이 바뀌어 새로 읽는다.
    /// 이미지는 Equatable 이 아니라 state 밖에 둔다
    private(set) var thumbnails: [String: CGImage] = [:]

    private let dependency: Dependency
    private var finishedWishes: [Wish] = []
    private var letGoWishes: [Wish] = []
    private var activitiesByDay: [Date: [WishActivity]] = [:]
    private var didLogGrassImpression = false
    private var didLogExpectationImpression = false
    private var didLogOnThisDayImpression = false
    /// 카드가 처음 썸네일을 청한 크기. 다시 읽을 때(사진을 받음·바꿈) 같은 크기로 다시 청한다
    private var onThisDayThumbnailPixelSize: Int?

    init(dependency: Dependency = Dependency()) {
        self.dependency = dependency
    }

    func send(_ action: Action) {
        switch action {
        case .onAppear:
            reload()

        case .selectFilter(let filter):
            // 카테고리를 바꾸면 모아 보기를 푼다 (GH-139 R-7)
            if filter != state.filter { state.isBetterFilterOn = false }
            state.filter = filter
            rebuildSections()

        case .tapWish(let id):
            route = .push(.wishDetail(id: id, isFinished: true))

        case .tapSearch:
            route = .push(.search(finishedOnly: true))

        case .tapBadgeCollection:
            sendClickLog(objectId: .badgeCollection)
            route = .push(.badgeCollection)

        case .tapYearReview:
            guard let yearReview = state.yearReview else { return }
            sendClickLog(objectId: .yearReviewCard, extraParameters: [.year: yearReview.year])
            route = .yearReview(year: yearReview.year)

        case .grassAppeared:
            logGrassImpressionOnce()

        case .tapGrassDay(let date):
            openActivityDay(date)

        case .tapActivityWish(let activity):
            sendClickLog(objectId: .activityDayWish)
            state.activityDay = nil
            route = .push(.wishDetail(id: activity.wishId, isFinished: activity.isWishFinished))

        case .activityDayDismissed:
            state.activityDay = nil

        case .expectationSummaryAppeared:
            logExpectationImpressionOnce()

        case .tapExpectationBetterFilter:
            toggleBetterFilter()

        case .selectList(let list):
            selectList(list)

        case .tapLetGoWish(let id):
            // 이룬 싶 탭에서 연 상세라 수정·시작이 없다. 보내준 싶이면 상세가 보기 전용으로 그린다 (R-7)
            route = .push(.wishDetail(id: id, isFinished: true))

        case .restoreLetGoWish(let id):
            restoreLetGoWish(id: id)

        case .tapDeleteLetGoWish(let id):
            state.deleteLetGoWish = letGoWishes.first { $0.id == id }

        case .confirmDeleteLetGoWish:
            deleteLetGoWish()

        case .cancelDeleteLetGoWish:
            state.deleteLetGoWish = nil

        case .tapVisitedStamps:
            guard state.visibleVisitedStamps != nil else { return }
            dependency.logManager.sendEvent(event: ClickEvent(screen: screenName, objectType: .card, objectId: .visitedStamps))
            route = .push(.visitedStamps)

        case .onThisDayAppeared:
            logOnThisDayImpressionOnce()

        case .tapOnThisDayWish(let id):
            tapOnThisDayWish(id: id)

        case .loadOnThisDayThumbnail(let wishId, let maxPixelSize):
            loadOnThisDayThumbnail(wishId: wishId, maxPixelSize: maxPixelSize)

        case .routeHandled:
            route = nil
        }
    }

    private func reload() {
        finishedWishes = dependency.wishRepository.fetchAllFinishedWishes().filter(\.isSuccess)
        state.totalCount = finishedWishes.count

        let badges = BadgeCalculator.calculate(finishedWishes: finishedWishes, calendar: dependency.calendar)
        let earned = badges.filter(\.isEarned)
        state.earnedBadgeCount = earned.count
        state.recentBadges = earned
            .sorted { ($0.earnedDate ?? .distantPast) > ($1.earnedDate ?? .distantPast) }
            .prefix(Self.recentBadgeLimit)
            .map(\.type)

        // 카드에는 닫기가 없어 닫은 연도와 상관없이 기간이면 보인다 (R-18)
        state.yearReview = YearReviewEligibility.make(
            remoteConfigRepository: dependency.remoteConfigRepository,
            wishRepository: dependency.wishRepository,
            now: dependency.now(),
            calendar: dependency.calendar
        )
        reloadGrass()
        reloadOnThisDay()
        state.expectationSummary = ExpectationSummary.make(finishedWishes: finishedWishes)
        state.visitedStamps = VisitedStampBook.summary(from: finishedWishes)
        // 카드가 사라지면(완료 취소 등으로 3개 미만) 끌 버튼도 없으니 모아 보기를 푼다
        if state.expectationSummary == nil { state.isBetterFilterOn = false }
        rebuildSections()
        reloadLetGo()
    }

    private func reloadGrass() {
        let today = dependency.now()
        let calendar = dependency.calendar
        let range = ActivityGrass.fetchRange(today: today, calendar: calendar)
        let activities = dependency.wishRepository.fetchActivities(from: range.from, to: range.to)
        activitiesByDay = Dictionary(grouping: activities) { calendar.startOfDay(for: $0.date) }
        state.grass = activities.isEmpty ? nil : ActivityGrass.make(activities: activities, today: today, calendar: calendar)
        // 시트가 열린 채 다시 읽으면(동기화·다른 열에서 지움) 시트 줄도 새 값으로 맞춘다
        if let openDay = state.activityDay {
            state.activityDay = state.grass == nil
                ? nil
                : ActivityDay(date: openDay.date, activities: (activitiesByDay[openDay.date] ?? []).sorted(by: WishActivity.chronological))
        }
    }

    private func logGrassImpressionOnce() {
        guard state.grass != nil, !didLogGrassImpression else { return }
        didLogGrassImpression = true
        dependency.logManager.sendEvent(event: ImpressionEvent(screen: screenName, objectType: .card, objectId: .activityGrass))
    }

    private func openActivityDay(_ date: Date) {
        let day = dependency.calendar.startOfDay(for: date)
        guard state.grass != nil, day <= dependency.calendar.startOfDay(for: dependency.now()) else { return }
        let activities = (activitiesByDay[day] ?? []).sorted(by: WishActivity.chronological)
        dependency.logManager.sendEvent(event: ClickEvent(
            screen: screenName,
            objectType: .card,
            objectId: .activityDay,
            extraParameters: [.count: activities.count]
        ))
        state.activityDay = ActivityDay(date: day, activities: activities)
    }

    private func reloadOnThisDay() {
        let entries = OnThisDay.entries(finishedWishes: finishedWishes, on: dependency.now(), calendar: dependency.calendar)
        state.onThisDay = entries.isEmpty
            ? nil
            : OnThisDayCard(rows: Array(entries.prefix(OnThisDay.cardRowLimit)), totalCount: entries.count)
        // 카드가 화면에 있는 채로 사진 파일을 받거나 바꾸면 줄의 onAppear 가 다시 오지 않아, 여기서 빈 썸네일을 다시 청한다
        if let pixelSize = onThisDayThumbnailPixelSize, let rows = state.onThisDay?.rows {
            rows.forEach { loadOnThisDayThumbnail(wishId: $0.id, maxPixelSize: pixelSize) }
        }
    }

    private func logOnThisDayImpressionOnce() {
        guard let card = state.onThisDay, !didLogOnThisDayImpression else { return }
        didLogOnThisDayImpression = true
        dependency.logManager.sendEvent(event: ImpressionEvent(
            screen: screenName,
            objectType: .card,
            objectId: .onThisDayCard,
            extraParameters: [.count: card.rows.count]
        ))
    }

    private func tapOnThisDayWish(id: String) {
        guard let entry = state.onThisDay?.rows.first(where: { $0.id == id }) else { return }
        sendClickLog(objectId: .onThisDayWish, extraParameters: [.yearsAgo: entry.yearsAgo])
        route = .push(.wishDetail(id: id, isFinished: true))
    }

    /// 이룬 날 사진(GH-153)이 있으면 그것을, 없으면 위시 사진(GH-36)을 쓴다
    private func loadOnThisDayThumbnail(wishId: String, maxPixelSize: Int) {
        guard maxPixelSize > 0 else { return }
        onThisDayThumbnailPixelSize = maxPixelSize
        guard let wish = state.onThisDay?.rows.first(where: { $0.id == wishId })?.wish,
              let fileName = Self.thumbnailFileName(of: wish),
              thumbnails[fileName] == nil else { return }
        dependency.photoStorage.loadThumbnail(fileName: fileName, maxPixelSize: maxPixelSize) { [weak self] image in
            guard let self, let image else { return }
            thumbnails[fileName] = image
        }
    }

    /// 카드 줄에 그릴 썸네일. 아직 못 읽었으면 nil
    func thumbnail(for wish: Wish) -> CGImage? {
        Self.thumbnailFileName(of: wish).flatMap { thumbnails[$0] }
    }

    static func thumbnailFileName(of wish: Wish) -> String? {
        if !wish.finishPhotoFileName.isEmpty { return wish.finishPhotoFileName }
        return wish.photoFileName.isEmpty ? nil : wish.photoFileName
    }

    private func logExpectationImpressionOnce() {
        guard state.expectationSummary != nil, !didLogExpectationImpression else { return }
        didLogExpectationImpression = true
        dependency.logManager.sendEvent(event: ImpressionEvent(screen: screenName, objectType: .card, objectId: .expectationSummary))
    }

    private func toggleBetterFilter() {
        // 좋았던 싶이 없으면 버튼이 없다. 켜진 채라면 끄는 것만 받는다
        guard let summary = state.expectationSummary, summary.betterCount > 0 || state.isBetterFilterOn else { return }
        state.isBetterFilterOn.toggle()
        // "모아 보기"를 켤 때만 센다. 끄는 "전체 보기"는 세지 않는다 (TC-12)
        if state.isBetterFilterOn { sendClickLog(objectId: .expectationBetterFilter) }
        rebuildSections()
    }

    private func rebuildSections() {
        let wishes = state.isBetterFilterOn ? finishedWishes.filter { $0.finishFeeling == .better } : finishedWishes
        state.sections = FinishedSectionBuilder.sections(
            finishedWishes: wishes,
            filter: state.filter,
            calendar: dependency.calendar
        )
    }

    // MARK: 보내준 싶 (GH-132)

    private func reloadLetGo() {
        letGoWishes = dependency.wishRepository.fetchLetGoWishes()
        state.letGoCount = letGoWishes.count
        state.letGoSections = LetGoSectionBuilder.sections(letGoWishes: letGoWishes, calendar: dependency.calendar)
        // 다 꺼내거나 지우면 전환이 사라지니 이룬 싶으로 돌아간다 (R-6)
        if state.letGoCount == 0 { state.list = .finished }
    }

    private func selectList(_ list: FinishedList) {
        guard list != state.list, list == .finished || state.isListSwitchVisible else { return }
        state.list = list
        if list == .letGo {
            dependency.logManager.sendEvent(event: ClickEvent(screen: screenName, objectType: .tab, objectId: .letGoList))
        }
    }

    private func restoreLetGoWish(id: String) {
        let restorer = LetGoRestorer(
            wishRepository: dependency.wishRepository,
            notificationManager: dependency.notificationManager,
            logManager: dependency.logManager
        )
        switch restorer.restore(wishId: id, screen: screenName) {
        case .success(let restored):
            reloadLetGo()
            route = .restored(toast: Strings.LetGo.Toast.restored, category: restored.category)
        case .failure(let error):
            reloadLetGo()
            route = .errorAlert(error.localizedDescription)
        }
    }

    private func deleteLetGoWish() {
        guard let wish = state.deleteLetGoWish else { return }
        state.deleteLetGoWish = nil
        dependency.wishRepository.deleteWish(id: wish.id)
        // 보낼 때 지웠지만 다른 기기·구버전이 다시 건 알림이 남지 않게 한 번 더 지운다
        dependency.notificationManager.cancelNotifications(wish: wish)
        WishDeletionCleanup(
            preference: dependency.preference,
            linkPreviewCache: dependency.linkPreviewCache,
            photoStorage: dependency.photoStorage
        ).run(wish: wish)
        reloadLetGo()
        route = .deleted(wishId: wish.id)
    }

    private func sendClickLog(objectId: LogObjectId, extraParameters: [ParameterName: Any]? = nil) {
        dependency.logManager.sendEvent(event: ClickEvent(
            screen: screenName,
            objectType: .button,
            objectId: objectId,
            extraParameters: extraParameters
        ))
    }
}
