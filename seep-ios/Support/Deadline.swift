import Foundation

/// 끝나지 않을 수 있는 작업을 정한 시간까지만 기다린다.
/// Firestore 쓰기는 연결이 없으면 실패하지 않고 연결될 때까지 끝나지 않는다. 취소해도 돌아오지 않아 태스크 그룹으로는 못 끊는다 (GH-201)
enum Deadline {
    /// 시간이 지나면 nil. 작업은 뒤에서 계속되고, 늦게라도 성공하면 `onLateSuccess`를 부른다
    static func wait<T>(
        seconds: TimeInterval,
        onLateSuccess: @escaping () async -> Void = {},
        _ operation: @escaping () async throws -> T
    ) async throws -> T? {
        try await withCheckedThrowingContinuation { continuation in
            let once = Once(continuation)
            Task {
                do {
                    let value = try await operation()
                    if !once.resume(.success(value)) { await onLateSuccess() }
                } catch {
                    once.resume(.failure(error))
                }
            }
            Task {
                try? await Task.sleep(for: .seconds(seconds))
                once.resume(.success(nil))
            }
        }
    }

    private final class Once<T>: @unchecked Sendable {
        private let lock = NSLock()
        private var continuation: CheckedContinuation<T?, Error>?

        init(_ continuation: CheckedContinuation<T?, Error>) {
            self.continuation = continuation
        }

        /// 이미 끝났으면 false
        @discardableResult
        func resume(_ result: Result<T?, Error>) -> Bool {
            let waiting = lock.withLock {
                defer { continuation = nil }
                return continuation
            }
            waiting?.resume(with: result)
            return waiting != nil
        }
    }
}
