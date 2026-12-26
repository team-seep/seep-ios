import SwiftUI

/// 싶 달력 화면 (GH-207). 라우터를 받아 ViewModel 을 한 번만 만든다
struct WishMonthScreen: View {
    @Environment(AppRouter.self) private var router
    @State private var viewModel: WishMonthViewModel?

    var body: some View {
        Group {
            if let viewModel {
                WishMonthView(viewModel: viewModel)
            } else {
                Color.gray2.ignoresSafeArea()
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if viewModel == nil {
                viewModel = WishMonthViewModel(dependency: .init(router: router))
            }
        }
    }
}

/// ‹ 2026년 12월 › · 오늘 → 달력 카드 → 기한만 정한 싶 줄 → 고른 날의 싶 (GH-207 R-2 ~ R-6)
private struct WishMonthView: View {
    let viewModel: WishMonthViewModel

    @Environment(AppRouter.self) private var router
    @Environment(ToastCenter.self) private var toastCenter
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 달력 페이지에서 지금 보이는 달(1일). 손으로 넘기면 스크롤이, ‹ ›·오늘은 상태가 먼저 바뀐다
    @State private var visibleMonth: Date?

    private var state: WishMonthViewModel.State { viewModel.state }

    init(viewModel: WishMonthViewModel) {
        self.viewModel = viewModel
        _visibleMonth = State(initialValue: viewModel.state.month.start)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                calendarCard
                if !state.periodWishes.isEmpty {
                    periodSection
                        .padding(.top, 8)
                }
                daySection
                    .padding(.top, 12)
            }
            .padding(.top, 8)
            .padding(.bottom, 24)
            .frame(maxWidth: SeepLayout.maxContentWidth)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(Color.gray2.ignoresSafeArea())
        .toolbar {
            ToolbarItem(placement: .principal) { monthSwitcher }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    goToMonth(.tapToday)
                } label: {
                    Text(Strings.WishCalendar.today)
                        .font(.appleBold(size: 15))
                        .foregroundStyle(Color.seepBlue)
                }
            }
        }
        .trackScreen(viewModel.screenName)
        .onAppear { viewModel.send(.onAppear) }
        .onChange(of: router.wishesChangedToken) { _, _ in viewModel.send(.refresh) }
        .onChange(of: scenePhase) { _, phase in
            // 위젯은 다른 프로세스라 DB 관찰로 잡히지 않는다
            if phase == .active { viewModel.send(.refresh) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
            viewModel.send(.refresh)
        }
        .onChange(of: state.toast) { _, toast in
            if let toast { toastCenter.show(toast.message) }
        }
        .sensoryFeedback(.selection, trigger: state.selectedDay)
        .seepSheet(item: pickBinding, detent: .mediumLarge) { pick in
            WishDayPickSheet(viewModel: pick.viewModel)
        }
        .seepSheet(item: finishBinding) { sheet in
            switch sheet {
            case .finishNote(let finishNoteViewModel):
                FinishNoteSheet(viewModel: finishNoteViewModel)
            case .badgeCelebration(let celebrationViewModel):
                BadgeCelebrationSheet(viewModel: celebrationViewModel)
            case .pick:
                EmptyView()
            }
        }
        .alert(
            state.errorMessage ?? "",
            isPresented: Binding(
                get: { state.errorMessage != nil },
                set: { if !$0 { viewModel.send(.errorAlertDismissed) } }
            ),
            actions: {
                Button(Strings.Home.ErrorAlert.confirm, role: .cancel) { viewModel.send(.errorAlertDismissed) }
            }
        )
    }

    // MARK: 달 바꾸기

    private var monthSwitcher: some View {
        HStack(spacing: 4) {
            monthButton(systemName: "chevron.left", label: Strings.WishCalendar.previousMonth, offset: -1)
            Text(verbatim: DisplayDate.string(state.month.start, template: "yMMMM", calendar: viewModel.calendar))
                .font(.appleBold(size: 18))
                .foregroundStyle(Color.gray5)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            monthButton(systemName: "chevron.right", label: Strings.WishCalendar.nextMonth, offset: 1)
        }
    }

    private func monthButton(systemName: String, label: String, offset: Int) -> some View {
        Button {
            goToMonth(.moveMonth(by: offset))
        } label: {
            Image(systemName: systemName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.gray4)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }

    /// 손으로 넘긴 스크롤이 아직 멈추지 않았어도 버튼을 따른다. 달 값이 그대로면 onChange 가 오지 않아 직접 맞춘다
    private func goToMonth(_ action: WishMonthViewModel.Action) {
        viewModel.send(action)
        scrollToSelectedMonth()
    }

    private func scrollToSelectedMonth() {
        guard visibleMonth != state.month.start else { return }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) { visibleMonth = state.month.start }
    }

    // MARK: 달력 카드

    private var calendarCard: some View {
        VStack(spacing: 4) {
            HStack(spacing: 0) {
                ForEach(WishMonth.weekdaySymbols(calendar: viewModel.calendar), id: \.self) { symbol in
                    Text(verbatim: symbol)
                        .font(.appleMedium(size: 12))
                        .foregroundStyle(Color.gray4)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
            monthPager
        }
        .padding(.horizontal, 8)
        .padding(.top, 14)
        .padding(.bottom, 10)
        .background(Color.gray1)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 16)
    }

    /// 옆으로 넘기는 달력 (R-2).
    /// 드래그 제스처로 받으면 오른쪽으로 밀 때 iOS 26부터의 "화면 안쪽에서 뒤로 가기"가 먼저 받아 달력이 닫힌다
    private var monthPager: some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: 0) {
                ForEach(viewModel.pageStarts, id: \.self) { start in
                    WishMonthGrid(month: viewModel.page(startingAt: start), selectedDay: state.selectedDay, calendar: viewModel.calendar) { day in
                        viewModel.send(.selectDay(day))
                    }
                    .containerRelativeFrame(.horizontal)
                    .accessibilityHidden(start != state.month.start)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        .scrollPosition(id: $visibleMonth)
        .frame(height: WishMonthGrid.height(rowCount: state.month.rowCount), alignment: .top)
        .onChange(of: state.month.start) { _, _ in scrollToSelectedMonth() }
        .onScrollPhaseChange { _, phase in
            // 넘기는 중에는 카드 높이가 흔들리지 않게 멈춘 뒤에 바꾼다
            guard phase == .idle, let visibleMonth, visibleMonth != state.month.start else { return }
            viewModel.send(.showMonth(visibleMonth))
        }
    }

    // MARK: 날짜 없이 기한만 정한 싶 (R-4)

    private var periodSection: some View {
        VStack(spacing: HomeLayout.listSpacing) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { viewModel.send(.togglePeriodWishes) }
            } label: {
                HStack {
                    Text(Strings.WishCalendar.periodFormat(state.periodWishes.count))
                        .font(.appleMedium(size: 14))
                        .foregroundStyle(Color.gray4)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.gray4)
                        .rotationEffect(.degrees(state.isPeriodExpanded ? 90 : 0))
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if state.isPeriodExpanded {
                rows(state.periodWishes)
            }
        }
        .padding(.horizontal, HomeLayout.horizontalInset)
    }

    // MARK: 고른 날의 싶 (R-5, R-6)

    private var daySection: some View {
        VStack(alignment: .leading, spacing: HomeLayout.listSpacing) {
            HStack {
                Text(verbatim: WishMonth.dayTitle(state.selectedDay, calendar: viewModel.calendar))
                    .font(.appleBold(size: 16))
                    .foregroundStyle(Color.gray5)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                if state.canAdd, !state.isEmptyStateVisible {
                    Button {
                        viewModel.send(.tapAdd)
                    } label: {
                        addLabel
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(minHeight: 44)
            if state.isEmptyStateVisible {
                Button {
                    viewModel.send(.tapAdd)
                } label: {
                    VStack(spacing: 8) {
                        Text(Strings.WishCalendar.empty)
                            .font(.appleMedium(size: 15))
                            .foregroundStyle(Color.gray4)
                        addLabel
                    }
                    .frame(maxWidth: .infinity, minHeight: 96)
                    .background(Color.gray1, in: RoundedRectangle(cornerRadius: 12))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                rows(state.dayWishes)
            }
        }
        .padding(.horizontal, HomeLayout.horizontalInset)
    }

    private var addLabel: some View {
        Text(Strings.WishCalendar.add)
            .font(.appleBold(size: 15))
            .foregroundStyle(Color.seepBlue)
    }

    private func rows(_ wishes: [WishRowModel]) -> some View {
        VStack(spacing: HomeLayout.listSpacing) {
            ForEach(wishes) { wish in
                WishRow(
                    model: wish,
                    farFutureText: Strings.homeInFarFurture,
                    noDateText: Strings.homeNoDeanline,
                    onToggle: { viewModel.send(.tapFinish(id: wish.id)) }
                )
                .padSelectionBorder(isSelected: router.padSelection?.id == wish.id)
                .contentShape(RoundedRectangle(cornerRadius: 12))
                .onTapGesture { viewModel.send(.tapWish(id: wish.id)) }
                // 체크 원에 이름이 없어 한 줄로 읽고 완료는 동작으로 준다. 합치면(combine) 이름 없는 동작이 섞인다 (R-10)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: accessibilityLabel(of: wish)))
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { viewModel.send(.tapWish(id: wish.id)) }
                .accessibilityValue(Text(verbatim: wish.isFinished ? Strings.Home.finishedAccessibility : ""))
                .accessibilityActions {
                    if !wish.isFinished {
                        Button(Strings.Home.finishAccessibility) { viewModel.send(.tapFinish(id: wish.id)) }
                    }
                }
            }
        }
    }

    private func accessibilityLabel(of wish: WishRowModel) -> String {
        let dday = wish.dday.text(farFuture: Strings.homeInFarFurture, noDate: Strings.homeNoDeanline)
        return [wish.title, dday, wish.tag].compactMap { $0 }.joined(separator: ", ")
    }

    // MARK: 시트

    private struct PickItem: Identifiable {
        let id: String
        let viewModel: WishDayPickViewModel
    }

    /// 고르기 시트는 높이 규칙이 달라 따로 띄운다
    private var pickBinding: Binding<PickItem?> {
        Binding(
            get: {
                guard let sheet = state.sheet, case .pick(let pick) = sheet else { return nil }
                return PickItem(id: sheet.id, viewModel: pick)
            },
            set: { newValue in
                if newValue == nil, case .pick = state.sheet { viewModel.send(.sheetDismissed) }
            }
        )
    }

    private var finishBinding: Binding<WishMonthSheet?> {
        Binding(
            get: {
                if case .pick = state.sheet { return nil }
                return state.sheet
            },
            set: { newValue in
                guard newValue == nil, let sheet = state.sheet else { return }
                if case .pick = sheet { return }
                viewModel.send(.sheetDismissed)
            }
        )
    }
}
