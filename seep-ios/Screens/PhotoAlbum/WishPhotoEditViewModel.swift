import Foundation
import Observation

extension WishPhotoEditViewModel {
    enum Action: Equatable {
        /// "사진 더하기"·"＋" 타일
        case tapAdd
        /// 고른 사진 원본, 고른 순서대로
        case pickPhotos([Data])
        case pickFailed
        /// 고른 사진 원본을 읽기 시작했다/끝냈다. iCloud 사진은 몇 초 걸린다
        case loadingPhotos(Bool)
        case remove(id: String)
        /// 끌어서 `to` 사진 자리로 옮긴다
        case move(id: String, to: String)
        case tapDone
        case routeHandled
    }

    enum Route: Equatable {
        case photoPicker
        case toast(String)
        case dismiss
    }

    struct Config {
        let wishId: String
        /// 지금 저장된 사진 이름, 대표가 맨 앞
        let fileNames: [String]
    }

    struct State: Equatable {
        var draft: WishPhotoDraft
        /// 고른 사진을 파일로 쓰는 중. 두 번 저장하지 않게 한다
        var isSaving = false
        /// 고른 사진을 읽는 중. 그사이 확인을 누르면 사진이 빠진 채 저장되므로 막는다
        var isLoadingPhotos = false
    }

    struct Dependency {
        let wishRepository: WishRepository
        let photoStorage: WishPhotoStorage
        let logManager: LogManagerProtocol
    }
}

/// 이룬 싶 상세의 사진 편집 시트 (GH-206 R-7). "확인"을 눌러야 저장하고, 그냥 닫으면 아무것도 바뀌지 않는다
@Observable
final class WishPhotoEditViewModel {
    let screenName: ScreenName = .wishDetail
    private(set) var state: State
    private(set) var route: Route?
    /// 저장한 사진 이름들. 상세가 위시에 반영한다
    @ObservationIgnored var onSave: (([String]) -> Void)?

    private let config: Config
    private let dependency: Dependency

    init(config: Config, dependency: Dependency) {
        self.config = config
        self.dependency = dependency
        self.state = State(draft: WishPhotoDraft(fileNames: config.fileNames))
    }

    var trayItems: [WishPhotoTrayItem] {
        WishPhotoTrayItem.items(state.draft, photoStorage: dependency.photoStorage)
    }

    func send(_ action: Action) {
        switch action {
        case .tapAdd:
            guard !state.isLoadingPhotos else {
                route = .toast(Strings.PhotoAlbum.loading)
                return
            }
            route = state.draft.isFull ? .toast(Self.limitMessage) : .photoPicker
        case .pickPhotos(let images):
            addPhotos(images)
        case .pickFailed:
            route = .toast(WishPhotoStorageError.invalidImage.localizedDescription)
        case .loadingPhotos(let isLoading):
            state.isLoadingPhotos = isLoading
        case .remove(let id):
            guard !state.isSaving else { return }
            state.draft.remove(id: id)
        case .move(let id, let targetId):
            guard !state.isSaving else { return }
            state.draft.move(id: id, to: targetId)
        case .tapDone:
            save()
        case .routeHandled:
            route = nil
        }
    }

    static var limitMessage: String {
        Strings.PhotoAlbum.limitFormat(WishPhotoNames.maxCount)
    }

    private func addPhotos(_ images: [Data]) {
        guard !state.isSaving else { return }
        let added = state.draft.add(images)
        if !added.isEmpty {
            dependency.logManager.sendEvent(event: ClickEvent(
                screen: screenName,
                objectType: .button,
                objectId: .addMorePhotos,
                extraParameters: [.count: added.count]
            ))
        }
        if added.count < images.count { route = .toast(Self.limitMessage) }
    }

    private func save() {
        guard !state.isSaving else { return }
        guard !state.isLoadingPhotos else {
            route = .toast(Strings.PhotoAlbum.loading)
            return
        }
        guard state.draft.hasChanges else {
            route = .dismiss
            return
        }
        state.isSaving = true
        // 쓰는 중에 시트가 닫혀도 확인을 누른 것이라 끝까지 저장한다 — 그래서 self 를 붙잡는다
        WishPhotoAlbumSaver(wishRepository: dependency.wishRepository, photoStorage: dependency.photoStorage)
            .save(state.draft.photos, wishId: config.wishId, previousFileNames: config.fileNames) { [self] result in
                state.isSaving = false
                switch result {
                case .success(let output):
                    if !output.newFileNames.isEmpty {
                        dependency.logManager.sendEvent(event: CustomEvent(screen: screenName, name: .savePhoto))
                    }
                    onSave?(output.fileNames)
                    route = .dismiss
                case .failure(let error):
                    route = .toast(error.localizedDescription)
                }
            }
    }
}

extension WishPhotoEditViewModel: Equatable, Identifiable {
    static func == (lhs: WishPhotoEditViewModel, rhs: WishPhotoEditViewModel) -> Bool {
        lhs === rhs
    }
}
