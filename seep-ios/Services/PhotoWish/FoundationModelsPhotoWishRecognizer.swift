#if canImport(FoundationModels)
import Foundation
import FoundationModels
import ImageIO

/// 기기 안 Apple 모델(`SystemLanguageModel.default`)이 사진을 직접 보고 제목·카테고리·가격을 낸다 (GH-197 R-2, R-3).
/// 사진은 기기 밖으로 나가지 않는다 — Private Cloud Compute 모델·외부 API 는 쓰지 않는다.
/// `import FoundationModels`는 이 파일에서만 한다 (R-12). iOS 18 기기는 `PhotoWishRecognizerFactory`가 이 타입을 만들지 않는다
@available(iOS 27, *)
final class FoundationModelsPhotoWishRecognizer: PhotoWishRecognizing, @unchecked Sendable {
    /// 모델에 넣을 사진 긴 변. 큰 사진일수록 토큰·시간이 는다. 실기기 측정(#197 측정 표)으로 조정한다
    static let maxPixelSize = 1024

    private let model = SystemLanguageModel.default
    private let lock = NSLock()
    /// prewarm 한 세션. 첫 요청이 가져다 쓴다
    private var warmSession: LanguageModelSession?

    var isAvailable: Bool {
        guard model.availability == .available else { return false }
        return model.supportsLocale(AppLanguage.shared.locale)
    }

    func prewarm() {
        guard isAvailable else { return }
        let session = makeSession()
        session.prewarm()
        lock.withLock { warmSession = session }
    }

    func recognize(imageData: Data) async throws -> PhotoWishGuess? {
        guard let image = Self.downscaledImage(data: imageData) else { return nil }
        try Task.checkCancellation()
        // 장마다 새 세션 — 앞 사진이 문맥(8,192 토큰)에 쌓이지 않게
        let session = lock.withLock { () -> LanguageModelSession? in
            defer { warmSession = nil }
            return warmSession
        } ?? makeSession()
        let response = try await session.respond(
            generating: PhotoWishModelAnswer.self,
            options: GenerationOptions(sampling: .greedy)
        ) {
            "Look at this photo and fill in one wishlist item."
            Attachment(image)
        }
        let answer = response.content
        return PhotoWishGuess(
            titles: answer.titles,
            category: answer.category.appCategory,
            priceText: answer.priceText,
            recognized: answer.recognized
        )
    }

    private func makeSession() -> LanguageModelSession {
        LanguageModelSession(model: model, instructions: Self.instructions(languageCode: AppLanguage.shared.code))
    }

    /// 프롬프트는 영어, 출력 언어는 앱 언어 (R-12)
    static func instructions(languageCode: String) -> String {
        let language = Locale(identifier: "en").localizedString(forIdentifier: languageCode) ?? "English"
        return """
        You help a user save something they want from a single photo.
        Name the main object or place in the photo.
        Use a brand or model name only when it is visible as text in the photo. If you are not sure, use a short general name such as "wireless headphones".
        Each title must be at most 18 characters.
        Category: wantToGet for a product or object, wantToGo for a place, travel destination, landmark, or shop, wantToDo for a performance, experience, activity, or something to learn.
        priceText: copy a price only when it is visible as text in the photo, exactly as written with its currency symbol. Otherwise leave it null. Never guess or invent a price.
        Set recognized to false if you cannot tell what the photo shows.
        Write the titles in \(language).
        """
    }

    /// 사진 방향(EXIF)을 반영해 긴 변 `maxPixelSize`로 줄인다
    private static func downscaledImage(data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}

/// 모델이 채우는 답 (guided generation, R-3). 속성 순서대로 생성된다
@available(iOS 27, *)
@Generable
struct PhotoWishModelAnswer {
    @Guide(description: "false if you cannot tell what the photo shows")
    var recognized: Bool
    @Guide(description: "Name of the main object or place, best first. At most 18 characters each.", .maximumCount(2))
    var titles: [String]
    var category: PhotoWishModelCategory
    @Guide(description: "A price visible as text in the photo, copied exactly with its currency symbol. Null when no price is visible.")
    var priceText: String?
}

@available(iOS 27, *)
@Generable
enum PhotoWishModelCategory {
    case wantToDo
    case wantToGet
    case wantToGo

    var appCategory: Category {
        switch self {
        case .wantToDo: return .wantToDo
        case .wantToGet: return .wantToGet
        case .wantToGo: return .wantToGo
        }
    }
}
#endif
