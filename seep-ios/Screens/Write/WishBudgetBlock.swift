import SwiftUI

/// 가고·하고 싶은 것의 예산 블록 (GH-181 R-2). 회색 카드 안 항목 줄(이름 + 금액, x) · "＋ 항목 추가",
/// 카드 아래 "합계 · 목표 금액" 줄. 저장할 항목이 있으면 합계는 항목 합이라 고칠 수 없다
struct WishBudgetBlock<CurrencyMenu: View>: View {
    let viewModel: WishFormViewModel
    let focus: FocusState<WishFormField?>.Binding
    let onRemove: () -> Void
    @ViewBuilder let currencyMenu: CurrencyMenu

    private var state: WishFormViewModel.State { viewModel.state }

    var body: some View {
        DocumentSection(
            title: Strings.Write.Budget.title,
            actionTitle: Strings.WishDocument.remove,
            action: onRemove
        ) {
            VStack(alignment: .leading, spacing: 0) {
                itemsCard
                totalRow
                    .padding(.top, 16)
                Text(Strings.Write.TargetAmount.caption)
                    .font(.appleMedium(size: 12))
                    .foregroundStyle(Color.gray4)
                    .padding(.top, 8)
            }
        }
    }

    private var itemsCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(state.budgetItems) { item in
                itemRow(item)
                Rectangle()
                    .fill(Color.gray2_5)
                    .frame(height: 1)
            }
            TextActionButton(title: Strings.Write.Budget.addItem) {
                viewModel.send(.tapAddBudgetItem)
            }
            .disabled(!state.isAddBudgetItemEnabled)
            .opacity(state.isAddBudgetItemEnabled ? 1 : 0.4)
            .frame(minHeight: 44)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .background(Color.gray2, in: RoundedRectangle(cornerRadius: 12))
    }

    private func itemRow(_ item: WishFormBudgetItem) -> some View {
        HStack(spacing: 8) {
            TextField(
                "",
                text: Binding(
                    get: { item.title },
                    set: { viewModel.send(.inputBudgetItemTitle(id: item.id, $0)) }
                ),
                prompt: Text(Strings.Write.Budget.itemPlaceholder).foregroundStyle(Color.gray3)
            )
            .font(.appleRegular(size: 16))
            .foregroundStyle(Color.gray5)
            .tint(Color.seepBlue)
            .submitLabel(.next)
            .focused(focus, equals: .budgetItemTitle(item.id))
            .onSubmit { focus.wrappedValue = .budgetItemAmount(item.id) }
            .accessibilityLabel(Text(Strings.Write.Budget.itemPlaceholder))
            HStack(spacing: 2) {
                TextField(
                    "",
                    text: Binding(
                        get: { item.amountText },
                        set: { viewModel.send(.inputBudgetItemAmount(id: item.id, $0)) }
                    ),
                    prompt: Text(Strings.Write.TargetAmount.placeholder).foregroundStyle(Color.gray3)
                )
                .keyboardType(AmountFormatter.fractionDigits(state.currency) > 0 ? .decimalPad : .numberPad)
                .multilineTextAlignment(.trailing)
                .font(.appleSemiBold(size: 16))
                .foregroundStyle(Color.gray5)
                .tint(Color.seepBlue)
                .focused(focus, equals: .budgetItemAmount(item.id))
                .fixedSize()
                .accessibilityLabel(Text(Strings.Write.Budget.itemAmount))
                Text(verbatim: AmountFormatter.unit(currency: state.currency))
                    .font(.appleRegular(size: 16))
                    .foregroundStyle(item.amountText.isEmpty ? Color.gray3 : Color.gray5)
            }
            Button {
                focus.wrappedValue = nil
                viewModel.send(.deleteBudgetItem(id: item.id))
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.gray4)
                    .frame(width: 32, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.trailing, -8)
            .accessibilityLabel(Text(Strings.Write.Budget.itemDelete))
        }
        .frame(minHeight: 52)
    }

    /// 합계 줄. 항목이 있으면 읽기 전용 금액, 없으면 직접 적는 칸 (R-2, R-9)
    private var totalRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(Strings.Write.Budget.total)
                .font(.appleMedium(size: 14))
                .foregroundStyle(Color.gray4)
            Spacer(minLength: 8)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                if state.isBudgetTotalAuto {
                    Text(verbatim: state.targetAmountText)
                        .font(.appleExtraBold(size: 22))
                        .foregroundStyle(Color.gray5)
                        .accessibilityLabel(Text(Strings.Write.Budget.total))
                        .accessibilityValue(Text(verbatim: state.targetAmountText))
                } else {
                    TextField(
                        "",
                        text: Binding(
                            get: { state.targetAmountText },
                            set: { viewModel.send(.inputTargetAmount($0)) }
                        ),
                        prompt: Text(Strings.Write.TargetAmount.placeholder).foregroundStyle(Color.gray3)
                    )
                    .keyboardType(AmountFormatter.fractionDigits(state.currency) > 0 ? .decimalPad : .numberPad)
                    .multilineTextAlignment(.trailing)
                    .font(.appleExtraBold(size: 22))
                    .foregroundStyle(Color.gray5)
                    .tint(Color.seepBlue)
                    .focused(focus, equals: .targetAmount)
                    .fixedSize()
                    .accessibilityLabel(Text(Strings.Write.Budget.total))
                }
                currencyMenu
            }
        }
        .frame(minHeight: 44)
    }
}
