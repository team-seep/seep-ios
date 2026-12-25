import SwiftUI

/// 초대 수락 화면 (GH-201, 디자인 After 2). `gray2` 바탕: ✕ → "{이름}님이 / **같이 이루자**고 해요" → 싶 카드 → 설명 카드 → 이름 칸 → 버튼
struct TogetherInviteScreen: View {
    @State private var viewModel: TogetherInviteViewModel
    @State private var isEditingName = false
    private static let nameFieldId = "name"
    @Environment(AppRouter.self) private var router
    @Environment(\.openURL) private var openURL

    init(token: String) {
        _viewModel = State(initialValue: TogetherInviteViewModel(config: .init(token: token)))
    }

    init(viewModel: TogetherInviteViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        VStack(spacing: 0) {
            closeButton
            switch viewModel.state.phase {
            case .loading:
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .invite(let invite):
                inviteContent(invite)
            case .signedOut(let invite):
                signedOutContent(invite)
            case .invalid:
                TogetherNoticeView(emoji: "🔗", title: Strings.Together.Accept.invalid, hint: Strings.Together.Accept.invalidHint)
            case .full:
                TogetherNoticeView(emoji: "👥", title: Strings.Together.Accept.full)
            case .own:
                TogetherNoticeView(emoji: "💌", title: Strings.Together.Accept.own, hint: Strings.Together.Accept.ownHint)
            case .unavailable:
                TogetherNoticeView(emoji: "🌙", title: Strings.Together.Accept.unavailable)
            case .loadFailed:
                TogetherNoticeView(
                    emoji: "📡",
                    title: Strings.Together.Accept.loadFailed,
                    hint: Strings.Together.Error.offline,
                    actionTitle: Strings.Together.Accept.retry,
                    action: { viewModel.send(.tapRetry) }
                )
            }
        }
        .frame(maxWidth: SeepLayout.maxContentWidth)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.gray2.ignoresSafeArea())
        .trackScreen(viewModel.screenName)
        .onAppear { viewModel.send(.onAppear) }
        .onChange(of: viewModel.route) { _, route in handle(route) }
    }

    private var closeButton: some View {
        HStack {
            Spacer()
            Button {
                viewModel.send(.tapClose)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Color.gray5)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(Strings.Together.Accept.close))
        }
        .padding(.horizontal, 8)
        .padding(.top, 8)
    }

    private func inviteContent(_ invite: TogetherInvite) -> some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        TogetherInviteHeader(invite: invite)
                        Text(Strings.Together.Accept.explanation)
                            .font(.appleRegular(size: 14))
                            .lineSpacing(22 - 14 * 1.2)
                            .foregroundStyle(Color.gray5)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                            .background(Color.gray1, in: RoundedRectangle(cornerRadius: 12))
                            .padding(.top, 12)
                        TogetherNameField(
                            label: Strings.Together.Accept.nameLabelFormat(TogetherName.display(invite.inviterName)),
                            text: Binding(get: { viewModel.state.name }, set: { viewModel.send(.inputName($0)) }),
                            errorMessage: viewModel.state.errorMessage,
                            background: .gray1,
                            onFocusChange: { isEditingName = $0 }
                        )
                        .padding(.top, 16)
                        .padding(.bottom, 20)
                        .id(Self.nameFieldId)
                    }
                    .padding(.horizontal, 20)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollDismissesKeyboard(.interactively)
                // 시스템은 커서까지만 올려 칸 아래와 오류가 버튼에 가린다. 키보드가 다 올라온 뒤 칸 전체를 보인다
                .task(id: "\(isEditingName)\(viewModel.state.errorMessage ?? "")") {
                    guard isEditingName else { return }
                    try? await Task.sleep(for: .milliseconds(350))
                    withAnimation { proxy.scrollTo(Self.nameFieldId, anchor: .bottom) }
                }
            }

            SeepCTA(title: Strings.Together.Accept.confirm, isEnabled: canAccept, fillsWidth: true) {
                viewModel.send(.tapAccept)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            // 키보드가 올라온 동안은 이름 칸과 오류가 가려지지 않게 접는다
            if !isEditingName { secondaryButtons }
        }
    }

    private var secondaryButtons: some View {
        VStack(spacing: 0) {
            Button {
                viewModel.send(.tapClose)
            } label: {
                Text(Strings.Together.Accept.decline)
                    .font(.appleMedium(size: 14))
                    .foregroundStyle(Color.gray4)
                    .frame(minWidth: 120, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button {
                viewModel.send(.tapReport)
            } label: {
                Text(Strings.Together.Menu.report)
                    .font(.appleRegular(size: 12))
                    .underline()
                    .foregroundStyle(Color.gray4)
                    .frame(minWidth: 88, minHeight: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.bottom, 4)
        }
    }

    private var canAccept: Bool {
        !viewModel.state.isWorking && TogetherText.cleanedName(viewModel.state.name) != nil
    }

    /// 팝업 없이 한 줄 안내와 "마이 탭으로"만 둔다
    private func signedOutContent(_ invite: TogetherInvite) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                TogetherInviteHeader(invite: invite)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 20)
            }
            .scrollBounceBehavior(.basedOnSize)
            Text(Strings.Together.Accept.signIn)
                .font(.appleMedium(size: 14))
                .foregroundStyle(Color.gray5)
                .padding(.bottom, 14)
            SeepCTA(title: Strings.Together.Accept.goToMy, fillsWidth: true) {
                viewModel.send(.tapGoToMy)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
    }

    private func handle(_ route: TogetherInviteViewModel.Route?) {
        guard let route else { return }
        switch route {
        case .close:
            router.togetherInvite = nil
        case .showWish(let id):
            router.showTogetherWish(id: id)
        case .goToMy:
            router.showSettingsForSignIn()
        case .openURL(let url):
            openURL(url)
        }
        viewModel.send(.routeHandled)
    }
}

/// 제목과 싶 카드. 초대 문서에 있는 값만 그린다
private struct TogetherInviteHeader: View {
    let invite: TogetherInvite

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(headline)
                .lineSpacing(9)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 12)
            VStack(alignment: .leading, spacing: 0) {
                if !invite.emoji.isEmpty {
                    Text(verbatim: invite.emoji)
                        .font(.system(size: 44))
                        .frame(height: 52)
                        .padding(.bottom, 10)
                        .accessibilityHidden(true)
                }
                Text(verbatim: invite.title)
                    .font(.appleBold(size: 20))
                    .foregroundStyle(Color.gray5)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 7) {
                    HomeDdayBadge(endDate: invite.endDate, deadlineKind: invite.deadlineKind)
                    Text(verbatim: metaText)
                        .font(.appleRegular(size: 14))
                        .foregroundStyle(Color.gray4)
                }
                .padding(.top, 10)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Color.gray1, in: RoundedRectangle(cornerRadius: 12))
            .padding(.top, 24)
        }
    }

    /// 이름과 "같이 이루자고 해요"는 Bold, 그중 "같이 이루자"는 `seep-blue`, 나머지는 Light
    private var headline: AttributedString {
        let name = TogetherName.display(invite.inviterName)
        var text = AttributedString(Strings.Together.Accept.headlineFormat(name))
        text.font = .appleLight(size: 24)
        text.foregroundColor = .gray5
        if let range = text.range(of: name) {
            text[range].font = .appleBold(size: 24)
        }
        if let range = text.range(of: Strings.Together.Accept.headlineBold, options: .backwards) {
            text[range].font = .appleBold(size: 24)
        }
        if let range = text.range(of: Strings.Together.Accept.headlineHighlight, options: .backwards) {
            text[range].foregroundColor = .seepBlue
        }
        return text
    }

    private var metaText: String {
        [invite.category.title, invite.stepCount > 0 ? Strings.Together.Accept.stepCountFormat(invite.stepCount) : nil]
            .compactMap { $0 }
            .joined(separator: " · ")
    }
}

/// 수락할 수 없는 초대의 안내
private struct TogetherNoticeView: View {
    let emoji: String
    let title: String
    var hint: String?
    var actionTitle: String?
    var action: () -> Void = {}

    var body: some View {
        VStack(spacing: 0) {
            Text(verbatim: emoji)
                .font(.system(size: 44))
                .accessibilityHidden(true)
            Text(verbatim: title)
                .font(.appleBold(size: 18))
                .foregroundStyle(Color.gray5)
                .multilineTextAlignment(.center)
                .padding(.top, 16)
            if let hint {
                Text(verbatim: hint)
                    .font(.appleMedium(size: 14))
                    .foregroundStyle(Color.gray4)
                    .multilineTextAlignment(.center)
                    .padding(.top, 8)
            }
            if let actionTitle {
                TextActionButton(title: actionTitle, font: .appleBold(size: 14), action: action)
                    .padding(.top, 12)
            }
        }
        .padding(.horizontal, 32)
        .padding(.bottom, 60)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// 어느 탭에 있든 초대 수락 화면을 띄운다. 아이폰·아이패드 루트가 같이 쓴다
struct TogetherInvitePresenter: ViewModifier {
    @Environment(AppRouter.self) private var router

    func body(content: Content) -> some View {
        @Bindable var router = router
        content
            .seepFullScreenCover(item: $router.togetherInvite, style: .pageSheetOnRegular) { invite in
                TogetherInviteScreen(token: invite.token)
            }
    }
}
