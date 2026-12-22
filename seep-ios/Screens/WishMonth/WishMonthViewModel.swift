import Foundation
import Observation

extension WishMonthViewModel {
    enum Action: Equatable {
        /// 보일 때마다 다시 읽는다 (상세·작성에서 바뀌었을 수 있다)
        case onAppear
        /// 다른 곳(작성·아이패드 상세 열·동기화)에서 위시가 바뀌었거나 자정을 넘겼다
        case refresh
        /// ‹ › · 옆으로 넘기기
        case moveMonth(by: Int)
        /// 옆으로 넘겨 멈춘 달
        case showMonth(Date)
        case tapToday
        case selectDay(Date)
        /// "날짜 없이 기한만 정한 싶 n개" 줄 펼치기·접기
        case togglePeriodWishes
        case tapWish(id: String)
        case tapFinish(id: String)
        /// "＋ 이 날 할 싶"·빈 상태
        case tapAdd
        case sheetDismissed
        case errorAlertDismissed
    }

    struct State: Equatable {
        var month: WishMonth
        /// 고른 날 0시
        var selectedDay: Date
        /// 고른 날의 싶. 이루기 전 싶이 먼저
        var dayWishes: [WishRowModel] = []
        /// 기간으로만 정한 이루기 전 싶 (R-4)
        var periodWishes: [WishRowModel] = []
        var isPeriodExpanded = false
        /// 오늘이나 앞으로의 날이면 싶을 넣을 수 있다 (R-6)
        var canAdd = true
        var sheet: WishMonthSheet?
        var errorMessage: String?
        var toast: HomeToast?

        /// 넣을 수 있는데 비어 있는 날의 빈 상태 (R-6)
        var isEmptyStateVisible: Bool { canAdd && dayWishes.isEmpty }
    }

    struct Dependency {
        let wishRepository: WishRepository
        let notificationManager: NotificationManagerProtocol
        let logManager: LogManagerProtocol
        let preference: Preference
        let photoStorage: WishPhotoStorage
        /// 화면 이동·작성 화면·이룬 싶 탭 점
        let router: AppRouter?
        let now: () -> Date
        /// 첫 요일은 기기 설정을 따른다 (R-2)
        let calendar: Calendar

        init(
            wishRepository: WishRepository = WishRepositoryImpl(),
            notificationManager: NotificationManagerProtocol = NotificationManager.shared,
            logManager: LogManagerProtocol = LogManager.shared,
            preference: Preference = .shared,
            photoStorage: WishPhotoStorage = WishPhotoStorageImpl.shared,
            router: AppRouter? = nil,
            now: @escaping () -> Date = Date.init,
            calendar: Calendar = .current
        ) {
            self.wishRepository = wishRepository
            self.notificationManager = notificationManager
            self.logManager = logManager
            self.preference = preference
            self.photoStorage = photoStorage
            self.router = router
            self.now = now
            self.calendar = calendar
        }
    }
}

/// 싶 달력 위에 뜨는 시트
enum WishMonthSheet: Identifiable, Equatable {
    /// "n월 n일, 뭐 할까요?" (GH-207 R-7)
    case pick(WishDayPickViewModel)
    case finishNote(FinishNoteViewModel)
    case badgeCelebration(BadgeCelebrationViewModel)

    var id: String {
        switch self {
        case .pick(let viewModel):
            return "pick-\(viewModel.day.timeIntervalSince1970)"
        case .finishNote(let viewModel):
            return "finish-note-\(viewModel.wish.id)"
        case .badgeCelebration(let viewModel):
            return "badge-celebration-\(viewModel.badges.map(\.type.rawValue).joined(separator: ","))"
        }
    }

    static func == (lhs: WishMonthSheet, rhs: WishMonthSheet) -> Bool {
        lhs.id == rhs.id
    }
}

/// 싶 달력 (GH-207). 세 카테고리의 싶을 한 달에 모아 보고, 빈 날에 날짜 없는 싶을 넣는다.
/// 보던 달·고른 날은 저장하지 않는다. 열 때마다 오늘에서 시작한다
@Observable
final class WishMonthViewModel {
    let screenName: ScreenName = .wishCalendar
    private(set) var state: State
    var calendar: Calendar { dependency.calendar }

    private let dependency: Dependency
    /// 옆으로 넘길 수 있는 달들의 1일 (R-2)
    let pageStarts: [Date]
    private var wishes: [Wish] = []
    /// 칸에 놓을 싶. 옆으로 넘기는 중에 보이는 앞뒤 달도 이 값으로 그린다
    private var wishesByDay: [Date: [Wish]] = [:]
    /// 완료 흐름(소감·배지)이 끝날 때까지 원래 칸에 흐리게 남겨 둘 싶의 완료 전 값 (홈과 같음, GH-64 R-14)
    private var finishingWish: Wish?
    /// 시트가 닫히면 할 일. 시트와 같이 뜨면 토스트·작성 화면이 가려진다
    private var pendingAfterSheet: PendingAction?
    private var toastId = 0
    private var changeObservation: WishChangeObservation?

    private enum PendingAction {
        case toast(String)
        case write
        case chainedWrite(Wish)
    }

    init(dependency: Dependency = Dependency()) {
        self.dependency = dependency
        let now = dependency.now()
        state = State(
            month: WishMonth.make(containing: now, wishesByDay: [:], today: now, calendar: dependency.calendar),
            selectedDay: dependency.calendar.startOfDay(for: now)
        )
        // 넘길 때마다 앞뒤 달을 갈아 끼우면 스크롤 위치가 어긋난다. 앞뒤 50년을 정해 두고 보이는 달만 그린다
        let start = WishMonth.monthStart(of: now, calendar: dependency.calendar)
        pageStarts = (-600...600).compactMap { dependency.calendar.date(byAdding: .month, value: $0, to: start) }
    }

    func send(_ action: Action) {
        switch action {
        case .onAppear:
            observeChanges()
            reload()
        case .refresh:
            reload()
        case .moveMonth(let offset):
            guard let moved = calendar.date(byAdding: .month, value: offset, to: state.month.start) else { return }
            showMonth(moved)
        case .showMonth(let start):
            showMonth(start)
        case .tapToday:
            select(day: dependency.now())
        case .selectDay(let day):
            select(day: day)
        case .togglePeriodWishes:
            state.isPeriodExpanded.toggle()
        case .tapWish(let id):
            guard let wish = wishes.first(where: { $0.id == id }) else { return }
            dependency.router?.push(.wishDetail(id: id, isFinished: wish.isSuccess))
        case .tapFinish(let id):
            finish(id: id)
        case .tapAdd:
            tapAdd()
        case .sheetDismissed:
            handleSheetDismissed()
        case .errorAlertDismissed:
            state.errorMessage = nil
        }
    }

    // MARK: 달력

    /// 달력을 열어 둔 사이 동기화로 바뀐 싶도 보이게 한다. 아이폰에서는 라우터가 DB 를 지켜보지 않는다
    private func observeChanges() {
        guard changeObservation == nil else { return }
        changeObservation = dependency.wishRepository.observeChanges { [weak self] in
            self?.reload()
        }
    }

    private func reload() {
        wishes = dependency.wishRepository.fetchActiveWishes()
        rebuild(month: state.month.start)
    }

    private func rebuild(month: Date) {
        let calendar = dependency.calendar
        let today = dependency.now()
        let ordered = wishes.sorted(by: WishMonth.isOrderedBefore)
        let byDay = Dictionary(grouping: ordered.filter { placementDay(of: $0) != nil }) { placementDay(of: $0) ?? .distantPast }

        state.month = WishMonth.make(containing: month, wishesByDay: byDay, today: today, calendar: calendar)
        wishesByDay = byDay
        state.canAdd = state.selectedDay >= calendar.startOfDay(for: today)
        state.dayWishes = (byDay[state.selectedDay] ?? []).map { WishRowModel(wish: $0, today: today) }
        state.periodWishes = ordered
            .filter { wish in
                let wish = placementSource(of: wish)
                return !wish.isSuccess && wish.deadlineKind.isPeriod && wish.endDate != nil
            }
            .sorted { ($0.endDate ?? .distantFuture) < ($1.endDate ?? .distantFuture) }
            .map { WishRowModel(wish: $0, today: today) }
        if state.periodWishes.isEmpty { state.isPeriodExpanded = false }
    }

    /// `start`로 시작하는 달의 칸들
    func page(startingAt start: Date) -> WishMonth {
        guard start != state.month.start else { return state.month }
        return WishMonth.make(containing: start, wishesByDay: wishesByDay, today: dependency.now(), calendar: dependency.calendar)
    }

    /// 완료 흐름 중인 싶은 완료 전 자리를 지킨다
    private func placementSource(of wish: Wish) -> Wish {
        finishingWish.flatMap { $0.id == wish.id ? $0 : nil } ?? wish
    }

    private func placementDay(of wish: Wish) -> Date? {
        WishMonth.day(of: placementSource(of: wish), calendar: dependency.calendar)
    }

    /// 옮긴 달의 1일을 고른다. 이번 달이면 오늘 — 아래 목록이 보이는 달과 어긋나지 않게
    private func showMonth(_ month: Date) {
        let calendar = dependency.calendar
        let now = dependency.now()
        let isThisMonth = calendar.isDate(month, equalTo: now, toGranularity: .month)
        select(day: isThisMonth ? now : WishMonth.monthStart(of: month, calendar: calendar))
    }

    private func select(day: Date) {
        state.selectedDay = dependency.calendar.startOfDay(for: day)
        rebuild(month: day)
    }

    // MARK: 이 날 할 싶 (R-6 ~ R-8)

    private func tapAdd() {
        // 화면을 켜 둔 채 자정을 넘겼을 수 있어 누를 때 다시 본다
        reload()
        guard state.canAdd else { return }
        let candidates = WishDayPickViewModel.candidates(in: wishes)
        // 고를 싶이 없으면 시트 대신 작성 화면을 바로 연다 (R-8)
        guard !candidates.isEmpty else {
            openWrite()
            return
        }
        let viewModel = WishDayPickViewModel(
            config: .init(day: state.selectedDay, wishes: candidates, screenName: screenName),
            dependency: .init(
                wishRepository: dependency.wishRepository,
                notificationManager: dependency.notificationManager,
                logManager: dependency.logManager,
                now: dependency.now,
                calendar: dependency.calendar
            )
        )
        viewModel.onSchedule = { [weak self] in
            guard let self else { return }
            let dateText = DisplayDate.monthDay(state.selectedDay, calendar: dependency.calendar)
            pendingAfterSheet = .toast(Strings.WishCalendar.Toast.scheduledFormat(dateText))
            reload()
        }
        viewModel.onWrite = { [weak self] in
            self?.pendingAfterSheet = .write
        }
        pendingAfterSheet = nil
        state.sheet = .pick(viewModel)
    }

    private func openWrite() {
        dependency.logManager.sendEvent(event: ClickEvent(
            screen: screenName,
            objectType: .button,
            objectId: .writeWishOnDay
        ))
        dependency.router?.openWrite(on: state.selectedDay)
    }

    private func handleSheetDismissed() {
        let dismissedSheet = state.sheet
        let pending = pendingAfterSheet
        state.sheet = nil
        pendingAfterSheet = nil
        switch (dismissedSheet, pending) {
        case (.pick, .toast(let message)):
            showToast(message)
        case (.pick, .write):
            openWrite()
        case (.finishNote, .chainedWrite(let previous)):
            // 이어서 적기를 골랐으면 배지는 다음 완료 때 축하한다 (홈과 같음, GH-84 R-1)
            completeFinishFlow()
            dependency.router?.openChainedWrite(from: previous)
        case (.finishNote, _):
            if !presentBadgeCelebration() { completeFinishFlow() }
        case (.badgeCelebration, _):
            completeFinishFlow()
        default:
            break
        }
    }

    private func showToast(_ message: String) {
        toastId += 1
        state.toast = HomeToast(id: toastId, message: message)
    }
}

// MARK: 완료 흐름 — 홈과 같다 (R-5)
extension WishMonthViewModel {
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

    private func finish(id: String) {
        guard state.sheet == nil else { return }
        // 보고 있던 줄이 낡았을 수 있다(위젯·다른 기기에서 이룸). 다시 완료하면 이룬 날·소감·사진을 덮어쓴다
        guard let wish = dependency.wishRepository.fetchWish(id: id), !wish.isSuccess, !wish.isLetGo else {
            reload()
            return
        }
        dependency.logManager.sendEvent(event: ClickEvent(
            screen: screenName,
            objectType: .button,
            objectId: .finish,
            extraParameters: [.category: wish.category.rawValue]
        ))
        switch finisher.finish(wish) {
        case .success(let finishedWish):
            finishingWish = wish
            reload()
            let viewModel = finisher.makeFinishNote(wish: finishedWish)
            viewModel.onChainNext = { [weak self] previous in
                self?.pendingAfterSheet = .chainedWrite(previous)
            }
            pendingAfterSheet = nil
            state.sheet = .finishNote(viewModel)
        case .failure:
            state.errorMessage = Strings.WishCalendar.Error.saveFailed
        }
    }

    /// 새로 얻은 배지가 있으면 축하 시트를 띄우고 true
    private func presentBadgeCelebration() -> Bool {
        let badges = BadgeCalculator.calculate(finishedWishes: dependency.wishRepository.fetchAllFinishedWishes())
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

    /// 이룬 싶을 이룬 날 칸으로 옮기고, 토스트와 이룬 싶 탭 점을 붙인다
    private func completeFinishFlow() {
        finishingWish = nil
        reload()
        showToast(Strings.Home.Toast.addedToFinished)
        guard let router = dependency.router, !router.showsFinishedDot else { return }
        router.showsFinishedDot = true
        dependency.logManager.sendEvent(event: ImpressionEvent(
            screen: screenName,
            objectType: .banner,
            objectId: .finishedTabDot
        ))
    }
}
