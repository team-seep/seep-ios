@testable import seep_ios

/// 기념일 알림 다시 맞추기 요청을 센다 (GH-131)
final class MockOnThisDayNotificationRefreshing: OnThisDayNotificationRefreshing {
    private(set) var requestRefreshCallCount = 0

    func requestRefresh() {
        requestRefreshCallCount += 1
    }
}
