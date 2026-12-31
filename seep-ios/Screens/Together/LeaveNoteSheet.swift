import SwiftUI

/// '한마디 남기기' 시트 (GH-223 R-6): 제목 → 설명 → 한 줄 입력(40자) → CTA. 초대 시트와 같은 모양
struct LeaveNoteSheet: View {
    let viewModel: LeaveNoteSheetViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Strings.Together.Note.sheetTitle)
                .font(.appleBold(size: 20))
                .foregroundStyle(Color.gray5)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 28)
            Text(Strings.Together.Note.sheetDescription)
                .font(.appleRegular(size: 14))
                .lineSpacing(22 - 14 * 1.2)
                .foregroundStyle(Color.gray4)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            HStack(spacing: 8) {
                TextField(
                    "",
                    text: Binding(get: { viewModel.state.noteText }, set: { viewModel.send(.inputNote($0)) }),
                    prompt: Text(Strings.Home.FinishNote.placeholder).foregroundStyle(Color.gray3)
                )
                .font(.appleRegular(size: 16))
                .foregroundStyle(Color.gray5)
                .submitLabel(.done)
                .accessibilityLabel(Text(Strings.Together.Note.sheetTitle))
                Text(verbatim: viewModel.state.countText)
                    .font(.appleMedium(size: 12))
                    .foregroundStyle(Color.gray4)
                    .fixedSize()
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .background(Color.gray2, in: RoundedRectangle(cornerRadius: 12))
            .padding(.top, 20)
            if let errorMessage = viewModel.state.errorMessage {
                Text(verbatim: errorMessage)
                    .font(.appleMedium(size: 12))
                    .foregroundStyle(Color.optionRed)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
            }
            SeepCTA(title: Strings.Together.Note.sheetConfirm, isEnabled: viewModel.state.canLeave, fillsWidth: true) {
                viewModel.send(.tapLeave)
            }
            .padding(.top, 20)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
        .onChange(of: viewModel.route) { _, route in
            guard route == .dismiss else { return }
            dismiss()
            viewModel.send(.routeHandled)
        }
    }
}
