import SwiftUI

/// 시트 높이 규칙 (GH-64 A-5)
enum SeepSheetDetent: Equatable {
    /// 내용 높이에 맞춘다(PanModal 의 shortForm 처럼)
    case fitContent
    case medium
    case large
    case mediumLarge

    /// 인디케이터가 차지하는 위쪽 영역
    static let indicatorArea: CGFloat = 20

    /// 내용 높이로 detent 높이를 정한다. 소수점은 올려 내용이 잘리지 않게 한다 (TC-48)
    static func fitHeight(contentHeight: CGFloat) -> CGFloat {
        (contentHeight + indicatorArea).rounded(.up)
    }
}

/// 풀스크린 화면을 넓은 화면(아이패드 regular)에서 어떻게 띄울지 (GH-99 R-8, R-12)
enum SeepFullScreenStyle: Equatable {
    /// 어디서나 전체 화면 (연말 회고·사진 공유처럼 화면을 다 쓰는 것)
    case fullScreen
    /// regular 에서는 뒤가 보이는 가운데 큰 시트, compact 에서는 전체 화면 (작성·수정 문서)
    case pageSheetOnRegular
}

extension View {
    /// 앱의 모든 시트는 이 modifier 로만 띄운다 (R5, 린트 `no_raw_sheet`).
    /// 잠금 오버레이·인디케이터·높이 규칙을 붙이고, 떠 있는 동안 `AppRouter`에 알려 위젯 링크를 막는다
    func seepSheet<Item: Identifiable, Content: View>(
        item: Binding<Item?>,
        detent: SeepSheetDetent = .fitContent,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping (Item) -> Content
    ) -> some View {
        sheet(item: item, onDismiss: onDismiss) { item in
            content(item).modifier(SeepSheetContentModifier(detent: detent))
        }
    }

    func seepSheet<Content: View>(
        isPresented: Binding<Bool>,
        detent: SeepSheetDetent = .fitContent,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        sheet(isPresented: isPresented, onDismiss: onDismiss) {
            content().modifier(SeepSheetContentModifier(detent: detent))
        }
    }

    func seepFullScreenCover<Item: Identifiable, Content: View>(
        item: Binding<Item?>,
        style: SeepFullScreenStyle = .fullScreen,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping (Item) -> Content
    ) -> some View {
        modifier(SeepFullScreenModifier(item: item, style: style, onDismiss: onDismiss, cover: content))
    }

    /// 고르기만 하는 시트(정렬·카테고리 고르기)를 아이패드에서 누른 버튼에 붙여 띄운다 (GH-99 R-9).
    /// 이 modifier 는 버튼에 붙인다. compact 에서는 쓰지 않고 지금처럼 `seepSheet`로 띄운다
    func seepPopover<Content: View>(
        isPresented: Binding<Bool>,
        width: CGFloat = 320,
        arrowEdge: Edge = .top,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        popover(isPresented: isPresented, arrowEdge: arrowEdge) {
            content()
                .frame(width: width)
                // 팝오버는 내용의 고유 높이로 크기를 정한다. 없으면 높이 0 으로 뜬다
                .fixedSize(horizontal: false, vertical: true)
                .presentationCompactAdaptation(.popover)
                .modifier(SeepModalTrackingModifier())
                .appLockOverlay()
        }
    }
}

/// 두 presentation 을 늘 붙여 두고 바인딩만 나눠, size class 가 바뀌어도 화면이 다시 만들어지지 않게 한다
private struct SeepFullScreenModifier<Item: Identifiable, Cover: View>: ViewModifier {
    let item: Binding<Item?>
    let style: SeepFullScreenStyle
    let onDismiss: (() -> Void)?
    let cover: (Item) -> Cover

    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(ToastCenter.self) private var toastCenter: ToastCenter?

    func body(content: Content) -> some View {
        let usesPageSheet = style == .pageSheetOnRegular && sizeClass == .regular
        content
            .fullScreenCover(item: usesPageSheet ? .constant(nil) : item, onDismiss: onDismiss) { item in
                cover(item)
                    .modifier(SeepModalTrackingModifier())
                    // 루트 토스트는 전체 화면 뒤에 가려지므로 시트처럼 안에도 그린다 (GH-144: 적기 화면 토스트)
                    .modifier(OptionalToastOverlay(center: toastCenter))
                    .appLockOverlay()
            }
            .sheet(item: usesPageSheet ? item : .constant(nil), onDismiss: onDismiss) { item in
                cover(item)
                    .modifier(SeepModalTrackingModifier())
                    .modifier(OptionalToastOverlay(center: toastCenter))
                    .appLockOverlay()
                    .presentationSizing(.page)
                    // 작성 중인 문서를 밀어서 닫아 잃지 않게 한다. 닫기는 문서의 버튼으로만
                    .interactiveDismissDisabled()
            }
    }
}

/// 스크롤로 감싼 시트가 안쪽 내용의 높이를 알린다. 스크롤 뷰 자체의 높이는 시트 높이를 따라가서 재도 소용이 없다
private struct SeepSheetScrollContentHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

/// `fitContent` 시트의 내용이 화면보다 길어질 수 있을 때 쓴다. 들어가면 내용 높이의 시트, 넘치면 스크롤한다 (GH-223)
struct SeepSheetScrollView<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var contentHeight: CGFloat = 0

    var body: some View {
        ScrollView {
            content
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.height
                } action: { height in
                    contentHeight = height
                }
                // 스크롤하지 않는 시트는 내용이 가운데에 놓여 인디케이터 영역을 위아래로 나눠 갖는다. 같은 자리에 둔다
                .padding(.vertical, SeepSheetDetent.indicatorArea / 2)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .preference(key: SeepSheetScrollContentHeightKey.self, value: contentHeight)
    }
}

private struct SeepSheetContentModifier: ViewModifier {
    let detent: SeepSheetDetent
    @State private var measuredHeight: CGFloat = 0
    @State private var scrollContentHeight: CGFloat = 0
    private var contentHeight: CGFloat { scrollContentHeight > 0 ? scrollContentHeight : measuredHeight }
    @Environment(ToastCenter.self) private var toastCenter: ToastCenter?

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.height
            } action: { height in
                measuredHeight = height
            }
            .onPreferenceChange(SeepSheetScrollContentHeightKey.self) { height in
                scrollContentHeight = height
            }
            .presentationDetents(presentationDetents)
            // 아이패드(regular)는 detent 를 쓰지 않고 가운데 시트로 뜬다. fitContent 는 내용 높이에 맞춘 작은 시트로 (GH-99 R-9)
            .presentationSizing(.form.fitted(horizontal: false, vertical: detent == .fitContent))
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(20)
            .modifier(SeepModalTrackingModifier())
            // 루트 토스트는 시트 뒤에 가려지므로 시트 안에도 같은 토스트를 그린다
            .modifier(OptionalToastOverlay(center: toastCenter))
            .appLockOverlay()
    }

    private var presentationDetents: Set<PresentationDetent> {
        switch detent {
        case .fitContent:
            // 처음 그릴 때는 높이를 모르니 medium 으로 시작했다가 측정한 높이로 바꾼다
            return contentHeight > 0 ? [.height(SeepSheetDetent.fitHeight(contentHeight: contentHeight))] : [.medium]
        case .medium:
            return [.medium]
        case .large:
            return [.large]
        case .mediumLarge:
            return [.medium, .large]
        }
    }
}

/// 시트가 떠 있는 동안 `AppRouter.presentedModalCount`를 올려 둔다(GH-50 링크 무시 규칙)
private struct SeepModalTrackingModifier: ViewModifier {
    @Environment(AppRouter.self) private var router: AppRouter?
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        content
            .onAppear { router?.modalDidAppear() }
            .onDisappear { router?.modalDidDisappear() }
            // 단축어로 작성 화면을 맨 위에 띄울 때 떠 있는 시트를 모두 닫는다 (GH-49 R-12)
            .onChange(of: router?.dismissAllModalsToken) { _, _ in
                dismiss()
            }
    }
}

private struct OptionalToastOverlay: ViewModifier {
    let center: ToastCenter?

    func body(content: Content) -> some View {
        if let center {
            content.toastOverlay(center)
        } else {
            content
        }
    }
}
