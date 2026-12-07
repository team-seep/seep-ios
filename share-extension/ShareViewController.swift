import SwiftUI
import UIKit
import UniformTypeIdentifiers
import WidgetKit

/// 공유 확장 "싶에 담기"의 진입점 (GH-130 R-9).
/// 시스템이 확장의 첫 화면으로 `UIViewController`를 요구해, R1 예외로 이 파일 하나에서만 `UIHostingController`로 SwiftUI 화면을 띄운다
/// (`AppDelegate`와 같은 성격). 화면 로직은 `ShareWishViewModel`에 있다
final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        let items = extensionContext?.inputItems.compactMap { $0 as? NSExtensionItem } ?? []
        Task { @MainActor in
            let content = await Self.loadContent(from: items)
            embed(content)
        }
    }

    private func embed(_ content: SharedContent) {
        let viewModel = ShareWishViewModel(config: .init(content: content))
        let root = ShareWishView(
            viewModel: viewModel,
            onCancel: { [weak self] in self?.cancel() },
            onComplete: { [weak self] in self?.complete() }
        )
        let host = UIHostingController(rootView: root)
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        host.didMove(toParent: self)
    }

    private func complete() {
        // 위젯도 새 위시를 바로 보이게 타임라인을 새로 고친다 (R-7)
        WidgetCenter.shared.reloadAllTimelines()
        extensionContext?.completeRequest(returningItems: nil)
    }

    private func cancel() {
        extensionContext?.cancelRequest(withError: NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError))
    }

    /// 첨부에서 URL·글자를 꺼낸다 (R-1). 이미지·파일은 활성화 규칙에서 이미 걸러진다
    private static func loadContent(from items: [NSExtensionItem]) async -> SharedContent {
        var urls: [URL] = []
        var texts: [String] = []
        for item in items {
            if let text = item.attributedContentText?.string { texts.append(text) }
            for provider in item.attachments ?? [] {
                if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier),
                   let url = await loadURL(from: provider) {
                    urls.append(url)
                } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
                          let text = await loadText(from: provider) {
                    texts.append(text)
                }
            }
        }
        return SharedContent(urls: urls, texts: texts)
    }

    private static func loadURL(from provider: NSItemProvider) async -> URL? {
        let item = try? await provider.loadItem(forTypeIdentifier: UTType.url.identifier)
        switch item {
        case let url as URL:
            return url
        case let data as Data:
            return URL(dataRepresentation: data, relativeTo: nil)
        case let text as String:
            return URL(string: text)
        default:
            return nil
        }
    }

    private static func loadText(from provider: NSItemProvider) async -> String? {
        let item = try? await provider.loadItem(forTypeIdentifier: UTType.plainText.identifier)
        switch item {
        case let text as String:
            return text
        case let data as Data:
            return String(data: data, encoding: .utf8)
        case let attributed as NSAttributedString:
            return attributed.string
        default:
            return nil
        }
    }
}
