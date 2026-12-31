import CoreGraphics
import Foundation

@testable import seep_ios

/// EndingCreditsVideoMaking 대역. `complete`를 부를 때까지 만드는 중으로 둔다
final class MockEndingCreditsVideoMaker: EndingCreditsVideoMaking {
    private(set) var requestedCredits: [EndingCredits] = []
    private(set) var requestedPhotos: [CGImage?] = []
    private(set) var removedURLs: [URL] = []
    private(set) var removeLeftoversCount = 0
    private(set) var onProgress: (@MainActor (Double) -> Void)?
    private var continuation: CheckedContinuation<URL, Error>?

    var isMaking: Bool { continuation != nil }

    @MainActor
    func makeVideo(
        credits: EndingCredits,
        photo: CGImage?,
        onProgress: @escaping @MainActor (Double) -> Void
    ) async throws -> URL {
        requestedCredits.append(credits)
        requestedPhotos.append(photo)
        self.onProgress = onProgress
        return try await withCheckedThrowingContinuation { continuation = $0 }
    }

    func removeVideo(at url: URL) {
        removedURLs.append(url)
    }

    func removeLeftovers() {
        removeLeftoversCount += 1
    }

    func complete(_ result: Result<URL, Error>) {
        let continuation = continuation
        self.continuation = nil
        continuation?.resume(with: result)
    }
}
