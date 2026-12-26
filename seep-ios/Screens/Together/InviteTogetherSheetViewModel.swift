import Foundation
import Observation

extension InviteTogetherSheetViewModel {
    enum Action: Equatable {
        case inputName(String)
        /// "초대 링크 보내기"
        case tapSend
        case routeHandled
    }

    struct State: Equatable {
        var name = ""
        var isWorking = false
        var errorMessage: String?

        var canSend: Bool { !isWorking && TogetherText.cleanedName(name) != nil }
    }

    enum Route: Equatable {
        case dismiss
    }

    struct Config {
        let wishId: String
    }

    struct Dependency {
        let togetherManager: TogetherManagerProtocol
        let logManager: LogManagerProtocol
    }
}

/// '같이 이루기' 초대 시트 (GH-201). 사본·초대를 서버에 만들고 링크를 돌려준다. 공유 시트는 시트가 닫힌 뒤 상세가 띄운다
@Observable
final class InviteTogetherSheetViewModel {
    private(set) var state = State()
    private(set) var route: Route?
    @ObservationIgnored var onInvited: ((URL) -> Void)?
    /// 이미 함께하는 싶이었다. 받아온 값으로 상세를 다시 그린다
    @ObservationIgnored var onAlreadyShared: (() -> Void)?

    private let config: Config
    private let dependency: Dependency

    init(config: Config, dependency: Dependency) {
        self.config = config
        self.dependency = dependency
        state.name = dependency.togetherManager.savedName
    }

    func send(_ action: Action) {
        switch action {
        case .inputName(let text):
            state.name = TogetherText.clipped(text, to: TogetherText.nameMaxLength)
            state.errorMessage = nil
        case .tapSend:
            invite()
        case .routeHandled:
            route = nil
        }
    }

    private func invite() {
        guard !state.isWorking else { return }
        dependency.logManager.sendEvent(event: ClickEvent(screen: .wishDetail, objectType: .button, objectId: .inviteTogether))
        // 이름과 싶의 글을 따로 알려 준다. 매니저는 둘 다 `forbiddenWord`로 막는다
        guard !TogetherText.hasForbiddenWord(state.name) else {
            state.errorMessage = Strings.Together.Error.forbiddenName
            return
        }
        state.isWorking = true
        state.errorMessage = nil
        Task { @MainActor [weak self, config, dependency, name = state.name] in
            do {
                let url = try await dependency.togetherManager.invite(wishId: config.wishId, name: name)
                self?.state.isWorking = false
                self?.onInvited?(url)
                self?.route = .dismiss
            } catch {
                self?.state.isWorking = false
                let error = TogetherError(error)
                self?.state.errorMessage = error.message
                if error == .full { self?.onAlreadyShared?() }
            }
        }
    }
}

/// 시트 바인딩에 넣기 위한 감싸개
struct InviteTogetherPresentation: Identifiable, Equatable {
    let id = UUID()
    let viewModel: InviteTogetherSheetViewModel

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
}
