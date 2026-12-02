import SwiftUI

/// "기존 위시에서 가져오기" 시트 (GH-178 R-15). 카테고리 탭 · 검색 · 고르기 줄(홈 선택 모드 모양) · "n개 담기"
struct NewYearChallengeImportScreen: View {
    @State private var viewModel: NewYearChallengeImportViewModel
    @State private var keyword = ""
    @State private var errorMessage: String?
    private let onFinish: (Int?) -> Void

    init(challenge: NewYearChallenge, onFinish: @escaping (Int?) -> Void) {
        _viewModel = State(initialValue: NewYearChallengeImportViewModel(config: .init(challenge: challenge)))
        self.onFinish = onFinish
    }

    private var state: NewYearChallengeImportViewModel.State { viewModel.state }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HomeCategoryTabs(selected: state.category) { viewModel.send(.selectCategory($0)) }
                        .padding(.horizontal, 12)
                        .padding(.top, 8)

                    if state.rows.isEmpty {
                        Text(Strings.Challenge.Newyear.Import.empty)
                            .font(.appleMedium(size: 14))
                            .foregroundStyle(Color.gray4)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity, minHeight: 120)
                    } else {
                        VStack(spacing: HomeLayout.listSpacing) {
                            ForEach(state.rows) { row in
                                NewYearChallengeImportRow(row: row, isSelected: state.selectedIds.contains(row.id))
                                    .onTapGesture { viewModel.send(.tapWish(id: row.id)) }
                            }
                        }
                        .padding(.horizontal, HomeLayout.horizontalInset)
                        .padding(.top, 16)
                    }
                }
                .padding(.bottom, 24)
                .frame(maxWidth: SeepLayout.maxContentWidth)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .background(Color.gray2.ignoresSafeArea())
            .safeAreaInset(edge: .bottom, spacing: 0) {
                SeepCTA(
                    title: Strings.Challenge.Newyear.Import.confirmFormat(state.selectedIds.count),
                    isEnabled: state.canConfirm,
                    fillsWidth: true
                ) {
                    viewModel.send(.tapConfirm)
                }
                .padding(.horizontal, HomeLayout.horizontalInset)
                .padding(.top, 8)
                .padding(.bottom, 12)
                .frame(maxWidth: SeepLayout.maxContentWidth)
                .frame(maxWidth: .infinity)
                .background(Color.gray2)
            }
            .navigationTitle(Strings.Challenge.Newyear.Import.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        viewModel.send(.tapClose)
                    } label: {
                        Image(systemName: "xmark")
                            .foregroundStyle(Color.gray5)
                    }
                    .accessibilityLabel(Text(Strings.Home.Select.cancel))
                }
            }
            // 위시 검색과 같은 검색 칸·같은 규칙(WishSearchMatcher)
            .searchable(
                text: $keyword,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: Text(Strings.WishSearch.placeholder)
            )
            .autocorrectionDisabled()
        }
        .trackScreen(viewModel.screenName)
        .onAppear { viewModel.send(.onAppear) }
        .onChange(of: keyword) { _, keyword in viewModel.send(.keywordChanged(keyword)) }
        .onChange(of: viewModel.route) { _, route in handle(route) }
        .sensoryFeedback(.selection, trigger: state.selectedIds)
        .alert(
            errorMessage ?? "",
            isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }),
            actions: {
                Button(Strings.Home.ErrorAlert.confirm, role: .cancel) { errorMessage = nil }
            }
        )
    }

    private func handle(_ route: NewYearChallengeImportViewModel.Route?) {
        guard let route else { return }
        switch route {
        case .finished(let count):
            onFinish(count)
        case .errorAlert(let message):
            errorMessage = message
        }
        viewModel.send(.routeHandled)
    }
}

/// 가져오기 한 줄: 이모지 · 제목 · 태그 · 선택 표시 (홈 선택 모드 줄과 같은 모양)
private struct NewYearChallengeImportRow: View {
    let row: NewYearChallengeImportViewModel.Row
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 14) {
            Text(verbatim: row.emoji)
                .font(.system(size: 30))
            VStack(alignment: .leading, spacing: 5) {
                Text(verbatim: row.title)
                    .font(.appleSemiBold(size: 16))
                    .foregroundStyle(Color.gray5)
                    .lineLimit(2)
                if let tag = row.tag {
                    TagBadges(text: tag, extraCount: 0)
                }
            }
            Spacer(minLength: 0)
            SelectionCheckCircle(isSelected: isSelected)
                .padding(.trailing, 16)
        }
        .padding(.leading, 14)
        .padding(.vertical, 12)
        .frame(minHeight: 64)
        .selectionCard(isSelected: isSelected)
    }
}
