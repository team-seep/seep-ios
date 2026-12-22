import SwiftUI

/// 한 달 칸들. 7열, 칸마다 날짜 위·이모지 아래 (GH-207 R-3, R-10)
struct WishMonthGrid: View {
    let month: WishMonth
    let selectedDay: Date
    let calendar: Calendar
    let onSelect: (Date) -> Void

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 2) {
            ForEach(0..<month.leadingBlankCount, id: \.self) { _ in
                Color.clear
                    .accessibilityHidden(true)
            }
            ForEach(month.days) { day in
                WishMonthCell(day: day, isSelected: day.date == selectedDay)
                    // 버튼이면 옆으로 넘기다 손을 뗀 칸이 눌린다. 탭 제스처는 움직이면 취소된다
                    .onTapGesture { onSelect(day.date) }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: day.accessibilityLabel(calendar: calendar)))
                    .accessibilityAddTraits(day.date == selectedDay ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { onSelect(day.date) }
            }
        }
    }
}

private struct WishMonthCell: View {
    let day: WishMonthDay
    let isSelected: Bool

    var body: some View {
        VStack(spacing: 2) {
            Text(verbatim: "\(day.number)")
                .font(day.isToday ? .appleBold(size: 14) : .appleMedium(size: 14))
                .foregroundStyle(numberColor)
                .frame(minWidth: 26, minHeight: 22)
                .background {
                    if day.isToday { Capsule().fill(Color.seepBlue) }
                }
            Text(verbatim: day.emoji ?? "")
                .font(.system(size: 22))
                .opacity(day.isEmojiFinished ? 0.4 : 1)
                .frame(height: 28)
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .bottomTrailing) {
            if day.extraCount > 0 {
                Text(verbatim: "+\(day.extraCount)")
                    .font(.appleBold(size: 10))
                    .foregroundStyle(Color.gray4)
                    .padding(.trailing, 3)
                    .padding(.bottom, 3)
            }
        }
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: 10).fill(Color.ddayBlueBg)
            }
        }
        .contentShape(Rectangle())
    }

    private var numberColor: Color {
        if day.isToday { return .onAccent }
        return day.isPast ? .gray3 : .gray5
    }
}
