import SwiftUI

/// "영상에 넣을 것" 시트: 값이 있는 항목 스위치 + "영상 보내기". 만드는 동안은 진행률과 "취소" (GH-212 R-10, R-11)
struct EndingCreditsVideoSheet: View {
    let viewModel: EndingCreditsVideoViewModel
    @Environment(ToastCenter.self) private var toastCenter: ToastCenter?
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Strings.EndingCredits.Video.title)
                .font(.appleBold(size: 20))
                .foregroundStyle(Color.gray5)
                .accessibilityAddTraits(.isHeader)
            // 기록이 거의 없는 싶은 고를 것이 없다 (R-5)
            if !viewModel.state.options.isEmpty {
                Text(Strings.EndingCredits.Video.caption)
                    .font(.appleMedium(size: 14))
                    .foregroundStyle(Color.gray4)
                    .padding(.top, 6)
            }
            VStack(spacing: 0) {
                ForEach(viewModel.state.options) { option in
                    row(option)
                }
            }
            .disabled(viewModel.state.progress != nil)
            .padding(.top, 12)
            footer
                .padding(.top, 20)
        }
        .padding(.horizontal, 24)
        .padding(.top, 28)
        .padding(.bottom, 12)
        // 시스템 반투명 바탕은 뒤의 어두운 크레딧이 비쳐 라이트 모드에서 글이 읽히지 않는다
        .presentationBackground(Color.gray1)
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background: viewModel.send(.enteredBackground)
            case .active: viewModel.send(.becameActive)
            default: break
            }
        }
        .onChange(of: viewModel.route) { _, route in handle(route) }
    }

    private func row(_ option: EndingCreditsVideoViewModel.Option) -> some View {
        Toggle(isOn: Binding(
            get: { option.isIncluded },
            set: { viewModel.send(.setIncluded(option.item, $0)) }
        )) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: option.title)
                    .font(.appleMedium(size: 16))
                    .foregroundStyle(Color.gray5)
                if let detail = option.detail {
                    Text(verbatim: detail)
                        .font(.appleMedium(size: 12))
                        .foregroundStyle(Color.gray4)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .tint(Color.seepBlue)
        .frame(minHeight: 52)
    }

    @ViewBuilder
    private var footer: some View {
        if let progress = viewModel.state.progress {
            VStack(spacing: 4) {
                ProgressView(value: progress) {
                    Text(Strings.EndingCredits.Video.makingFormat(Int(progress * 100)))
                        .font(.appleMedium(size: 14))
                        .foregroundStyle(Color.gray4)
                        .monospacedDigit()
                }
                .tint(Color.seepBlue)
                Button {
                    viewModel.send(.tapCancel)
                } label: {
                    Text(Strings.EndingCredits.Video.cancel)
                        .font(.appleBold(size: 14))
                        .foregroundStyle(Color.gray4)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        } else {
            SeepCTA(title: Strings.EndingCredits.Video.send, fillsWidth: true) { viewModel.send(.tapSend) }
        }
    }

    private func handle(_ route: EndingCreditsVideoViewModel.Route?) {
        guard let route else { return }
        switch route {
        case .share(let url):
            SystemShareSheet.present(url: url)
        case .toast(let message):
            toastCenter?.show(message)
        }
        viewModel.send(.routeHandled)
    }
}
