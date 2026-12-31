import CoreGraphics
import Foundation
import ImageIO

/// 사진 위젯이 읽는 작은 사본 폴더. 위젯은 앱 컨테이너의 원본을 못 읽어 App Group 에 둔다 (GH-216 R-11).
/// 사본 이름은 원본과 같다 — 사진을 바꾸면 이름도 바뀌어 옛 사본을 보일 일이 없다. 앱·위젯 두 타깃에 들어간다
final class WidgetPhotoStore {
    static let shared = WidgetPhotoStore()

    /// 긴 변. 위젯 메모리 한도(약 30MB) 안에서 중형 위젯을 채울 크기 (R-11)
    static let maxPixelSize = 800
    static let compressionQuality: CGFloat = 0.8

    private let directory: URL?
    private let fileManager: FileManager

    init(directory: URL? = WidgetPhotoStore.defaultDirectory, fileManager: FileManager = .default) {
        self.directory = directory
        self.fileManager = fileManager
    }

    /// 개발 앱·운영 앱이 같은 App Group 을 쓰므로 폴더를 나눈다 (R-11)
    static var defaultDirectory: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: AppDatabase.appGroupIdentifier)?
            .appendingPathComponent("WidgetPhotos-\(Bundle.appGroupKeySuffix)", isDirectory: true)
    }

    func contains(_ fileName: String) -> Bool {
        guard let url = fileURL(fileName) else { return false }
        return fileManager.fileExists(atPath: url.path)
    }

    var fileNames: Set<String> {
        guard let directory else { return [] }
        return Set((try? fileManager.contentsOfDirectory(atPath: directory.path)) ?? [])
    }

    func image(_ fileName: String) -> CGImage? {
        guard let url = fileURL(fileName), let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    /// 위젯 편집 목록의 작은 그림
    func thumbnailData(_ fileName: String, maxPixelSize: Int) -> Data? {
        fileURL(fileName).flatMap {
            PhotoDownsampler.jpegData(
                contentsOf: $0,
                maxPixelSize: maxPixelSize,
                compressionQuality: Self.compressionQuality,
                cropsToSquare: true
            )
        }
    }

    /// 원본에서 사본을 만든다. 위젯이 쓰다 만 파일을 읽지 않게 한 번에 바꿔 넣는다
    func makeCopy(of original: URL, fileName: String) -> Bool {
        guard let directory, let url = fileURL(fileName),
              let data = PhotoDownsampler.jpegData(
                contentsOf: original,
                maxPixelSize: Self.maxPixelSize,
                compressionQuality: Self.compressionQuality
              ) else { return false }
        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    func remove(_ fileName: String) {
        guard let url = fileURL(fileName) else { return }
        try? fileManager.removeItem(at: url)
    }

    func removeAll() {
        fileNames.forEach(remove)
    }

    private func fileURL(_ fileName: String) -> URL? {
        guard !fileName.isEmpty, !fileName.contains("/") else { return nil }
        return directory?.appendingPathComponent(fileName, isDirectory: false)
    }
}
