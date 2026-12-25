import Foundation
import Observation

extension TogetherInviteViewModel {
    enum Action: Equatable {
        case onAppear
        case inputName(String)
        /// "같이 할래요"
        case tapAccept
        /// "괜찮아요"·✕
        case tapClose
        case tapReport
        /// 비회원 "마이 탭으로"
        case tapGoToMy
        case tapRetry
        case routeHandled
    }

    enum Phase: Equatable {
        case loading
        /// 수락할 수 있다
        case invite(TogetherInvite)
        /// 초대는 보이지만 로그인해야 한다. 링크를 기억해 뒀다가 로그인하면 다시 띄운다
        case signedOut(TogetherInvite)
        /// 만료·취소
        case invalid
        /// 이미 다른 사람이 들어갔다
        case full
        /// 내가 보낸 초대
        case own
        /// 동기화가 꺼져 있다(Remote Config)
        case unavailable
        /// 연결이 없는 등 불러오지 못했다
        case loadFailed
    }

    struct State: Equatable {
        var phase: Phase = .loading
        var name = ""
        var isWorking = false
        var errorMessage: String?
    }

    enum Route: Equatable {
        case close
        case showWish(id: String)
        case goToMy
        case openURL(URL)
    }

    struct Config {
        let token: String
    }

    struct Dependency {
        let togetherManager: TogetherManagerProtocol
        let tokenStore: TogetherTokenStoring
        let logManager: LogManagerProtocol
        let contactEmail: String?
        let deviceInfo: DeviceInfo
        let now: () -> Date

        init(
            togetherManager: TogetherManagerProtocol = TogetherManager.shared,
            tokenStore: TogetherTokenStoring = Preference.shared,
            logManager: LogManagerProtocol = LogManager.shared,
            contactEmail: String? = SettingsLinks.contactEmail,
            deviceInfo: DeviceInfo = .current,
            now: @escaping () -> Date = Date.init
        ) {
            self.togetherManager = togetherManager
            self.tokenStore = tokenStore
            self.logManager = logManager
            self.contactEmail = contactEmail
            self.deviceInfo = deviceInfo
            self.now = now
        }
    }
}

/// 초대 링크를 열면 뜨는 수락 화면 (GH-201). 초대 문서만 읽어 보여 주고, 수락은 `TogetherManager`가 서버에 묻는다
@Observable
final class TogetherInviteViewModel {
    let screenName: ScreenName = .togetherInvite
    private(set) var state = State()
    private(set) var route: Route?

    private let config: Config
    private let dependency: Dependency

    init(config: Config, dependency: Dependency = Dependency()) {
        self.config = config
        self.dependency = dependency
        state.name = dependency.togetherManager.savedName
    }

    func send(_ action: Action) {
        switch action {
        case .onAppear:
            guard state.phase == .loading else { return }
            load()
        case .tapRetry:
            state.phase = .loading
            load()
        case .inputName(let text):
            state.name = TogetherText.clipped(text, to: TogetherText.nameMaxLength)
            state.errorMessage = nil
        case .tapAccept:
            accept()
        case .tapClose:
            // 닫은 초대를 나중에 로그인할 때 다시 띄우지 않는다
            if dependency.tokenStore.pendingTogetherToken == config.token { dependency.tokenStore.pendingTogetherToken = "" }
            route = .close
        case .tapReport:
            report()
        case .tapGoToMy:
            route = .goToMy
        case .routeHandled:
            route = nil
        }
    }

    private func load() {
        guard dependency.togetherManager.isAvailable else {
            state.phase = .unavailable
            return
        }
        Task { @MainActor [weak self, config, dependency] in
            do {
                let invite = try await dependency.togetherManager.fetchInvite(token: config.token)
                if invite.isUsed, dependency.togetherManager.linkedWishId(invite: invite) == nil,
                   let wishId = try await dependency.togetherManager.recoverAccepted(invite: invite) {
                    self?.route = .showWish(id: wishId)
                    return
                }
                self?.show(invite)
            } catch {
                self?.showLoadError(TogetherError(error))
            }
        }
    }

    private func show(_ invite: TogetherInvite) {
        // 이미 내 목록에 있는 싶이면(내가 보냈거나 전에 수락함) 상세로 간다
        if let wishId = dependency.togetherManager.linkedWishId(invite: invite) {
            route = .showWish(id: wishId)
        } else if invite.isUsed {
            state.phase = .full
        } else if invite.expiresAt <= dependency.now() {
            state.phase = .invalid
        } else if dependency.togetherManager.isSignedIn {
            state.phase = .invite(invite)
        } else {
            dependency.tokenStore.pendingTogetherToken = config.token
            state.phase = .signedOut(invite)
        }
    }

    private func showLoadError(_ error: TogetherError) {
        state.phase = Self.finalPhase(for: error) ?? .loadFailed
    }

    private func accept() {
        guard case .invite(let invite) = state.phase, !state.isWorking else { return }
        dependency.logManager.sendEvent(event: ClickEvent(screen: screenName, objectType: .button, objectId: .acceptTogether))
        state.isWorking = true
        state.errorMessage = nil
        Task { @MainActor [weak self, config, dependency, name = state.name] in
            do {
                let wishId = try await dependency.togetherManager.accept(token: config.token, name: name)
                self?.state.isWorking = false
                self?.route = .showWish(id: wishId)
            } catch {
                self?.handleAcceptError(TogetherError(error), invite: invite)
            }
        }
    }

    private func handleAcceptError(_ error: TogetherError, invite: TogetherInvite) {
        state.isWorking = false
        if let phase = Self.finalPhase(for: error) {
            state.phase = phase
        } else if error == .notSignedIn {
            dependency.tokenStore.pendingTogetherToken = config.token
            state.phase = .signedOut(invite)
        } else {
            // 이 화면에서 고칠 수 있는 글은 이름뿐이다
            state.errorMessage = error == .forbiddenWord ? Strings.Together.Error.forbiddenName : error.message
        }
    }

    /// 다시 해도 달라지지 않는 오류
    private static func finalPhase(for error: TogetherError) -> Phase? {
        switch error {
        case .notFound, .expired: return .invalid
        case .used, .full: return .full
        case .ownInvite: return .own
        case .offline, .notSignedIn, .invalidName, .forbiddenWord, .failed: return nil
        }
    }

    private func report() {
        guard case .invite(let invite) = state.phase,
              let url = TogetherReport.mailURL(
                  sharedWishId: invite.sharedWishId,
                  email: dependency.contactEmail,
                  deviceInfo: dependency.deviceInfo
              ) else { return }
        route = .openURL(url)
    }
}
