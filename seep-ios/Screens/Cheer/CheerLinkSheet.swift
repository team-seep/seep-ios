import SwiftUI

/// '응원 받기' 시트 (GH-196, 디자인 After 2): 제목 → 설명 → 공개 범위 상자(`gray2`) → 끄는 법 → CTA → 다음에 할게요
struct CheerLinkSheet: View {
    let viewModel: CheerLinkSheetViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Strings.Cheer.Sheet.titleFirst)
                    .font(.appleRegular(size: 24))
                Text(Strings.Cheer.Sheet.titleSecond)
                    .font(.appleBold(size: 24))
            }
            .foregroundStyle(Color.gray5)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .padding(.top, 28)

            if viewModel.state.isSignedIn {
                explanation
            } else {
                body14(Strings.Cheer.Sheet.signIn)
                    .padding(.top, 14)
            }
            laterButton
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
        // 서버에 만드는 동안 끌어내려 닫으면 링크를 못 보낸다
        .interactiveDismissDisabled(viewModel.state.isWorking)
        .onChange(of: viewModel.route) { _, route in
            guard route == .dismiss else { return }
            dismiss()
            viewModel.send(.routeHandled)
        }
    }

    @ViewBuilder
    private var explanation: some View {
        body14(Strings.Cheer.Sheet.description)
            .padding(.top, 14)
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 20, verticalSpacing: 8) {
            scopeRow(label: Strings.Cheer.Sheet.sharedLabel, items: Strings.Cheer.Sheet.sharedItems, font: .appleSemiBold(size: 14), color: .gray5)
            scopeRow(label: Strings.Cheer.Sheet.privateLabel, items: Strings.Cheer.Sheet.privateItems, font: .appleRegular(size: 14), color: .gray4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.gray2, in: RoundedRectangle(cornerRadius: 12))
        .padding(.top, 20)
        Text(Strings.Cheer.Sheet.footnote)
            .font(.appleRegular(size: 12))
            .foregroundStyle(Color.gray4)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 12)
        if let errorMessage = viewModel.state.errorMessage {
            Text(verbatim: errorMessage)
                .font(.appleMedium(size: 12))
                .foregroundStyle(Color.optionRed)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
        }
        SeepCTA(title: Strings.Cheer.Sheet.confirm, isEnabled: !viewModel.state.isWorking, fillsWidth: true) {
            viewModel.send(.tapSend)
        }
        .padding(.top, 24)
    }

    private var laterButton: some View {
        Button {
            viewModel.send(.tapLater)
        } label: {
            Text(Strings.Cheer.Sheet.later)
                .font(.appleMedium(size: 14))
                .foregroundStyle(Color.gray4)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(viewModel.state.isWorking)
        .padding(.top, 6)
    }

    private func body14(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.appleRegular(size: 14))
            .lineSpacing(22 - 14 * 1.2)
            .foregroundStyle(Color.gray4)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func scopeRow(label: String, items: String, font: Font, color: Color) -> some View {
        GridRow {
            Text(verbatim: label)
                .font(.appleRegular(size: 14))
                .foregroundStyle(Color.gray4)
            Text(verbatim: items)
                .font(font)
                .foregroundStyle(color)
                .fixedSize(horizontal: false, vertical: true)
                // 폭을 정하지 않으면 Grid 가 열을 글보다 좁게 잡아 자리가 남아도 줄이 바뀐다
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
