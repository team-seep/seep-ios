import SwiftUI

/// 새해 챌린지 화면 (GH-166 R-6 ~ R-10). 진행 바 아래 서브탭 "내가 담은 위시 n" / "추천 위시" (GH-178 R-13).
/// 싶 탭 스택에 push 되고(아이패드는 상세 열, R-16), 뒤로 버튼은 시스템 바가 그린다
struct NewYearChallengeScreen: View {
    @State private var viewModel = NewYearChallengeViewModel()
    @Environment(AppRouter.self) private var router
    @Environment(ToastCenter.self) private var toastCenter
    @State private var errorMessage: String?
    @State private var gridWidth: CGFloat = 0

    private let horizontalInset: CGFloat = 20

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let challenge = viewModel.state.challenge {
                    header(challenge: challenge)
                    // 내 위시와 추천을 같은 높이의 서브탭으로 나눈다 (GH-178 R-13)
                    subTabs
                        .padding(.top, 24)
                    switch viewModel.state.tab {
                    case .myWishes:
                        NewYearChallengeMyWishesTab(viewModel: viewModel)
                            .padding(.top, 12)
                    case .recommended:
                        categoryTabs
                            .padding(.top, 16)
                        templates
                            .padding(.top, 12)
                    }
                }
            }
            .padding(.horizontal, horizontalInset)
            .padding(.top, 4)
            // 하단 CTA·편집 버튼에 가리지 않게
            .padding(.bottom, hasBottomBar ? 50 + 24 + 24 : 24)
            .frame(maxWidth: SeepLayout.maxContentWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .overlay(alignment: .bottom) {
            if viewModel.state.challenge != nil {
                if viewModel.state.isEditing {
                    // 홈 선택 모드와 같은 [삭제] · [n개 챌린지에서 빼기] (GH-178 R-14)
                    SelectionActionButtons(
                        primaryTitle: Strings.Challenge.Newyear.removeFormat(viewModel.state.selectedIds.count),
                        isEnabled: viewModel.state.canActOnSelection,
                        onDelete: { viewModel.send(.tapDeleteSelected) },
                        onPrimary: { viewModel.send(.tapRemoveSelected) }
                    )
                    .padding(.top, 20)
                    .frame(maxWidth: .infinity)
                    // 흰 [삭제] 버튼이 아래 흰 카드와 겹쳐 묻히지 않게 바탕색으로 받친다
                    .background(
                        LinearGradient(
                            stops: [.init(color: Color.gray2.opacity(0), location: 0), .init(color: Color.gray2, location: 0.3)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .ignoresSafeArea(edges: .bottom)
                    )
                } else if viewModel.state.tab == .recommended {
                    SeepCTA(title: Strings.Challenge.Newyear.write) {
                        viewModel.send(.tapWrite)
                    }
                    .padding(.bottom, 24)
                }
            }
        }
        .sensoryFeedback(.selection, trigger: viewModel.state.selectedIds)
        .animation(.easeInOut(duration: 0.2), value: viewModel.state.isEditing)
        .background(Color.gray2.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .trackScreen(viewModel.screenName)
        .onAppear {
            viewModel.send(.modalsChanged(isClear: isModalClear))
            viewModel.send(.onAppear)
        }
        .onDisappear { viewModel.send(.onDisappear) }
        .onChange(of: isModalClear) { _, isClear in
            viewModel.send(.modalsChanged(isClear: isClear))
        }
        .onChange(of: router.wishesChangedToken) { _, _ in
            // 직접 적기로 저장하고 돌아오면 진행도를 다시 읽는다 (R-9)
            viewModel.send(.reload)
        }
        .onChange(of: router.padHomeUsesGrid) { _, _ in
            // 아이패드는 홈 목록 옆에 이 화면이 같이 보여 홈에서 보기 방식을 바꾸면 바로 따른다 (TC-28)
            viewModel.send(.reload)
        }
        .onChange(of: viewModel.route) { _, route in handle(route) }
        .seepFullScreenCover(item: completeBinding) { presentation in
            // "위시 고치기": 이 화면 위에 떠 있으니 닫기만 하면 챌린지 화면이다 (GH-178 R-10)
            NewYearChallengeCompleteScreen(challenge: presentation.challenge) {
                viewModel.send(.completeDismissed)
            }
        }
        .seepSheet(item: importBinding, detent: .large) { presentation in
            NewYearChallengeImportScreen(challenge: presentation.challenge) { count in
                viewModel.send(.importFinished(count: count))
            }
        }
        .alert(
            Strings.Home.Select.DeleteAlert.titleFormat(viewModel.state.deleteConfirmCount ?? 0),
            isPresented: Binding(
                get: { viewModel.state.deleteConfirmCount != nil },
                set: { if !$0 { viewModel.send(.cancelDeleteSelected) } }
            ),
            actions: {
                Button(Strings.Home.Select.cancel, role: .cancel) {
                    viewModel.send(.cancelDeleteSelected)
                }
                Button(Strings.Home.Select.DeleteAlert.confirm, role: .destructive) {
                    viewModel.send(.confirmDeleteSelected)
                }
            },
            message: {
                // 같이 이루는 싶이 들어 있으면 한 줄을 덧붙인다 (GH-201)
                Text(verbatim: [
                    Strings.Home.Select.DeleteAlert.message,
                    viewModel.state.deletesTogetherWish ? Strings.Together.Delete.message : nil
                ].compactMap { $0 }.joined(separator: "\n"))
            }
        )
        .alert(
            errorMessage ?? "",
            isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }),
            actions: {
                Button(Strings.Home.ErrorAlert.confirm, role: .cancel) { errorMessage = nil }
            }
        )
    }

    /// 아래에 떠 있는 버튼(직접 적기·편집 버튼)이 있는지
    private var hasBottomBar: Bool {
        viewModel.state.isEditing || viewModel.state.tab == .recommended
    }

    /// 시트·작성 화면이 하나도 없는지 (완료 화면을 띄워도 되는지)
    private var isModalClear: Bool {
        router.presentedModalCount == 0 && router.writeCategory == nil
    }

    // MARK: 헤드라인 · 진행

    private func header(challenge: NewYearChallenge) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            headline(challenge: challenge)
                .lineSpacing(9)
                .foregroundStyle(Color.gray5)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 8)

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if let endDate = viewModel.state.endDate {
                    Text(verbatim: Strings.Challenge.Newyear.guideFormat(DisplayDate.monthDay(endDate)))
                        .font(.appleMedium(size: 13))
                        .foregroundStyle(Color.gray4)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                progressText(goal: challenge.goal)
            }
            .padding(.top, 24)

            NewYearChallengeProgressBar(
                filled: viewModel.state.displayCount,
                total: challenge.goal,
                color: .tennisGreen,
                height: 6,
                spacing: 4
            )
            .padding(.top, 10)

            if viewModel.state.isCompleted {
                shareButton
                    .padding(.top, 12)
            }
        }
    }

    /// 다 채우면 완료 화면과 같은 "n개 다 적었어요!" 헤드라인 (GH-178 R-10)
    private func headline(challenge: NewYearChallenge) -> Text {
        let year = String(challenge.targetYear)
        let highlight = Strings.Challenge.Newyear.headlineHighlightFormat(challenge.goal)
        if viewModel.state.isCompleted {
            return NewYearChallengeHeadline.text(
                full: Strings.Challenge.Newyear.Complete.headlineFormat(year, challenge.goal),
                bold: Strings.Challenge.Newyear.Complete.headlineBoldFormat(challenge.goal),
                highlight: highlight,
                highlightColor: .tennisGreen
            )
        }
        return NewYearChallengeHeadline.text(
            full: Strings.Challenge.Newyear.headlineFormat(year, challenge.goal),
            bold: Strings.Challenge.Newyear.headlineBoldFormat(challenge.goal),
            highlight: highlight,
            highlightColor: .seepBlue
        )
    }

    /// 다 채운 뒤에도 고치다가 언제든 공유할 수 있게 (GH-178 R-10)
    private var shareButton: some View {
        Button {
            viewModel.send(.tapShare)
        } label: {
            Text(Strings.Challenge.Newyear.Complete.share)
                .font(.appleBold(size: 14))
                .foregroundStyle(Color.onAccent)
                .padding(.horizontal, 16)
                .frame(height: 34)
                .background(Color.tennisGreen, in: Capsule())
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func progressText(goal: Int) -> Text {
        var count = AttributedString("\(viewModel.state.displayCount)")
        count.foregroundColor = .tennisGreen
        var total = AttributedString("/\(goal)")
        total.foregroundColor = .gray5
        var text = count + total
        text.font = .appleBold(size: 15)
        return Text(text)
    }

    // MARK: 서브탭 (GH-178 R-13)

    private var subTabs: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                subTab(.myWishes) {
                    HStack(spacing: 4) {
                        Text(Strings.Challenge.Newyear.myWishesTitle)
                        Text(verbatim: "\(viewModel.state.myWishes.count)")
                            .foregroundStyle(Color.tennisGreen)
                    }
                }
                subTab(.recommended) {
                    Text(Strings.Challenge.Newyear.Tab.recommended)
                }
            }
            Rectangle()
                .fill(Color.gray2_5)
                .frame(height: 1)
        }
    }

    private func subTab<Label: View>(_ tab: NewYearChallengeViewModel.Tab, @ViewBuilder label: () -> Label) -> some View {
        let isSelected = viewModel.state.tab == tab
        return Button {
            viewModel.send(.selectTab(tab))
        } label: {
            label()
                .font(isSelected ? .appleBold(size: 15) : .appleMedium(size: 15))
                .foregroundStyle(isSelected ? Color.gray5 : Color.gray4)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 44)
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(isSelected ? Color.gray5 : Color.clear)
                        .frame(height: 2)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.appleBold(size: 15))
            .foregroundStyle(Color.gray5)
    }

    // MARK: 카테고리 · 예시

    private var categoryTabs: some View {
        HomeCategoryTabs(selected: viewModel.state.category) { viewModel.send(.selectCategory($0)) }
    }

    private var templates: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                sectionTitle(Strings.Challenge.Newyear.templatesTitle)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Button {
                    viewModel.send(.tapMoreTemplates)
                } label: {
                    Text(Strings.Challenge.Newyear.moreTemplates)
                        .font(.appleBold(size: 14))
                        .foregroundStyle(Color.seepBlue)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            // 홈 보기 방식을 그대로 따른다. 이 화면엔 전환 버튼이 없다 (검수 피드백, TC-28)
            switch viewModel.state.viewType {
            case .list:
                ForEach(viewModel.state.rows) { row in
                    templateRow(row)
                }
            case .grid:
                grid(viewModel.state.rows) { row in
                    NewYearChallengeTemplateTile(row: row) {
                        viewModel.send(.tapAddTemplate(id: row.id))
                    }
                }
            }
        }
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

    private func templateRow(_ row: NewYearChallengeViewModel.TemplateRow) -> some View {
        HStack(spacing: 12) {
            Text(verbatim: row.template.emoji)
                .font(.system(size: 24))
                .frame(width: 32)
            Text(verbatim: row.template.title)
                .font(.appleSemiBold(size: 16))
                .foregroundStyle(row.isAdded ? Color.gray4 : Color.gray5)
                .lineLimit(2)
            Spacer(minLength: 8)
            if row.isAdded {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color.tennisGreen)
                    Text(Strings.Challenge.Newyear.added)
                        .font(.appleMedium(size: 14))
                        .foregroundStyle(Color.gray4)
                }
                .accessibilityElement(children: .combine)
            } else {
                Button {
                    viewModel.send(.tapAddTemplate(id: row.id))
                } label: {
                    Text(Strings.Challenge.Newyear.add)
                        .font(.appleBold(size: 15))
                        .foregroundStyle(Color.seepBlue)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 12)
        .frame(minHeight: 64)
        .background(Color.gray1, in: RoundedRectangle(cornerRadius: 12))
    }

    // MARK: Route

    private var importBinding: Binding<NewYearChallengeImportPresentation?> {
        Binding(
            get: { viewModel.state.importPresentation },
            set: { newValue in
                // 밀어서 닫았다
                if newValue == nil, viewModel.state.importPresentation != nil { viewModel.send(.importFinished(count: nil)) }
            }
        )
    }

    private var completeBinding: Binding<NewYearChallengeCompletePresentation?> {
        Binding(
            get: { viewModel.state.completePresentation },
            set: { newValue in
                if newValue == nil { viewModel.send(.completeDismissed) }
            }
        )
    }

    private func handle(_ route: NewYearChallengeViewModel.Route?) {
        guard let route else { return }
        switch route {
        case .write(let category):
            router.openWriteKeepingCurrentScreen(category: category)
        case .wishDetail(let id, let isFinished, let category):
            router.openWishFromNewYearChallenge(id: id, isFinished: isFinished, category: category)
        case .templateAdded(let message):
            toastCenter.show(message)
            router.wishesDidChange()
        case .wishesChanged(let message):
            if let message { toastCenter.show(message) }
            router.wishesDidChange()
        case .errorAlert(let message):
            errorMessage = message
        }
        viewModel.send(.routeHandled)
    }
}
