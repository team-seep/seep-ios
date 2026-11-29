import XCTest

@testable import seep_ios

/// App Store 인앱 이벤트 링크 → 챌린지 화면 (GH-166 R-13 ~ R-16, TC-25). 로그 규칙은 `RootView`와 같다
final class NewYearChallengeDeepLinkTests: ViewModelTestCase {
    private var preference: Preference!
    private var router: AppRouter!
    private var activeChallenge: NewYearChallenge?

    private let link = "seep-dev://challenge?source=app_event"

    override func setUp() {
        super.setUp()
        preference = Preference(name: "test.gh166.deepLink")
        preference.reservedDeepLink = ""
        activeChallenge = NewYearChallengeFixture.challenge
        router = AppRouter(dependency: .init(
            wishRepository: MockWishRepository(),
            deepLinkStore: preference,
            activeNewYearChallenge: { [unowned self] in self.activeChallenge }
        ))
    }

    override func tearDown() {
        router = nil
        preference = nil
        super.tearDown()
    }

    private func open(_ string: String) {
        guard let url = URL(string: string) else { return XCTFail("URL 이 아니다: \(string)") }
        log(router.open(url: url))
    }

    private func log(_ deepLink: WidgetDeepLink?) {
        guard let deepLink, let event = deepLink.source?.clickEvent else { return }
        logManager.sendEvent(event: event)
    }

    private var eventClicks: [any LogEventType] {
        logManager.sentEvents.filter { $0.parameters[ParameterName.objectId.rawValue] as? String == "newyear_challenge_event" }
    }

    // MARK: GH-166 TC12

    func test_GH166_TC12_링크를읽으면_challenge_app_event이고_운영·개발스킴모두읽는다() {
        // When / Then
        XCTAssertEqual(WidgetDeepLink(string: "seep://challenge?source=app_event"), .challenge(source: .appEvent))
        XCTAssertEqual(WidgetDeepLink(string: link), .challenge(source: .appEvent))
        XCTAssertEqual(WidgetDeepLink(string: "seep://challenge"), .challenge(source: nil))
        XCTAssertNil(WidgetDeepLink(string: "seep://unknown"))
        XCTAssertNil(WidgetDeepLink(string: "other://challenge"))
        // 기존 위젯 링크는 그대로
        XCTAssertEqual(WidgetDeepLink(string: "widget://home"), .home(source: nil))
        XCTAssertEqual(WidgetDeepLink.challenge(source: .appEvent).url?.absoluteString, link)
    }

    func test_GH166_TC12_앱실행중링크를열면_싶탭에챌린지화면이열린다() {
        // Given
        router.mainDidAppear()
        router.select(.settings)

        // When
        open(link)

        // Then
        XCTAssertEqual(router.selectedTab, .wish)
        XCTAssertEqual(router.wishPath, [.newYearChallenge])
        XCTAssertEqual(preference.reservedDeepLink, "")
    }

    // MARK: GH-166 TC13

    func test_GH166_TC13_앱이꺼져있을때링크로실행하면_메인이뜬뒤챌린지화면이열린다() {
        // Given: 스플래시 중에 온 링크는 맡아 둔다
        open(link)
        XCTAssertTrue(router.wishPath.isEmpty)
        XCTAssertEqual(preference.reservedDeepLink, link)

        // When
        log(router.mainDidAppear())

        // Then
        XCTAssertEqual(router.wishPath, [.newYearChallenge])
        XCTAssertEqual(preference.reservedDeepLink, "")
        XCTAssertEqual(eventClicks.count, 1)
    }

    func test_GH166_TC13_처음설치라RemoteConfig적용전이면_적용을마친뒤챌린지화면이열린다() {
        // Given: 적용 전이라 꺼져 보인다
        activeChallenge = nil
        open(link)
        log(router.mainDidAppear())
        XCTAssertTrue(router.wishPath.isEmpty)

        // When: 적용을 마치니 켜져 있다
        activeChallenge = NewYearChallengeFixture.challenge
        let token = router.wishesChangedToken
        router.remoteConfigDidActivate()
        router.remoteConfigDidActivate()

        // Then: 한 번만 연다, 홈 카드도 다시 읽는다
        XCTAssertEqual(router.wishPath, [.newYearChallenge])
        XCTAssertEqual(router.wishesChangedToken, token + 2)
    }

    func test_GH166_TC13_적용전에다른화면으로옮겼거나_적용뒤에도꺼져있으면_끼어들지않는다() {
        // Given
        activeChallenge = nil
        router.mainDidAppear()
        open(link)

        // When: 그사이 위시 상세를 열었다
        router.push(.wishDetail(id: "wish-1", isFinished: false))
        activeChallenge = NewYearChallengeFixture.challenge
        router.remoteConfigDidActivate()

        // Then
        XCTAssertEqual(router.wishPath, [.wishDetail(id: "wish-1", isFinished: false)])

        // Given / When: 적용 뒤에도 꺼져 있다
        router.setPath([], for: .wish)
        activeChallenge = nil
        open(link)
        router.remoteConfigDidActivate()

        // Then
        XCTAssertTrue(router.wishPath.isEmpty)
    }

    func test_GH166_TC20_아이패드에서적용을기다리는동안위시를열었으면_적용뒤에도바꾸지않는다() {
        // Given
        router.setRegularLayout(true)
        router.mainDidAppear()
        activeChallenge = nil
        open(link)
        router.push(.wishDetail(id: "wish-1", isFinished: false))

        // When
        activeChallenge = NewYearChallengeFixture.challenge
        router.remoteConfigDidActivate()

        // Then
        XCTAssertEqual(router.padSelection, PadWishSelection(id: "wish-1", isFinished: false))
        XCTAssertFalse(router.padShowsNewYearChallenge)
    }

    // MARK: GH-166 TC14

    func test_GH166_TC14_기간밖이거나꺼져있으면_홈만열린다() {
        // Given
        activeChallenge = nil
        router.mainDidAppear()
        router.select(.finished)

        // When
        open(link)

        // Then
        XCTAssertEqual(router.selectedTab, .wish)
        XCTAssertTrue(router.wishPath.isEmpty)
    }

    // MARK: GH-166 TC15

    func test_GH166_TC15_다른시트가떠있으면_링크를버리고다음실행에도열리지않는다() {
        // Given
        router.mainDidAppear()
        router.modalDidAppear()

        // When
        open(link)
        router.modalDidDisappear()
        let nextLaunch = AppRouter(dependency: .init(
            wishRepository: MockWishRepository(),
            deepLinkStore: preference,
            activeNewYearChallenge: { NewYearChallengeFixture.challenge }
        ))
        nextLaunch.mainDidAppear()

        // Then
        XCTAssertTrue(router.wishPath.isEmpty)
        XCTAssertTrue(nextLaunch.wishPath.isEmpty)
        XCTAssertEqual(preference.reservedDeepLink, "")
        XCTAssertTrue(eventClicks.isEmpty)
    }

    // MARK: GH-166 TC20

    func test_GH166_TC20_아이패드에서링크를열면_싶섹션과상세열에챌린지화면이열린다() {
        // Given
        router.setRegularLayout(true)
        router.selectPadSection(.settings)
        router.mainDidAppear()

        // When
        open(link)

        // Then
        XCTAssertEqual(router.padSection, .category(router.homeCategory))
        XCTAssertTrue(router.padShowsNewYearChallenge)
        XCTAssertNil(router.padSelection)
        XCTAssertTrue(router.wishPath.isEmpty)
    }

    func test_GH166_TC20_아이패드에서카드를누르면_상세열에열고_위시를고르면위시상세로바뀐다() {
        // Given
        router.setRegularLayout(true)

        // When
        router.push(.newYearChallenge)
        let showsChallenge = router.padShowsNewYearChallenge
        router.push(.wishDetail(id: "wish-1", isFinished: false))

        // Then
        XCTAssertTrue(showsChallenge)
        XCTAssertFalse(router.padShowsNewYearChallenge)
        XCTAssertEqual(router.padSelection, PadWishSelection(id: "wish-1", isFinished: false))
    }

    func test_GH166_TC20_아이패드와아이폰을오가도_챌린지화면을잇는다() {
        // Given
        router.push(.newYearChallenge)

        // When
        router.setRegularLayout(true)
        let onPad = router.padShowsNewYearChallenge
        router.setRegularLayout(false)

        // Then
        XCTAssertTrue(onPad)
        XCTAssertEqual(router.wishPath, [.newYearChallenge])
        XCTAssertFalse(router.padShowsNewYearChallenge)
    }

    // MARK: GH-166 TC25

    func test_GH166_TC25_링크로열리면_app_store_event_banner_클릭1건() throws {
        // Given
        router.mainDidAppear()

        // When
        open(link)

        // Then
        XCTAssertEqual(eventClicks.count, 1)
        let event = try XCTUnwrap(eventClicks.first)
        XCTAssertEqual(event.name, .click)
        XCTAssertEqual(event.screen, .appStoreEvent)
        XCTAssertEqual(event.parameters["object_type"] as? String, "banner")
    }

    // MARK: GH-166 TC27

    func test_GH166_TC27_개발빌드Info_plist에_seep_dev스킴이등록돼있다() throws {
        // Given: 테스트는 Debug(개발 앱) 빌드에서 돈다. Release 는 빌드 설정 APP_URL_SCHEME=seep (project.yml)
        let types = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]])

        // When
        let schemes = types.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }

        // Then
        XCTAssertEqual(schemes, ["seep-dev"])
        XCTAssertEqual(WidgetDeepLink.appScheme, "seep-dev")
    }
}
