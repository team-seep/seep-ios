import SwiftUI

/// 이룬 싶 탭 루트 (GH-64 R-17 ~ R-23).
/// 헤드라인 → [이룬 싶 | 보내준 싶] 전환(보내준 싶이 있을 때, GH-132) → 배지 카드 → 1년 전 오늘 이룬 싶(기념일인 싶이 있을 때, GH-131)
/// → 기대보다 좋았어요(기록 3개 이상, GH-139)
/// → 싶에 다가간 날(행동이 있을 때, GH-146) → 다녀온 곳(도장이 있을 때, GH-170) → 연말 회고 카드(기간에만)
/// → 카테고리 필터 + 검색 → 월별 완료 목록.
/// 보내준 싶을 고르면 헤드라인 → 전환 → 보낸 달별 목록만 (GH-132 R-6)
struct FinishedTabRootView: View {
    @Environment(AppRouter.self) private var router
    @State private var viewModel = FinishedViewModel()
    @State private var presentedYearReview: PresentedYear?

    private let filters: [Category?] = [nil, .wantToDo, .wantToGet, .wantToGo]

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    headline
                        .id(ScrollAnchor.top)
                        .padding(.top, 24)
                        .padding(.horizontal, 22)

                    if viewModel.state.isListSwitchVisible {
                        FinishedListSwitch(
                            finishedCount: viewModel.state.totalCount,
                            letGoCount: viewModel.state.letGoCount,
                            selected: viewModel.state.list
                        ) { viewModel.send(.selectList($0)) }
                        .padding(.top, 20)
                        .padding(.horizontal, 20)
                    }

                    if viewModel.state.list == .letGo {
                        FinishedLetGoList(
                            sections: viewModel.state.letGoSections,
                            selectedId: router.padSelection?.id,
                            onTap: { viewModel.send(.tapLetGoWish(id: $0)) },
                            onRestore: { viewModel.send(.restoreLetGoWish(id: $0)) },
                            onDelete: { viewModel.send(.tapDeleteLetGoWish(id: $0)) }
                        )
                        .padding(.top, 24)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 24)
                    } else {
                        finishedContent
                    }
                }
                .frame(maxWidth: SeepLayout.maxContentWidth)
                .frame(maxWidth: .infinity)
            }
            .onChange(of: router.scrollToTopToken[.finished]) { _, _ in
                withAnimation { proxy.scrollTo(ScrollAnchor.top, anchor: .top) }
            }
        }
        .modifier(FinishedEvents(viewModel: viewModel, presentedYearReview: $presentedYearReview))
    }

    // MARK: Subviews

    /// 이룬 싶 목록: 카드들 → 카테고리 필터 + 검색 → 월별 목록
    @ViewBuilder
    private var finishedContent: some View {
        VStack(spacing: 10) {
            FinishedBadgeCard(
                earnedCount: viewModel.state.earnedBadgeCount,
                recentBadges: viewModel.state.recentBadges,
                onTap: { viewModel.send(.tapBadgeCollection) }
            )
            if let onThisDay = viewModel.state.onThisDay {
                FinishedOnThisDayCard(
                    card: onThisDay,
                    thumbnail: { viewModel.thumbnail(for: $0) },
                    onTapWish: { viewModel.send(.tapOnThisDayWish(id: $0)) },
                    onNeedThumbnail: { viewModel.send(.loadOnThisDayThumbnail(wishId: $0, maxPixelSize: $1)) }
                )
                .onAppear { viewModel.send(.onThisDayAppeared) }
            }
            if let summary = viewModel.state.expectationSummary {
                FinishedExpectationCard(
                    summary: summary,
                    isBetterFilterOn: viewModel.state.isBetterFilterOn,
                    onTapFilter: { viewModel.send(.tapExpectationBetterFilter) }
                )
                .onAppear { viewModel.send(.expectationSummaryAppeared) }
            }
            if let grass = viewModel.state.grass {
                FinishedActivityGrassCard(grass: grass) { viewModel.send(.tapGrassDay($0)) }
                    .onAppear { viewModel.send(.grassAppeared) }
            }
            if let visitedStamps = viewModel.state.visibleVisitedStamps {
                FinishedVisitedStampsCard(summary: visitedStamps) { viewModel.send(.tapVisitedStamps) }
            }
            if let yearReview = viewModel.state.yearReview {
                yearReviewCard(year: yearReview.year)
            }
        }
        .padding(.top, 20)
        .padding(.horizontal, 20)

        filterBar
            .padding(.top, 24)

        content
            .padding(.top, 12)
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
    }

    private var headline: some View {
        Group {
            if viewModel.state.list == .letGo {
                letGoHeadline
            } else if viewModel.state.isEmpty {
                HeadlineText(text: Strings.Finished.headlineEmpty, boldPart: Strings.Finished.headlineEmptyBold)
            } else {
                countHeadline
            }
        }
        .accessibilityAddTraits(.isHeader)
    }

    /// "지금까지 이룬 싶이 / **n개** 모였어요!" — 숫자만 tennis-green (R-17)
    private var countHeadline: some View {
        let full = Strings.Finished.headlineFormat(viewModel.state.totalCount)
        let count = Strings.Finished.headlineCountFormat(viewModel.state.totalCount)
        let bold = Strings.Finished.headlineBold
        var text = Text(verbatim: full).font(.appleLight(size: 22))
        if let countRange = full.range(of: count), let boldRange = full.range(of: bold) {
            text = Text(verbatim: String(full[..<countRange.lowerBound])).font(.appleLight(size: 22))
                + Text(verbatim: count).font(.appleBold(size: 22)).foregroundStyle(Color.tennisGreen)
                + Text(verbatim: String(full[countRange.upperBound..<boldRange.lowerBound])).font(.appleLight(size: 22))
                + Text(verbatim: bold).font(.appleBold(size: 22))
        }
        return text
            .lineSpacing(9)
            .foregroundStyle(Color.gray5)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// "그동안 보내준 싶 / **n개예요**" — 숫자부터 끝까지 굵게, 숫자만 seep-blue (GH-132 R-6)
    private var letGoHeadline: some View {
        let full = Strings.Finished.LetGo.headlineFormat(viewModel.state.letGoCount)
        let count = Strings.Finished.LetGo.headlineCountFormat(viewModel.state.letGoCount)
        var text = Text(verbatim: full).font(.appleLight(size: 22))
        if let countRange = full.range(of: count) {
            text = Text(verbatim: String(full[..<countRange.lowerBound])).font(.appleLight(size: 22))
                + Text(verbatim: count).font(.appleBold(size: 22)).foregroundStyle(Color.seepBlue)
                + Text(verbatim: String(full[countRange.upperBound...])).font(.appleBold(size: 22))
        }
        return text
            .lineSpacing(9)
            .foregroundStyle(Color.gray5)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func yearReviewCard(year: Int) -> some View {
        Button {
            viewModel.send(.tapYearReview)
        } label: {
            HStack {
                Text(Strings.Finished.YearReviewCard.titleFormat(String(year)))
                    .font(.appleSemiBold(size: 16))
                    .foregroundStyle(Color.gray5)
                Spacer(minLength: 8)
                Text(Strings.Finished.YearReviewCard.more)
                    .font(.appleExtraBold(size: 14))
                    .foregroundStyle(Color.seepBlue)
            }
            .padding(.horizontal, 14)
            .frame(height: 52)
            .background(Color.gray1, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }

    private var filterBar: some View {
        HStack(spacing: 0) {
            CategoryTabs(titles: filters.map(filterTitle), selectedIndex: filterIndexBinding)
                .padding(.leading, 12)
            Spacer(minLength: 8)
            Button {
                viewModel.send(.tapSearch)
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 18))
                    .foregroundStyle(Color.gray4)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(Strings.Finished.search))
            .padding(.trailing, 10)
        }
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.state.isEmpty {
            emptyView(title: Strings.Finished.Empty.title, description: Strings.Finished.Empty.description)
        } else if viewModel.state.isFilteredEmpty {
            emptyView(
                title: viewModel.state.isBetterFilterOn ? Strings.Finished.Empty.betterFiltered : Strings.Finished.Empty.filtered,
                description: nil
            )
        } else {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(viewModel.state.sections) { section in
                    Text(verbatim: section.title)
                        .font(.appleMedium(size: 14))
                        .foregroundStyle(Color.gray4)
                        .padding(.top, 4)
                        .padding(.leading, 2)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(section.rows) { row in
                        Button {
                            viewModel.send(.tapWish(id: row.id))
                        } label: {
                            WishRow(
                                model: row,
                                farFutureText: Strings.homeInFarFurture,
                                noDateText: Strings.homeNoDeanline,
                                dimsFinished: false
                            )
                            .padSelectionBorder(isSelected: router.padSelection?.id == row.id)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func emptyView(title: String, description: String?) -> some View {
        VStack(spacing: 6) {
            Text(verbatim: title)
                .font(.appleMedium(size: 14))
                .foregroundStyle(Color.gray4)
            if let description {
                Text(verbatim: description)
                    .font(.appleMedium(size: 12))
                    .foregroundStyle(Color.gray4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }

    // MARK: Helpers

    private var filterIndexBinding: Binding<Int> {
        Binding(
            get: { filters.firstIndex(of: viewModel.state.filter) ?? 0 },
            set: { viewModel.send(.selectFilter(filters[$0])) }
        )
    }

    private func filterTitle(_ filter: Category?) -> String {
        switch filter {
        case nil: return Strings.Finished.Filter.all
        case .wantToDo: return Strings.Finished.Filter.wantToDo
        case .wantToGet: return Strings.Finished.Filter.wantToGet
        case .wantToGo: return Strings.Finished.Filter.wantToGo
        }
    }
}

/// 이룬 싶 탭 수명주기·시트·알럿·라우트. 본문과 나눠 타입 검사를 가볍게 한다
private struct FinishedEvents: ViewModifier {
    let viewModel: FinishedViewModel
    @Binding var presentedYearReview: PresentedYear?
    @Environment(AppRouter.self) private var router
    @Environment(ToastCenter.self) private var toastCenter
    @Environment(\.scenePhase) private var scenePhase
    @State private var errorMessage: String?

    func body(content: Content) -> some View {
        content
            .background(Color.gray2)
            // 루트는 헤드라인이 제목이라 내비게이션 바를 두지 않는다
            // 아이패드는 바에 사이드바 버튼이 있어 바를 남긴다 (GH-99 R-6)
            .toolbarVisibility(router.isRegularLayout ? .automatic : .hidden, for: .navigationBar)
            .onAppear { viewModel.send(.onAppear) }
            // 아이패드에서 상세 열이 완료를 취소하거나 지우면 목록이 보이는 채로 다시 읽는다 (GH-99 TC-4)
            .onChange(of: router.wishesChangedToken) { _, _ in
                viewModel.send(.onAppear)
            }
            // 다음 날 앱으로 돌아오면 "1년 전 오늘" 카드를 오늘 기준으로 다시 고른다 (GH-131 R-1)
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { viewModel.send(.onAppear) }
            }
            // 탭을 연 채 자정을 넘기면 잔디의 오늘 칸을 다시 정한다 (GH-146)
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
                viewModel.send(.onAppear)
            }
            .trackScreen(viewModel.screenName)
            .onChange(of: viewModel.route) { _, route in
                handle(route)
            }
            .seepFullScreenCover(item: $presentedYearReview) { presented in
                YearReviewScreen(year: presented.year)
            }
            .seepSheet(item: activityDayBinding) { day in
                FinishedActivityDaySheet(day: day) { viewModel.send(.tapActivityWish($0)) }
            }
            .alert(Text(Strings.LetGo.DeleteForeverAlert.title), isPresented: deleteLetGoBinding) {
                Button(role: .cancel) { viewModel.send(.cancelDeleteLetGoWish) } label: { Text(Strings.commonCancel) }
                Button(role: .destructive) { viewModel.send(.confirmDeleteLetGoWish) } label: { Text(Strings.LetGo.DeleteAlert.confirm) }
            } message: {
                // 같이 이루는 싶이면 한 줄을 덧붙인다 (GH-201)
                Text(verbatim: [
                    Strings.LetGo.DeleteForeverAlert.message,
                    viewModel.state.deleteLetGoWish?.together?.isWithPartner == true ? Strings.Together.Delete.message : nil
                ].compactMap { $0 }.joined(separator: "\n"))
            }
            .alert(Text(verbatim: ""), isPresented: errorBinding) {
                Button(role: .cancel) {} label: { Text(Strings.commonOk) }
            } message: {
                Text(verbatim: errorMessage ?? "")
            }
    }

    private var activityDayBinding: Binding<ActivityDay?> {
        Binding(
            get: { viewModel.state.activityDay },
            set: { newValue in
                if newValue == nil, viewModel.state.activityDay != nil { viewModel.send(.activityDayDismissed) }
            }
        )
    }

    private var deleteLetGoBinding: Binding<Bool> {
        Binding(
            get: { viewModel.state.deleteLetGoWish != nil },
            set: { if !$0, viewModel.state.deleteLetGoWish != nil { viewModel.send(.cancelDeleteLetGoWish) } }
        )
    }

    private var errorBinding: Binding<Bool> {
        Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
    }

    private func handle(_ route: FinishedViewModel.Route?) {
        guard let route else { return }
        switch route {
        case .push(let destination):
            router.push(destination)
        case .yearReview(let year):
            presentedYearReview = PresentedYear(year: year)
        case .restored(let message, let category):
            toastCenter.show(message)
            // 다시 꺼낸 싶이 있는 싶 탭의 그 카테고리로 간다 (GH-132 R-7)
            router.showSavedWish(category: category)
        case .deleted(let wishId):
            // 아이패드 상세 열에 지운 위시가 떠 있으면 닫고, 다른 목록도 다시 읽게 한다
            if router.padSelection?.id == wishId { router.closePadDetail() }
            router.wishesDidChange()
        case .errorAlert(let message):
            errorMessage = message
        }
        viewModel.send(.routeHandled)
    }
}

private enum ScrollAnchor: Hashable {
    case top
}

private struct PresentedYear: Identifiable {
    let year: Int
    var id: Int { year }
}

/// 배지 카드: "배지 n/8" + "모아보기 ›" + 최근 배지 5칸, 빈 칸은 점선 원 (R-18)
struct FinishedBadgeCard: View {
    let earnedCount: Int
    let recentBadges: [BadgeType]
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(Strings.Finished.BadgeCard.titleFormat(earnedCount, BadgeType.allCases.count))
                        .font(.appleSemiBold(size: 16))
                        .foregroundStyle(Color.gray5)
                    Spacer(minLength: 8)
                    Text(Strings.Finished.BadgeCard.more)
                        .font(.appleExtraBold(size: 14))
                        .foregroundStyle(Color.seepBlue)
                }
                HStack(spacing: 10) {
                    ForEach(0..<FinishedViewModel.recentBadgeLimit, id: \.self) { index in
                        if index < recentBadges.count {
                            FinishedBadgeMedal(type: recentBadges[index])
                        } else {
                            Circle()
                                .strokeBorder(Color.gray3, style: StrokeStyle(lineWidth: 2, dash: [4, 3]))
                                .frame(width: 40, height: 40)
                                .accessibilityHidden(true)
                        }
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.gray1, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}

/// 배지 메달 축소판(40). 얻은 배지 = tennis-green 링 + 숫자·카테고리 일러스트·"D-day" (GH-35 메달과 같은 내용)
private struct FinishedBadgeMedal: View {
    let type: BadgeType

    var body: some View {
        ZStack {
            Circle().fill(Color.gray1)
            Circle().strokeBorder(Color.tennisGreen, lineWidth: 2)
            switch type.medal {
            case .number(let number):
                Text(verbatim: "\(number)")
                    .font(.appleBold(size: 15))
                    .foregroundStyle(Color.gray5)
            case .category(let category):
                category.illustration
                    .resizable()
                    .scaledToFit()
                    .frame(width: 24, height: 24)
            case .dday:
                Text(Strings.Badge.dday)
                    .font(.appleExtraBold(size: 9))
                    .foregroundStyle(Color.gray5)
            }
        }
        .frame(width: 40, height: 40)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: type.name))
    }
}
