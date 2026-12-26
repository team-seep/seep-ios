import Foundation
import Observation

extension DetailTogetherViewModel {
    enum Action: Equatable {
        case reload(Wish)
        /// '👥 같이 이룰 사람 초대하기'
        case tapInvite
        /// '다시 보내기'·'다시 초대'
        case tapResend
        /// 초대 '취소'
        case tapCancelInvite
        /// 초대 시트가 다 내려갔다. 만든 링크가 있으면 공유 시트를 띄운다
        case inviteSheetDismissed
        /// ⋯ '그만 같이 하기'
        case tapLeave
        case toggleBlocksPartner
        case confirmLeave
        case dismissLeaveSheet
        /// ⋯ '신고하기'
        case tapReport
        case routeHandled
    }

    /// 단계 아래 초대 줄
    enum Row: Equatable {
        /// 비회원: 안내 한 줄만. 누를 것이 없다
        case signIn
        case invite
        case inviting
        case partnerLeft(name: String?)
    }

    struct LeaveSheet: Equatable, Identifiable {
        var blocksPartner = false
        var isWorking = false
        var errorMessage: String?
        let id = "leave_together"
    }

    struct State: Equatable {
        /// nil 이면 줄을 그리지 않는다(갖고 싶어요·이룬 싶·보내준 싶·같이 이루는 중)
        var row: Row?
        /// 상대 이름. 같이 이루는 중일 때만
        var partnerName: String?
        /// 단계가 같이 하는 단계인지(초대 중 포함). 메모에 '나만 봐요'도 이때 붙는다
        var isSharing = false
        /// 상대가 먼저 이뤘다고 했고 나는 아직이다
        var isPartnerFinished = false
        /// 다시 보내기·취소를 서버에 묻는 중
        var isWorking = false
        var leaveSheet: LeaveSheet?
    }

    enum Route: Equatable {
        case inviteSheet(InviteTogetherPresentation)
        case share(URL)
        case toast(String)
        case openURL(URL)
    }

    struct Config {
        let wish: Wish
        /// 홈에서 연 상세에서만 초대·나가기를 한다
        let isEditable: Bool
    }

    struct Dependency {
        let togetherManager: TogetherManagerProtocol
        let logManager: LogManagerProtocol
        let contactEmail: String?
        let deviceInfo: DeviceInfo

        init(
            togetherManager: TogetherManagerProtocol = TogetherManager.shared,
            logManager: LogManagerProtocol = LogManager.shared,
            contactEmail: String? = SettingsLinks.contactEmail,
            deviceInfo: DeviceInfo = .current
        ) {
            self.togetherManager = togetherManager
            self.logManager = logManager
            self.contactEmail = contactEmail
            self.deviceInfo = deviceInfo
        }
    }
}

/// 상세의 같이 이루기 (GH-201): 초대 줄, 함께 칩, 그만 같이 하기, 신고. 단계 체크는 `DetailStepsViewModel`이 그대로 맡는다
@Observable
final class DetailTogetherViewModel {
    private(set) var state = State()
    private(set) var route: Route?
    /// 서버가 받아들여 이 기기의 싶이 바뀌었다. 상세가 다시 읽는다
    @ObservationIgnored var onUpdate: (() -> Void)?

    private var wish: Wish
    private let config: Config
    private let dependency: Dependency
    /// 시트가 닫힌 뒤 공유 시트에 넣을 링크. 시트 위에 바로 띄우면 시트가 닫히면서 같이 닫힌다
    private var pendingShareURL: URL?

    init(config: Config, dependency: Dependency = Dependency()) {
        self.wish = config.wish
        self.config = config
        self.dependency = dependency
        apply(config.wish)
    }

    func send(_ action: Action) {
        switch action {
        case .reload(let wish):
            apply(wish)
        case .tapInvite:
            presentInviteSheet()
        case .tapResend:
            resend()
        case .tapCancelInvite:
            cancelInvite()
        case .inviteSheetDismissed:
            if let url = pendingShareURL {
                pendingShareURL = nil
                route = .share(url)
            }
        case .tapLeave:
            guard state.partnerName != nil else { return }
            state.leaveSheet = LeaveSheet()
        case .toggleBlocksPartner:
            state.leaveSheet?.blocksPartner.toggle()
        case .confirmLeave:
            leave()
        case .dismissLeaveSheet:
            guard state.leaveSheet?.isWorking == false else { return }
            state.leaveSheet = nil
        case .tapReport:
            report()
        case .routeHandled:
            route = nil
        }
    }

    // MARK: - Private

    private func apply(_ wish: Wish) {
        self.wish = wish
        let together = wish.together
        state.row = makeRow(wish: wish)
        state.partnerName = together?.partnerName
        state.isSharing = together?.isSharing ?? false
        state.isPartnerFinished = config.isEditable && !wish.isSuccess && !wish.isLetGo
            && together?.isWithPartner == true && together?.isFinishedByPartner == true
    }

    private func makeRow(wish: Wish) -> Row? {
        guard config.isEditable, !wish.isSuccess, !wish.isLetGo, dependency.togetherManager.isAvailable else { return nil }
        switch wish.together?.status {
        case .together:
            return nil
        case .inviting:
            return .inviting
        case .partnerLeft(let name):
            return .partnerLeft(name: name)
        case nil:
            guard wish.category != .wantToGet else { return nil }
            return dependency.togetherManager.isSignedIn ? .invite : .signIn
        }
    }

    private func presentInviteSheet() {
        guard state.row == .invite else { return }
        let sheet = InviteTogetherSheetViewModel(
            config: .init(wishId: wish.id),
            dependency: .init(togetherManager: dependency.togetherManager, logManager: dependency.logManager)
        )
        sheet.onInvited = { [weak self] url in
            self?.pendingShareURL = url
            self?.onUpdate?()
        }
        sheet.onAlreadyShared = { [weak self] in self?.onUpdate?() }
        pendingShareURL = nil
        route = .inviteSheet(InviteTogetherPresentation(viewModel: sheet))
    }

    private func resend() {
        guard let sharedWishId = wish.together?.sharedWishId, !state.isWorking else { return }
        run {
            let url = try await $0.resendInvite(sharedWishId: sharedWishId)
            return .share(url)
        }
    }

    private func cancelInvite() {
        guard state.row == .inviting, let sharedWishId = wish.together?.sharedWishId, !state.isWorking else { return }
        run {
            try await $0.cancelInvite(sharedWishId: sharedWishId)
            return .toast(Strings.Together.Toast.canceled)
        }
    }

    /// 다시 보내기·취소. 그사이 상대가 수락했으면(`full`) 매니저가 받아온 값으로 화면을 맞춘다
    private func run(_ work: @escaping (TogetherManagerProtocol) async throws -> Route) {
        state.isWorking = true
        Task { @MainActor [weak self, dependency] in
            let result: Route
            do {
                result = try await work(dependency.togetherManager)
            } catch {
                let error = TogetherError(error)
                result = .toast(error == .full ? Strings.Together.Error.joined : error.message)
            }
            guard let self else { return }
            state.isWorking = false
            onUpdate?()
            route = result
        }
    }

    private func leave() {
        guard let sheet = state.leaveSheet, !sheet.isWorking, let sharedWishId = wish.together?.sharedWishId else { return }
        dependency.logManager.sendEvent(event: ClickEvent(screen: .wishDetail, objectType: .button, objectId: .leaveTogether))
        state.leaveSheet?.isWorking = true
        state.leaveSheet?.errorMessage = nil
        Task { @MainActor [weak self, dependency] in
            do {
                try await dependency.togetherManager.leave(sharedWishId: sharedWishId, blocksPartner: sheet.blocksPartner)
                guard let self else { return }
                state.leaveSheet = nil
                onUpdate?()
                route = .toast(Strings.Together.Toast.left)
            } catch {
                guard let self else { return }
                state.leaveSheet?.isWorking = false
                state.leaveSheet?.errorMessage = TogetherError(error).message
            }
        }
    }

    private func report() {
        guard let sharedWishId = wish.together?.sharedWishId,
              let url = TogetherReport.mailURL(
                  sharedWishId: sharedWishId,
                  email: dependency.contactEmail,
                  deviceInfo: dependency.deviceInfo
              ) else { return }
        route = .openURL(url)
    }
}
