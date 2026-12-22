import SwiftUI

/// 상세 "사진" 섹션 본문 (GH-36, GH-59 R-6, GH-206 R-5): 16:9 사진(라운드 12). 두 장 이상이면 옆으로 넘기고 "2 / 4"·점을 보인다.
/// 없으면 파란 글자 "＋ 사진 붙이기" 한 줄 — 빈 자리는 이룬 싶 탭 상세에만 있다 (GH-61 R-9, R-12)
struct DetailPhotoBody: View {
    let photo: WishPhotoViewModel

    var body: some View {
        let state = photo.state
        if state.photos.count > 1 {
            VStack(spacing: 10) {
                TabView(selection: Binding(get: { state.selectedIndex }, set: { photo.send(.selectPage(index: $0)) })) {
                    ForEach(Array(state.photos.enumerated()), id: \.element.id) { index, item in
                        photoButton(item, label: Strings.PhotoAlbum.positionAccessibilityFormat(index + 1, state.photos.count))
                            .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(alignment: .topTrailing) {
                    Text(verbatim: "\(state.selectedIndex + 1) / \(state.photos.count)")
                        .font(.appleBold(size: 12))
                        .foregroundStyle(Color.onAccent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.black.opacity(0.55), in: Capsule())
                        .padding(10)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                dots(count: state.photos.count, selected: state.selectedIndex)
            }
        } else if let item = state.photos.first {
            photoButton(item, label: Strings.Detail.Photo.title)
        } else if photo.isEditable, state.isBusy {
            ProgressView()
        } else if photo.isEditable {
            // 파일이 없으면 빈 상태로 보여준다 (GH-36 R-7)
            TextActionButton(title: Strings.Detail.Photo.add) { photo.send(.tapAdd) }
        }
    }

    private func photoButton(_ item: WishPhotoItem, label: String) -> some View {
        Button {
            photo.send(.tapPhoto)
        } label: {
            PhotoFrame(url: item.url)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }

    private func dots(count: Int, selected: Int) -> some View {
        HStack(spacing: 5) {
            ForEach(0..<count, id: \.self) { index in
                Capsule()
                    .fill(index == selected ? Color.gray5 : Color.gray2_5)
                    .frame(width: index == selected ? 14 : 5, height: 5)
            }
        }
        .frame(maxWidth: .infinity)
        .animation(.easeInOut(duration: 0.2), value: selected)
        .accessibilityHidden(true)
    }
}

/// 16:9로 잘라 보여주는 사진
private struct PhotoFrame: View {
    let url: URL
    /// 부모가 다시 그려질 때마다 디코딩하지 않게 url 이 바뀔 때만 읽는다
    @State private var image: CGImage?
    /// 파일은 있는데 깨져서 읽지 못했다
    @State private var isUnreadable = false

    var body: some View {
        Color.gray2
            .aspectRatio(16 / 9, contentMode: .fit)
            .overlay {
                // scaledToFill 로 넘친 부분은 clipShape 로 안 보일 뿐 터치는 받는다.
                // 세로로 긴 사진이 위 섹션(일지·링크 등)의 버튼을 덮어 눌리지 않게 막는다 (GH-95)
                if let image {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .scaledToFill()
                        .allowsHitTesting(false)
                } else if isUnreadable {
                    Image(systemName: "photo")
                        .font(.system(size: 28))
                        .foregroundStyle(Color.gray3)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .contentShape(RoundedRectangle(cornerRadius: 12))
            .task(id: url) {
                image = await WishPhotoDecoder.image(url: url)
                isUnreadable = image == nil && !Task.isCancelled
            }
    }
}

/// 사진 섹션의 화면 전환: 사진 고르기 · 편집 시트 · 전체 화면 보기 · 오류 (GH-206 R-6, R-7)
struct DetailPhotoEvents: ViewModifier {
    let photo: WishPhotoViewModel?
    @Binding var errorMessage: String?
    @State private var isPickerPresented = false
    @State private var editSheet: WishPhotoEditViewModel?
    @State private var viewer: WishPhotoViewerViewModel?

    func body(content: Content) -> some View {
        content
            .onChange(of: photo?.route) { _, route in handle(route) }
            .wishPhotosPicker(
                isPresented: $isPickerPresented,
                remainingCount: photo?.remainingCount ?? 1,
                onLoading: { photo?.send(.loadingPhotos($0)) },
                onPick: { photo?.send(.pickPhotos($0)) },
                onFailure: { photo?.send(.pickFailed) }
            )
            .seepSheet(item: $editSheet) { WishPhotoEditSheet(viewModel: $0) }
            .seepFullScreenCover(item: $viewer) { WishPhotoViewer(viewModel: $0) }
    }

    private func handle(_ route: WishPhotoViewModel.Route?) {
        guard let route else { return }
        switch route {
        case .photoPicker:
            isPickerPresented = true
        case .edit(let viewModel):
            editSheet = viewModel
        case .viewer(let viewModel):
            viewer = viewModel
        case .errorAlert(let message):
            errorMessage = message
        }
        photo?.send(.routeHandled)
    }
}
