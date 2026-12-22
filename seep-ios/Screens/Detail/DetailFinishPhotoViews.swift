import PhotosUI
import SwiftUI

/// 이룬 싶 상세 "담을 때 → 이룬 날" 섹션 (GH-153 R-6~R-8).
/// 이룬 날 사진이 있으면 두 칸(4:5, 라운드 12, 사이 10) + 캡션 + 기간 문장, 없으면 "＋ 이룬 날 사진 남기기" 한 줄
struct DetailFinishPhotoSection: View {
    let finishPhoto: WishFinishPhotoViewModel
    /// "담을 때" 사진이 여러 장이면 누를 때 모두 넘겨 본다 (GH-206 R-6)
    var onTapAlbum: (() -> Void)?

    private let spacing: CGFloat = 10

    var body: some View {
        let state = finishPhoto.state
        if finishPhoto.hasFinishPhoto {
            DocumentSection(
                title: Strings.Detail.FinishPhoto.title,
                actionTitle: state.isFinished ? Strings.Detail.Photo.change : nil,
                action: { finishPhoto.send(.tapChange) }
            ) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .top, spacing: spacing) {
                        column(
                            side: .before,
                            url: state.wishPhotoURL,
                            caption: Strings.Detail.FinishPhoto.before,
                            date: state.createdDateText,
                            emoji: state.emoji
                        )
                        column(
                            side: .after,
                            url: state.finishPhotoURL,
                            caption: Strings.Detail.FinishPhoto.after,
                            date: state.finishedDateText,
                            emoji: state.emoji
                        )
                    }
                    if let duration = state.duration {
                        Text(Self.attributed(duration))
                            .font(.appleRegular(size: 15))
                            .foregroundStyle(Color.gray5)
                    }
                }
            }
            .onAppear { finishPhoto.send(.onAppear) }
        } else if state.isFinished {
            TextActionButton(title: Strings.Detail.FinishPhoto.add) {
                finishPhoto.send(.tapAdd)
            }
        }
    }

    private func column(
        side: WishFinishPhotoViewModel.Side,
        url: URL?,
        caption: String,
        date: String,
        emoji: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                if side == .before, let onTapAlbum {
                    onTapAlbum()
                } else {
                    finishPhoto.send(.tapPhoto(side))
                }
            } label: {
                FinishPhotoTile(url: url, placeholder: side == .before ? .emoji(emoji) : .pending)
            }
            .buttonStyle(.plain)
            // 대표만 아직 못 받았어도 나머지 사진은 전체 화면으로 볼 수 있다 (GH-206 R-6)
            .disabled(url == nil && !(side == .before && onTapAlbum != nil))
            .accessibilityLabel(Text(Strings.Detail.FinishPhoto.tileAccessibilityFormat(caption, date)))
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: caption)
                    .font(.appleMedium(size: 12))
                    .foregroundStyle(Color.gray4)
                Text(verbatim: date)
                    .font(.appleMedium(size: 14))
                    .foregroundStyle(Color.gray5)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 기간만 seep-blue 굵게. 문장은 번역 키 하나로 만들고, 그 안에서 기간 범위만 찾아 꾸민다
    private static func attributed(_ duration: FinishDuration) -> AttributedString {
        var text = AttributedString(duration.text)
        if let period = duration.period, let range = text.range(of: period) {
            text[range].font = .appleBold(size: 15)
            text[range].foregroundColor = .seepBlue
        }
        return text
    }
}

/// 4:5 사진 칸. 담을 때 사진이 없으면 `gray2` 바탕에 위시 이모지를 크게(R-6), 이룬 날 사진을 아직 못 받았으면 사진 심볼을 보인다
private struct FinishPhotoTile: View {
    enum Placeholder {
        case emoji(String)
        case pending
    }

    let url: URL?
    let placeholder: Placeholder
    /// 부모가 다시 그려질 때마다 디코딩하지 않게 url 이 바뀔 때만 읽는다
    @State private var image: CGImage?

    var body: some View {
        Color.gray2
            .aspectRatio(4 / 5, contentMode: .fit)
            .overlay {
                if url != nil, let image {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .scaledToFill()
                        .allowsHitTesting(false)
                } else {
                    switch placeholder {
                    case .emoji(let emoji):
                        Text(verbatim: emoji)
                            .font(.system(size: 56))
                    case .pending:
                        Image(systemName: "photo")
                            .font(.system(size: 28))
                            .foregroundStyle(Color.gray3)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .contentShape(RoundedRectangle(cornerRadius: 12))
            .task(id: url) {
                image = url.flatMap { DetailImageDecoder.cgImage(url: $0, maxPixelSize: 900) }
            }
    }
}

/// 이룬 날 사진 섹션의 화면 전환: 바꾸기 선택지 · 사진 고르기 · 전체 화면 보기 · 오류 (GH-153 R-7)
struct DetailFinishPhotoEvents: ViewModifier {
    let finishPhoto: WishFinishPhotoViewModel?
    @Binding var errorMessage: String?
    @State private var isChangeMenuPresented = false
    @State private var isPickerPresented = false
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var viewerPhoto: ViewerPhoto?

    func body(content: Content) -> some View {
        content
            .onChange(of: finishPhoto?.route) { _, route in handle(route) }
            .onChange(of: pickedPhoto) { _, item in load(item) }
            .confirmationDialog("", isPresented: $isChangeMenuPresented, titleVisibility: .hidden) {
                Button {
                    finishPhoto?.send(.selectPickAnother)
                } label: {
                    Text(Strings.Detail.FinishPhoto.pickAnother)
                }
                Button(role: .destructive) {
                    finishPhoto?.send(.selectDelete)
                } label: {
                    Text(Strings.Detail.FinishPhoto.delete)
                }
                Button(role: .cancel) {} label: { Text(Strings.detailActionSheetCancel) }
            }
            .photosPicker(isPresented: $isPickerPresented, selection: $pickedPhoto, matching: .images)
            .seepFullScreenCover(item: $viewerPhoto) { photo in
                FinishPhotoViewer(url: photo.url)
            }
    }

    private func handle(_ route: WishFinishPhotoViewModel.Route?) {
        guard let route, let finishPhoto else { return }
        switch route {
        case .changeMenu:
            isChangeMenuPresented = true
        case .photoPicker:
            isPickerPresented = true
        case .viewer(let url):
            viewerPhoto = ViewerPhoto(url: url)
        case .errorAlert(let message):
            errorMessage = message
        }
        finishPhoto.send(.routeHandled)
    }

    /// 원본 데이터를 넘기고, 줄이기·저장은 저장소가 메인 스레드 밖에서 한다 (GH-36 R-3)
    private func load(_ item: PhotosPickerItem?) {
        guard let item else { return }
        pickedPhoto = nil
        Task { @MainActor in
            if let data = try? await item.loadTransferable(type: Data.self) {
                finishPhoto?.send(.pickPhoto(data))
            } else {
                finishPhoto?.send(.pickFailed)
            }
        }
    }
}

/// 전체 화면 사진 보기를 `seepFullScreenCover(item:)`로 띄우기 위한 감싸개
private struct ViewerPhoto: Identifiable {
    let url: URL
    var id: URL { url }
}

/// 사진 한 장을 검은 바탕에 화면에 맞춰 보여 준다 (R-7). 앱에 기존 사진 보기가 없어 새로 둔다
private struct FinishPhotoViewer: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss
    @State private var image: CGImage?

    var body: some View {
        ZStack(alignment: .topTrailing) {
            // 사진 보기는 라이트·다크와 상관없이 검은 바탕이 관례라 토큰(라이트/다크 쌍) 대신 고정색을 쓴다
            Color.black.ignoresSafeArea()
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityHidden(true)
            }
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.onAccent)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(Strings.Detail.FinishPhoto.viewerClose))
            .padding(.trailing, 12)
        }
        .task(id: url) {
            image = DetailImageDecoder.cgImage(url: url)
        }
    }
}
