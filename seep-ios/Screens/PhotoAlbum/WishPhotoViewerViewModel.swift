import Foundation
import Observation

/// 이 기기에 파일이 있는 위시 사진 한 장
struct WishPhotoItem: Identifiable, Equatable {
    let fileName: String
    let url: URL
    var id: String { fileName }
}

extension WishPhotoViewerViewModel {
    enum Action: Equatable {
        /// 옆으로 넘기거나 썸네일을 눌렀다
        case select(index: Int)
        /// ⋯ → "사진 앱에 저장"
        case tapSave
        case routeHandled
    }

    enum Route: Equatable {
        case toast(String)
        case permissionDeniedAlert
    }

    struct Config {
        let photos: [WishPhotoItem]
        /// 처음 보일 사진
        var index = 0
    }

    struct State: Equatable {
        let photos: [WishPhotoItem]
        var index: Int
        var isSaving = false

        /// 위 가운데 "2 / 4"
        var positionText: String { "\(index + 1) / \(photos.count)" }
    }

    struct Dependency {
        let photoLibrary: PhotoLibraryProviding
        let readData: (URL) -> Data?

        init(
            photoLibrary: PhotoLibraryProviding = PhotoLibrary(),
            readData: @escaping (URL) -> Data? = { try? Data(contentsOf: $0) }
        ) {
            self.photoLibrary = photoLibrary
            self.readData = readData
        }
    }
}

/// 전체 화면 사진 보기 (GH-206 R-6)
@Observable
final class WishPhotoViewerViewModel {
    private(set) var state: State
    private(set) var route: Route?
    private let dependency: Dependency

    init(config: Config, dependency: Dependency = Dependency()) {
        self.dependency = dependency
        let index = config.photos.indices.contains(config.index) ? config.index : 0
        self.state = State(photos: config.photos, index: index)
    }

    func send(_ action: Action) {
        switch action {
        case .select(let index):
            guard state.photos.indices.contains(index), index != state.index else { return }
            state.index = index
        case .tapSave:
            guard !state.isSaving, state.photos.indices.contains(state.index) else { return }
            state.isSaving = true
            let url = state.photos[state.index].url
            Task { @MainActor [weak self] in await self?.save(url: url) }
        case .routeHandled:
            route = nil
        }
    }

    @MainActor
    private func save(url: URL) async {
        defer { state.isSaving = false }
        var status = dependency.photoLibrary.authorizationStatus()
        if status == .notDetermined {
            status = await dependency.photoLibrary.requestAuthorization()
        }
        guard status == .authorized else {
            route = .permissionDeniedAlert
            return
        }
        do {
            guard let data = dependency.readData(url) else { throw PhotoLibraryError.saveFailed }
            try await dependency.photoLibrary.saveImage(data)
            route = .toast(Strings.PhotoAlbum.savedToast)
        } catch {
            route = .toast(Strings.SharePhoto.saveFailed)
        }
    }
}

extension WishPhotoViewerViewModel: Equatable, Identifiable {
    static func == (lhs: WishPhotoViewerViewModel, rhs: WishPhotoViewerViewModel) -> Bool {
        lhs === rhs
    }
}
