import Foundation
import CoreGraphics

@testable import seep_ios

/// WishPhotoStorage 스파이. 파일을 실제로 쓰지 않고 "있는 파일 이름" 집합으로 흉내 낸다. 완료 콜백은 바로(동기로) 부른다.
final class MockWishPhotoStorage: WishPhotoStorage {
    /// 실제로 있는 것으로 볼 파일 이름
    var existingFileNames: Set<String> = []
    var savePhotoResult: Result<String, WishPhotoStorageError> = .success("wish-1-new.jpg")
    /// 위시마다 다른 결과가 필요할 때(여러 장 저장, GH-183). 있으면 `savePhotoResult`보다 먼저 쓴다
    var savePhotoResultForWishId: ((String) -> Result<String, WishPhotoStorageError>)?
    /// 한 위시에 여러 장을 저장할 때 차례로 돌려줄 결과(GH-206). 비면 위 값을 쓴다
    var savePhotoResultQueue: [Result<String, WishPhotoStorageError>] = []
    var thumbnailResult: CGImage?
    private(set) var savePhotoCalls: [(imageData: Data, wishId: String)] = []
    private(set) var deletedFileNames: [String] = []
    private(set) var deletePhotosCalledWishIds: [String] = []
    private(set) var loadThumbnailCalls: [(fileName: String, maxPixelSize: Int)] = []

    /// true 면 완료 콜백을 바로 부르지 않고 쌓아 둔다. `finishPendingSaves()`로 부른다 (저장 중에 화면이 닫히는 경우)
    var defersSaveCompletion = false
    /// true 면 `completePendingSave()`를 부를 때까지 끝내지 않는다(파일 쓰는 중 상태를 만든다, GH-171)
    var defersSavePhoto = false
    private var pendingSaveCompletions: [() -> Void] = []

    func savePhoto(imageData: Data, wishId: String, completion: @escaping (Result<String, WishPhotoStorageError>) -> Void) {
        savePhotoCalls.append((imageData, wishId))
        let result = savePhotoResultQueue.isEmpty
            ? savePhotoResultForWishId?(wishId) ?? savePhotoResult
            : savePhotoResultQueue.removeFirst()
        let finish = { [weak self] in
            if case .success(let fileName) = result {
                self?.existingFileNames.insert(fileName)
            }
            completion(result)
        }
        if defersSaveCompletion || defersSavePhoto {
            pendingSaveCompletions.append(finish)
        } else {
            finish()
        }
    }

    func finishPendingSaves() {
        let completions = pendingSaveCompletions
        pendingSaveCompletions = []
        completions.forEach { $0() }
    }

    func completePendingSave() {
        finishPendingSaves()
    }

    func photoURL(fileName: String) -> URL? {
        guard existingFileNames.contains(fileName) else { return nil }
        return URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(fileName)
    }

    func deletePhoto(fileName: String) {
        deletedFileNames.append(fileName)
        existingFileNames.remove(fileName)
    }

    func deletePhotos(wishId: String) {
        deletePhotosCalledWishIds.append(wishId)
    }

    private(set) var importedFileNames: [String] = []

    func importPhoto(data: Data, fileName: String) throws {
        importedFileNames.append(fileName)
        existingFileNames.insert(fileName)
    }

    func loadThumbnail(fileName: String, maxPixelSize: Int, completion: @escaping (CGImage?) -> Void) {
        loadThumbnailCalls.append((fileName, maxPixelSize))
        completion(thumbnailResult)
    }
}
