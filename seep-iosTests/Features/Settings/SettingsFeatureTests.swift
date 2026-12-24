import XCTest

@testable import seep_ios

final class MockPasteboard: PasteboardWriting {
    private(set) var copiedTexts: [String] = []

    func copy(_ text: String) {
        copiedTexts.append(text)
    }
}

/// 설정 탭 (GH-64 R-24 ~ R-29, GH-77)
final class SettingsFeatureTests: ViewModelTestCase {
    private var preference: Preference!
    private var authenticationManager: MockAuthenticationManager!
    private var notificationManager: MockNotificationManager!
    private var pasteboard: MockPasteboard!

    private let deviceInfo = DeviceInfo(appVersion: "2.5.0", osVersion: "18.1", deviceModel: "iPhone17,1")

    override func setUp() {
        super.setUp()
        preference = Preference(name: "test-gh64-settings")
        authenticationManager = MockAuthenticationManager()
        notificationManager = MockNotificationManager()
        pasteboard = MockPasteboard()
    }

    override func tearDown() {
        preference = nil
        authenticationManager = nil
        notificationManager = nil
        pasteboard = nil
        super.tearDown()
    }

    private func makeSut(
        appStoreID: String? = "1234567890",
        contactEmail: String? = "help@example.com",
        appLanguageCode: String = "ko"
    ) -> SettingsViewModel {
        SettingsViewModel(dependency: .init(
            preference: preference,
            authenticationManager: authenticationManager,
            notificationManager: notificationManager,
            logManager: logManager,
            deviceInfo: deviceInfo,
            appStoreID: appStoreID,
            contactEmail: contactEmail,
            pasteboard: pasteboard,
            appLanguageCode: { appLanguageCode },
            onThisDayNotification: MockOnThisDayNotificationRefreshing()
        ))
    }

    private func rows(_ sut: SettingsViewModel) -> [SettingsRow] {
        sut.state.groups.flatMap(\.rows)
    }

    // MARK: GH-64 TC14

    func test_GH64_TC14_잠금스위치를켜고인증에성공하면_잠금이켜진다() {
        // Given
        preference.isAppLockEnabled = false
        let sut = makeSut()
        authenticationManager.authenticateResult = true

        // When
        sut.send(.tapAppLock)
        let sheet = AppLockSheetViewModel(dependency: .init(
            preference: preference,
            authenticationManager: authenticationManager,
            logManager: logManager
        ))
        sheet.send(.tapConfirm)
        sut.send(.appLockSheetDismissed)

        // Then
        XCTAssertEqual(sut.route, .appLockSheet)
        XCTAssertTrue(preference.isAppLockEnabled)
        XCTAssertTrue(sut.state.isAppLockEnabled)
    }

    func test_GH64_TC14_인증을취소하면_스위치가꺼짐으로돌아온다() {
        // Given
        preference.isAppLockEnabled = false
        let sut = makeSut()
        authenticationManager.authenticateResult = false

        // When
        sut.send(.tapAppLock)
        let sheet = AppLockSheetViewModel(dependency: .init(
            preference: preference,
            authenticationManager: authenticationManager,
            logManager: logManager
        ))
        sheet.send(.tapConfirm)
        sut.send(.appLockSheetDismissed)

        // Then
        XCTAssertFalse(preference.isAppLockEnabled)
        XCTAssertFalse(sut.state.isAppLockEnabled)
        XCTAssertTrue(rows(sut).contains(.appLock(
            title: "Face ID로 잠그기",
            description: "앱을 열 때 Face ID나 기기 암호로 확인해요",
            isOn: false
        )))
    }

    // MARK: GH-64 TC15

    func test_GH64_TC15_알림권한이거부면_꺼짐이고_누르면시스템설정을연다() {
        // Given
        notificationManager.authorizationStatusResult = .denied
        let sut = makeSut()

        // When
        sut.send(.onAppear)

        // Then
        waitUntil { sut.state.notificationStatus == .denied }
        XCTAssertTrue(rows(sut).contains(.notification(status: .denied)))

        // When
        sut.send(.tapNotification)

        // Then
        XCTAssertEqual(sut.route, .openURL(URL(string: "app-settings:")!))
        XCTAssertEqual(clickEvents(objectId: .notificationSetting).count, 1)
    }

    func test_GH64_TC15_알림권한이허용이면_켜짐이고_다시보일때다시읽는다() {
        // Given
        notificationManager.authorizationStatusResult = .authorized
        let sut = makeSut()

        // When
        sut.send(.onAppear)
        waitUntil { sut.state.notificationStatus == .authorized }
        notificationManager.authorizationStatusResult = .denied
        sut.send(.onAppear)

        // Then
        waitUntil { sut.state.notificationStatus == .denied }
        XCTAssertEqual(notificationManager.authorizationStatusCallCount, 2)
    }

    // MARK: GH-64 TC16

    func test_GH64_TC16_홈보기방식에서그리드를고르면_저장되고줄값이바뀐다() {
        // Given
        preference.viewType = .list
        let sut = makeSut()

        // When
        sut.send(.tapViewType)
        let route = sut.route
        sut.send(.selectViewType(.grid))

        // Then
        XCTAssertEqual(route, .viewTypeDialog)
        XCTAssertEqual(preference.viewType, .grid)
        XCTAssertTrue(rows(sut).contains(.viewType(.grid)))
        XCTAssertEqual(clickEvents(objectId: .viewTypeSetting).count, 1)
    }

    // MARK: GH-64 TC17

    func test_GH64_TC17_생체인증종류에따라_잠금줄이름이바뀐다() {
        // Given / When / Then
        XCTAssertEqual(SettingsMenuBuilder.lockTitle(biometry: .faceID), "Face ID로 잠그기")
        XCTAssertEqual(SettingsMenuBuilder.lockTitle(biometry: .touchID), "Touch ID로 잠그기")
        XCTAssertEqual(SettingsMenuBuilder.lockTitle(biometry: .passcode), "암호로 잠그기")
    }

    func test_GH64_TC17_설정그룹은_잠금과알림_보기_바로적기_정보순서다() {
        // Given / When
        let groups = SettingsMenuBuilder.groups(
            biometry: .faceID,
            isAppLockEnabled: true,
            notificationStatus: .authorized,
            viewType: .list,
            version: "2.5.0"
        )

        // Then
        XCTAssertEqual(groups.map(\.title), ["잠금과 알림", "보기", "바로 적기", "정보"])
        XCTAssertEqual(groups[3].rows, [.rateApp, .contact, .privacyPolicy, .license, .version("2.5.0")])
    }

    // MARK: GH-64 TC18

    func test_GH64_TC18_메일앱을열수없으면_주소를복사하고_알려주는토스트를띄운다() {
        // Given
        let sut = makeSut()

        // When
        sut.send(.contactUnavailable)

        // Then: GH-77 R-3 — #64 R-28 대로 주소를 클립보드에 넣는다
        XCTAssertEqual(pasteboard.copiedTexts, ["help@example.com"])
        XCTAssertEqual(sut.route, .toast("메일 앱을 열 수 없어 주소를 복사했어요. help@example.com 로 보내주세요"))
    }

    // MARK: GH-77

    func test_GH77_TC1_기본설정에서앱평가하기를누르면_싶의리뷰쓰기를연다() {
        // Given
        let sut = SettingsViewModel(dependency: .init(
            preference: preference,
            authenticationManager: authenticationManager,
            notificationManager: notificationManager,
            logManager: logManager,
            deviceInfo: deviceInfo,
            pasteboard: pasteboard,
            onThisDayNotification: MockOnThisDayNotificationRefreshing()
        ))

        // When
        sut.send(.tapRateApp)

        // Then
        XCTAssertEqual(sut.route, .openURL(URL(string: "itms-apps://apps.apple.com/app/id1559479928?action=write-review")!))
        XCTAssertEqual(clickEvents(objectId: .rateApp).count, 1)
    }

    func test_GH77_TC2_기본설정에서문의하기를누르면_확정된주소로메일을연다() {
        // Given
        let sut = SettingsViewModel(dependency: .init(
            preference: preference,
            authenticationManager: authenticationManager,
            notificationManager: notificationManager,
            logManager: logManager,
            deviceInfo: deviceInfo,
            pasteboard: pasteboard,
            onThisDayNotification: MockOnThisDayNotificationRefreshing()
        ))

        // When
        sut.send(.tapContact)

        // Then
        guard case .openURL(let url) = sut.route,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return XCTFail("메일 Route 가 나와야 한다")
        }
        XCTAssertEqual(components.scheme, "mailto")
        XCTAssertEqual(components.path, "dbgustlr92@gmail.com")
        XCTAssertEqual(components.queryItems?.first { $0.name == "subject" }?.value, "[싶 문의]")
    }

    func test_GH77_TC4_앱id나메일주소가없으면_그줄을숨긴다() {
        // Given / When
        let noLinks = makeSut(appStoreID: nil, contactEmail: nil)
        let noMail = makeSut(appStoreID: "1559479928", contactEmail: "")

        // Then
        XCTAssertFalse(rows(noLinks).contains(.rateApp))
        XCTAssertFalse(rows(noLinks).contains(.contact))
        XCTAssertTrue(rows(noMail).contains(.rateApp))
        XCTAssertFalse(rows(noMail).contains(.contact))
    }

    func test_GH77_TC5_출시설정의앱id와문의주소는_비어있지않다() {
        // 비어 있으면 설정 줄이 숨거나 눌러도 반응이 없다 — 출시 전에 테스트로 막는다
        XCTAssertEqual(SettingsLinks.appStoreID, "1559479928")
        XCTAssertFalse((SettingsLinks.contactEmail ?? "").isEmpty)
    }

    // MARK: GH-64 TC19

    func test_GH64_TC19_안내와라이선스는_탭안에화면을쌓는다() {
        // Given
        let sut = makeSut()

        // When / Then
        sut.send(.tapWidgetGuide)
        XCTAssertEqual(sut.route, .push(.widgetGuide))
        sut.send(.tapControlGuide)
        XCTAssertEqual(sut.route, .push(.controlGuide))
        sut.send(.tapLicense)
        XCTAssertEqual(sut.route, .push(.license))
    }

    // MARK: GH-64 TC301

    func test_GH64_TC301_버전줄은_번들버전을보여주고_누를수없다() {
        // Given / When
        let sut = makeSut()

        // Then
        XCTAssertEqual(rows(sut).last, .version("2.5.0"))
    }

    // MARK: GH-64 TC302

    func test_GH64_TC302_문의하기는_제목과버전정보가들어간mailto를연다() throws {
        // Given
        let sut = makeSut()

        // When
        sut.send(.tapContact)

        // Then
        guard case .openURL(let url) = sut.route else { return XCTFail("메일 링크가 없다") }
        let components = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))
        XCTAssertEqual(components.scheme, "mailto")
        XCTAssertEqual(components.path, "help@example.com")
        let query = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(query["subject"], "[싶 문의]")
        XCTAssertTrue(query["body"]?.contains("앱 버전: 2.5.0") == true)
        XCTAssertTrue(query["body"]?.contains("iOS 버전: 18.1") == true)
        XCTAssertTrue(query["body"]?.contains("기기: iPhone17,1") == true)
        XCTAssertEqual(clickEvents(objectId: .contact).count, 1)
    }

    func test_GH64_TC302_문의주소가정해지지않았으면_링크를열지않는다() {
        // Given
        let sut = makeSut(contactEmail: nil)

        // When
        sut.send(.tapContact)

        // Then
        XCTAssertNil(sut.route)
    }

    func test_GH64_TC302_iOS버전문구는_패치가0이면뺀다() {
        // Given / When / Then
        XCTAssertEqual(DeviceInfo.osVersionText(OperatingSystemVersion(majorVersion: 18, minorVersion: 1, patchVersion: 0)), "18.1")
        XCTAssertEqual(DeviceInfo.osVersionText(OperatingSystemVersion(majorVersion: 18, minorVersion: 1, patchVersion: 2)), "18.1.2")
    }

    // MARK: GH-64 TC303

    func test_GH64_TC303_앱평가하기는_리뷰쓰기링크를열고_rate_app로그가간다() {
        // Given
        let sut = makeSut(appStoreID: "1234567890")

        // When
        sut.send(.tapRateApp)

        // Then
        XCTAssertEqual(sut.route, .openURL(URL(string: "itms-apps://apps.apple.com/app/id1234567890?action=write-review")!))
        XCTAssertEqual(clickEvents(objectId: .rateApp).count, 1)
    }

    // MARK: GH-64 TC304

    func test_GH64_TC304_설정항목을누르면_항목별클릭로그가1건씩간다() {
        // Given
        let sut = makeSut()
        let actions: [(SettingsViewModel.Action, LogObjectId)] = [
            (.tapAppLock, .appLock),
            (.tapNotification, .notificationSetting),
            (.tapViewType, .viewTypeSetting),
            (.tapWidgetGuide, .widgetGuide),
            (.tapControlGuide, .controlGuide),
            (.tapRateApp, .rateApp),
            (.tapContact, .contact),
            (.tapPrivacyPolicy, .privacyPolicy),
            (.tapLicense, .license)
        ]

        for (action, objectId) in actions {
            // When
            sut.send(action)
            sut.send(.routeHandled)

            // Then
            let events = clickEvents(objectId: objectId)
            XCTAssertEqual(events.count, 1, "\(objectId)")
            XCTAssertEqual(events.first?.screen, .settings)
        }
    }

    func test_GH64_TC304_잠금줄로그에는_누를때켜져있었는지가붙는다() {
        // Given
        preference.isAppLockEnabled = true
        let sut = makeSut()

        // When
        sut.send(.tapAppLock)

        // Then
        XCTAssertEqual(clickEvents(objectId: .appLock).first?.extraParameters?[.enabled] as? Bool, true)
    }

    // MARK: GH-145

    func test_GH145_TC4_정보섹션의처리방침을누르면_처리방침을열고_info클릭로그가간다() {
        // Given
        let sut = makeSut()

        // When
        sut.send(.tapPrivacyPolicy)

        // Then
        XCTAssertEqual(sut.route, .openURL(URL(string: "https://team-seep.github.io/seep-ios/privacy/")!))
        let clicks = clickEvents(objectId: .privacyPolicy)
        XCTAssertEqual(clicks.count, 1)
        XCTAssertEqual(clicks.first?.screen, .settings)
        XCTAssertEqual(clicks.first?.extraParameters?[.type] as? String, "info")
    }

    func test_GH145_TC5_처리방침줄은_앱id나문의주소가없어도_늘보인다() {
        // 정보 섹션은 로그인·sync_enabled 를 보지 않는다 — 링크 값이 비어 있는 설정에서도 줄이 남는지 본다
        // Given / When
        let noLinks = makeSut(appStoreID: nil, contactEmail: nil)

        // Then
        XCTAssertEqual(noLinks.state.groups.last?.rows, [.privacyPolicy, .license, .version("2.5.0")])
    }

    func test_GH145_TC6_앱언어가한국어면_한국어페이지_그밖이면_영어페이지다() {
        // Given / When / Then
        XCTAssertEqual(SettingsLinks.privacyPolicyURL(languageCode: "ko")?.absoluteString, "https://team-seep.github.io/seep-ios/privacy/")
        for code in ["en", "ja", "zh-Hans", "zh-Hant"] {
            XCTAssertEqual(
                SettingsLinks.privacyPolicyURL(languageCode: code)?.absoluteString,
                "https://team-seep.github.io/seep-ios/privacy/en/",
                code
            )
        }
    }

    func test_GH145_TC6_앱언어가일본어면_정보섹션도영어처리방침을연다() {
        // Given
        let sut = makeSut(appLanguageCode: "ja")

        // When
        sut.send(.tapPrivacyPolicy)

        // Then
        XCTAssertEqual(sut.route, .openURL(URL(string: "https://team-seep.github.io/seep-ios/privacy/en/")!))
    }
}
