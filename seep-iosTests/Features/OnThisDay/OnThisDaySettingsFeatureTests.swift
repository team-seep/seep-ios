import XCTest

@testable import seep_ios

/// 설정 "그날의 싶 알림" 켬/끔 (GH-131 R-8, TC-8, TC-13)
final class OnThisDaySettingsFeatureTests: ViewModelTestCase {
    private var preference: Preference!
    private var refresher: MockOnThisDayNotificationRefreshing!

    override func setUp() {
        super.setUp()
        preference = Preference(name: "test-gh131-settings")
        refresher = MockOnThisDayNotificationRefreshing()
    }

    override func tearDown() {
        preference = nil
        refresher = nil
        super.tearDown()
    }

    private func makeSut() -> SettingsViewModel {
        SettingsViewModel(dependency: .init(
            preference: preference,
            authenticationManager: MockAuthenticationManager(),
            notificationManager: MockNotificationManager(),
            logManager: logManager,
            deviceInfo: DeviceInfo(appVersion: "2.12.0", osVersion: "26.0", deviceModel: "iPhone17,1"),
            onThisDayNotification: refresher
        ))
    }

    // MARK: TC-8

    func test_GH131_TC8_잠금과알림그룹에_그날의싶알림스위치가기본켬으로있다() {
        // Given / When
        let sut = makeSut()

        // Then
        XCTAssertEqual(sut.state.groups.first?.rows.last, .onThisDayNotification(isOn: true))
        XCTAssertEqual(Strings.Settings.OnThisDay.title, "그날의 싶 알림")
    }

    func test_GH131_TC8_스위치를끄면_설정에저장하고_기념일알림다시맞추기를요청한다() {
        // Given
        let sut = makeSut()

        // When
        sut.send(.setOnThisDayNotification(false))

        // Then
        XCTAssertFalse(preference.isOnThisDayNotificationOn)
        XCTAssertFalse(sut.state.isOnThisDayNotificationOn)
        XCTAssertEqual(sut.state.groups.first?.rows.last, .onThisDayNotification(isOn: false))
        XCTAssertEqual(refresher.requestRefreshCallCount, 1)
    }

    // MARK: TC-13

    func test_GH131_TC13_스위치를바꾸면_on_this_day_notification_setting클릭로그가is_on과함께1건간다() {
        // Given
        let sut = makeSut()

        // When: 끄고, 같은 값을 다시 보내고(무시), 다시 켠다
        sut.send(.setOnThisDayNotification(false))
        sut.send(.setOnThisDayNotification(false))
        sut.send(.setOnThisDayNotification(true))

        // Then
        let events = clickEvents(objectId: .onThisDayNotificationSetting)
        XCTAssertEqual(events.count, 2)
        XCTAssertEqual(events.map { $0.screen }, [.settings, .settings])
        XCTAssertEqual(events.map { $0.extraParameters?[.isOn] as? Bool }, [false, true])
        XCTAssertEqual(events.first?.extraParameters?[.objectType] as? LogObjectType, .button)
        XCTAssertEqual(refresher.requestRefreshCallCount, 2)
    }
}
