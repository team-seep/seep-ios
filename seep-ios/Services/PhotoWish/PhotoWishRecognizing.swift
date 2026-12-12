import Foundation

/// 기기 안 모델이 사진 한 장을 보고 낸 답 (GH-197 R-3). 제안에만 쓰고 저장하지 않는다
struct PhotoWishGuess: Equatable, Sendable {
    /// 사진 속 주된 물건·장소 이름 후보, 1순위부터
    var titles: [String]
    /// 모델이 고른 카테고리. 고르지 못했으면 nil
    var category: Category?
    /// 사진에 글자로 보인 가격 그대로. 안 보이면 nil (R-3, R-4)
    var priceText: String?
    /// 무엇인지 알아보지 못했으면 false
    var recognized: Bool
}

/// 사진을 보고 제목·카테고리·가격을 알아본다 (GH-197 R-12). ViewModel 은 이 protocol 만 안다
protocol PhotoWishRecognizing: AnyObject, Sendable {
    /// iOS 27+, 기기 모델 사용 가능, 앱 언어 지원이 모두 맞을 때만 true (R-1). 부를 때마다 다시 본다
    var isAvailable: Bool { get }
    /// 모델을 미리 메모리에 올린다. 시트를 열 때 부른다 (R-6)
    func prewarm()
    /// 사진 원본 한 장을 알아본다. 취소되면 CancellationError 를 던진다
    func recognize(imageData: Data) async throws -> PhotoWishGuess?
}

/// 지원 안 되는 OS·기기용. 이 기능은 보이지 않고 지금 OCR 흐름 그대로다 (R-1, R-12)
final class UnavailablePhotoWishRecognizer: PhotoWishRecognizing {
    var isAvailable: Bool { false }

    func prewarm() {}

    func recognize(imageData: Data) async throws -> PhotoWishGuess? { nil }
}

enum PhotoWishRecognizerFactory {
    static func make() -> PhotoWishRecognizing {
        #if DEBUG
        // 시뮬레이터에서 AI 화면을 볼 때: 정해 둔 답을 천천히 돌려준다 (GH-197 증거용)
        if ProcessInfo.processInfo.arguments.contains("-photoAIPreview") {
            return PreviewPhotoWishRecognizer()
        }
        #endif
        // 시뮬레이터는 모델이 "사용 가능"이라고 답해도 추론을 거절한다(Simulator is not supported) — 지원 안 됨으로 본다 (TC-12)
        #if canImport(FoundationModels) && !targetEnvironment(simulator)
        if #available(iOS 27, *) {
            return FoundationModelsPhotoWishRecognizer()
        }
        #endif
        return UnavailablePhotoWishRecognizer()
    }
}

#if DEBUG
/// `-photoAIPreview` 실행 인자용. 부를 때마다 차례로 의자(가격 보임) · 신사 · 못 알아봄을 1.5초 뒤 돌려준다
final class PreviewPhotoWishRecognizer: PhotoWishRecognizing, @unchecked Sendable {
    private let lock = NSLock()
    private var callCount = 0
    private let answers = [
        PhotoWishGuess(titles: ["접이식 캠핑 의자"], category: .wantToGet, priceText: "89,000원", recognized: true),
        PhotoWishGuess(titles: ["교토 후시미 이나리 신사"], category: .wantToGo, priceText: nil, recognized: true),
        PhotoWishGuess(titles: ["무선 헤드폰", "헤드폰"], category: .wantToGet, priceText: nil, recognized: true),
        PhotoWishGuess(titles: [], category: nil, priceText: nil, recognized: false)
    ]

    var isAvailable: Bool { true }

    func prewarm() {}

    func recognize(imageData: Data) async throws -> PhotoWishGuess? {
        let index = lock.withLock { () -> Int in
            defer { callCount += 1 }
            return callCount
        }
        try await Task.sleep(for: .milliseconds(1500))
        return answers[index % answers.count]
    }
}
#endif
