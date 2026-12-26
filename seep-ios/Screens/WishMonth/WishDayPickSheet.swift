import SwiftUI

/// "n월 n일, 뭐 할까요?" 시트 (GH-207 R-7, R-8): 제목 → 설명 → 날짜 없는 싶 목록 → 새로 적기 → 정하기
struct WishDayPickSheet: View {
    let viewModel: WishDayPickViewModel

    @Environment(\.dismiss) private var dismiss
    @State private var errorMessage: String?

    private var state: WishDayPickViewModel.State { viewModel.state }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: viewModel.title)
                    .font(.appleBold(size: 20))
                    .foregroundStyle(Color.gray5)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(Strings.WishCalendar.Pick.description)
                    .font(.appleRegular(size: 14))
                    .foregroundStyle(Color.gray4)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
                LazyVStack(spacing: HomeLayout.listSpacing) {
                    ForEach(state.rows) { row in
                        WishDayPickRow(row: row, isSelected: state.selectedId == row.id)
                            .onTapGesture { viewModel.send(.selectWish(id: row.id)) }
                    }
                }
                .padding(.top, 18)
                Button {
                    viewModel.send(.tapWrite)
                } label: {
                    Text(Strings.WishCalendar.Pick.write)
                        .font(.appleBold(size: 15))
                        .foregroundStyle(Color.seepBlue)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.top, 8)
            }
            .padding(.horizontal, HomeLayout.horizontalInset)
            .padding(.top, 28)
            .padding(.bottom, 12)
        }
        .scrollIndicators(.hidden)
        .background(Color.gray2.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SeepCTA(title: viewModel.confirmTitle, isEnabled: state.canConfirm, fillsWidth: true) {
                viewModel.send(.tapConfirm)
            }
            .padding(.horizontal, HomeLayout.horizontalInset)
            .padding(.vertical, 12)
            .background(Color.gray2)
        }
        .sensoryFeedback(.selection, trigger: state.selectedId)
        .onChange(of: viewModel.route) { _, route in handle(route) }
        .alert(
            errorMessage ?? "",
            isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }),
            actions: {
                Button(Strings.Home.ErrorAlert.confirm, role: .cancel) { errorMessage = nil }
            }
        )
    }

    private func handle(_ route: WishDayPickViewModel.Route?) {
        guard let route else { return }
        switch route {
        case .dismiss:
            dismiss()
        case .errorAlert(let message):
            errorMessage = message
        }
        viewModel.send(.routeHandled)
    }
}

/// 고르기 한 줄: 이모지 · 제목 · (기간 뱃지) 카테고리 · 선택 표시
private struct WishDayPickRow: View {
    let row: WishDayPickViewModel.Row
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 12) {
            Text(verbatim: row.emoji)
                .font(.system(size: 30))
                .frame(width: 40)
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: row.title)
                    .font(.appleSemiBold(size: 16))
                    .foregroundStyle(Color.gray5)
                    .lineLimit(1)
                HStack(spacing: 7) {
                    if let style = row.periodStyle {
                        DdayBadge(style: style, farFutureText: Strings.homeInFarFurture, noDateText: Strings.homeNoDeanline)
                    }
                    TagBadge(text: row.categoryTitle)
                }
            }
            Spacer(minLength: 0)
            SelectionCheckCircle(isSelected: isSelected)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: HomeLayout.listRowHeight)
        .selectionCard(isSelected: isSelected)
    }
}
