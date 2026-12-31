import Foundation

/// 언제 동기화할지 정한다 (GH-93 R-38, 설계 §6.1). 실행·포그라운드는 올리고 받기, 로컬 쓰기는 2초 모았다가 올리기만.
/// 비회원이면 엔진이 아무것도 하지 않는다(서버에 붙지 않음)
@MainActor
final class SyncScheduler {
    static let shared = SyncScheduler()

    private static let debounce: Duration = .seconds(2)

    private let engine: SyncEngineProtocol
    private let wishRepository: WishRepository
    private var observation: WishChangeObservation?
    private var pendingLocalSync: Task<Void, Never>?
    private var photoDownloadObserver: NSObjectProtocol?

    init(engine: SyncEngineProtocol = SyncEngine.shared, wishRepository: WishRepository = WishRepositoryImpl()) {
        self.engine = engine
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

        guard let toast = TogetherNewsToast(news: report.news) else { return }
        // 스플래시 위에 뜨면 못 보고 지나간다
        while !environment.router.isMainReady {
            try? await Task.sleep(for: .milliseconds(200))
        }
        // 고치는 중이면 "보기"를 빼 적던 글을 버리지 않게 한다
        if let wishId = toast.wishId, !environment.router.isEditingDetail {
            environment.toastCenter.show(toast.message, actionTitle: Strings.Together.News.view) {
                environment.router.openWishDetail(id: wishId)
            }
        } else {
            environment.toastCenter.show(toast.message, duration: ToastCenter.actionDuration)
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
            let report = await engine.sync(trigger: .localChange)
            // 한마디를 남기면 상대 글이 이어서 열린다. 떠 있는 상세가 다시 읽게 한다 (GH-223)
            if !report.changedWishIds.isEmpty { AppEnvironment.shared.router.wishesDidChange() }
        }
    }
}
