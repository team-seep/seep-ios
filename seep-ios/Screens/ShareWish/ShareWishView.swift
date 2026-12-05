import SwiftUI

/// 공유 시트 "싶에 담기" (GH-130 R-2): 취소 · 제목 → 카테고리 트랙 → 이모지 + 제목 → (링크 카드 | 장소 카드) → 메모 → CTA.
/// 작성 문서와 같은 토큰·문구를 쓴다. 담으면 토스트를 0.8초 보여 준 뒤 닫는다 (R-7)
struct ShareWishView: View {
    /// 토스트를 보여 주는 시간 (R-7)
    static let toastDuration: Duration = .milliseconds(800)

    @State var viewModel: ShareWishViewModel
    /// 담지 않고 닫기
    let onCancel: () -> Void
    /// 담고 닫기
    let onComplete: () -> Void

    @State private var toast: String?
    @FocusState private var focusedField: Field?

    private enum Field {
        case title
        case memo
    }

    private var state: ShareWishViewModel.State { viewModel.state }
    private let categories: [Category] = [.wantToDo, .wantToGet, .wantToGo]

    var body: some View {
        VStack(spacing: 0) {
            header
            if state.isLocked {
                Spacer()
                ProgressView()
                Spacer()
            } else {
                content
            }
        }
        .background(Color.gray1)
        .overlay(alignment: .bottom) { toastView }
        .onAppear { viewModel.send(.onAppear) }
        .onChange(of: viewModel.route) { _, route in handle(route) }
    }

    // MARK: 머리

    private var header: some View {
        ZStack {
            Text(Strings.ShareExtension.title)
                .font(.appleBold(size: 17))
                .foregroundStyle(Color.gray5)
            HStack {
                Button {
                    viewModel.send(.tapCancel)
                } label: {
                    Text(Strings.commonCancel)
                        .font(.appleRegular(size: 16))
                        .foregroundStyle(Color.gray4)
                        .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                }
                .buttonStyle(.plain)
                Spacer()
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
    }

    // MARK: 본문

    private var content: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    categoryTrack
                    titleRow
                    if state.showsLinkCard {
                        section(title: Strings.Write.Link.title) {
                            WishFormLinkPreviewCard(preview: state.linkPreview)
                        }
                    }
                    if state.showsPlaceCard {
                        section(title: Strings.Detail.Place.title) { placeCard }
                    }
                    section(title: Strings.ShareExtension.memoTitle) { memoField }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
            .scrollDismissesKeyboard(.interactively)

            VStack(spacing: 8) {
                if let message = state.errorMessage {
                    Text(verbatim: message)
                        .font(.appleMedium(size: 13))
                        .foregroundStyle(Color.optionRed)
                }
                SeepCTA(title: state.saveTitle, isEnabled: state.canSave, fillsWidth: true) {
                    focusedField = nil
                    viewModel.send(.tapSave)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
        .frame(maxWidth: SeepLayout.maxContentWidth)
        .frame(maxWidth: .infinity)
    }

    private var categoryTrack: some View {
        CategoryTabs(
            titles: categories.map(Self.tabTitle),
            selectedIndex: Binding(
                get: { categories.firstIndex(of: state.category) ?? 0 },
                set: { viewModel.send(.selectCategory(categories[$0])) }
            )
        )
        .padding(4)
        .frame(maxWidth: .infinity)
        .background(Color.categoryTrack, in: Capsule())
    }

    private var titleRow: some View {
        HStack(spacing: 10) {
            Button {
                viewModel.send(.tapEmoji)
            } label: {
                Text(verbatim: state.emoji)
                    .font(.system(size: 30))
                    .frame(width: 56, height: 56)
                    .background(Color.gray2, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(Strings.WishForm.randomEmojiAccessibility))
            .accessibilityValue(Text(verbatim: state.emoji))

            TextField(
                "",
                text: Binding(get: { state.title }, set: { viewModel.send(.inputTitle($0)) }),
                prompt: Text(verbatim: state.titlePlaceholder).foregroundStyle(Color.gray3)
            )
            .font(.appleMedium(size: 17))
            .foregroundStyle(Color.gray5)
            .tint(Color.seepBlue)
            .submitLabel(.done)
            .focused($focusedField, equals: .title)
            .padding(.horizontal, 16)
            .frame(height: 56)
            .background(Color.gray2, in: RoundedRectangle(cornerRadius: 12))
            .accessibilityLabel(Text(Strings.writeHeaderTitle))
        }
    }

    @ViewBuilder
    private var placeCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "mappin.and.ellipse")
                .foregroundStyle(Color.optionRed)
                .frame(width: 24)
            if let place = state.place {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: place.name)
                        .font(.appleSemiBold(size: 16))
                        .foregroundStyle(Color.gray5)
                    if !place.address.isEmpty {
                        Text(verbatim: place.address)
                            .font(.appleRegular(size: 14))
                            .foregroundStyle(Color.gray4)
                    }
                }
            } else {
                ProgressView()
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(Color.gray2, in: RoundedRectangle(cornerRadius: 12))
    }

    private var memoField: some View {
        TextField(
            "",
            text: Binding(get: { state.memo }, set: { viewModel.send(.inputMemo($0)) }),
            prompt: Text(Strings.WishDocument.memoPlaceholder).foregroundStyle(Color.gray3),
            axis: .vertical
        )
        .font(.appleRegular(size: 16))
        .foregroundStyle(Color.gray5)
        .tint(Color.seepBlue)
        .lineLimit(1...4)
        .focused($focusedField, equals: .memo)
        .padding(16)
        .background(Color.gray2, in: RoundedRectangle(cornerRadius: 12))
    }

    private func section<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: title)
                .font(.appleBold(size: 14))
                .foregroundStyle(Color.gray5)
            content()
        }
    }

    // MARK: 토스트

    @ViewBuilder
    private var toastView: some View {
        if let toast {
            Text(verbatim: toast)
                .font(.appleBold(size: 15))
                .foregroundStyle(Color.onAccent)
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                .background(Color.gray5.opacity(0.95), in: RoundedRectangle(cornerRadius: 8))
                .padding(.horizontal, 20)
                .padding(.bottom, 80)
                .transition(.opacity)
        }
    }

    // MARK: Route

    private func handle(_ route: ShareWishViewModel.Route?) {
        guard let route else { return }
        switch route {
        case .close:
            onCancel()
        case .complete(let message):
            withAnimation { toast = message }
            Task { @MainActor in
                try? await Task.sleep(for: Self.toastDuration)
                onComplete()
            }
        }
        viewModel.send(.routeHandled)
    }

    private static func tabTitle(_ category: Category) -> String {
        switch category {
        case .wantToDo: return Strings.commonCategoryWantToDo
        case .wantToGet: return Strings.commonCategoryWantToGet
        case .wantToGo: return Strings.commonCategoryWantToGo
        }
    }
}
