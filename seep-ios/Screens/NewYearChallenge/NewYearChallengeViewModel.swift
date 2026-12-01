import Foundation
import Observation

extension NewYearChallengeViewModel {
    enum Action: Equatable {
        /// 화면이 나타날 때. 작성 화면에서 돌아올 때도 다시 읽는다 (R-9)
        case onAppear
        /// 다른 탭으로 가거나 화면이 닫혔다. 가려진 동안은 완료 화면을 띄우지 않는다
        case onDisappear
        /// 다른 곳에서 위시가 바뀌었다(작성 화면 저장 등)
        case reload
        /// 시트·작성 화면이 모두 닫혔는지. 다른 화면이 닫히는 중에 띄운 풀스크린은 빠질 수 있어 다 닫힌 뒤 띄운다
        case modalsChanged(isClear: Bool)
        case selectCategory(Category)
        /// "다른 예시" (R-7)
        case tapMoreTemplates
        /// 예시 "담기" (R-8)
        case tapAddTemplate(id: String)
        /// "직접 적기" (R-9)
        case tapWrite
        /// "내가 담은 위시"의 위시 → 상세 (GH-178)
        case tapMyWish(id: String)
        /// 다 채운 상태의 "공유하기" → 완료·공유 화면 (GH-178 R-10)
        case tapShare
        case completeDismissed
        case routeHandled
    }

    struct State: Equatable {
        /// 기간이 끝났거나 꺼졌으면 nil — 빈 화면 대신 안내 없이 헤드라인을 숨긴다
        var challenge: NewYearChallenge?
        var endDate: Date?
        var category: Category = .wantToDo
        /// 진행 표시(목표에서 멈춤, R-10)
        var displayCount = 0
        /// 목표를 채웠는지. 헤드라인이 "n개 다 적었어요"가 되고 공유하기가 생긴다. 지워서 목표 밑이면 다시 false (GH-178 R-10)
        var isCompleted = false
        var rows: [TemplateRow] = []
        /// 기간 안에 담아 진행 바에 세어진 위시, 방금 담은 것이 맨 앞. 카테고리 탭과 상관없이 전부 (GH-178)
        var myWishes: [MyWishRow] = []
        /// 예시를 홈과 같은 목록/그리드로 보여 준다. 화면에 전환 버튼은 없고 홈 설정을 따른다 (검수 피드백, TC-28)
        var viewType: ViewType = .list
        var completePresentation: NewYearChallengeCompletePresentation?

        var goal: Int { challenge?.goal ?? 0 }
    }

    struct TemplateRow: Equatable, Identifiable {
        let template: NewYearChallengeTemplate
        /// 같은 카테고리에 기간 안에 만든 같은 제목의 위시가 있으면 담은 것으로 본다 (R-8)
        let isAdded: Bool

        var id: String { template.id }
    }

    /// "내가 담은 위시" 한 줄. `Wish ==`는 id 만 비교해 제목·완료가 바뀌어도 다시 그리지 않으므로 보여 줄 값만 담는다
    struct MyWishRow: Equatable, Identifiable {
        let id: String
        let emoji: String
        let title: String
        let category: Category
        let isFinished: Bool

        init(wish: Wish) {
            id = wish.id
            emoji = wish.emoji
            title = wish.title
            category = wish.category
            isFinished = wish.isSuccess
        }
    }

    enum Route: Equatable {
        case write(Category)
        /// 내 위시를 눌렀다 → 기존 상세 화면. 아이패드는 그 위시의 사이드바 항목을 고르려고 카테고리를 같이 준다 (GH-178)
        case wishDetail(id: String, isFinished: Bool, category: Category)
        /// 예시를 담았다. 토스트를 띄우고 다른 화면(아이패드 목록·사이드바 개수)에 위시가 바뀌었다고 알린다
        case templateAdded(toast: String)
        case errorAlert(message: String)
    }

    struct Dependency {
        let wishRepository: WishRepository
        let remoteConfigRepository: RemoteConfigRepository
        let store: NewYearChallengeStoring
        let logManager: LogManagerProtocol
        let now: () -> Date
        let calendar: Calendar
        /// 홈 보기 방식(목록/그리드). 홈에서 바꾸고 돌아와도 맞게 읽을 때마다 묻는다
        let viewType: () -> ViewType

        init(
            wishRepository: WishRepository = WishRepositoryImpl(),
            remoteConfigRepository: RemoteConfigRepository = RemoteConfigRepositoryImpl(),
            store: NewYearChallengeStoring = Preference.shared,
            logManager: LogManagerProtocol = LogManager.shared,
            now: @escaping () -> Date = Date.init,
            calendar: Calendar = .current,
            viewType: @escaping () -> ViewType = { Preference.shared.viewType }
        ) {
            self.wishRepository = wishRepository
            self.remoteConfigRepository = remoteConfigRepository
            self.store = store
            self.logManager = logManager
            self.now = now
            self.calendar = calendar
            self.viewType = viewType
        }
    }
}

/// 새해 챌린지 완료·공유 풀스크린 (R-11)
struct NewYearChallengeCompletePresentation: Identifiable, Equatable {
    let challenge: NewYearChallenge
    var id: String { challenge.id }
}

/// 새해 챌린지 화면: 진행도 + 내가 담은 위시(GH-178) + 카테고리별 시즌 예시 + 직접 적기 (GH-166 R-6 ~ R-10)
@Observable
final class NewYearChallengeViewModel {
    let screenName: ScreenName = .newyearChallenge
    private(set) var state = State()
    private(set) var route: Route?

    private let dependency: Dependency
    /// 카테고리마다 지금 보이는 예시의 시작 위치 (R-7)
    private var templateOffsets: [Category: Int] = [:]
    private var progress: NewYearChallengeProgress?
    private var isVisible = false
    private var isModalClear = true

    init(dependency: Dependency = Dependency()) {
        self.dependency = dependency
    }

    func send(_ action: Action) {
        switch action {
        case .onAppear:
            isVisible = true
            reload()

        case .onDisappear:
            isVisible = false

        case .reload:
            reload()

        case .modalsChanged(let isClear):
            isModalClear = isClear
            presentCompletionIfNeeded()

        case .selectCategory(let category):
            state.category = category
            rebuildRows()

        case .tapMoreTemplates:
            let count = NewYearChallengeTemplate.all(category: state.category).count
            guard count > 0 else { return }
            templateOffsets[state.category] = ((templateOffsets[state.category] ?? 0) + NewYearChallengeTemplate.pageSize) % count
            rebuildRows()

        case .tapAddTemplate(let id):
            addTemplate(id: id)

        case .tapWrite:
            guard state.challenge != nil else { return }
            sendClickLog(objectId: .writeChallengeWish, extraParameters: [.category: state.category.rawValue])
            route = .write(state.category)

        case .tapMyWish(let id):
            guard let wish = state.myWishes.first(where: { $0.id == id }) else { return }
            sendClickLog(objectId: .challengeMyWish, extraParameters: [.category: wish.category.rawValue])
            route = .wishDetail(id: wish.id, isFinished: wish.isFinished, category: wish.category)

        case .tapShare:
            guard let challenge = state.challenge, state.isCompleted else { return }
            sendClickLog(objectId: .shareNewyearChallenge)
            state.completePresentation = NewYearChallengeCompletePresentation(challenge: challenge)

        case .completeDismissed:
            state.completePresentation = nil

        case .routeHandled:
            route = nil
        }
    }

    private func reload() {
        state.viewType = dependency.viewType()
        guard let challenge = NewYearChallenge.active(
            remoteConfigRepository: dependency.remoteConfigRepository,
            now: dependency.now(),
            calendar: dependency.calendar
        ) else {
            state.challenge = nil
            progress = nil
            state.displayCount = 0
            state.isCompleted = false
            state.rows = []
            state.myWishes = []
            return
        }
        let progress = NewYearChallengeProgress.make(
            challenge: challenge,
            wishRepository: dependency.wishRepository,
            calendar: dependency.calendar
        )
        self.progress = progress
        state.challenge = challenge
        state.endDate = challenge.endDate(calendar: dependency.calendar)
        state.displayCount = progress.displayCount
        state.isCompleted = progress.isCompleted
        state.myWishes = progress.wishes.reversed().map(MyWishRow.init(wish:))
        rebuildRows()
        presentCompletionIfNeeded()
    }

    /// 목표에 닿았고 아직 완료 화면을 못 봤으면 띄운다. 보이고 다른 모달이 없을 때만. 기록은 완료 화면이 보일 때 한다 (R-11)
    private func presentCompletionIfNeeded() {
        guard isVisible, isModalClear, state.completePresentation == nil,
              let challenge = state.challenge, let progress,
              challenge.needsCompletion(progress: progress, store: dependency.store) else { return }
        state.completePresentation = NewYearChallengeCompletePresentation(challenge: challenge)
    }

    private func rebuildRows() {
        let wishes = progress?.wishes ?? []
        state.rows = NewYearChallengeTemplate
            .page(category: state.category, offset: templateOffsets[state.category] ?? 0)
            .map { template in
                TemplateRow(template: template, isAdded: Self.isAdded(template, in: wishes))
            }
    }

    private static func isAdded(_ template: NewYearChallengeTemplate, in wishes: [Wish]) -> Bool {
        wishes.contains { $0.category == template.category && $0.title == template.title }
    }

    private func addTemplate(id: String) {
        guard state.challenge != nil,
              let row = state.rows.first(where: { $0.id == id }),
              !row.isAdded else { return }
        let template = row.template
        // 제목·이모지만, 날짜 없이 (R-8)
        let wish = Wish(emoji: template.emoji, category: template.category, title: template.title, createdAt: dependency.now())
        switch dependency.wishRepository.addWish(wish) {
        case .success:
            sendClickLog(objectId: .addChallengeTemplate, extraParameters: [.category: template.category.rawValue])
            route = .templateAdded(toast: Strings.Challenge.Newyear.Toast.added)
            reload()
        case .failure(let error):
            route = .errorAlert(message: error.localizedDescription)
        }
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
