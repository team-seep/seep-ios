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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 달이 넘어가는 방향. 앞으로 가면 오른쪽에서 들어온다
    @State private var slideEdge: Edge = .trailing

    private var state: WishMonthViewModel.State { viewModel.state }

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
                    let now = Date()
                    slide(forward: now > state.month.start) { viewModel.send(.tapToday) }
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
            moveMonth(by: offset)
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

    private func moveMonth(by offset: Int) {
        slide(forward: offset > 0) { viewModel.send(.moveMonth(by: offset)) }
    }

    private func slide(forward: Bool, _ change: () -> Void) {
        slideEdge = forward ? .trailing : .leading
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25), change)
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
            WishMonthGrid(month: state.month, selectedDay: state.selectedDay, calendar: viewModel.calendar) { day in
                viewModel.send(.selectDay(day))
            }
            .id(state.month.start)
            .transition(reduceMotion ? .opacity : .asymmetric(
                insertion: .move(edge: slideEdge),
                removal: .move(edge: slideEdge == .trailing ? .leading : .trailing)
            ))
        }
        .padding(.horizontal, 8)
        .padding(.top, 14)
        .padding(.bottom, 10)
        .background(Color.gray1)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .contentShape(Rectangle())
        // 세로 스크롤을 막지 않게 같이 듣고, 옆으로 넘긴 것만 받는다 (R-2)
        .simultaneousGesture(
            DragGesture(minimumDistance: 24).onEnded { value in
                let width = value.translation.width
                guard abs(width) > 50, abs(width) > abs(value.translation.height) * 1.5 else { return }
                moveMonth(by: width < 0 ? 1 : -1)
            }
        )
        .padding(.horizontal, 16)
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
            }
        }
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
