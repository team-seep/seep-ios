import SwiftUI

/// "👥 지은과 같이 이루는 중"·"지은과 같이 이룬 싶"(GH-223) 칩 (GH-201, 디자인 After 3). `category-track` 바탕 + `seep-blue` Bold 13
struct DetailTogetherChip: View {
    let partnerName: String
    var isFinished = false

    var body: some View {
        HStack(spacing: 5) {
            Text(verbatim: "👥")
                .font(.system(size: 13))
                .accessibilityHidden(true)
            Text(verbatim: TogetherName.chip(partnerName, isFinished: isFinished))
                .font(.appleBold(size: 13))
                .foregroundStyle(Color.seepBlue)
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .frame(height: 30)
        .background(Color.categoryTrack, in: Capsule())
        .accessibilityElement(children: .combine)
    }
}

/// "지은님이 이뤘다고 했어요 · 나도 이뤘어요" (GH-201). 누르면 평소 이루기 흐름을 연다
struct DetailPartnerFinishedLine: View {
    let partnerName: String
    let onFinish: () -> Void

    var body: some View {
        TogetherLine(
            text: Strings.Together.Finished.lineFormat(TogetherName.display(partnerName)),
            actions: [.init(title: Strings.Together.Finished.meToo, action: onFinish)]
        )
    }
}

/// 단계 아래 초대 줄 (GH-201). 비회원은 안내 한 줄만 있고 누를 것이 없다
struct DetailTogetherRow: View {
    let row: DetailTogetherViewModel.Row
    let isWorking: Bool
    let onInvite: () -> Void
    let onResend: () -> Void
    let onCancel: () -> Void

    var body: some View {
        switch row {
        case .signIn:
            TogetherLine(text: Strings.Together.Row.signIn)
        case .invite:
            Button(action: onInvite) {
                HStack(spacing: 8) {
                    Text(verbatim: "👥")
                        .font(.system(size: 16))
                        .accessibilityHidden(true)
                    Text(Strings.Together.Row.invite)
                        .font(.appleMedium(size: 14))
                        .foregroundStyle(Color.seepBlue)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        case .inviting:
            TogetherLine(text: Strings.Together.Row.inviting, actions: [
                .init(title: Strings.Together.Row.resend, action: onResend),
                .init(title: Strings.Together.Row.cancel, action: onCancel)
            ])
            .disabled(isWorking)
        case .partnerLeft(let name):
            TogetherLine(
                text: name.map(Strings.Together.Row.leftFormat) ?? Strings.Together.Row.left,
                actions: [.init(title: Strings.Together.Row.reinvite, action: onResend)]
            )
            .disabled(isWorking)
        }
    }
}

/// `gray4` 글 뒤에 파란 글자 버튼이 이어지는 한 줄. 글이 길면 버튼이 아랫줄로 내려간다
private struct TogetherLine: View {
    struct Action: Identifiable {
        let title: String
        let action: () -> Void
        var id: String { title }
    }

    let text: String
    var actions: [Action] = []

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                message.fixedSize()
                buttons
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: 0) {
                message
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
                buttons
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }

    private var message: some View {
        HStack(spacing: 8) {
            Text(verbatim: "👥")
                .font(.system(size: 16))
                .accessibilityHidden(true)
            Text(verbatim: text)
                .font(.appleMedium(size: 14))
                .foregroundStyle(Color.gray4)
        }
    }

    private var buttons: some View {
        HStack(spacing: 14) {
            ForEach(actions) { item in
                TextActionButton(title: item.title, font: .appleBold(size: 14), action: item.action)
            }
        }
    }
}

/// '그만 같이 하기' 확인 시트 (GH-201): 제목 → 설명 → "이 사람의 초대 다시 받지 않기" 체크 → 확인 → 계속하기
struct LeaveTogetherSheet: View {
    let viewModel: DetailTogetherViewModel

    var body: some View {
        // 닫히는 동안에는 값이 없다. 마지막 모양을 그대로 그린다
        let sheet = viewModel.state.leaveSheet ?? .init(isWorking: true)
        VStack(alignment: .leading, spacing: 0) {
            Text(Strings.Together.Leave.title)
                .font(.appleBold(size: 20))
                .foregroundStyle(Color.gray5)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 28)
            Text(Strings.Together.Leave.message)
                .font(.appleRegular(size: 14))
                .lineSpacing(22 - 14 * 1.2)
                .foregroundStyle(Color.gray4)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            Button {
                viewModel.send(.toggleBlocksPartner)
            } label: {
                HStack(spacing: 10) {
                    (sheet.blocksPartner ? Assets.Icons.icCheckOn : Assets.Icons.icCheckOff).swiftUIImage
                        .resizable()
                        .foregroundStyle(Color.gray3)
                        .frame(width: 24, height: 24)
                    Text(Strings.Together.Leave.block)
                        .font(.appleMedium(size: 14))
                        .foregroundStyle(Color.gray5)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 52)
                .background(Color.gray2, in: RoundedRectangle(cornerRadius: 12))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(sheet.blocksPartner ? [.isButton, .isSelected] : .isButton)
            .padding(.top, 20)
            if let errorMessage = sheet.errorMessage {
                Text(verbatim: errorMessage)
                    .font(.appleMedium(size: 12))
                    .foregroundStyle(Color.optionRed)
                    .padding(.top, 10)
            }
            SeepCTA(title: Strings.Together.Leave.confirm, isEnabled: !sheet.isWorking, fillsWidth: true) {
                viewModel.send(.confirmLeave)
            }
            .padding(.top, 24)
            Button {
                viewModel.send(.dismissLeaveSheet)
            } label: {
                Text(Strings.Together.Leave.keep)
                    .font(.appleMedium(size: 14))
                    .foregroundStyle(Color.gray4)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(sheet.isWorking)
            .padding(.top, 6)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
        .interactiveDismissDisabled(sheet.isWorking)
    }
}

/// 상세의 같이 이루기 시트·공유·토스트. 화면 본문이 길어 나눴다 (R7)
struct DetailTogetherEvents: ViewModifier {
    let together: DetailTogetherViewModel?
    @State private var inviteSheet: InviteTogetherPresentation?
    @State private var leaveNoteSheet: LeaveNotePresentation?
    @Environment(ToastCenter.self) private var toastCenter: ToastCenter?
    @Environment(\.openURL) private var openURL

    func body(content: Content) -> some View {
        content
            .onChange(of: together?.route) { _, route in handle(route) }
            .seepSheet(item: $inviteSheet, onDismiss: { together?.send(.inviteSheetDismissed) }) { presentation in
                InviteTogetherSheet(viewModel: presentation.viewModel)
            }
            .seepSheet(item: $leaveNoteSheet) { presentation in
                LeaveNoteSheet(viewModel: presentation.viewModel)
            }
            .seepSheet(item: leaveSheetBinding) { _ in
                if let together { LeaveTogetherSheet(viewModel: together) }
            }
    }

    /// 체크를 켜면 값이 바뀌지만 `id`가 같아 시트는 다시 뜨지 않는다
    private var leaveSheetBinding: Binding<DetailTogetherViewModel.LeaveSheet?> {
        Binding(
            get: { together?.state.leaveSheet },
            set: { if $0 == nil { together?.send(.dismissLeaveSheet) } }
        )
    }

    private func handle(_ route: DetailTogetherViewModel.Route?) {
        guard let route else { return }
        switch route {
        case .inviteSheet(let presentation):
            inviteSheet = presentation
        case .leaveNoteSheet(let presentation):
            leaveNoteSheet = presentation
        case .share(let url):
            SystemShareSheet.present(url: url)
        case .toast(let message):
            toastCenter?.show(message)
        case .openURL(let url):
            openURL(url)
        }
        together?.send(.routeHandled)
    }
}
