import SwiftUI

/// 도장 원: 위시 이모지 + `tennis-green` 점선 테두리, 위시 id 로 정한 기울기 (GH-170 R-4, R-7, R-9).
/// 이룬 싶 탭 카드·도장첩·장소 지도 도장 핀·카드가 같이 쓴다
struct StampCircle: View {
    let emoji: String
    let diameter: CGFloat
    var lineWidth: CGFloat = 2
    /// 도장첩 칸은 `gray2`, 지도 핀은 흰 원 (R-9)
    var fill: Color = .gray2
    let tiltDegrees: Double

    var body: some View {
        Circle()
            .fill(fill)
            .overlay {
                Circle().strokeBorder(Color.tennisGreen, style: StrokeStyle(lineWidth: lineWidth, dash: [diameter / 12, diameter / 20]))
            }
            .overlay {
                Text(verbatim: emoji)
                    .font(.system(size: diameter * 0.46))
            }
            .frame(width: diameter, height: diameter)
            .rotationEffect(.degrees(tiltDegrees))
            .accessibilityHidden(true)
    }
}

extension VisitedStamp {
    /// "26.11.23" (R-4)
    var finishDateText: String {
        DisplayDate.fixed(finishDate, pattern: "yy.MM.dd")
    }
}
