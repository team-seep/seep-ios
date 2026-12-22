import ImageIO
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// 사진 줄에 그릴 썸네일 하나 (GH-206 R-1)
struct WishPhotoTrayItem: Identifiable, Equatable {
    enum Source: Equatable {
        case file(URL)
        case photo(WishFormPhoto)
        /// 이름만 있고 파일은 아직 이 기기에 없다
        case pending
    }

    let id: String
    let source: Source

    static func items(_ draft: WishPhotoDraft, photoStorage: WishPhotoStorage) -> [WishPhotoTrayItem] {
        draft.photos.map { photo in
            switch photo.source {
            case .stored(let fileName):
                let url = photoStorage.photoURL(fileName: fileName)
                return WishPhotoTrayItem(id: photo.id, source: url.map { .file($0) } ?? .pending)
            case .picked:
                return WishPhotoTrayItem(id: photo.id, source: .photo(photo))
            }
        }
    }
}

/// 62pt 썸네일 줄: 대표 뱃지 · ✕ · 끝의 "＋ n장 더" 타일 · 길게 눌러 끌어 순서 바꾸기 (GH-206 R-1, R-3)
struct WishPhotoTray: View {
    enum Layout {
        static let tileSize: CGFloat = 62
        static let spacing: CGFloat = 8
        static let cornerRadius: CGFloat = 10
    }

    let items: [WishPhotoTrayItem]
    /// 고른 사진을 읽는 중이면 "＋" 자리에 진행 표시를 보인다
    let isLoading: Bool
    let onAdd: () -> Void
    let onRemove: (String) -> Void
    let onMove: (_ id: String, _ targetId: String) -> Void

    /// 끌고 있는 썸네일
    @State private var draggingId: String?

    private var remainingCount: Int { max(0, WishPhotoNames.maxCount - items.count) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal) {
                HStack(spacing: Layout.spacing) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        tile(item, index: index)
                    }
                    if remainingCount > 0 {
                        addTile
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            // 한 장이면 바꿀 순서도 대표 뱃지도 없다 (R-4)
            if items.count > 1 {
                Text(Strings.PhotoAlbum.reorderHint)
                    .font(.appleRegular(size: 12))
                    .foregroundStyle(Color.gray4)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: items.map(\.id))
    }

    private func tile(_ item: WishPhotoTrayItem, index: Int) -> some View {
        WishPhotoThumbnail(source: item.source, size: Layout.tileSize, cornerRadius: Layout.cornerRadius)
            .overlay(alignment: .bottomLeading) {
                if index == 0, items.count > 1 {
                    Text(Strings.PhotoAlbum.coverBadge)
                        .font(.appleBold(size: 10))
                        .foregroundStyle(Color.onAccent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 5))
                        .padding(5)
                }
            }
            .contentShape(.dragPreview, RoundedRectangle(cornerRadius: Layout.cornerRadius))
            .onDrag {
                draggingId = item.id
                // 문서의 글자 칸이 받지 않도록 글자가 아닌 앱 안 전용 데이터로 끈다
                let provider = NSItemProvider()
                provider.registerDataRepresentation(for: .data, visibility: .ownProcess) { completion in
                    completion(Data(item.id.utf8), nil)
                    return nil
                }
                return provider
            }
            .onDrop(of: [.data], delegate: WishPhotoDropDelegate(targetId: item.id, draggingId: $draggingId, onMove: onMove))
            .accessibilityElement()
            .accessibilityLabel(Text(accessibilityLabel(item, index: index)))
            .accessibilityActions {
                if index > 0 {
                    Button { onMove(item.id, items[0].id) } label: { Text(Strings.PhotoAlbum.makeCover) }
                }
            }
            .overlay(alignment: .topTrailing) {
                Button {
                    onRemove(item.id)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Color.onAccent)
                        .frame(width: 20, height: 20)
                        .background(Color.black.opacity(0.55), in: Circle())
                        .padding(4)
                        // 썸네일 안에서 누르기 쉽게 넓힌다
                        .padding([.leading, .bottom], 6)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(Strings.Detail.Photo.delete))
                .accessibilityValue(Text(accessibilityLabel(item, index: index)))
            }
    }

    private var addTile: some View {
        Button(action: onAdd) {
            VStack(spacing: 4) {
                if isLoading {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.seepBlue)
                }
                Text(Strings.PhotoAlbum.remainingFormat(remainingCount))
                    .font(.appleMedium(size: 11))
                    .foregroundStyle(Color.gray4)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 4)
            .frame(width: Layout.tileSize, height: Layout.tileSize)
            .overlay {
                RoundedRectangle(cornerRadius: Layout.cornerRadius)
                    .strokeBorder(Color.gray3, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(Strings.PhotoAlbum.add))
        .accessibilityValue(Text(Strings.PhotoAlbum.remainingFormat(remainingCount)))
    }

    private func accessibilityLabel(_ item: WishPhotoTrayItem, index: Int) -> String {
        if item.source == .pending { return Strings.PhotoAlbum.pending }
        return Strings.PhotoAlbum.positionAccessibilityFormat(index + 1, items.count)
    }
}

private struct WishPhotoDropDelegate: DropDelegate {
    let targetId: String
    @Binding var draggingId: String?
    let onMove: (String, String) -> Void

    /// 이 줄에서 끌기 시작한 썸네일이 있을 때만 받는다
    func validateDrop(info: DropInfo) -> Bool {
        draggingId != nil
    }

    func dropEntered(info: DropInfo) {
        guard let draggingId, draggingId != targetId else { return }
        onMove(draggingId, targetId)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        draggingId = nil
        return true
    }
}

/// 정사각 썸네일. 메인 스레드 밖에서 작게 디코딩하고, 아직 못 받은 사진은 사진 심볼을 보인다
struct WishPhotoThumbnail: View {
    let source: WishPhotoTrayItem.Source
    let size: CGFloat
    let cornerRadius: CGFloat

    @Environment(\.displayScale) private var displayScale
    @State private var image: CGImage?
    /// 파일은 있는데 깨져서 읽지 못했다
    @State private var isUnreadable = false

    var body: some View {
        Color.gray2
            .frame(width: size, height: size)
            .overlay {
                if let image {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .scaledToFill()
                        .allowsHitTesting(false)
                } else if source == .pending || isUnreadable {
                    Image(systemName: "photo")
                        .font(.system(size: size * 0.3))
                        .foregroundStyle(Color.gray3)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
            // 잘려 안 보이는 부분까지 누르는 자리·VoiceOver 틀에 들어가지 않게 한다 (GH-95)
            .contentShape([.interaction, .accessibility], RoundedRectangle(cornerRadius: cornerRadius))
            .task(id: source) {
                // 가로세로 비가 큰 사진도 정사각을 채우도록 넉넉히 읽는다
                let pixelSize = Int(size * displayScale * 2)
                switch source {
                case .file(let url): image = await WishPhotoDecoder.image(url: url, maxPixelSize: pixelSize)
                case .photo(let photo): image = await WishPhotoDecoder.image(photo: photo, maxPixelSize: pixelSize)
                case .pending: image = nil
                }
                isUnreadable = image == nil && !Task.isCancelled
            }
    }
}

/// 여러 장을 한꺼번에 그려도 화면이 멈추지 않게 메인 스레드 밖에서 디코딩한다
enum WishPhotoDecoder {
    /// 이보다 큰 원본(RAW·4800만 화소)은 줄여 들고 있는다. 저장할 때까지 10장을 메모리에 두기 때문이다
    static let maxOriginalBytes = 4_000_000
    /// 줄인 사진의 긴 변. 세로로 긴 캡처는 글자를 읽을 수 있게 더 남긴다 (GH-144)
    static let reducedPixelSize = 3000

    /// 큰 원본만 줄인다. 줄이지 못하면 원본을 그대로 돌려준다
    static func reduced(_ data: Data) async -> Data {
        guard data.count > maxOriginalBytes else { return data }
        return await Task.detached(priority: .userInitiated) {
            guard let full = CGImageSourceCreateWithData(data as CFData, nil)
                .flatMap({ CGImageSourceCopyPropertiesAtIndex($0, 0, nil) as? [CFString: Any] }) else { return data }
            let textPixelSize = PhotoTextRecognizer.thumbnailMaxPixelSize(
                width: full[kCGImagePropertyPixelWidth] as? Int ?? 0,
                height: full[kCGImagePropertyPixelHeight] as? Int ?? 0
            )
            let pixelSize = max(reducedPixelSize, textPixelSize)
            guard let image = DetailImageDecoder.cgImage(data: data, maxPixelSize: pixelSize) else { return data }
            let output = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else {
                return data
            }
            CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
            guard CGImageDestinationFinalize(destination), output.length < data.count else { return data }
            return output as Data
        }.value
    }

    static func image(url: URL, maxPixelSize: Int = 1600) async -> CGImage? {
        await Task.detached(priority: .userInitiated) {
            DetailImageDecoder.cgImage(url: url, maxPixelSize: maxPixelSize)
        }.value
    }

    static func image(photo: WishFormPhoto, maxPixelSize: Int) async -> CGImage? {
        guard case .picked(let data) = photo.source else { return nil }
        return await Task.detached(priority: .userInitiated) {
            DetailImageDecoder.cgImage(data: data, maxPixelSize: maxPixelSize)
        }.value
    }
}

extension Array where Element == PhotosPickerItem {
    /// 고른 순서대로 원본을 읽는다. 못 읽은 사진은 빼고, 하나라도 빠졌는지 알려 준다
    func loadImages() async -> (images: [Data], hasFailure: Bool) {
        var images: [Data] = []
        for item in self {
            if let data = try? await item.loadTransferable(type: Data.self) {
                images.append(await WishPhotoDecoder.reduced(data))
            }
        }
        return (images, images.count < count)
    }
}

extension View {
    /// 남은 장수까지 고르는 사진 고르기 (GH-206 R-2). 읽지 못한 사진이 있으면 `onFailure`도 부른다
    func wishPhotosPicker(
        isPresented: Binding<Bool>,
        remainingCount: Int,
        onLoading: @escaping (Bool) -> Void = { _ in },
        onPick: @escaping ([Data]) -> Void,
        onFailure: @escaping () -> Void
    ) -> some View {
        modifier(WishPhotosPickerModifier(
            isPresented: isPresented,
            remainingCount: remainingCount,
            onLoading: onLoading,
            onPick: onPick,
            onFailure: onFailure
        ))
    }
}

private struct WishPhotosPickerModifier: ViewModifier {
    @Binding var isPresented: Bool
    let remainingCount: Int
    let onLoading: (Bool) -> Void
    let onPick: ([Data]) -> Void
    let onFailure: () -> Void
    @State private var items: [PhotosPickerItem] = []

    func body(content: Content) -> some View {
        content
            .photosPicker(
                isPresented: $isPresented,
                selection: $items,
                maxSelectionCount: max(1, remainingCount),
                selectionBehavior: .ordered,
                matching: .images
            )
            .onChange(of: items) { _, picked in
                guard !picked.isEmpty else { return }
                items = []
                onLoading(true)
                Task { @MainActor in
                    let result = await picked.loadImages()
                    onLoading(false)
                    if !result.images.isEmpty { onPick(result.images) }
                    if result.hasFailure { onFailure() }
                }
            }
    }
}
