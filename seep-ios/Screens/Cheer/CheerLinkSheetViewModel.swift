import Foundation
import Observation

extension CheerLinkSheetViewModel {
    enum Action: Equatable {
        /// "링크 보내기"
        case tapSend
        /// "다음에 할게요"
        case tapLater
        case routeHandled
    }

    struct State: Equatable {
        /// 비회원에게는 로그인 안내만 보인다
        var isSignedIn: Bool
        var isWorking = false
        var errorMessage: String?
    }

    enum Route: Equatable {
        case dismiss
    }

    struct Config {
        let wishId: String
    }

    struct Dependency {
        let cheerManager: CheerManagerProtocol
        let logManager: LogManagerProtocol
    }
}

/// '응원 받기' 시트 (GH-196). 링크를 서버에 만들고 돌려준다. 공유 시트는 이 시트가 닫힌 뒤 상세가 띄운다
@Observable
final class CheerLinkSheetViewModel {
    private(set) var state: State
    private(set) var route: Route?
    @ObservationIgnored var onCreated: ((URL) -> Void)?

    private let config: Config
    private let dependency: Dependency

    init(config: Config, dependency: Dependency) {
        self.config = config
        self.dependency = dependency
        state = State(isSignedIn: dependency.cheerManager.isSignedIn)
    }

    func send(_ action: Action) {
        switch action {
        case .tapSend:
            createLink()
        case .tapLater:
            guard !state.isWorking else { return }
            route = .dismiss
        case .routeHandled:
            route = nil
        }
    }

    private func createLink() {
        guard state.isSignedIn, !state.isWorking else { return }
        dependency.logManager.sendEvent(event: ClickEvent(screen: .wishDetail, objectType: .button, objectId: .cheerLinkCreate))
        state.isWorking = true
        state.errorMessage = nil
        Task { @MainActor [weak self, config, dependency] in
            do {
                let url = try await dependency.cheerManager.createLink(wishId: config.wishId)
                self?.state.isWorking = false
                self?.onCreated?(url)
                self?.route = .dismiss
            } catch {
                self?.state.isWorking = false
                self?.state.errorMessage = TogetherError(error) == .offline ? Strings.Cheer.Error.offline : Strings.Cheer.Error.failed
            }
        }
    }
}

/// 시트 바인딩에 넣기 위한 감싸개
struct CheerLinkPresentation: Identifiable, Equatable {
    let id = UUID()
    let viewModel: CheerLinkSheetViewModel

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
}
