import Foundation
import Observation

extension LetGoSheetViewModel {
    enum Action: Equatable {
        /// 이유 칩. 고른 칩을 다시 누르면 선택을 푼다 (R-4)
        case selectReason(LetGoReason)
        case inputNote(String)
        /// CTA "보내주기"
        case tapLetGo
        /// "그냥 지울게요" — 시트를 닫고 띄운 화면이 기존 삭제 확인을 띄운다 (R-4)
        case tapDelete
        case routeHandled
    }

    struct State: Equatable {
        var selectedReason: LetGoReason?
        /// 입력 칸에 보일 문자열 (최대 길이로 자른 값)
        var noteText = ""
        /// 저장이 끝나 닫히는 중. 두 번 눌러 두 번 보내지 않게 막는다
        var isFinished = false
    }

    enum Route: Equatable {
        case dismiss
        case errorAlert(message: String)
    }

    struct Config {
        let wish: Wish
        /// 시트를 띄운 화면(home / wish_detail). 로그 `screen`에 그대로 쓴다 (GH-132 트래킹)
        let screenName: ScreenName
    }

    struct Dependency {
        let wishRepository: WishRepository
        let notificationManager: NotificationManagerProtocol
        let logManager: LogManagerProtocol

        init(
            wishRepository: WishRepository = WishRepositoryImpl(),
            notificationManager: NotificationManagerProtocol = NotificationManager.shared,
            logManager: LogManagerProtocol = LogManager.shared
        ) {
            self.wishRepository = wishRepository
            self.notificationManager = notificationManager
            self.logManager = logManager
        }
    }
}

/// 보내주기 시트 (GH-132 R-4): 이모지·제목 → "지우지 말고 / **보내줄까요?**" → 설명 → 이유 칩 4개 → 한 줄 → 보내주기 → 그냥 지울게요.
/// 저장·알림 취소·로그까지 여기서 하고, 띄운 화면은 결과(`onLetGo`·`onDelete`)만 받는다
@Observable
final class LetGoSheetViewModel {
    let wish: Wish
    private(set) var state = State()
    private(set) var route: Route?
    /// 보내기에 성공한 위시. 띄운 화면이 목록에서 빼고 "되돌리기" 토스트를 띄운다 (R-8)
    @ObservationIgnored var onLetGo: ((Wish) -> Void)?
    /// "그냥 지울게요". 띄운 화면이 시트가 닫힌 뒤 기존 삭제 확인을 띄운다
    @ObservationIgnored var onDelete: ((Wish) -> Void)?
    /// 시트를 연 사이 다른 기기에서 먼저 보냈다. 새로 보낸 게 아니라 로그·"되돌리기" 없이 목록만 맞춘다
    @ObservationIgnored var onAlreadyLetGo: ((Wish) -> Void)?

    private let config: Config
    private let dependency: Dependency

    init(config: Config, dependency: Dependency = Dependency()) {
        self.wish = config.wish
        self.config = config
        self.dependency = dependency
    }

    func send(_ action: Action) {
        switch action {
        case .selectReason(let reason):
            state.selectedReason = state.selectedReason == reason ? nil : reason
        case .inputNote(let text):
            // 한 줄만 받는다. 줄바꿈은 빈칸으로 (R-4)
            state.noteText = String(WishLetGo.singleLine(text).prefix(WishLetGo.maxNoteLength))
        case .tapLetGo:
            letGo()
        case .tapDelete:
            guard !state.isFinished else { return }
            state.isFinished = true
            onDelete?(wish)
            route = .dismiss
        case .routeHandled:
            route = nil
        }
    }

    private func letGo() {
        guard !state.isFinished else { return }
        if let current = dependency.wishRepository.fetchWish(id: wish.id), current.isLetGo {
            state.isFinished = true
            onAlreadyLetGo?(current)
            route = .dismiss
            return
        }
        let note = WishLetGo.cleanedNote(state.noteText)
        switch dependency.wishRepository.letGoWish(wishId: wish.id, reason: state.selectedReason, note: note) {
        case .success(let saved):
            state.isFinished = true
            // 예약한 D-day·적금·근처 알림을 모두 지운다. 다시 꺼내면 다시 건다 (R-2)
            // 시트를 연 뒤 동기화로 붙은 알림까지 지우게 저장소에서 다시 읽은 값으로 지운다
            dependency.notificationManager.cancelNotifications(wish: saved)
            dependency.logManager.sendEvent(event: ClickEvent(
                screen: config.screenName,
                objectType: .button,
                objectId: .letGoWish,
                extraParameters: [
                    .reason: state.selectedReason?.rawValue ?? "none",
                    .hasNote: !note.isEmpty
                ]
            ))
            onLetGo?(saved)
            route = .dismiss
        case .failure(let error):
            route = .errorAlert(message: error.localizedDescription)
        }
    }
}

/// 보내준 싶 다시 꺼내기 (R-7, R-8). 이룬 싶 탭·상세·토스트 "되돌리기"가 같이 쓴다
struct LetGoRestorer {
    let wishRepository: WishRepository
    let notificationManager: NotificationManagerProtocol
    let logManager: LogManagerProtocol

    /// 보낸 기록을 비우고 알림을 다시 걸고 `restore_let_go_wish`를 보낸다. 이미 꺼냈거나 지웠으면 실패
    func restore(wishId: String, screen: ScreenName) -> Result<Wish, RepositoryError> {
        // 토스트는 화면을 떠난 뒤에도 눌릴 수 있다. 그사이 다른 화면·기기에서 꺼냈거나 지웠을 수 있어 저장소에서 다시 본다
        guard let current = wishRepository.fetchWish(id: wishId), current.isLetGo else { return .failure(.targetNotFound) }
        let result = wishRepository.restoreLetGoWish(wishId: wishId)
        if case .success(let restored) = result {
            notificationManager.reserveNotifications(wish: restored)
            logManager.sendEvent(event: ClickEvent(screen: screen, objectType: .button, objectId: .restoreLetGoWish))
        }
        return result
    }
}

/// 보내주기 시트를 `seepSheet(item:)`로 띄우기 위한 감싸개. 상세 Route 가 Equatable 이라 위시 id 로 비교한다
struct LetGoSheetPresentation: Identifiable, Equatable {
    let viewModel: LetGoSheetViewModel

    var id: String { viewModel.wish.id }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id
    }
}
