import SwiftUI
import WidgetKit

/// 스플래시 → 메인 전환, 토스트·앱 잠금 오버레이, 위젯 링크·생명주기를 받는 루트 (GH-64 A-1, A-8)
struct RootView: View {
    @Environment(AppRouter.self) private var router
    @Environment(ToastCenter.self) private var toastCenter
    @Environment(AppLockOverlayViewModel.self) private var appLock
    @Environment(\.scenePhase) private var scenePhase

    @State private var isSplashFinished = false
    /// 언어를 바꿔 메인을 다시 만들 때는 콜드 스타트 잠금·맡아 둔 링크 처리를 다시 하지 않는다
    @State private var hasMainAppeared = false
    /// 처음 활성화는 실행, 그다음은 포그라운드 동기화 (GH-93)
    @State private var hasBecomeActive = false
    /// 설정 "화면 모드". `Preference.appearance`가 같은 키에 쓴다 (GH-85 R-3)
    @AppStorage(AppAppearance.storageKey) private var appearanceRawValue = AppAppearance.system.rawValue
    /// 설정 "언어". 바뀌면 메인 화면을 새 언어로 다시 만든다 (GH-103 R-21). 위젯과 같이 쓰려고 App Group 에 둔다
    @AppStorage(AppLanguage.storageKey, store: UserDefaults(suiteName: AppDatabase.appGroupIdentifier))
    private var languageRawValue = ""

    var logManager: LogManagerProtocol = LogManager.shared

    var body: some View {
        ZStack {
            if isSplashFinished {
                MainLayoutView(onAppear: mainDidAppear)
                    // 문구는 화면을 그릴 때 읽으므로, 새로 만들면 열려 있던 탭·화면도 새 언어로 나온다
                    .id(languageRawValue)
                    .environment(\.locale, AppLanguage.shared.locale)
                    // 초대 링크 수락 화면 (GH-201)
                    .modifier(TogetherInvitePresenter())
                    .transition(.opacity)
            } else {
                SplashScreen {
                    withAnimation(.easeInOut(duration: 0.3)) {
                        isSplashFinished = true
                    }
                }
            }
        }
        .toastOverlay(toastCenter)
        .appLockOverlay()
        .preferredColorScheme(AppAppearance(rawValue: appearanceRawValue)?.colorScheme)
        .onOpenURL { url in
            log(router.open(url: url))
        }
        .onReceive(NotificationCenter.default.publisher(for: .remoteConfigDidActivate)) { _ in
            router.remoteConfigDidActivate()
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                appLock.send(.phaseChanged(.active))
                SyncScheduler.shared.appDidBecomeActive(isLaunch: !hasBecomeActive)
                // 공유 확장은 Firebase 를 띄우지 않아 쌓아 둔 로그를 앱이 대신 보낸다 (GH-130 트래킹 이벤트)
                PendingLogQueue.shared.flush(to: LogManager.shared)
                // 한 번 울려 사라진 근처 알림을 다시 건다. 앱을 열기 전까지는 같은 곳을 지나도 한 번만 온다 (GH-126 R-5)
                Task { await NearbyAlertScheduler.shared.rescheduleMissing() }
                // 지난 기념일을 흘려보내고 다음 기념일 날짜 3개로 다시 채운다. 동기화·위젯으로 바뀐 완료도 여기서 맞춘다 (GH-131 R-7)
                OnThisDayNotificationScheduler.shared.requestRefresh()
                // 사진 위젯용 사본을 맞추고(업데이트 뒤 첫 실행이면 모두 만든다) 위젯 수 로그를 하루 한 번 보낸다 (GH-216)
                WidgetPhotoSync.shared.appDidBecomeActive()
                Task { await PhotoWidgetUsageLog().sendIfNeeded() }
                hasBecomeActive = true
            case .inactive:
                appLock.send(.phaseChanged(.inactive))
            case .background:
                WidgetCenter.shared.reloadAllTimelines()
                // 앱 안에서 바꾼 소감·언어도 다음 기념일 알림 문구에 담기게 나가기 전에 한 번 더 맞춘다 (GH-131 R-6)
                OnThisDayNotificationScheduler.shared.requestRefresh()
                appLock.send(.phaseChanged(.background))
            @unknown default:
                break
            }
        }
    }

    private func mainDidAppear() {
        guard !hasMainAppeared else { return }
        hasMainAppeared = true
        // 콜드 스타트 잠금은 스플래시 다음, 메인이 뜨는 순간에 덮는다 (GH-46 R-5)
        appLock.send(.mainDidAppear)
        log(router.mainDidAppear())
        // 적용 알림이 구독 전에 지나갔으면(오프라인에서 바로 실패 등) 여기서 한 번 받는다 (GH-166 R-14)
        if RemoteConfigActivation.didActivate {
            router.remoteConfigDidActivate()
        }
    }

    /// 위젯은 GA 를 직접 보내지 못해, 링크로 화면을 옮겼을 때 앱이 클릭 로그를 남긴다 (GH-47, GH-49)
    private func log(_ deepLink: WidgetDeepLink?) {
        guard let deepLink else { return }
        if let event = deepLink.source?.clickEvent {
            logManager.sendEvent(event: event)
        }
        if let event = deepLink.writeIntentClickEvent {
            logManager.sendEvent(event: event)
        }
    }
}
