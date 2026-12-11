import SwiftUI

/// '다녀온 곳' 지도 핀 (GH-170 R-9): 위시 이모지 + 흰 원 + `tennis-green` 점선 테두리 + `tennis-green` 꼬리,
/// 도장첩과 같은 기울기. 고르면 커지고(52, 테두리 3pt) 다른 핀 위로 온다. `EmojiPin`과 크기·꼬리가 같아 `anchor: .bottom`으로 맞춘다
struct StampPin: View {
    let emoji: String
    let isSelected: Bool
    let tiltDegrees: Double

    private var diameter: CGFloat { isSelected ? EmojiPin.Layout.selectedDiameter : EmojiPin.Layout.normalDiameter }

    var body: some View {
        ZStack(alignment: .top) {
            PinTail()
                .fill(Color.tennisGreen)
                .frame(width: 12, height: EmojiPin.Layout.tailLength + 4)
                .offset(y: diameter - 4)
            StampCircle(emoji: emoji, diameter: diameter, lineWidth: isSelected ? 3 : 2, fill: .gray1, tiltDegrees: tiltDegrees)
        }
        .frame(width: diameter, height: diameter + EmojiPin.Layout.tailLength, alignment: .top)
        .animation(.easeOut(duration: 0.15), value: isSelected)
    }
}

/// '다녀온 곳'에서 핀을 고르면 아래에 뜨는 카드 (GH-170 R-9): 점선 원 이모지 · 제목 · "yy.MM.dd 이룸" 뱃지 · 장소 이름 · ›.
/// `PlaceMapWishCard`와 같은 자리·크기
struct PlaceMapVisitedCard: View {
    let wish: Wish
    let onTap: () -> Void

    private var dateText: String {
        Strings.PlaceMap.visitedDateFormat(DisplayDate.fixed(VisitedStampBook.finishDate(of: wish), pattern: "yy.MM.dd"))
    }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                StampCircle(
                    emoji: wish.emoji,
                    diameter: 48,
                    fill: .gray1,
                    tiltDegrees: VisitedStamp.tiltDegrees(wishId: wish.id)
                )
                VStack(alignment: .leading, spacing: 8) {
                    Text(verbatim: wish.title)
                        .font(.appleBold(size: 16))
                        .foregroundStyle(Color.gray5)
                        .lineLimit(1)
                    HStack(spacing: 8) {
                        Text(verbatim: dateText)
                            .font(.appleBold(size: 11))
                            .foregroundStyle(Color.ddayGreenText)
                            .padding(EdgeInsets(top: 3, leading: 6, bottom: 1, trailing: 6))
                            .background(Color.ddayGreenBg, in: RoundedRectangle(cornerRadius: 4))
                            .fixedSize()
                        if let placeName = wish.place?.name {
                            Text(verbatim: placeName)
                                .font(.appleRegular(size: 14))
                                .foregroundStyle(Color.gray4)
                                .lineLimit(1)
                        }
                    }
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.gray4)
                    .frame(width: 16, height: 16)
            }
            .padding(.horizontal, 16)
            .frame(height: PlaceMapWishCard.height)
            .background(Color.gray1, in: RoundedRectangle(cornerRadius: 16))
            .shadow(color: Color.gray5.opacity(0.12), radius: 12, y: 4)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [wish.title, dateText, wish.place?.name].compactMap { $0 }.joined(separator: ", ")))
        .accessibilityAddTraits(.isButton)
    }
}
