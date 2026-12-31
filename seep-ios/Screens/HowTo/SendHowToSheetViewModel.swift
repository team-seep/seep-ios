import Foundation
import Observation

extension SendHowToSheetViewModel {
    enum Action: Equatable {
        case toggleStep(id: String)
        case toggleDuration(Bool)
        case toggleBudget(Bool)
        case togglePlace(Bool)
        case inputWord(String)
        /// "링크 보내기"
        case tapSend
        case routeHandled
    }

    struct Step: Equatable, Identifiable {
        let id: String
        let title: String
        var isSelected: Bool
    }

    /// 보내지 못한 이유. 어느 줄 아래에 보일지까지 정한다 (R-6)
    enum Issue: Equatable {
        /// 단계·예산·장소·한마디가 모두 빠졌다
        case empty
        /// 단계를 한도보다 많이 골랐다
        case tooManySteps
        case forbidden(Field)
        /// 링크를 만들지 못했다
        case failed

        var message: String {
            switch self {
            case .empty: return Strings.HowTo.Send.Error.empty
            case .tooManySteps: return Strings.Detail.Step.Toast.maxCount
            case .forbidden: return Strings.HowTo.Send.Error.forbidden
            case .failed: return Strings.HowTo.Send.Error.failed
            }
        }
    }

    enum Field: Equatable {
        case title
        case step(id: String)
        case budget
        case place
        case word
    }

    struct State: Equatable {
        let emoji: String
        let title: String
        var steps: [Step]
        /// nil 이면 줄을 숨긴다 (R-3, R-4)
        let duration: HowToPlan.Duration?
        let budget: HowToPlan.Budget?
        let place: WishPlace?
        var includesDuration = true
        /// 금액과 장소는 고를 때만 나간다
        var includesBudget = false
        var includesPlace = false
        var word = ""
        var issue: Issue?

        var selectedSteps: [Step] { steps.filter(\.isSelected) }
        var hasExtras: Bool { duration != nil || budget != nil || place != nil }
    }

    enum Route: Equatable {
        /// 시스템 공유 시트에 넣을 글(문구 + 링크)
        case share(String)
    }

    struct Config {
        let wish: Wish
    }

    struct Dependency {
        let logManager: LogManagerProtocol
        var calendar: Calendar = .current
    }
}

/// "어떻게 이뤘는지 보내기" 시트 (GH-221). 아무것도 저장하지 않고, 고른 것만 링크에 담는다
@Observable
final class SendHowToSheetViewModel {
    let screenName: ScreenName = .howToShare
    private(set) var state: State
    private(set) var route: Route?

    private let config: Config
    private let dependency: Dependency

    init(config: Config, dependency: Dependency) {
        self.config = config
        self.dependency = dependency
        let wish = config.wish
        let picked = Set(wish.steps.filter(\.isDone).prefix(WishStep.maxCount).map(\.id))
        state = State(
            emoji: wish.emoji,
            title: wish.title,
            steps: wish.steps.map { Step(id: $0.id, title: $0.title, isSelected: picked.contains($0.id)) },
            duration: wish.finishDate.flatMap { HowToPlan.Duration(from: wish.createdAt, to: $0, calendar: dependency.calendar) },
            budget: HowToPlan.Budget(wish: wish),
            // 장소는 가고 싶은 곳에만 있다. 받는 쪽도 가고 싶은 곳에만 저장한다
            place: wish.category == .wantToGo ? wish.place : nil
        )
    }

    /// 이룬 싶에서만 보낸다 (R-1)
    static func canSend(_ wish: Wish) -> Bool {
        wish.isSuccess && !wish.isLetGo
    }

    func send(_ action: Action) {
        switch action {
        case .toggleStep(let id):
            guard let index = state.steps.firstIndex(where: { $0.id == id }) else { return }
            guard state.steps[index].isSelected || state.selectedSteps.count < WishStep.maxCount else {
                state.issue = .tooManySteps
                return
            }
            state.steps[index].isSelected.toggle()
            state.issue = nil
        case .toggleDuration(let isOn):
            state.includesDuration = isOn
            state.issue = nil
        case .toggleBudget(let isOn):
            state.includesBudget = isOn
            state.issue = nil
        case .togglePlace(let isOn):
            state.includesPlace = isOn
            state.issue = nil
        case .inputWord(let text):
            state.word = String(text.replacingOccurrences(of: "\n", with: " ").prefix(HowToPlan.wordMaxLength))
            state.issue = nil
        case .tapSend:
            share()
        case .routeHandled:
            route = nil
        }
    }

    // MARK: - Private

    private var plan: HowToPlan {
        let word = state.word.trimmingCharacters(in: .whitespacesAndNewlines)
        return HowToPlan(
            emoji: state.emoji,
            title: state.title,
            category: config.wish.category,
            steps: state.selectedSteps.map(\.title),
            duration: state.includesDuration ? state.duration : nil,
            budget: state.includesBudget ? state.budget : nil,
            place: state.includesPlace ? state.place : nil,
            word: word.isEmpty ? nil : word
        )
    }

    private func share() {
        let plan = plan
        guard !plan.steps.isEmpty || plan.budget != nil || plan.place != nil || plan.word != nil else {
            state.issue = .empty
            return
        }
        if let field = forbiddenField(in: plan) {
            state.issue = .forbidden(field)
            return
        }
        guard let url = HowToLink.url(for: plan) else {
            state.issue = .failed
            return
        }
        state.issue = nil
        dependency.logManager.sendEvent(event: ClickEvent(
            screen: screenName,
            objectType: .button,
            objectId: .sendHowTo,
            extraParameters: [.count: plan.steps.count]
        ))
        route = .share(Strings.HowTo.Send.messageFormat(url.absoluteString))
    }

    /// 보내는 글만 위에서부터 본다 (GH-201 금칙어와 같은 규칙)
    private func forbiddenField(in plan: HowToPlan) -> Field? {
        if TogetherText.hasForbiddenWord(plan.title) { return .title }
        if let step = state.selectedSteps.first(where: { TogetherText.hasForbiddenWord($0.title) }) { return .step(id: step.id) }
        if plan.budget?.items.contains(where: { TogetherText.hasForbiddenWord($0.title) }) == true { return .budget }
        if let place = plan.place, TogetherText.hasForbiddenWord(place.name) || TogetherText.hasForbiddenWord(place.address) { return .place }
        if let word = plan.word, TogetherText.hasForbiddenWord(word) { return .word }
        return nil
    }
}

extension HowToPlan.Budget {
    /// 가고·하고 싶은 것은 예산 항목과 합계, 갖고 싶은 것은 목표 금액 (R-4). 적어 둔 돈이 없으면 nil
    init?(wish: Wish) {
        let items = wish.usesBudget ? wish.budgetItems.filter(\.isComplete).prefix(WishBudgetItem.maxCount) : []
        let total = items.isEmpty ? wish.targetAmount : WishBudgetItem.total(Array(items))
        guard total > 0 else { return nil }
        self.init(currency: wish.currency, total: total, items: items.map { Item(title: $0.title, amount: $0.amount) })
    }
}

/// 시트 바인딩에 넣기 위한 감싸개
struct SendHowToPresentation: Identifiable, Equatable {
    let id = UUID()
    let viewModel: SendHowToSheetViewModel

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
}
