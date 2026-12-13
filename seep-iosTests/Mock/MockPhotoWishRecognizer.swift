import Foundation

@testable import seep_ios

/// PhotoWishRecognizing 스파이 (GH-197). 기본은 지원 안 됨(`isAvailable == false`) — 기존 글자 읽기 테스트가 그대로 돈다.
/// 부른 요청은 `complete(at:with:)`·`fail(at:)`로 끝낼 때까지 기다린다. 취소되면 CancellationError 로 끝나고 `cancelledIndices`에 남는다
final class MockPhotoWishRecognizer: PhotoWishRecognizing, @unchecked Sendable {
    private let lock = NSLock()
    private var _isAvailable = false
    private var _recognizedImages: [Data] = []
    private var _cancelledIndices: [Int] = []
    private var _prewarmCount = 0
    private var continuations: [Int: CheckedContinuation<PhotoWishGuess?, Error>] = [:]
    /// 결과가 먼저 정해졌는데 아직 요청이 continuation 을 걸기 전인 경우
    private var earlyResults: [Int: Result<PhotoWishGuess?, Error>] = [:]

    var isAvailable: Bool {
        get { lock.withLock { _isAvailable } }
        set { lock.withLock { _isAvailable = newValue } }
    }

    var recognizedImages: [Data] { lock.withLock { _recognizedImages } }
    var callCount: Int { recognizedImages.count }
    var cancelledIndices: [Int] { lock.withLock { _cancelledIndices } }
    var prewarmCount: Int { lock.withLock { _prewarmCount } }

    func prewarm() {
        lock.withLock { _prewarmCount += 1 }
    }

    func recognize(imageData: Data) async throws -> PhotoWishGuess? {
        let index = lock.withLock { () -> Int in
            _recognizedImages.append(imageData)
            return _recognizedImages.count - 1
        }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let early = lock.withLock { () -> Result<PhotoWishGuess?, Error>? in
                    if let result = earlyResults.removeValue(forKey: index) { return result }
                    continuations[index] = continuation
                    return nil
                }
                if let early { continuation.resume(with: early) }
            }
        } onCancel: {
            resume(index, with: .failure(CancellationError()), isCancel: true)
        }
    }

    func complete(at index: Int, with guess: PhotoWishGuess?) {
        resume(index, with: .success(guess))
    }

    func fail(at index: Int) {
        resume(index, with: .failure(NSError(domain: "MockPhotoWishRecognizer", code: 1)))
    }

    private func resume(_ index: Int, with result: Result<PhotoWishGuess?, Error>, isCancel: Bool = false) {
        let continuation = lock.withLock { () -> CheckedContinuation<PhotoWishGuess?, Error>? in
            if isCancel { _cancelledIndices.append(index) }
            guard let continuation = continuations.removeValue(forKey: index) else {
                if earlyResults[index] == nil { earlyResults[index] = result }
                return nil
            }
            return continuation
        }
        continuation?.resume(with: result)
    }
}
