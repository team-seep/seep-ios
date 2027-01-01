import Foundation

/// 언제 동기화할지 정한다 (GH-93 R-38, 설계 §6.1). 실행·포그라운드는 올리고 받기, 로컬 쓰기는 2초 모았다가 올리기만.
/// 비회원이면 엔진이 아무것도 하지 않는다(서버에 붙지 않음)
@MainActor
final class SyncScheduler {
    static let shared = SyncScheduler()

    private static let debounce: Duration = .seconds(2)

    private let engine: SyncEngineProtocol
    private let wishRepository: WishRepository
    private let cheerNews: CheerNewsNotifier
    private var observation: WishChangeObservation?
    private var pendingLocalSync: Task<Void, Never>?
    /// 앱을 껐다 켜기를 빠르게 되풀이해도 같은 응원을 두 번 알리지 않게 한 번에 하나만 확인한다
    private var isCheckingCheerNews = false
    private var photoDownloadObserver: NSObjectProtocol?

    init(
        engine: SyncEngineProtocol = SyncEngine.shared,
        wishRepository: WishRepository = WishRepositoryImpl(),
        cheerNews: CheerNewsNotifier = CheerNewsNotifier()
    ) {
        self.engine = engine
        self.cheerNews = cheerNews
        self.wishRepository = wishRepository
    }

    func appDidBecomeActive(isLaunch: Bool) {
        startObservingIfNeeded()
        let engine = engine
        Task {
            let report = await engine.sync(trigger: isLaunch ? .launch : .foreground)
            await handle(report)
        }
    }

    /// 받아온 변경을 화면에 알린다. 상대 소식은 토스트 한 번만 (GH-201)
    private func handle(_ report: SyncReport) async {
        let environment = AppEnvironment.shared
        if !report.changedWishIds.isEmpty { environment.router.wishesDidChange() }
        guard !report.isSkipped, report.failedStage == nil else { return }
        // 로그인하면서 처음 맞추기가 실패했던 경우. 이제 맞췄으니 미뤄 둔 초대를 띄운다
        environment.router.resumeTogetherInvite()

        guard let toast = TogetherNewsToast(news: report.news) else {
            await showCheerNews()
            return
        }
        await waitUntilMainReady()
        // 고치는 중이면 "보기"를 빼 적던 글을 버리지 않게 한다
        if let wishId = toast.wishId, !environment.router.isEditingDetail {
            environment.toastCenter.show(toast.message, actionTitle: Strings.Together.News.view) {
                environment.router.openWishDetail(id: wishId)
            }
        } else {
            environment.toastCenter.show(toast.message, duration: ToastCenter.actionDuration)
        }
    }

    /// 앱이 없는 동안 온 응원을 한 번 알린다 (GH-196). 같이 이루기 소식이 있으면 부르지 않아 다음에 열 때 뜬다
    private func showCheerNews() async {
        guard !isCheckingCheerNews else { return }
        isCheckingCheerNews = true
        defer { isCheckingCheerNews = false }
        guard let news = await cheerNews.check() else { return }
        let environment = AppEnvironment.shared
        // 열려 있는 상세의 응원 수·꺼진 링크를 다시 그린다
        environment.router.wishesDidChange()
        guard let message = news.message else { return }
        await waitUntilMainReady()
        environment.toastCenter.show(message)
        cheerNews.didShow(news)
    }

    /// 스플래시나 앱 잠금 화면 아래에 뜨면 못 보고 지나간다
    private func waitUntilMainReady() async {
        while !AppEnvironment.shared.router.isMainReady || AppEnvironment.shared.appLock.state.lockState != .unlocked {
            try? await Task.sleep(for: .milliseconds(200))
        }
    }

    private func startObservingIfNeeded() {
        guard observation == nil else { return }
        // 받은 사진은 DB 를 바꾸지 않아 관찰에 안 잡힌다. 목록이 사진을 다시 읽게 한다 (GH-93 R-41)
        photoDownloadObserver = NotificationCenter.default.addObserver(forName: .wishPhotosDidDownload, object: nil, queue: .main) { _ in
            Task { @MainActor in AppEnvironment.shared.router.wishesDidChange() }
        }
        // DB 쓰기 큐에서 불린다
        observation = wishRepository.observeChanges { [weak self] in
            Task { @MainActor in self?.scheduleLocalSync() }
        }
    }

    private func scheduleLocalSync() {
        pendingLocalSync?.cancel()
        let engine = engine
        pendingLocalSync = Task {
            try? await Task.sleep(for: Self.debounce)
            guard !Task.isCancelled else { return }
            await engine.sync(trigger: .localChange)
        }
    }
}
