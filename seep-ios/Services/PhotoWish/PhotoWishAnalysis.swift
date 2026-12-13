import Foundation

/// 모델 답을 화면에 쓸 제안으로 다듬은 것 (GH-197 R-3, R-4)
struct PhotoWishSuggestion: Equatable {
    /// 제목 최대 길이로 자르고 겹치는 것을 뺀 후보, 1순위부터. 비어 있지 않다
    let titles: [String]
    let category: Category
    /// R-4 를 통과한 금액만. 칩으로 보일지는 카테고리가 정한다
    let amount: PhotoTextAmount?

    static let maxTitleCount = 2

    /// 알아보지 못했거나 쓸 제목이 없으면 nil (R-5)
    init?(guess: PhotoWishGuess, fallbackCategory: Category, currency: String, titleMaxLength: Int) {
        guard guess.recognized else { return nil }
        var titles: [String] = []
        for title in guess.titles {
            let trimmed = String(
                title.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(titleMaxLength)
            ).trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, !titles.contains(trimmed) else { continue }
            titles.append(trimmed)
            if titles.count == Self.maxTitleCount { break }
        }
        guard !titles.isEmpty else { return nil }
        self.titles = titles
        category = guess.category ?? fallbackCategory
        amount = Self.amount(priceText: guess.priceText, currency: currency)
    }

    /// 금액 안전장치 (R-4): 기존 금액 파서가 통화 표시와 함께 읽은 것만. 0·상한 초과·통화 없는 숫자는 파서가 버린다.
    /// 모델이 숫자를 지어내도 통화 표시가 없으면 금액 칸이 채워지지 않는다
    static func amount(priceText: String?, currency: String) -> PhotoTextAmount? {
        guard let priceText, !priceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return PhotoTextAmountReader.read(priceText, currentCurrency: currency).amount
    }
}

/// 사진 한 장 분석 결과 — 로그 `photo_ai_analyze`의 `result` 값 (GH-197 트래킹)
enum PhotoWishAnalysisResult: String {
    case success
    case unrecognized
    case error
    case timeout
    case cancelled
}

struct PhotoWishAnalysisOutcome {
    let result: PhotoWishAnalysisResult
    /// `success`일 때만 있다
    let suggestion: PhotoWishSuggestion?
    let durationMs: Int
}

/// 사진 한 장을 시간 제한 안에서 알아본다 (R-5). 실패는 던지지 않고 결과 종류로 돌려준다 — 화면은 조용히 넘어간다
enum PhotoWishAnalysis {
    static let defaultTimeout: Duration = .seconds(20)

    private struct TimeoutError: Error {}

    static func run(
        recognizer: PhotoWishRecognizing,
        imageData: Data,
        timeout: Duration,
        fallbackCategory: Category,
        currency: String,
        titleMaxLength: Int
    ) async -> PhotoWishAnalysisOutcome {
        let clock = ContinuousClock()
        let start = clock.now
        var result: PhotoWishAnalysisResult
        var suggestion: PhotoWishSuggestion?
        do {
            let guess = try await withTimeout(timeout) {
                try await recognizer.recognize(imageData: imageData)
            }
            if Task.isCancelled {
                result = .cancelled
            } else if let guess, let made = PhotoWishSuggestion(
                guess: guess,
                fallbackCategory: fallbackCategory,
                currency: currency,
                titleMaxLength: titleMaxLength
            ) {
                result = .success
                suggestion = made
            } else {
                result = .unrecognized
            }
        } catch is TimeoutError {
            result = .timeout
        } catch {
            result = Task.isCancelled || error is CancellationError ? .cancelled : .error
        }
        let elapsed = clock.now - start
        let durationMs = Int(elapsed.components.seconds * 1000 + elapsed.components.attoseconds / 1_000_000_000_000_000)
        return PhotoWishAnalysisOutcome(result: result, suggestion: suggestion, durationMs: durationMs)
    }

    /// 먼저 끝나는 쪽을 쓰고 다른 쪽은 취소한다. 시간 초과면 `TimeoutError`, 바깥 Task 가 취소되면 `CancellationError`.
    /// 작업이 취소에 늦게 응해도(모델 호출) 기다리지 않고 바로 돌아온다 — 태스크 그룹은 자식이 끝날 때까지 기다려서 쓰지 않는다
    private static func withTimeout<T: Sendable>(
        _ timeout: Duration,
        operation: @escaping @Sendable () async throws -> T
    ) async throws -> T {
        let gate = ResumeGate<T>()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                gate.set(continuation)
                let work = Task {
                    do {
                        gate.resume(with: .success(try await operation()))
                    } catch {
                        gate.resume(with: .failure(error))
                    }
                }
                let timer = Task {
                    try? await Task.sleep(for: timeout)
                    guard !Task.isCancelled else { return }
                    gate.resume(with: .failure(TimeoutError()))
                    work.cancel()
                }
                gate.onFinish = {
                    work.cancel()
                    timer.cancel()
                }
            }
        } onCancel: {
            gate.resume(with: .failure(CancellationError()))
        }
    }
}

/// continuation 을 한 번만 이어 준다. 작업·시간 제한·취소 중 먼저 온 쪽이 이긴다
private final class ResumeGate<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<T, Error>?
    private var pending: Result<T, Error>?
    private var isFinished = false
    var onFinish: (() -> Void)? {
        get { lock.withLock { _onFinish } }
        set {
            let runNow = lock.withLock { () -> Bool in
                _onFinish = newValue
                return isFinished
            }
            if runNow { newValue?() }
        }
    }
    private var _onFinish: (() -> Void)?

    func set(_ continuation: CheckedContinuation<T, Error>) {
        let early = lock.withLock { () -> Result<T, Error>? in
            if let pending {
                self.pending = nil
                return pending
            }
            self.continuation = continuation
            return nil
        }
        if let early { continuation.resume(with: early) }
    }

    func resume(with result: Result<T, Error>) {
        let (target, finish) = lock.withLock { () -> (CheckedContinuation<T, Error>?, (() -> Void)?) in
            guard !isFinished else { return (nil, nil) }
            isFinished = true
            if let continuation {
                self.continuation = nil
                return (continuation, _onFinish)
            }
            // 취소가 continuation 보다 먼저 왔다
            pending = result
            return (nil, _onFinish)
        }
        target?.resume(with: result)
        finish?()
    }
}
