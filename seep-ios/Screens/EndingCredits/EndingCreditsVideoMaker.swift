import AVFoundation
import SwiftUI

/// 엔딩 크레딧 영상 만들기 (GH-212 R-11, R-12)
protocol EndingCreditsVideoMaking {
    /// 1080×1920 · 30fps · H.264 MP4 를 임시 폴더에 만들고 주소를 돌려준다.
    /// 작업이 취소되거나 실패하면 만들던 파일을 지우고 오류를 던진다. 진행률은 0~1
    @MainActor
    func makeVideo(
        credits: EndingCredits,
        photo: CGImage?,
        onProgress: @escaping @MainActor (Double) -> Void
    ) async throws -> URL

    func removeVideo(at url: URL)

    /// 앱이 강제 종료돼 지우지 못한 지난 영상을 지운다. 이름과 사진이 들어 있어 시스템이 비울 때까지 두지 않는다
    func removeLeftovers()
}

enum EndingCreditsVideoError: Error {
    case renderFailed
    case writeFailed
}

/// 덩어리마다 뷰를 이미지로 한 번만 그려 두고, 프레임마다 위치만 옮겨 쓴다
struct EndingCreditsVideoMaker: EndingCreditsVideoMaking {
    enum Config {
        static let pixelSize = CGSize(width: 1080, height: 1920)
        static let scale: CGFloat = 3
        static let framesPerSecond: Int32 = 30
        static let bitRate = 6_000_000
        static let fileName = "seep.mp4"
        static let folderPrefix = "EndingCredits-"
    }

    private let directory: URL

    init(directory: URL = FileManager.default.temporaryDirectory) {
        self.directory = directory
    }

    @MainActor
    func makeVideo(
        credits: EndingCredits,
        photo: CGImage?,
        onProgress: @escaping @MainActor (Double) -> Void
    ) async throws -> URL {
        let film = try await renderFilm(credits: credits, photo: photo)
        // 공유 시트에 파일 이름이 보여 이름은 짧게 두고 폴더로 나눈다
        let folder = directory.appendingPathComponent(Config.folderPrefix + UUID().uuidString, isDirectory: true)
        let url = folder.appendingPathComponent(Config.fileName)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try await Self.write(film: film, to: url, onProgress: onProgress)
            return url
        } catch {
            removeVideo(at: url)
            throw error
        }
    }

    func removeVideo(at url: URL) {
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }

    func removeLeftovers() {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        for name in names where name.hasPrefix(Config.folderPrefix) {
            try? FileManager.default.removeItem(at: directory.appendingPathComponent(name))
        }
    }

    // MARK: 그리기

    /// 세로로 이어 붙일 이미지들과 위아래 그림자
    private struct Film: @unchecked Sendable {
        let strips: [CGImage]
        let topFade: CGImage
        let bottomFade: CGImage
        let timeline: EndingCreditsTimeline
    }

    /// 한 장으로 그리면 텍스처 한도를 넘을 수 있어 덩어리마다 나눠 그린다
    @MainActor
    private func renderFilm(credits: EndingCredits, photo: CGImage?) async throws -> Film {
        let size = CGSize(width: Config.pixelSize.width / Config.scale, height: Config.pixelSize.height / Config.scale)
        let layout = EndingCreditsLayout(viewportHeight: size.height)
        var strips: [CGImage] = []
        for section in credits.sections {
            try Task.checkCancellation()
            strips.append(try render(
                EndingCreditsSectionView(section: section, photo: photo, layout: layout)
                    .background(Color.gray1),
                width: size.width,
                isOpaque: true
            ))
            // 긴 크레딧을 그리는 동안에도 진행률·취소 버튼이 반응하게 한다
            await Task.yield()
        }
        let pixelHeight = strips.reduce(0) { $0 + $1.height }
        return Film(
            strips: strips,
            topFade: try render(EndingCreditsFade(height: size.height, edge: .top), width: size.width, isOpaque: false),
            bottomFade: try render(EndingCreditsFade(height: size.height, edge: .bottom), width: size.width, isOpaque: false),
            timeline: EndingCreditsTimeline(distance: Double((CGFloat(pixelHeight) - Config.pixelSize.height) / Config.scale))
        )
    }

    @MainActor
    private func render(_ view: some View, width: CGFloat, isOpaque: Bool) throws -> CGImage {
        let renderer = ImageRenderer(content: view
            .frame(width: width)
            .fixedSize(horizontal: false, vertical: true)
            // 화면 모드와 상관없이 다크 색 (R-9)
            .environment(\.colorScheme, .dark))
        renderer.scale = Config.scale
        renderer.isOpaque = isOpaque
        guard let image = renderer.cgImage else { throw EndingCreditsVideoError.renderFailed }
        return image
    }

    // MARK: 쓰기

    /// 메인 스레드 밖에서 돈다 (액터에 묶이지 않은 async 함수)
    private static func write(film: Film, to url: URL, onProgress: @escaping @MainActor (Double) -> Void) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        writer.shouldOptimizeForNetworkUse = true
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: outputSettings)
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Int(Config.pixelSize.width),
            kCVPixelBufferHeightKey as String: Int(Config.pixelSize.height),
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
        ])
        guard writer.canAdd(input) else { throw EndingCreditsVideoError.writeFailed }
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? EndingCreditsVideoError.writeFailed }
        writer.startSession(atSourceTime: .zero)
        do {
            let frameCount = Int((film.timeline.duration * Double(Config.framesPerSecond)).rounded())
            for frame in 0..<frameCount {
                while !input.isReadyForMoreMediaData {
                    try Task.checkCancellation()
                    guard writer.status == .writing else { throw writer.error ?? EndingCreditsVideoError.writeFailed }
                    try await Task.sleep(for: .milliseconds(5))
                }
                try Task.checkCancellation()
                try autoreleasepool {
                    let buffer = try makeFrame(film: film, at: Double(frame) / Double(Config.framesPerSecond), pool: adaptor.pixelBufferPool)
                    guard adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: Config.framesPerSecond)) else {
                        throw writer.error ?? EndingCreditsVideoError.writeFailed
                    }
                }
                if frame.isMultiple(of: 10) {
                    await onProgress(Double(frame) / Double(frameCount))
                }
            }
            input.markAsFinished()
            writer.endSession(atSourceTime: CMTime(value: CMTimeValue(frameCount), timescale: Config.framesPerSecond))
            await writer.finishWriting()
            try Task.checkCancellation()
            guard writer.status == .completed else { throw writer.error ?? EndingCreditsVideoError.writeFailed }
        } catch {
            if writer.status == .writing { writer.cancelWriting() }
            throw error
        }
    }

    private static var outputSettings: [String: Any] {
        [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(Config.pixelSize.width),
            AVVideoHeightKey: Int(Config.pixelSize.height),
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2
            ],
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: Config.bitRate]
        ]
    }

    private static func makeFrame(film: Film, at time: TimeInterval, pool: CVPixelBufferPool?) throws -> CVPixelBuffer {
        var created: CVPixelBuffer?
        guard let pool, CVPixelBufferPoolCreatePixelBuffer(nil, pool, &created) == kCVReturnSuccess, let buffer = created else {
            throw EndingCreditsVideoError.writeFailed
        }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let context = CGContext(
            data: CVPixelBufferGetBaseAddress(buffer),
            width: Int(Config.pixelSize.width),
            height: Int(Config.pixelSize.height),
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else { throw EndingCreditsVideoError.writeFailed }

        // 픽셀에 맞춰 옮겨 글자가 번지지 않게 한다. CoreGraphics 는 아래가 0 이다
        var top = -(film.timeline.offset(at: time) * Double(Config.scale)).rounded()
        for strip in film.strips {
            let height = Double(strip.height)
            if top < Config.pixelSize.height, top + height > 0 {
                context.draw(strip, in: CGRect(x: 0, y: Config.pixelSize.height - top - height, width: Double(strip.width), height: height))
            }
            top += height
        }
        let fadeHeight = CGFloat(film.topFade.height)
        context.draw(film.topFade, in: CGRect(x: 0, y: Config.pixelSize.height - fadeHeight, width: Config.pixelSize.width, height: fadeHeight))
        context.draw(film.bottomFade, in: CGRect(x: 0, y: 0, width: Config.pixelSize.width, height: fadeHeight))
        return buffer
    }
}
