import Foundation
import Observation

extension DetailCheerViewModel {
    enum Action: Equatable {
        /// 화면이 보인다. 응원 수를 다시 읽고 본 것으로 한다
        case appear(Wish)
        case reload(Wish)
        /// ⋯ '응원 받기'
        case tapStart
        /// ⋯ '응원 그만 받기'
        case tapStop
        /// 섹션 '링크 보내기'
        case tapShare
        /// 시트가 다 내려갔다. 만든 링크가 있으면 공유 시트를 띄운다
        case sheetDismissed
        case routeHandled
    }

    struct Count: Equatable, Identifiable {
        let title: String
        let count: Int
        var id: String { title }
    }

    /// '응원' 섹션에 그릴 값
    struct Section: Equatable {
        let total: Int
        /// 받은 종류만
        let counts: [Count]
        let caption: String
    }

    struct State: Equatable {
        /// nil 이면 섹션을 그리지 않는다(링크를 켜지 않음·비회원·보내준 싶)
        var section: Section?
    }

    enum Route: Equatable {
        case linkSheet(CheerLinkPresentation)
        case share(URL)
        case toast(String)
        case errorAlert(String)
    }

    struct Config {
        let wish: Wish
    }

    struct Dependency {
        let cheerManager: CheerManagerProtocol
        let logManager: LogManagerProtocol
        let now: () -> Date

        init(
            cheerManager: CheerManagerProtocol = CheerManager.shared,
            logManager: LogManagerProtocol = LogManager.shared,
            now: @escaping () -> Date = Date.init
        ) {
            self.cheerManager = cheerManager
            self.logManager = logManager
            self.now = now
        }
    }
}

/// 상세의 응원 링크 (GH-196): 받은 응원 수 섹션, 링크 보내기, ⋯ 메뉴의 켜기·끄기
@Observable
final class DetailCheerViewModel {
    private(set) var state = State()
    private(set) var route: Route?
    /// 링크를 켜거나 꺼서 이 기기의 싶이 바뀌었다. 상세가 다시 읽는다
    @ObservationIgnored var onUpdate: (() -> Void)?

    private var wish: Wish
    private let dependency: Dependency
    private var manager: CheerManagerProtocol { dependency.cheerManager }
    /// 시트가 닫힌 뒤 공유 시트에 넣을 링크. 시트 위에 바로 띄우면 시트가 닫히면서 같이 닫힌다
    private var pendingShareURL: URL?
    /// 서버에서 꺼진 것을 확인한 링크. 위시에서 떼지 못했어도 다시 읽기를 되풀이하지 않는다
    private var stoppedLinkId: String?
    /// 넓은 화면은 DB 가 바뀔 때마다 `appear`를 부른다. 그때마다 서버에서 읽지 않게 마지막으로 읽은 때를 둔다
    private var lastRead: (linkId: String, at: Date)?
    private static let minimumReadInterval: TimeInterval = 10

    init(config: Config, dependency: Dependency = Dependency()) {
        wish = config.wish
        self.dependency = dependency
        apply(config.wish)
    }

    /// ⋯ 메뉴에 넣을 항목. 동기화를 못 쓰는 앱이면 켤 수 없지만, 켜 둔 링크는 언제나 끌 수 있다
    var menuItem: DetailMoreMenu.Item? {
        guard !wish.isLetGo else { return nil }
        if wish.cheerLinkId != nil { return .stopCheer }
        return manager.isAvailable ? .startCheer : nil
    }

    func send(_ action: Action) {
        switch action {
        case .appear(let wish):
            apply(wish)
            refresh()
        case .reload(let wish):
            apply(wish)
        case .tapStart:
            presentSheet()
        case .tapStop:
            stop()
        case .tapShare:
            share()
        case .sheetDismissed:
            if let url = pendingShareURL {
                pendingShareURL = nil
                route = .share(url)
            }
        case .routeHandled:
            route = nil
        }
    }

    // MARK: - Private

    /// 섹션을 보일 수 있는 링크
    private var visibleLinkId: String? {
        guard !wish.isLetGo, manager.isAvailable, manager.isSignedIn else { return nil }
        return wish.cheerLinkId
    }

    private func apply(_ wish: Wish) {
        self.wish = wish
        let section = visibleLinkId.map { makeSection(manager.cachedSummary(linkId: $0) ?? CheerSummary()) }
        if section != state.section { state.section = section }
    }

    private func makeSection(_ summary: CheerSummary) -> Section {
        let caption: String
        if summary.total == 0 {
            caption = Strings.Cheer.Section.empty
        } else if let lastCheerAt = summary.lastCheerAt {
            caption = Strings.Cheer.Section.captionFormat(DisplayDate.relative(lastCheerAt, now: dependency.now()))
        } else {
            caption = Strings.Cheer.Section.caption
        }
        return Section(
            total: summary.total,
            counts: CheerKind.allCases.map { Count(title: $0.title, count: summary.count($0)) }.filter { $0.count > 0 },
            caption: caption
        )
    }

    /// 읽지 못하면(오프라인 등) 마지막으로 읽은 수를 그대로 둔다
    private func refresh() {
        guard let linkId = visibleLinkId, linkId != stoppedLinkId else { return }
        let now = dependency.now()
        if let lastRead, lastRead.linkId == linkId, abs(now.timeIntervalSince(lastRead.at)) < Self.minimumReadInterval { return }
        lastRead = (linkId, now)
        Task { @MainActor [weak self, dependency] in
            do {
                guard let summary = try await dependency.cheerManager.refresh(linkId: linkId) else {
                    self?.linkDidStop(linkId)
                    return
                }
                dependency.cheerManager.markSeen(linkIds: [linkId])
                guard let self, visibleLinkId == linkId else { return }
                let section = makeSection(summary)
                if section != state.section { state.section = section }
            } catch {
                // 읽지 못했으면 다음에 보일 때 바로 다시 읽는다
                self?.lastRead = nil
            }
        }
    }

    /// 서버에서 꺼진 링크라 매니저가 위시에서 뗐다 (R-4)
    private func linkDidStop(_ linkId: String) {
        stoppedLinkId = linkId
        onUpdate?()
    }

    private func presentSheet() {
        guard menuItem == .startCheer else { return }
        let sheet = CheerLinkSheetViewModel(
            config: .init(wishId: wish.id),
            dependency: .init(cheerManager: manager, logManager: dependency.logManager)
        )
        sheet.onCreated = { [weak self] url in
            self?.pendingShareURL = url
            self?.onUpdate?()
        }
        pendingShareURL = nil
        route = .linkSheet(CheerLinkPresentation(viewModel: sheet))
    }

    private func stop() {
        guard wish.cheerLinkId != nil else { return }
        switch manager.stop(wishId: wish.id) {
        case .success:
            onUpdate?()
            route = .toast(Strings.Cheer.Toast.stopped)
        case .failure(let error):
            route = .errorAlert(error.localizedDescription)
        }
    }

    private func share() {
        guard let url = visibleLinkId.flatMap(manager.url(linkId:)) else { return }
        dependency.logManager.sendEvent(event: ClickEvent(screen: .wishDetail, objectType: .button, objectId: .cheerLinkShare))
        route = .share(url)
    }
}
