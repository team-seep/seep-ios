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
        /// 서브탭 "내가 담은 위시"·"추천 위시" (GH-178 R-13)
        case selectTab(Tab)
        /// "내가 담은 위시"의 위시 → 상세. 편집 모드면 고르기/풀기 (GH-178, R-14)
        case tapMyWish(id: String)
        /// "편집" ↔ "완료" (GH-178 R-14)
        case tapEdit
        /// 편집 모드 "전체 선택" — 다 골랐으면 모두 푼다
        case selectAll
        /// 편집 모드 "챌린지에서 빼기" — 위시는 남긴다 (R-14)
        case tapRemoveSelected
        /// 편집 모드 "삭제" → 확인창 (R-14)
        case tapDeleteSelected
        case confirmDeleteSelected
        case cancelDeleteSelected
        /// "기존 위시에서 가져오기" (GH-178 R-15)
        case tapImport
        /// 가져오기 시트에서 담았다(개수) 또는 그냥 닫았다(nil)
        case importFinished(count: Int?)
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
        /// 지금 보이는 서브탭. 처음 열 때 담은 게 없으면 추천, 있으면 내 위시 (GH-178 R-13)
        var tab: Tab = .recommended
        /// "내가 담은 위시" 편집 모드. 고른 위시를 빼거나 지운다 (GH-178 R-14)
        var isEditing = false
        var selectedIds: Set<String> = []
        /// 삭제 확인창에 보일 개수. nil 이면 확인창 없음
        var deleteConfirmCount: Int?
        /// 지울 것 중 같이 이루는 싶이 있는지 (GH-201)
        var deletesTogetherWish = false
        /// "기존 위시에서 가져오기" 시트 (GH-178 R-15)
        var importPresentation: NewYearChallengeImportPresentation?

        var goal: Int { challenge?.goal ?? 0 }
        /// 빼기·삭제 버튼을 누를 수 있는지
        var canActOnSelection: Bool { isEditing && !selectedIds.isEmpty }
    }

    /// 챌린지 화면 서브탭 (GH-178 R-13). rawValue 는 로그 type 값
    enum Tab: String, CaseIterable, Equatable {
        case myWishes = "my_wishes"
        case recommended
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
        /// 빼기·삭제·가져오기로 위시가 바뀌었다. 토스트(있으면)를 띄우고 다른 화면에 알린다 (GH-178 R-14, R-15)
        case wishesChanged(toast: String?)
        case errorAlert(message: String)
    }

    struct Dependency {
        let wishRepository: WishRepository
        let remoteConfigRepository: RemoteConfigRepository
        let store: NewYearChallengeStoring
        let logManager: LogManagerProtocol
        let notificationManager: NotificationManagerProtocol
        /// 지운 위시의 사진·링크 캐시·캘린더 기록을 정리한다 (홈·상세 삭제와 같음)
        let deletionCleanup: (Wish) -> Void
        let now: () -> Date
        let calendar: Calendar
        /// 홈 보기 방식(목록/그리드). 홈에서 바꾸고 돌아와도 맞게 읽을 때마다 묻는다
        let viewType: () -> ViewType

        init(
            wishRepository: WishRepository = WishRepositoryImpl(),
            remoteConfigRepository: RemoteConfigRepository = RemoteConfigRepositoryImpl(),
            store: NewYearChallengeStoring = Preference.shared,
            logManager: LogManagerProtocol = LogManager.shared,
            notificationManager: NotificationManagerProtocol = NotificationManager.shared,
            deletionCleanup: @escaping (Wish) -> Void = { wish in
                WishDeletionCleanup(
                    preference: .shared,
                    linkPreviewCache: LinkPreviewCache.shared,
                    photoStorage: WishPhotoStorageImpl.shared
                ).run(wish: wish)
            },
            now: @escaping () -> Date = Date.init,
            calendar: Calendar = .current,
            viewType: @escaping () -> ViewType = { Preference.shared.viewType }
        ) {
            self.wishRepository = wishRepository
            self.remoteConfigRepository = remoteConfigRepository
            self.store = store
            self.logManager = logManager
            self.notificationManager = notificationManager
            self.deletionCleanup = deletionCleanup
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

/// "기존 위시에서 가져오기" 시트 (GH-178 R-15)
struct NewYearChallengeImportPresentation: Identifiable, Equatable {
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
    /// 처음 읽을 때 한 번만 기본 탭을 고른다. 그 뒤엔 사용자가 고른 탭을 지킨다 (R-13)
    private var hasChosenInitialTab = false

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

        case .selectTab(let tab):
            guard state.tab != tab else { return }
            sendClickLog(objectId: .newyearChallengeTab, extraParameters: [.type: tab.rawValue])
            state.tab = tab
            endEditing()

        case .tapMyWish(let id):
            guard let wish = state.myWishes.first(where: { $0.id == id }) else { return }
            if state.isEditing {
                toggleSelection(id: id)
                return
            }
            sendClickLog(objectId: .challengeMyWish, extraParameters: [.category: wish.category.rawValue])
            route = .wishDetail(id: wish.id, isFinished: wish.isFinished, category: wish.category)

        case .tapShare:
            guard let challenge = state.challenge, state.isCompleted else { return }
            sendClickLog(objectId: .shareNewyearChallenge)
            state.completePresentation = NewYearChallengeCompletePresentation(challenge: challenge)

        case .tapEdit:
            if state.isEditing {
                endEditing()
            } else {
                guard !state.myWishes.isEmpty else { return }
                sendClickLog(objectId: .editChallengeWishes)
                state.selectedIds = []
                state.isEditing = true
            }

        case .selectAll:
            guard state.isEditing else { return }
            let all = Set(state.myWishes.map(\.id))
            state.selectedIds = state.selectedIds == all ? [] : all

        case .tapRemoveSelected:
            removeSelected()

        case .tapDeleteSelected:
            guard state.canActOnSelection else { return }
            state.deletesTogetherWish = (progress?.wishes ?? []).contains {
                state.selectedIds.contains($0.id) && $0.together?.isWithPartner == true
            }
            state.deleteConfirmCount = state.selectedIds.count

        case .confirmDeleteSelected:
            state.deleteConfirmCount = nil
            deleteSelected()

        case .cancelDeleteSelected:
            state.deleteConfirmCount = nil

        case .tapImport:
            guard let challenge = state.challenge else { return }
            sendClickLog(objectId: .importChallengeWishes)
            endEditing()
            state.importPresentation = NewYearChallengeImportPresentation(challenge: challenge)

        case .importFinished(let count):
            state.importPresentation = nil
            guard let count, count > 0 else { return }
            state.tab = .myWishes
            route = .wishesChanged(toast: Strings.Challenge.Newyear.Toast.importedFormat(count))
            reload()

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
            endEditing()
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
        if !hasChosenInitialTab {
            hasChosenInitialTab = true
            state.tab = state.myWishes.isEmpty ? .recommended : .myWishes
        }
        // 다른 곳(상세 등)에서 지운 위시는 고른 목록에서도 뺀다
        state.selectedIds.formIntersection(state.myWishes.map(\.id))
        if state.myWishes.isEmpty { endEditing() }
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

    private func endEditing() {
        state.isEditing = false
        state.selectedIds = []
        state.deleteConfirmCount = nil
    }

    private func toggleSelection(id: String) {
        if state.selectedIds.contains(id) {
            state.selectedIds.remove(id)
        } else {
            state.selectedIds.insert(id)
        }
    }

    /// 위시는 남기고 이 챌린지에서만 뺀다. 진행 바가 바로 준다 (R-14)
    private func removeSelected() {
        guard state.canActOnSelection, let challenge = state.challenge else { return }
        let ids = state.myWishes.map(\.id).filter { state.selectedIds.contains($0) }
        switch dependency.wishRepository.updateChallengeMembership(wishIds: ids, challengeId: challenge.id, state: .removed) {
        case .success:
            sendClickLog(objectId: .removeChallengeWishes, extraParameters: [.count: ids.count])
            endEditing()
            route = .wishesChanged(toast: Strings.Challenge.Newyear.Toast.removedFormat(ids.count))
            reload()
        case .failure(let error):
            route = .errorAlert(message: error.localizedDescription)
        }
    }

    /// 위시 자체를 한 트랜잭션으로 지우고 알림·사진·링크 캐시를 정리한다. 홈 선택 모드 삭제와 같다 (R-14, GH-86 R-4)
    private func deleteSelected() {
        guard state.canActOnSelection else { return }
        let targets = (progress?.wishes ?? []).filter { state.selectedIds.contains($0.id) }
        guard !targets.isEmpty else { return }
        switch dependency.wishRepository.deleteWishes(ids: targets.map(\.id)) {
        case .success:
            sendClickLog(objectId: .deleteChallengeWishes, extraParameters: [.count: targets.count])
            for wish in targets {
                dependency.notificationManager.cancelNotifications(wish: wish)
                dependency.deletionCleanup(wish)
            }
            endEditing()
            route = .wishesChanged(toast: nil)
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
