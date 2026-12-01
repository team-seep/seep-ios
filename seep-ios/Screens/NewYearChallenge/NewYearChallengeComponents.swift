import SwiftUI

/// 10칸 진행 막대 (GH-166 R-3, R-6). 채운 칸은 받은 색, 빈 칸은 gray2-5
struct NewYearChallengeProgressBar: View {
    let filled: Int
    let total: Int
    let color: Color
    var height: CGFloat = 4
    var spacing: CGFloat = 3

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(0..<max(total, 0), id: \.self) { index in
                Capsule()
                    .fill(index < filled ? color : Color.gray2_5)
                    .frame(height: height)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityValue(Text(verbatim: "\(min(filled, total))/\(total)"))
    }
}

/// 그리드 보기의 예시 타일 (검수 피드백, TC-28). 홈 그리드 셀 틀을 쓰고, 체크 자리에 "담기"·"담았어요"를 둔다
struct NewYearChallengeTemplateTile: View {
    let row: NewYearChallengeViewModel.TemplateRow
    let onAdd: () -> Void

    var body: some View {
        HomeGridTileContent(emoji: row.template.emoji) {
            Text(verbatim: row.template.title)
                .font(.appleSemiBold(size: 16))
                .foregroundStyle(row.isAdded ? Color.gray4 : Color.gray5)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
        } bottom: {
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                status
            }
        }
        .homeGridTileFrame()
    }

    @ViewBuilder
    private var status: some View {
        if row.isAdded {
            HStack(spacing: 4) {
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color.tennisGreen)
                Text(Strings.Challenge.Newyear.added)
                    .font(.appleMedium(size: 14))
                    .foregroundStyle(Color.gray4)
                    .lineLimit(1)
            }
            .accessibilityElement(children: .combine)
        } else {
            Button(action: onAdd) {
                Text(Strings.Challenge.Newyear.add)
                    .font(.appleBold(size: 15))
                    .foregroundStyle(Color.seepBlue)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // 터치 영역 44 를 지키면서 글자는 카드 안쪽 여백(14)에 맞춘다
            .padding(.vertical, -12)
            .padding(.trailing, -8)
        }
    }
}

/// 목록 보기의 "내가 담은 위시" 한 줄 (GH-178). 예시 줄과 같은 카드에, "담기" 자리에 체크 + 카테고리를 둔다. 누르면 상세
struct NewYearChallengeMyWishRow: View {
    let wish: NewYearChallengeViewModel.MyWishRow
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                Text(verbatim: wish.emoji)
                    .font(.system(size: 24))
                    .frame(width: 32)
                NewYearChallengeMyWishTitle(wish: wish)
                Spacer(minLength: 8)
                NewYearChallengeMyWishStatus(category: wish.category)
            }
            .padding(.leading, 16)
            .padding(.trailing, 16)
            .frame(minHeight: 64)
            .background(Color.gray1, in: RoundedRectangle(cornerRadius: 12))
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}

/// 그리드 보기의 "내가 담은 위시" 타일 (GH-178). 홈 그리드 셀 틀에 체크 + 카테고리. 누르면 상세
struct NewYearChallengeMyWishTile: View {
    let wish: NewYearChallengeViewModel.MyWishRow
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HomeGridTileContent(emoji: wish.emoji) {
                NewYearChallengeMyWishTitle(wish: wish)
            } bottom: {
                // 예시 타일의 "담기"·"담았어요"와 같은 오른쪽 아래
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    NewYearChallengeMyWishStatus(category: wish.category)
                }
            }
            .homeGridTileFrame()
        }
        .buttonStyle(.plain)
    }
}

/// 편집 모드의 "내가 담은 위시" 한 줄 (GH-178 R-14). 홈 선택 모드 줄처럼 오른쪽 선택 표시 + 고르면 seep-blue 테두리
struct NewYearChallengeMyWishSelectRow: View {
    let wish: NewYearChallengeViewModel.MyWishRow
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 12) {
            Text(verbatim: wish.emoji)
                .font(.system(size: 24))
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 4) {
                NewYearChallengeMyWishTitle(wish: wish)
                Text(verbatim: wish.category.title)
                    .font(.appleMedium(size: 13))
                    .foregroundStyle(Color.gray4)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            SelectionCheckCircle(isSelected: isSelected)
                .padding(.trailing, 16)
        }
        .padding(.leading, 16)
        .padding(.vertical, 10)
        .frame(minHeight: 64)
        .selectionCard(isSelected: isSelected)
    }
}

/// 내 위시 제목. 이룬 위시는 홈처럼 gray4 취소선
private struct NewYearChallengeMyWishTitle: View {
    let wish: NewYearChallengeViewModel.MyWishRow

    var body: some View {
        Text(verbatim: wish.title)
            .font(.appleSemiBold(size: 16))
            .foregroundStyle(wish.isFinished ? Color.gray4 : Color.gray5)
            .strikethrough(wish.isFinished, color: .gray4)
            .lineLimit(2)
            .multilineTextAlignment(.leading)
    }
}

/// 담긴 상태: 체크 + 카테고리 이름. 예시의 "담기" 버튼과 한눈에 구분된다 (GH-178)
private struct NewYearChallengeMyWishStatus: View {
    let category: Category

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "checkmark")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color.tennisGreen)
                .accessibilityHidden(true)
            Text(verbatim: category.title)
                .font(.appleMedium(size: 13))
                .foregroundStyle(Color.gray4)
                .lineLimit(1)
        }
    }
}

/// 챌린지·완료 화면 헤드라인: 첫 줄 Light, 둘째 줄 Bold, 개수만 색 (R-6, R-11)
enum NewYearChallengeHeadline {
    static func text(full: String, bold: String, highlight: String, highlightColor: Color, size: CGFloat = 22) -> Text {
        var attributed = AttributedString(full)
        attributed.font = .appleLight(size: size)
        guard let boldRange = attributed.range(of: bold, options: .backwards) else { return Text(attributed) }
        attributed[boldRange].font = .appleBold(size: size)
        // 개수는 굵게 칠할 줄 안에서만 찾는다(첫 줄의 해 숫자와 겹치지 않게)
        let boldText = AttributedString(attributed[boldRange])
        if let local = boldText.range(of: highlight) {
            let offset = boldText.characters.distance(from: boldText.startIndex, to: local.lowerBound)
            let length = boldText.characters.distance(from: local.lowerBound, to: local.upperBound)
            let start = attributed.characters.index(boldRange.lowerBound, offsetBy: offset)
            let end = attributed.characters.index(start, offsetBy: length)
            attributed[start..<end].foregroundColor = highlightColor
        }
        return Text(attributed)
    }
}

/// 공유 카드: "2027" + 먼저 담은 싶 목표 개수 + "싶 seep" (R-12). 화면 미리보기와 공유 이미지가 같이 쓴다
struct NewYearChallengeShareCard: View {
    let year: Int
    let goal: Int
    let items: [NewYearChallengeCompleteViewModel.ShareItem]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: String(year))
                    .font(.appleExtraBold(size: 40))
                    .foregroundStyle(Color.gray5)
                Spacer(minLength: 8)
                Text(verbatim: Strings.Challenge.Newyear.ShareCard.goalFormat(goal))
                    .font(.appleMedium(size: 12))
                    .foregroundStyle(Color.gray4)
            }
            .padding(.bottom, 16)

            VStack(alignment: .leading, spacing: 10) {
                ForEach(items) { item in
                    HStack(spacing: 12) {
                        Text(verbatim: item.emoji)
                            .font(.system(size: 16))
                            .frame(width: 22)
                        Text(verbatim: item.title)
                            .font(.appleMedium(size: 15))
                            .foregroundStyle(Color.gray5)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
            }

            Rectangle()
                .fill(Color.gray2_5)
                .frame(height: 1)
                .padding(.top, 18)
                .padding(.bottom, 14)

            Text(verbatim: "싶 seep")
                .font(.appleBold(size: 13))
                .foregroundStyle(Color.gray4)
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.gray1, in: RoundedRectangle(cornerRadius: 16))
    }
}

/// 공유 카드를 4:5 이미지(@3x)로 그린다. 회고 공유 이미지와 같은 캔버스 규칙 (GH-34 R-5, GH-166 R-12)
enum NewYearChallengeShareImageRenderer {
    @MainActor
    static func render(year: Int, goal: Int, items: [NewYearChallengeCompleteViewModel.ShareItem], cardWidth: CGFloat) -> Image? {
        // 공유 이미지는 화면 모드와 상관없이 라이트로 만든다 (GH-85 R-6)
        let card = NewYearChallengeShareCard(year: year, goal: goal, items: items)
            .frame(width: cardWidth)
            .fixedSize(horizontal: false, vertical: true)
            .environment(\.colorScheme, .light)

        let measuring = ImageRenderer(content: card)
        measuring.scale = 1
        guard let measured = measuring.cgImage, measured.width > 0, measured.height > 0 else { return nil }
        let canvas = YearReviewImageRenderer.canvasSize(cardSize: CGSize(width: measured.width, height: measured.height))

        let renderer = ImageRenderer(content: ZStack {
            Color.gray2
            card
        }
        .frame(width: canvas.width, height: canvas.height)
        .environment(\.colorScheme, .light))
        renderer.scale = YearReviewImageRenderer.scale
        renderer.isOpaque = true
        guard let cgImage = renderer.cgImage else { return nil }
        return Image(decorative: cgImage, scale: YearReviewImageRenderer.scale)
    }
}
