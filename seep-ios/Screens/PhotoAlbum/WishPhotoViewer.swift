import SwiftUI

/// 전체 화면 사진 보기 (GH-206 R-6): 검은 바탕에 원본 비율, 옆으로 넘기기, "n / N", 썸네일 줄, ✕, ⋯ → 사진 앱에 저장
struct WishPhotoViewer: View {
    let viewModel: WishPhotoViewerViewModel

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(ToastCenter.self) private var toastCenter: ToastCenter?
    @State private var isDeniedAlertPresented = false

    private var state: WishPhotoViewerViewModel.State { viewModel.state }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            TabView(selection: Binding(get: { state.index }, set: { viewModel.send(.select(index: $0)) })) {
                ForEach(Array(state.photos.enumerated()), id: \.element.id) { index, photo in
                    WishPhotoViewerPage(url: photo.url)
                        .accessibilityLabel(Text(Strings.PhotoAlbum.positionAccessibilityFormat(index + 1, state.photos.count)))
                        .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            if state.photos.count > 1 {
                thumbnails
                Text(Strings.PhotoAlbum.viewerHint)
                    .font(.appleRegular(size: 12))
                    .foregroundStyle(Color.onAccent.opacity(0.6))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 14)
            }
        }
        // 사진 보기는 라이트·다크와 상관없이 검은 바탕이 관례라 토큰(라이트/다크 쌍) 대신 고정색을 쓴다 (GH-153 과 같음)
        .background(Color.black.ignoresSafeArea())
        // 검은 바탕이라 상태 바 글자도 밝게 보이게 한다
        .preferredColorScheme(.dark)
        .onChange(of: viewModel.route) { _, route in handle(route) }
        .alert(Text(Strings.PhotoAlbum.deniedMessage), isPresented: $isDeniedAlertPresented) {
            Button(role: .cancel) {} label: { Text(Strings.SharePhoto.alertCancel) }
            Button {
                // UIApplication.openSettingsURLString 과 같은 값 (UIKit 없이 앱 설정 열기)
                if let url = URL(string: "app-settings:") { openURL(url) }
            } label: { Text(Strings.SharePhoto.alertSettings) }
        }
    }

    private var topBar: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                barIcon("xmark")
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(Strings.Detail.FinishPhoto.viewerClose))
            Spacer()
            Menu {
                Button {
                    viewModel.send(.tapSave)
                } label: {
                    Label(Strings.PhotoAlbum.save, systemImage: "square.and.arrow.down")
                }
                .disabled(state.isSaving)
            } label: {
                barIcon("ellipsis")
            }
            .accessibilityLabel(Text(Strings.Detail.Nav.more))
        }
        .overlay {
            if state.photos.count > 1 {
                Text(verbatim: state.positionText)
                    .font(.appleBold(size: 16))
                    .foregroundStyle(Color.onAccent)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 52)
    }

    private func barIcon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(Color.onAccent)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }

    /// 지금 보는 사진이 가운데 오도록 따라 움직인다
    private var thumbnails: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(Array(state.photos.enumerated()), id: \.element.id) { index, photo in
                        thumbnail(photo, index: index)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
            .defaultScrollAnchor(.center, for: .alignment)
            .onChange(of: state.index, initial: true) { _, index in
                guard state.photos.indices.contains(index) else { return }
                withAnimation(.easeInOut(duration: 0.2)) { proxy.scrollTo(state.photos[index].id, anchor: .center) }
            }
        }
    }

    private func thumbnail(_ photo: WishPhotoItem, index: Int) -> some View {
        let isSelected = index == state.index
        return Button {
            withAnimation(.easeInOut(duration: 0.2)) { viewModel.send(.select(index: index)) }
        } label: {
            WishPhotoThumbnail(source: .file(photo.url), size: 48, cornerRadius: 8)
                .overlay {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 8).strokeBorder(Color.onAccent, lineWidth: 2)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(Strings.PhotoAlbum.positionAccessibilityFormat(index + 1, state.photos.count)))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func handle(_ route: WishPhotoViewerViewModel.Route?) {
        guard let route else { return }
        switch route {
        case .toast(let message):
            toastCenter?.show(message)
        case .permissionDeniedAlert:
            isDeniedAlertPresented = true
        }
        viewModel.send(.routeHandled)
    }
}

private struct WishPhotoViewerPage: View {
    let url: URL
    @State private var image: CGImage?
    /// 파일은 있는데 깨져서 읽지 못했다
    @State private var isUnreadable = false

    var body: some View {
        ZStack {
            Color.clear
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .scaledToFit()
            } else if isUnreadable {
                Image(systemName: "photo")
                    .font(.system(size: 40))
                    .foregroundStyle(Color.onAccent.opacity(0.6))
            }
        }
        .accessibilityElement()
        .task(id: url) {
            image = await WishPhotoDecoder.image(url: url)
            isUnreadable = image == nil && !Task.isCancelled
        }
    }
}
