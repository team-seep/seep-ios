import Foundation

/// 사진 위젯을 둔 기기 수를 본다. 위젯은 GA 를 못 보내 앱을 켤 때 하루 1번 보낸다 (GH-216 트래킹 이벤트)
struct PhotoWidgetUsageLog {
    var installedWidgets: InstalledPhotoWidgetProviding = InstalledPhotoWidgetProvider()
    var preference: Preference = .shared
    var logManager: LogManagerProtocol = LogManager.shared
    var now: () -> Date = Date.init

    @MainActor
    func sendIfNeeded() async {
        guard let count = await installedWidgets.installedPhotoWidgets()?.count, count > 0 else { return }
        let today = DisplayDate.fixed(now(), pattern: "yyyy-MM-dd")
        guard preference.photoWidgetInstalledLogDay != today else { return }
        preference.photoWidgetInstalledLogDay = today
        logManager.sendEvent(event: CustomEvent(
            screen: .appLaunch,
            name: .photoWidgetInstalled,
            extraParameters: [.count: count]
        ))
    }
}
