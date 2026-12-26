import SwiftUI

/// "상대에게 보일 내 이름" 칸 (GH-201). 제목 Medium 14 `gray4` → 높이 52 칸(라운드 12) → 오류 Medium 12 `optionRed`
struct TogetherNameField: View {
    let label: String
    let text: Binding<String>
    let errorMessage: String?
    /// 초대 시트는 흰 바탕 위 `gray2`, 수락 화면은 `gray2` 바탕 위 흰 칸
    let background: Color
    var onFocusChange: (Bool) -> Void = { _ in }
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: label)
                .font(.appleMedium(size: 14))
                .foregroundStyle(Color.gray4)
            TextField(
                "",
                text: text,
                prompt: Text(Strings.Together.Sheet.namePlaceholder).foregroundStyle(Color.gray3)
            )
            .font(.appleRegular(size: 16))
            .foregroundStyle(Color.gray5)
            .focused($isFocused)
            .onChange(of: isFocused) { _, isFocused in onFocusChange(isFocused) }
            .submitLabel(.done)
            .onSubmit { isFocused = false }
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .background(background, in: RoundedRectangle(cornerRadius: 12))
            .accessibilityLabel(Text(verbatim: label))
            if let errorMessage {
                Text(verbatim: errorMessage)
                    .font(.appleMedium(size: 12))
                    .foregroundStyle(Color.optionRed)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
