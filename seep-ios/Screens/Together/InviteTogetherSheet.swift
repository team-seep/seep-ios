import SwiftUI

/// '같이 이루기' 초대 시트 (GH-201, 디자인 After 1): 제목 → 설명 → 공유 범위 상자(`gray2`) → 이름 칸 → CTA → 안내
struct InviteTogetherSheet: View {
    let viewModel: InviteTogetherSheetViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Strings.Together.Sheet.title)
                .font(.appleBold(size: 20))
                .foregroundStyle(Color.gray5)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 28)
            Text(Strings.Together.Sheet.description)
                .font(.appleRegular(size: 14))
                .lineSpacing(22 - 14 * 1.2)
                .foregroundStyle(Color.gray4)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)

            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 10, verticalSpacing: 8) {
                scopeRow(label: Strings.Together.Sheet.sharedLabel, items: Strings.Together.Sheet.sharedItems)
                scopeRow(label: Strings.Together.Sheet.privateLabel, items: Strings.Together.Sheet.privateItems)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Color.gray2, in: RoundedRectangle(cornerRadius: 12))
            .padding(.top, 16)

            TogetherNameField(
                label: Strings.Together.Sheet.nameLabel,
                text: Binding(get: { viewModel.state.name }, set: { viewModel.send(.inputName($0)) }),
                errorMessage: viewModel.state.errorMessage,
                background: .gray2
            )
            .padding(.top, 20)

            SeepCTA(title: Strings.Together.Sheet.confirm, isEnabled: viewModel.state.canSend, fillsWidth: true) {
                viewModel.send(.tapSend)
            }
            .padding(.top, 20)
            Text(Strings.Together.Sheet.footnote)
                .font(.appleRegular(size: 12))
                .foregroundStyle(Color.gray4)
                .frame(maxWidth: .infinity)
                .padding(.top, 12)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
        // 서버에 만드는 동안 끌어내려 닫으면 링크를 못 보낸다
        .interactiveDismissDisabled(viewModel.state.isWorking)
        .onChange(of: viewModel.route) { _, route in
            guard route == .dismiss else { return }
            dismiss()
            viewModel.send(.routeHandled)
        }
    }

    private func scopeRow(label: String, items: String) -> some View {
        GridRow {
            Text(verbatim: label)
                .font(.appleRegular(size: 14))
                .foregroundStyle(Color.gray4)
            Text(verbatim: items)
                .font(.appleSemiBold(size: 14))
                .foregroundStyle(Color.gray5)
                .fixedSize(horizontal: false, vertical: true)
                // 폭을 정하지 않으면 Grid 가 열을 글보다 좁게 잡아 자리가 남아도 줄이 바뀐다
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
