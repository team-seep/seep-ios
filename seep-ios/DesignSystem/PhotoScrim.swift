import SwiftUI
import WidgetKit

/// 사진 위 흰 글자가 읽히게 아래쪽을 어둡게 까는 그라데이션 (디자인 시스템 photoScrim, GH-216 R-2). 검정 0% → 62%.
/// 틴트·투명 홈 화면은 색을 버리고 불투명도만 남겨 검정이 흰색이 된다. 이미지로 그려 원래 색을 지킨다 (R-6)
struct PhotoScrim: View {
    enum Style {
        /// 아래로 갈수록 어둡게
        case bottom
        /// 고르게 62%. 틴트·투명 홈 화면의 뱃지 바탕
        case solid
    }

    static let maxOpacity: CGFloat = 0.62
    /// 어두워지기 시작하는 높이와 가장 어두워지는 높이 (위 0, 아래 1)
    static let start: CGFloat = 0.3
    static let end: CGFloat = 0.72

    private static let bottomImage = makeImage(startOpacity: 0)
    private static let solidImage = makeImage(startOpacity: maxOpacity)

    var style: Style = .bottom

    var body: some View {
        if let image = style == .bottom ? Self.bottomImage : Self.solidImage {
            Image(decorative: image, scale: 1)
                .resizable()
                .widgetAccentedRenderingMode(.fullColor)
        }
    }

    private static func makeImage(startOpacity: CGFloat) -> CGImage? {
        let height = 128
        guard let context = CGContext(
            data: nil,
            width: 1,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let gradient = CGGradient(
            colorSpace: CGColorSpaceCreateDeviceRGB(),
            colorComponents: [0, 0, 0, startOpacity, 0, 0, 0, maxOpacity],
            locations: [start, end],
            count: 2
        ) else { return nil }
        // CGContext 는 아래가 0 이라 위에서 아래로 그린다
        context.drawLinearGradient(
            gradient,
            start: CGPoint(x: 0, y: height),
            end: .zero,
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
        return context.makeImage()
    }
}
