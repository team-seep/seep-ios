import SwiftUI

/// "어떻게 이뤘는지 보내기" 시트 (GH-221, 디자인 After 1): 제목 → 순서 → 함께 보낼 것 → 한마디 → 안내 → CTA.
/// `gray2` 바탕에 `gray1` 카드
struct SendHowToSheet: View {
    typealias Field = SendHowToSheetViewModel.Field

    let viewModel: SendHowToSheetViewModel
    @FocusState private var isWordFocused: Bool

    private var state: SendHowToSheetViewModel.State { viewModel.state }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    header
                    if !state.steps.isEmpty { steps }
                    if state.hasExtras { extras }
                    word
                }
                .padding(.horizontal, 20)
                .padding(.top, 32)
                .padding(.bottom, 24)
                .frame(maxWidth: SeepLayout.maxContentWidth)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
            // 고칠 줄이 화면 밖이면 보이게 옮긴다 (R-6)
            .onChange(of: state.issue) { _, issue in
                guard case .forbidden(let field) = issue else { return }
                withAnimation { proxy.scrollTo(Self.anchor(field), anchor: .center) }
            }
        }
        .background(Color.gray2)
        .trackScreen(viewModel.screenName)
        .onChange(of: viewModel.route) { _, route in
            guard case .share(let text) = route else { return }
            isWordFocused = false
            SystemShareSheet.present(text: text)
            viewModel.send(.routeHandled)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(Strings.HowTo.Send.title)
                .font(.appleBold(size: 20))
                .foregroundStyle(Color.gray5)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: "\(state.emoji) \(state.title)".trimmingCharacters(in: .whitespaces))
                .font(.appleRegular(size: 14))
                .foregroundStyle(Color.gray4)
            issueText(for: .title)
        }
        .id(Self.anchor(.title))
    }

    // MARK: 순서 (R-2)

    private var steps: some View {
        section(title: Strings.HowTo.Send.steps, count: "\(state.selectedSteps.count)") {
            ForEach(state.steps) { step in
                VStack(alignment: .leading, spacing: 0) {
                    Button {
                        viewModel.send(.toggleStep(id: step.id))
                    } label: {
                        HStack(spacing: 10) {
                            (step.isSelected ? Assets.Icons.icCheckOn : Assets.Icons.icCheckOff).swiftUIImage
                                .resizable()
                                .foregroundStyle(Color.gray3)
                                .frame(width: 24, height: 24)
                            Text(verbatim: step.title)
                                .font(.appleRegular(size: 16))
                                .foregroundStyle(step.isSelected ? Color.gray5 : Color.gray4)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(step.isSelected ? [.isButton, .isSelected] : .isButton)
                    issueText(for: .step(id: step.id))
                }
                .id(Self.anchor(.step(id: step.id)))
            }
        }
    }

    // MARK: 함께 보낼 것 (R-3, R-4)

    private var extras: some View {
        section(title: Strings.HowTo.Send.extras) {
            if let duration = state.duration {
                toggleRow(title: Strings.HowTo.Send.duration, value: duration.text(), isOn: state.includesDuration) {
                    viewModel.send(.toggleDuration($0))
                }
            }
            if let budget = state.budget {
                toggleRow(
                    title: Strings.HowTo.Send.budget,
                    value: AmountFormatter.money(budget.total, currency: budget.currency),
                    // 항목 이름도 나가므로 보내기 전에 보여 준다 (R-5)
                    caption: budget.items.map { "\($0.title) \(AmountFormatter.money($0.amount, currency: budget.currency))" }.joined(separator: " · "),
                    field: .budget,
                    isOn: state.includesBudget
                ) { viewModel.send(.toggleBudget($0)) }
            }
            if let place = state.place {
                toggleRow(title: Strings.HowTo.Send.place, value: place.name, caption: place.address, field: .place, isOn: state.includesPlace) {
                    viewModel.send(.togglePlace($0))
                }
            }
        }
    }

    private func toggleRow(
        title: String,
        value: String,
        caption: String = "",
        field: Field? = nil,
        isOn: Bool,
        onChange: @escaping (Bool) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle(isOn: Binding(get: { isOn }, set: onChange)) {
                HStack(spacing: 12) {
                    Text(verbatim: title)
                        .foregroundStyle(Color.gray5)
                        .fixedSize()
                    Text(verbatim: value)
                        .foregroundStyle(Color.gray4)
                        .lineLimit(2)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .font(.appleRegular(size: 16))
            }
            .tint(Color.tennisGreen)
            if !caption.isEmpty {
                Text(verbatim: caption)
                    .font(.appleRegular(size: 12))
                    .foregroundStyle(Color.gray4)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let field { issueText(for: field) }
        }
        .padding(.vertical, 8)
        .id(field.map(Self.anchor) ?? title)
    }

    // MARK: 한마디 (R-5)

    private var word: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(Strings.HowTo.Send.word)
                Spacer(minLength: 8)
                Text(verbatim: "\(state.word.count)/\(HowToPlan.wordMaxLength)")
            }
            .font(.appleMedium(size: 14))
            .foregroundStyle(Color.gray4)
            TextField(
                "",
                text: Binding(get: { state.word }, set: { viewModel.send(.inputWord($0)) }),
                prompt: Text(Strings.HowTo.Send.wordPlaceholder).foregroundStyle(Color.gray3)
            )
            .font(.appleRegular(size: 16))
            .foregroundStyle(Color.gray5)
            .focused($isWordFocused)
            .submitLabel(.done)
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .background(Color.gray1, in: RoundedRectangle(cornerRadius: 12))
            .accessibilityLabel(Text(Strings.HowTo.Send.word))
            issueText(for: .word)
        }
        .id(Self.anchor(.word))
    }

    private var bottomBar: some View {
        VStack(spacing: 12) {
            if let issue = state.issue, issue.isGeneral {
                Text(verbatim: issue.message)
                    .font(.appleMedium(size: 13))
                    .foregroundStyle(Color.optionRed)
            }
            Text(Strings.HowTo.Send.footnote)
                .font(.appleRegular(size: 12))
                .foregroundStyle(Color.gray4)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            SeepCTA(title: Strings.HowTo.Send.confirm, fillsWidth: true) {
                viewModel.send(.tapSend)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 12)
        .frame(maxWidth: SeepLayout.maxContentWidth)
        .frame(maxWidth: .infinity)
        .background(Color.gray2)
    }

    // MARK: 부품

    private func section<Content: View>(title: String, count: String? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 5) {
                Text(verbatim: title)
                    .font(.appleMedium(size: 14))
                    .foregroundStyle(Color.gray4)
                if let count {
                    Text(verbatim: count)
                        .font(.appleBold(size: 14))
                        .foregroundStyle(Color.gray5)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0) { content() }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.gray1, in: RoundedRectangle(cornerRadius: 12))
        }
    }

    @ViewBuilder
    private func issueText(for field: Field) -> some View {
        if state.issue == .forbidden(field) {
            Text(Strings.HowTo.Send.Error.forbidden)
                .font(.appleMedium(size: 12))
                .foregroundStyle(Color.optionRed)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 6)
        }
    }

    private static func anchor(_ field: Field) -> String {
        switch field {
        case .title: return "title"
        case .step(let id): return "step-" + id
        case .budget: return "budget"
        case .place: return "place"
        case .word: return "word"
        }
    }
}

private extension SendHowToSheetViewModel.Issue {
    /// 특정 줄이 아니라 버튼 위에 보이는 안내
    var isGeneral: Bool {
        if case .forbidden = self { return false }
        return true
    }
}

/// 상세 단계 아래 "어떻게 이뤘는지 보내기" 줄 (R-1). `DetailTogetherRow` 초대 줄과 같은 모양
struct DetailHowToRow: View {
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 8) {
                Text(verbatim: "💌")
                    .font(.system(size: 16))
                    .accessibilityHidden(true)
                Text(Strings.HowTo.Send.title)
                    .font(.appleMedium(size: 14))
                    .foregroundStyle(Color.seepBlue)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 채워진 작성 화면 맨 위 안내 (GH-221 R-12). `dday-blue-bg` 바탕
struct ReceivedHowToNotice: View {
    var body: some View {
        Text(Strings.HowTo.Received.notice)
            .font(.appleRegular(size: 14))
            .lineSpacing(4)
            .foregroundStyle(Color.gray5)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Color.ddayBlueBg, in: RoundedRectangle(cornerRadius: 12))
    }
}
