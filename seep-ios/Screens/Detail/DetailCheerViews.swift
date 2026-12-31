import SwiftUI

/// 상세의 '응원' 섹션 (GH-196, 디자인 After 1): "응원 12 · 링크 보내기" → 종류별 수 → 안내 한 줄. 누가 보냈는지는 보이지 않는다
struct DetailCheerSection: View {
    let section: DetailCheerViewModel.Section
    let onShare: () -> Void

    var body: some View {
        DocumentSection(
            title: Strings.Cheer.Section.title,
            count: section.total > 0 ? String(section.total) : nil,
            actionTitle: Strings.Cheer.Sheet.confirm,
            action: onShare
        ) {
            VStack(alignment: .leading, spacing: 8) {
                if !section.counts.isEmpty {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 14) { counts.fixedSize() }
                        VStack(alignment: .leading, spacing: 4) { counts }
                    }
                }
                Text(verbatim: section.caption)
                    .font(.appleRegular(size: 12))
                    .foregroundStyle(Color.gray4)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var counts: some View {
        ForEach(section.counts) { item in
            HStack(spacing: 5) {
                Text(verbatim: item.title)
                    .font(.appleMedium(size: 14))
                    .foregroundStyle(Color.gray4)
                Text(item.count, format: .number)
                    .font(.appleBold(size: 14))
                    .foregroundStyle(Color.gray5)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

/// 상세의 응원 시트·공유·토스트. 화면 본문이 길어 나눴다 (R7)
struct DetailCheerEvents: ViewModifier {
    let cheer: DetailCheerViewModel?
    @State private var sheet: CheerLinkPresentation?
    @State private var errorMessage: String?
    @Environment(ToastCenter.self) private var toastCenter: ToastCenter?

    func body(content: Content) -> some View {
        content
            .onChange(of: cheer?.route) { _, route in handle(route) }
            .seepSheet(item: $sheet, onDismiss: { cheer?.send(.sheetDismissed) }) { presentation in
                CheerLinkSheet(viewModel: presentation.viewModel)
            }
            .alert(Text(verbatim: ""), isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button {} label: { Text(Strings.commonOk) }
            } message: {
                Text(verbatim: errorMessage ?? "")
            }
    }

    private func handle(_ route: DetailCheerViewModel.Route?) {
        guard let route else { return }
        switch route {
        case .linkSheet(let presentation):
            sheet = presentation
        case .share(let url):
            SystemShareSheet.present(url: url, message: Strings.Cheer.shareMessage)
        case .toast(let message):
            toastCenter?.show(message)
        case .errorAlert(let message):
            errorMessage = message
        }
        cheer?.send(.routeHandled)
    }
}
