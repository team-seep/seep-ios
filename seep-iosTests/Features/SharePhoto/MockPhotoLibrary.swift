import CoreGraphics
import Foundation

@testable import seep_ios

/// 사진 앱 목 — 공유 화면(GH-64)·전체 화면 사진 보기(GH-206)가 같이 쓴다
final class MockPhotoLibrary: PhotoLibraryProviding {
    var status: PhotoLibraryAuthorization = .authorized
    var statusAfterRequest: PhotoLibraryAuthorization = .authorized
    var photoIds: [String] = ["p1", "p2", "p3"]
    var saveError: Error?
    private(set) var requestCount = 0
    private(set) var savedData: [Data] = []

    func authorizationStatus() -> PhotoLibraryAuthorization { status }

    func requestAuthorization() async -> PhotoLibraryAuthorization {
        requestCount += 1
        status = statusAfterRequest
        return statusAfterRequest
    }

    func fetchPhotoIds() -> [String] { photoIds }

    func image(for photoId: String, maxPixelSize: CGFloat) async -> CGImage? { nil }

    func saveImage(_ data: Data) async throws {
        if let saveError { throw saveError }
        savedData.append(data)
    }
}
