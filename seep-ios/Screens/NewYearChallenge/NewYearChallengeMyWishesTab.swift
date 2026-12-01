import SwiftUI

/// 새해 챌린지 서브탭 "내가 담은 위시" (GH-178). 보기: 가져오기 · 편집 + 목록/그리드, 편집: 전체 선택 · n개 선택됨 · 완료 + 고르기 줄 (R-14, R-15)
struct NewYearChallengeMyWishesTab: View {
    let viewModel: NewYearChallengeViewModel
    @State private var gridWidth: CGFloat = 0

    var body: some View {
        if viewModel.state.myWishes.isEmpty {
            myWishesEmpty
        } else {
            VStack(alignment: .leading, spacing: 10) {
                myWishesToolbar
                if viewModel.state.isEditing {
                    // 홈 선택 모드처럼 목록으로 고른다
                    ForEach(viewModel.state.myWishes) { wish in
                        NewYearChallengeMyWishSelectRow(wish: wish, isSelected: viewModel.state.selectedIds.contains(wish.id))
                            .onTapGesture { viewModel.send(.tapMyWish(id: wish.id)) }
                    }
                } else {
                    // 예시와 같이 홈 보기 방식을 따른다 (GH-166 TC-28)
                    switch viewModel.state.viewType {
                    case .list:
                        ForEach(viewModel.state.myWishes) { wish in
                            NewYearChallengeMyWishRow(wish: wish) {
                                viewModel.send(.tapMyWish(id: wish.id))
                            }
                        }
                    case .grid:
                        grid(viewModel.state.myWishes) { wish in
                            NewYearChallengeMyWishTile(wish: wish) {
                                viewModel.send(.tapMyWish(id: wish.id))
                            }
                        }
                    }
                }
            }
        }
    }

    private var myWishesEmpty: some View {
        VStack(spacing: 12) {
            Text(Strings.Challenge.Newyear.myWishesEmpty)
                .font(.appleMedium(size: 14))
                .foregroundStyle(Color.gray4)
                .multilineTextAlignment(.center)
            importButton
        }
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity)
        .background(Color.gray1, in: RoundedRectangle(cornerRadius: 12))
    }

    /// 보기: [+ 기존 위시에서 가져오기] … [편집] / 편집: [전체 선택] n개 선택됨 [완료]
    private var myWishesToolbar: some View {
        HStack(spacing: 8) {
            if viewModel.state.isEditing {
                toolbarButton(Strings.Home.Select.all, color: .seepBlue) { viewModel.send(.selectAll) }
                Spacer(minLength: 0)
                Text(Strings.Home.Select.countFormat(viewModel.state.selectedIds.count))
                    .font(.appleBold(size: 15))
                    .foregroundStyle(Color.gray5)
                Spacer(minLength: 0)
                toolbarButton(Strings.Challenge.Newyear.editDone, color: .gray5) { viewModel.send(.tapEdit) }
            } else {
                importButton
                Spacer(minLength: 0)
                toolbarButton(Strings.Challenge.Newyear.edit, color: .gray5) { viewModel.send(.tapEdit) }
            }
        }
    }

    private var importButton: some View {
        Button {
            viewModel.send(.tapImport)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .bold))
                Text(Strings.Challenge.Newyear.Import.title)
                    .font(.appleBold(size: 14))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(Color.seepBlue)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func toolbarButton(_ title: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: title)
                .font(.appleBold(size: 14))
                .foregroundStyle(color)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// 홈 그리드와 같은 열 수·간격 (`HomeGridLayout`)
    private func grid<Item: Identifiable, Tile: View>(_ items: [Item], @ViewBuilder tile: @escaping (Item) -> Tile) -> some View {
        LazyVGrid(
            columns: Array(
                repeating: GridItem(.flexible(), spacing: HomeGridLayout.spacing),
                count: HomeGridLayout.columnCount(availableWidth: gridWidth)
            ),
            spacing: HomeGridLayout.spacing
        ) {
            ForEach(items, content: tile)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { gridWidth = $0 }
    }
}
