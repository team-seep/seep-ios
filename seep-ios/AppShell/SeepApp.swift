import SwiftUI

/// 앱 진입점 (GH-64 A-1). Firebase·DB·알림 델리게이트는 `AppDelegate`가 맡는다
@main
struct SeepApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    /// 앱이 만들어질 때 바로 읽는다(DB 도 이때 열린다). 유닛 테스트 호스트로 뜰 때만 만들지 않는다
    private let environment = TestHost.isRunning ? nil : AppEnvironment.shared

    var body: some Scene {
        WindowGroup {
            if let environment {
                RootView()
                    .environment(environment.router)
                    .environment(environment.toastCenter)
                    .environment(environment.appLock)
            } else {
                Color.clear
            }
        }
    }
}
