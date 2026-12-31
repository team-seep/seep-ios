import WidgetKit

/// 홈 화면에 둔 사진 위젯 하나 (GH-216)
struct InstalledPhotoWidget: Equatable {
    /// 고른 싶. 시스템이 설정을 주지 않으면 nil
    let choice: PhotoWidgetChoice?
}

protocol InstalledPhotoWidgetProviding {
    /// 이 기기에 둔 사진 위젯. 알아내지 못하면 nil
    func installedPhotoWidgets() async -> [InstalledPhotoWidget]?
}

struct InstalledPhotoWidgetProvider: InstalledPhotoWidgetProviding {
    func installedPhotoWidgets() async -> [InstalledPhotoWidget]? {
        await withCheckedContinuation { continuation in
            WidgetCenter.shared.getCurrentConfigurations { result in
                guard case .success(let widgets) = result else { return continuation.resume(returning: nil) }
                continuation.resume(returning: widgets
                    .filter { $0.kind == WidgetKind.photo }
                    .map { InstalledPhotoWidget(choice: $0.widgetConfigurationIntent(of: PhotoWidgetIntent.self)?.choice) })
            }
        }
    }
}
