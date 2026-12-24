import Foundation

/// 유닛 테스트의 호스트 앱으로 떴는지. 테스트 옆에서 앱 전체(Firebase·StoreKit·알림 권한·첫 화면·동기화)가 같이 뜨면
/// 과부하 러너에서 테스트가 약 10분씩 멈춘다. 그래서 호스트로 뜰 때는 이 초기화를 건너뛴다.
/// 배포 빌드(Release)에서는 언제나 false
enum TestHost {
    static let isRunning: Bool = {
        #if DEBUG
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        #else
        false
        #endif
    }()
}
