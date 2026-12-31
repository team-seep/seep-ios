import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

@testable import seep_ios

final class MockWidgetPhotoSync: WidgetPhotoSyncing {
    private(set) var removeAllCallCount = 0

    func removeAll() {
        removeAllCallCount += 1
    }
}

struct StubInstalledPhotoWidgets: InstalledPhotoWidgetProviding {
    var widgets: [InstalledPhotoWidget]?

    func installedPhotoWidgets() async -> [InstalledPhotoWidget]? { widgets }
}

/// 읽기에 실패하는 저장소 (백그라운드에서 DB 가 멈춘 상황)
struct FailingWidgetWishRepository: WidgetWishRepository {
    func fetchUnfinishedWishes() -> [Wish] { [] }
    func fetchUnfinishedCount(category: seep_ios.Category) -> Int { 0 }
    func fetchWish(id: String) -> Wish? { nil }
    func fetchPhotoTargets() -> WidgetPhotoTargets? { nil }
}

enum PhotoWidgetTestImage {
    static func jpeg(width: Int = 1080, height: Int = 720) -> Data {
        let data = NSMutableData()
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ), let image = context.makeImage(),
        let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return Data() }
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)
        return data as Data
    }
}
