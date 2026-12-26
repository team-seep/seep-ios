import Foundation
import Observation

extension WishPhotoViewModel {
    enum Action: Equatable {
        /// 상세가 열렸다 (노출 로그)
        case onAppear
        /// 빈 자리 "＋ 사진 붙이기" 탭 (사진 고르기 열기)
        case tapAdd
        /// 섹션 "편집" 탭 (GH-206 R-7)
        case tapEdit
        /// 사진 고르기에서 고른 이미지 원본들, 고른 순서대로
        case pickPhotos([Data])
        /// 고른 사진을 읽지 못했다
        case pickFailed
        /// 고른 사진 원본을 읽기 시작했다/끝냈다. iCloud 사진은 몇 초 걸린다
        case loadingPhotos(Bool)
        /// ⋯ 메뉴 "사진 지우기" (한 장일 때만)
        case tapDelete
        /// 사진을 옆으로 넘겼다 (GH-206 R-5)
        case selectPage(index: Int)
        /// 지금 보이는 사진을 눌렀다 (GH-206 R-6)
        case tapPhoto
        /// 수정 화면에서 돌아왔다
        case reload(Wish)
        case routeHandled
    }

    enum Route: Equatable {
        case photoPicker
        case edit(WishPhotoEditViewModel)
        case viewer(WishPhotoViewerViewModel)
        case errorAlert(String)
    }

    struct Config {
        let wish: Wish
        /// 상세에서 붙이기·편집·지우기를 하는지. 이룬 싶 탭 상세만 (GH-61 R-12)
        var isEditable = false
    }

    struct State: Equatable {
        /// 이 기기에 파일이 있는 사진, 대표가 맨 앞. 비어 있으면 빈 상태("＋ 사진 붙이기") (GH-36 R-2, R-7)
        var photos: [WishPhotoItem] = []
        /// 지금 보이는 사진 (GH-206 R-5)
        var selectedIndex = 0
        var isLoadingPhotos = false
        var isSaving = false
        /// 고른 사진을 읽거나 쓰는 중. 그사이 또 고르면 뒤에 고른 사진을 잃으므로 "＋ 사진 붙이기" 대신 진행 표시를 보인다
        var isBusy: Bool { isLoadingPhotos || isSaving }
    }

    struct Dependency {
        let wishRepository: WishRepository
        let photoStorage: WishPhotoStorage
        let logManager: LogManagerProtocol

        init(
            wishRepository: WishRepository = WishRepositoryImpl(),
            photoStorage: WishPhotoStorage = WishPhotoStorageImpl.shared,
            logManager: LogManagerProtocol = LogManager.shared
        ) {
            self.wishRepository = wishRepository
            self.photoStorage = photoStorage
            self.logManager = logManager
        }
    }
}

/// 상세 "사진" 섹션 (GH-36, GH-59 R-6, GH-206). 홈에서 연 상세는 보기만 하고, 사진은 작성/수정 문서에서 바꾼다 (GH-61 R-9)
@Observable
final class WishPhotoViewModel {
    let screenName: ScreenName = .wishDetail
    private(set) var state = State()
    private(set) var route: Route?
    /// 저장한 사진 이름들(비면 모두 지움). 상세가 위시에 반영한다
    @ObservationIgnored var onUpdate: (([String]) -> Void)?

    let isEditable: Bool
    private let wishId: String
    /// 저장된 이름 전부. 아직 이 기기에 파일이 없는 것도 들어 있다
    private var fileNames: [String]
    private let dependency: Dependency
    /// 노출 로그는 상세를 연 동안 한 번만 보낸다
    private var hasSentImpression = false

    /// 파일이 없으면 사진이 없는 것으로 본다 (GH-36 R-7)
    var hasPhoto: Bool {
        !state.photos.isEmpty
    }

    /// ⋯ 메뉴에 "사진 지우기"를 넣을지 (GH-36 R-4). 여러 장이면 한 번에 다 지우지 않게 편집 시트에서만 지운다
    var isDeletable: Bool {
        hasPhoto && fileNames.count == 1
    }

    /// 사진 섹션이 숨은 상세(이룬 날 사진이 나란히 보일 때)의 ⋯ 메뉴에 "사진 편집"을 넣을지 (GH-206 R-7)
    var isEditableFromMenu: Bool {
        isEditable && !fileNames.isEmpty
    }

    /// "담을 때" 칸을 누르면 전체 화면 넘겨 보기를 열지 (GH-206 R-6)
    var isAlbumViewable: Bool {
        hasPhoto && fileNames.count > 1
    }

    var remainingCount: Int {
        max(0, WishPhotoNames.maxCount - fileNames.count)
    }

    init(config: Config, dependency: Dependency = Dependency()) {
        self.wishId = config.wish.id
        self.isEditable = config.isEditable
        self.fileNames = config.wish.photoFileNames
        self.dependency = dependency
        apply(fileNames: config.wish.photoFileNames)
    }

    func send(_ action: Action) {
        switch action {
        case .onAppear:
            sendImpressionIfNeeded()
        case .tapAdd:
            guard isEditable, !state.isBusy else { return }
            sendClickLog(objectId: .addPhoto)
            if remainingCount > 0 {
                route = .photoPicker
            } else {
                // 이름만 10개 있고 파일은 없다. 편집 시트에서 못 받은 사진을 지울 수 있게 한다
                presentEdit()
            }
        case .tapEdit:
            guard isEditable else { return }
            sendClickLog(objectId: .changePhoto)
            presentEdit()
        case .pickPhotos(let images):
            addPhotos(images)
        case .pickFailed:
            route = .errorAlert(WishPhotoStorageError.invalidImage.localizedDescription)
        case .loadingPhotos(let isLoading):
            state.isLoadingPhotos = isLoading
        case .tapDelete:
            guard isEditable, !fileNames.isEmpty else { return }
            sendClickLog(objectId: .deletePhoto)
            save([])
        case .selectPage(let index):
            guard state.photos.indices.contains(index), index != state.selectedIndex else { return }
            state.selectedIndex = index
        case .tapPhoto:
            guard hasPhoto else { return }
            sendClickLog(objectId: .openPhotoViewer, extraParameters: [.count: state.photos.count])
            route = .viewer(WishPhotoViewerViewModel(config: .init(photos: state.photos, index: state.selectedIndex)))
        case .reload(let wish):
            apply(fileNames: wish.photoFileNames)
        case .routeHandled:
            route = nil
        }
    }

    private func presentEdit() {
        let sheet = WishPhotoEditViewModel(
            config: .init(wishId: wishId, fileNames: fileNames),
            dependency: .init(
                wishRepository: dependency.wishRepository,
                photoStorage: dependency.photoStorage,
                logManager: dependency.logManager
            )
        )
        sheet.onSave = { [weak self] fileNames in
            self?.apply(fileNames: fileNames)
            self?.onUpdate?(fileNames)
        }
        route = .edit(sheet)
    }

    /// 빈 자리에서 고른 사진. 이름만 있고 아직 못 받은 사진은 지우지 않고 뒤에 남긴다 (GH-206 R-9)
    private func addPhotos(_ images: [Data]) {
        var draft = WishPhotoDraft(fileNames: fileNames)
        guard !draft.add(images, atFront: !hasPhoto).isEmpty else { return }
        save(draft.photos)
    }

    private func save(_ photos: [WishFormPhoto]) {
        guard !state.isSaving else { return }
        state.isSaving = true
        // 저장하는 사이 상세를 떠나도 위시에는 붙는다
        WishPhotoAlbumSaver(wishRepository: dependency.wishRepository, photoStorage: dependency.photoStorage)
            .save(photos, wishId: wishId, previousFileNames: fileNames) { [self] result in
                state.isSaving = false
                switch result {
                case .success(let output):
                    apply(fileNames: output.fileNames)
                    onUpdate?(output.fileNames)
                    if !output.newFileNames.isEmpty {
                        dependency.logManager.sendEvent(event: CustomEvent(screen: screenName, name: .savePhoto))
                    }
                case .failure(let error):
                    route = .errorAlert(error.localizedDescription)
                }
            }
    }

    private func apply(fileNames newFileNames: [String]) {
        fileNames = newFileNames
        let photos = newFileNames.compactMap { name in
            dependency.photoStorage.photoURL(fileName: name).map { WishPhotoItem(fileName: name, url: $0) }
        }
        guard photos != state.photos else { return }
        // 목록이 바뀌면 대표부터 다시 보인다
        state.photos = photos
        state.selectedIndex = 0
    }

    private func sendImpressionIfNeeded() {
        guard fileNames.count > 1, !hasSentImpression else { return }
        hasSentImpression = true
        dependency.logManager.sendEvent(event: ImpressionEvent(screen: screenName, objectType: .card, objectId: .photoAlbum))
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
