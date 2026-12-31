import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// 사진 줄이기·JPEG 만들기. 원본 저장(`WishPhotoStorage`)과 위젯용 사본(`WidgetPhotoStore`)이 같이 쓴다. 앱·위젯 두 타깃에 들어간다 (GH-216)
enum PhotoDownsampler {
    /// 원본 전체를 디코딩하지 않고 긴 변 `maxPixelSize` 이하로 줄인다. EXIF 방향도 반영한다.
    static func downsample(source: CGImageSource, maxPixelSize: Int) -> CGImage? {
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ] as CFDictionary
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options)
    }

    static func jpegData(contentsOf url: URL, maxPixelSize: Int, compressionQuality: CGFloat) -> Data? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = downsample(source: source, maxPixelSize: maxPixelSize) else { return nil }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        let properties = [kCGImageDestinationLossyCompressionQuality: compressionQuality] as CFDictionary
        CGImageDestinationAddImage(destination, image, properties)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}
