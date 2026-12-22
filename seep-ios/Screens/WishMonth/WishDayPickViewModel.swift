import Foundation
import Observation

extension WishDayPickViewModel {
    enum Action: Equatable {
        case selectWish(id: String)
        /// "n월 n일로 정하기"
        case tapConfirm
        /// "＋ 새로 적기"
        case tapWrite
        case routeHandled
    }

    struct State: Equatable {
        let rows: [Row]
        var selectedId: String?
        /// 정했거나 새로 적기를 골라 닫히는 중. 두 번 눌러도 한 번만 처리한다
        var isFinished = false

        var canConfirm: Bool { selectedId != nil && !isFinished }
    }

    struct Row: Equatable, Identifiable {
        let id: String
        let emoji: String
        let title: String
        let categoryTitle: String
        /// 기간 기한이면 "올해 안" 뱃지 — 정하면 이 기한이 바뀐다
        let periodStyle: DdayBadgeStyle?
    }

    enum Route: Equatable {
        case dismiss
        case errorAlert(message: String)
    }

    struct Config {
        /// 고른 날 0시
        let day: Date
        /// `candidates(in:)`로 고른 싶
        let wishes: [Wish]
        /// 시트를 띄운 화면. 로그 `screen`에 쓴다
        let screenName: ScreenName
    }

    struct Dependency {
        let wishRepository: WishRepository
        let notificationManager: NotificationManagerProtocol
        let logManager: LogManagerProtocol
        let now: () -> Date
        let calendar: Calendar
    }
}

/// "n월 n일, 뭐 할까요?" 시트 (GH-207 R-7, R-9). 날짜 없는 싶 하나를 골라 그 날로 정한다.
/// 저장·알림·로그까지 여기서 하고, 달력은 결과(`onSchedule`·`onWrite`)만 받는다
@Observable
final class WishDayPickViewModel {
    let day: Date
    private(set) var state: State
    private(set) var route: Route?
    @ObservationIgnored var onSchedule: (() -> Void)?
    /// 달력이 시트가 닫힌 뒤 작성 화면을 연다
    @ObservationIgnored var onWrite: (() -> Void)?

    private let config: Config
    private let dependency: Dependency

    /// "12월 26일 토요일, 뭐 할까요?"
    var title: String {
        Strings.WishCalendar.Pick.titleFormat(WishMonth.dayTitle(day, calendar: dependency.calendar))
    }

    /// "12월 26일로 정하기"
    var confirmTitle: String {
        Strings.WishCalendar.Pick.confirmFormat(DisplayDate.monthDay(day, calendar: dependency.calendar))
    }

    init(config: Config, dependency: Dependency) {
        self.day = config.day
        self.config = config
        self.dependency = dependency
        state = State(rows: config.wishes.map { wish in
            Row(
                id: wish.id,
                emoji: wish.emoji,
                title: wish.title,
                categoryTitle: wish.category.title,
                periodStyle: wish.deadlineKind.isPeriod && wish.endDate != nil
                    ? DdayBadgeStyle(wish: wish, today: dependency.now(), calendar: dependency.calendar) : nil
            )
        })
    }

    /// 이루지 않은 싶 중 날짜가 없거나 기간으로만 정한 것, 최근에 담은 순 (R-7)
    static func candidates(in wishes: [Wish]) -> [Wish] {
        wishes
            .filter { !$0.isSuccess && ($0.endDate == nil || $0.deadlineKind.isPeriod) }
            .sorted { ($0.createdAt, $0.id) > ($1.createdAt, $1.id) }
    }

    func send(_ action: Action) {
        switch action {
        case .selectWish(let id):
            guard !state.isFinished else { return }
            state.selectedId = id
        case .tapConfirm:
            schedule()
        case .tapWrite:
            guard !state.isFinished else { return }
            state.isFinished = true
            onWrite?()
            route = .dismiss
        case .routeHandled:
            route = nil
        }
    }

    private func schedule() {
        guard state.canConfirm, let id = state.selectedId else { return }
        // 시트를 연 사이 동기화로 지워졌거나 이룬·보내준 싶은 바꾸지 않는다. 알림도 저장된 값으로 지운다
        guard let wish = dependency.wishRepository.fetchWish(id: id), !wish.isSuccess, !wish.isLetGo,
              let nextDay = dependency.calendar.date(byAdding: .day, value: 1, to: day),
              case .success(let saved) = dependency.wishRepository.updateDeadline(
                  wishId: id,
                  // 날짜 기한은 그날 23:59:59 로 저장한다 (작성 문서와 같음)
                  endDate: nextDay.addingTimeInterval(-1),
                  kind: .date
              )
        else {
            route = .errorAlert(message: Strings.WishCalendar.Error.saveFailed)
            return
        }
        state.isFinished = true
        // 기간 기한에 걸어 둔 알림만 새 날짜로 옮긴다. 없던 알림은 켜지 않는다 (R-9, GH-118 미루기와 같음)
        dependency.notificationManager.cancelNotifications(wish: wish)
        dependency.notificationManager.reserveNotifications(wish: saved)
        dependency.logManager.sendEvent(event: ClickEvent(
            screen: config.screenName,
            objectType: .button,
            objectId: .scheduleWishOnDay
        ))
        onSchedule?()
        route = .dismiss
    }
}
