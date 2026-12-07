import SwiftUI

/// 보내주기 시트 (GH-132 R-4, 디자인 After 1).
/// 이모지 + 제목 → "지우지 말고 / **보내줄까요?**" → 설명(`gray4`) → "왜 보내주나요? (선택)" + 이유 칩(높이 34 알약,
/// 선택 `seep-blue` 흰 ExtraBold 14 / 비선택 `gray2` `gray5` Medium 14) → 한 줄 입력(`gray2` 칸) → 보내주기(CTA) → 그냥 지울게요
struct LetGoSheet: View {
    @Bindable var viewModel: LetGoSheetViewModel
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                if !viewModel.wish.emoji.isEmpty {
                    Text(verbatim: viewModel.wish.emoji)
                        .font(.system(size: 30))
                        .accessibilityHidden(true)
                }
                Text(verbatim: viewModel.wish.title)
                    .font(.appleSemiBold(size: 16))
                    .foregroundStyle(Color.gray5)
                    .lineLimit(1)
            }
            .frame(minHeight: 36)
            .padding(.top, 24)

            HeadlineText(text: Strings.LetGo.Sheet.headline, boldPart: Strings.LetGo.Sheet.headlineBold)
                .padding(.top, 20)
                .accessibilityAddTraits(.isHeader)

            Text(Strings.LetGo.Sheet.description)
                .font(.appleMedium(size: 13))
                .foregroundStyle(Color.gray4)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)

            Text(Strings.LetGo.Sheet.reasonTitle)
                .font(.appleMedium(size: 14))
                .foregroundStyle(Color.gray5)
                .padding(.top, 24)

            WishFormFlowLayout(spacing: 8) {
                ForEach(LetGoReason.allCases, id: \.self) { reason in
                    reasonChip(reason)
                }
            }
            .padding(.top, 12)

            TextField(
                "",
                text: Binding(
                    get: { viewModel.state.noteText },
                    set: { viewModel.send(.inputNote($0)) }
                ),
                prompt: Text(Strings.LetGo.Sheet.notePlaceholder).foregroundStyle(Color.gray3)
            )
            .font(.appleRegular(size: 16))
            .foregroundStyle(Color.gray5)
            .focused($isFocused)
            .submitLabel(.done)
            .onSubmit { isFocused = false }
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .background(Color.gray2, in: RoundedRectangle(cornerRadius: 12))
            .padding(.top, 16)

            SeepCTA(title: Strings.LetGo.Sheet.confirm, isEnabled: !viewModel.state.isFinished, fillsWidth: true) {
                viewModel.send(.tapLetGo)
            }
            .padding(.top, 24)

            Button {
                viewModel.send(.tapDelete)
            } label: {
                Text(Strings.LetGo.Sheet.delete)
                    .font(.appleMedium(size: 14))
                    .foregroundStyle(Color.gray4)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 6)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
        .onChange(of: viewModel.route) { _, route in
            guard route == .dismiss else { return }
            dismiss()
            viewModel.send(.routeHandled)
        }
        .alert(
            errorMessage ?? "",
            isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { viewModel.send(.routeHandled) } }),
            actions: {
                Button(Strings.Home.ErrorAlert.confirm, role: .cancel) {}
            }
        )
    }

    private func reasonChip(_ reason: LetGoReason) -> some View {
        let isSelected = viewModel.state.selectedReason == reason
        return Button {
            viewModel.send(.selectReason(reason))
        } label: {
            Text(verbatim: reason.title)
                .font(isSelected ? .appleExtraBold(size: 14) : .appleMedium(size: 14))
                .foregroundStyle(isSelected ? Color.onAccent : Color.gray5)
                .padding(.horizontal, 14)
                .frame(height: 34)
                .background(isSelected ? Color.seepBlue : Color.gray2, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: isSelected)
    }

    private var errorMessage: String? {
        if case .errorAlert(let message) = viewModel.route { return message }
        return nil
    }
}
