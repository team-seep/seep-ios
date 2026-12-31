import Foundation

protocol WidgetPhotoSyncing: AnyObject {
    /// 사본을 모두 지운다. 이 기기의 싶을 지울 때 (GH-216 R-13)
    func removeAll()
}

/// 사진 위젯이 읽을 작은 사본을 싶과 맞춘다 (GH-216 R-11~R-13).
/// 사진 저장·바꾸기·지우기, 이루기·취소·보내주기·삭제, 동기화는 모두 DB 를 바꾸므로 화면마다 부르지 않고 DB 변경을 지켜본다
final class WidgetPhotoSync: WidgetPhotoSyncing, @unchecked Sendable {
    struct Dependency {
        let repository: WidgetWishRepository
        let photoStorage: WishPhotoStorage
        let store: WidgetPhotoStore
        let installedWidgets: InstalledPhotoWidgetProviding
        let reloadWidget: () -> Void
        let observeChanges: (@escaping () -> Void) -> WishChangeObservation?

        init(
            repository: WidgetWishRepository = WidgetWishRepositoryImpl(),
            photoStorage: WishPhotoStorage = WishPhotoStorageImpl.shared,
            store: WidgetPhotoStore = .shared,
            installedWidgets: InstalledPhotoWidgetProviding = InstalledPhotoWidgetProvider(),
            reloadWidget: @escaping () -> Void = WidgetReloader.reloadPhotoWidget,
            observeChanges: @escaping (@escaping () -> Void) -> WishChangeObservation? = { WishRepositoryImpl().observeChanges($0) }
        ) {
            self.repository = repository
            self.photoStorage = photoStorage
            self.store = store
            self.installedWidgets = installedWidgets
            self.reloadWidget = reloadWidget
            self.observeChanges = observeChanges
        }
    }

    struct Report: Equatable {
        var created: Set<String> = []
        var removed: Set<String> = []

        var isEmpty: Bool { created.isEmpty && removed.isEmpty }
    }

    static let shared = WidgetPhotoSync()

    private let dependency: Dependency
    /// 맞추기와 모두 지우기가 섞이지 않게 한 줄로 돌린다
    private let queue = DispatchQueue(label: "macgongmon.seep.widget-photo-sync", qos: .utility)
    private let lock = NSLock()
    private var isPending = false
    private var pendingReload = false
    private var observation: WishChangeObservation?
    private var photoDownloadObserver: NSObjectProtocol?

    init(dependency: Dependency = Dependency()) {
        self.dependency = dependency
    }

    deinit {
        photoDownloadObserver.map(NotificationCenter.default.removeObserver)
    }

    /// 앱을 켤 때마다 빠진 것은 만들고 주인 없는 것은 지운다. 업데이트 뒤 첫 실행이면 여기서 모두 만든다 (R-13)
    func appDidBecomeActive() {
        startObservingIfNeeded()
        requestSync(alwaysReloads: false)
    }

    private func startObservingIfNeeded() {
        guard observation == nil else { return }
        observation = dependency.observeChanges { [weak self] in
            self?.requestSync(alwaysReloads: true)
        }
        // DB 를 못 열면 observation 이 nil 로 남아 켤 때마다 여기로 온다. 알림은 한 번만 듣는다
        guard photoDownloadObserver == nil else { return }
        // 받은 사진은 DB 를 바꾸지 않아 관찰에 안 잡힌다 (R-12)
        photoDownloadObserver = NotificationCenter.default.addObserver(
            forName: .wishPhotosDidDownload, object: nil, queue: nil
        ) { [weak self] _ in
            self?.requestSync(alwaysReloads: false)
        }
    }

    /// 뒤에서 한 번 맞춘다. 기다리는 요청이 있으면 합친다.
    /// - Parameter alwaysReloads: 사본이 그대로여도(제목·기한·이룸만 바뀜) 위젯을 다시 그린다
    private func requestSync(alwaysReloads: Bool) {
        let isFirst = lock.withLock {
            pendingReload = pendingReload || alwaysReloads
            defer { isPending = true }
            return !isPending
        }
        guard isFirst else { return }
        Task { [weak self] in
            guard let self else { return }
            let widgets = await dependency.installedWidgets.installedPhotoWidgets()
            queue.async { [weak self] in
                guard let self else { return }
                // DB 를 읽기 전에 풀어야 그 뒤에 온 변경이 새로 돈다
                let alwaysReloads = self.lock.withLock {
                    defer { (self.isPending, self.pendingReload) = (false, false) }
                    return self.pendingReload
                }
                let report = self.sync(widgets: widgets)
                if alwaysReloads || !report.isEmpty { self.dependency.reloadWidget() }
            }
        }
    }

    /// - Parameter widgets: 이 기기에 둔 사진 위젯. nil 이거나 고른 싶을 모르는 위젯이 있으면 이룬 싶의 사본을 지우지 않는다
    @discardableResult
    func sync(widgets: [InstalledPhotoWidget]?) -> Report {
        // 백그라운드에서 DB 가 멈춰 못 읽었을 때 "싶이 없다"로 보고 사본을 다 지우지 않는다 (TC-19)
        guard let targets = dependency.repository.fetchPhotoTargets() else { return Report() }
        let chosenIds = (widgets ?? []).compactMap { widget -> String? in
            guard case .wish(let id) = widget.choice else { return nil }
            return id
        }
        let needed = targets.unfinished.union(chosenIds.compactMap { targets.finished[$0] })
        let isChoiceKnown = widgets?.allSatisfy { $0.choice != nil } ?? false
        let kept = isChoiceKnown ? needed : needed.union(targets.finished.values)

        let existing = dependency.store.fileNames
        var report = Report()
        for fileName in needed.subtracting(existing) {
            // 아직 내려받지 못한 사진은 받은 뒤에 만든다 (R-12)
            guard let original = dependency.photoStorage.photoURL(fileName: fileName),
                  dependency.store.makeCopy(of: original, fileName: fileName) else { continue }
            report.created.insert(fileName)
        }
        for fileName in existing.subtracting(kept) {
            dependency.store.remove(fileName)
            report.removed.insert(fileName)
        }
        return report
    }

    func removeAll() {
        queue.async { [dependency] in
            dependency.store.removeAll()
            dependency.reloadWidget()
        }
    }
}
