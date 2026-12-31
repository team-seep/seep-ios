import SwiftUI

/// 이룬 싶 상세 제목 아래 "엔딩 크레딧 보기" 줄 (GH-212 R-1). `gray2` 라운드 12 바탕 + 필름 아이콘 + 기간
struct DetailEndingCreditsRow: View {
    let caption: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: "film")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(Color.seepBlue)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(Strings.Detail.EndingCredits.title)
                        .font(.appleSemiBold(size: 16))
                        .foregroundStyle(Color.gray5)
                    if let caption {
                        Text(verbatim: caption)
                            .font(.appleMedium(size: 12))
                            .foregroundStyle(Color.gray4)
                    }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.gray3)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .frame(minHeight: 62)
            .background(Color.gray2, in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}
