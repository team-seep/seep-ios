import XCTest

@testable import seep_ios

/// 공유 시트 "싶에 담기" (GH-130) — 분류·미리 채우기·저장·로그·잠금
final class ShareWishFeatureTests: ViewModelTestCase {
    private var repository: MockShareWishRepository!
    private var metadataProvider: MockLinkMetadataProvider!
    private var placeResolver: MockMapPlaceResolver!
    private var authenticationManager: MockAuthenticationManager!
    private var scheduler: ManualScheduler!
    private var isAppLockEnabled = false

    private let shoppingURL = URL(string: "https://shop.example.com/items/42")!
    private let seongsu = WishPlace(name: "성수 작은 책방", address: "서울 성동구 성수이로 00", latitude: 37.544, longitude: 127.055)

    override func setUp() {
        super.setUp()
        repository = MockShareWishRepository()
        metadataProvider = MockLinkMetadataProvider()
        placeResolver = MockMapPlaceResolver()
        authenticationManager = MockAuthenticationManager()
        scheduler = ManualScheduler()
        isAppLockEnabled = false
    }

    override func tearDown() {
        repository = nil
        metadataProvider = nil
        placeResolver = nil
        authenticationManager = nil
        scheduler = nil
        super.tearDown()
    }

    private func makeViewModel(urls: [URL] = [], texts: [String] = []) -> ShareWishViewModel {
        let scheduler = scheduler!
        return ShareWishViewModel(
            config: .init(content: SharedContent(urls: urls, texts: texts)),
            dependency: .init(
                repository: repository,
                linkMetadataProvider: metadataProvider,
                placeResolver: placeResolver,
                authenticationManager: authenticationManager,
                isAppLockEnabled: { [unowned self] in isAppLockEnabled },
                logManager: logManager,
                schedule: { scheduler.schedule($0, $1) },
                randomEmoji: { "🎁" },
                defaultCurrency: { "KRW" },
                now: { Date(timeIntervalSince1970: 1_800_000_000) }
            )
        )
    }

    private func events(_ name: EventName, objectId: LogObjectId) -> [any LogEventType] {
        logManager.sentEvents.filter { $0.name == name && ($0.extraParameters?[.objectId] as? LogObjectId) == objectId }
    }

    // MARK: TC-1

    func test_GH130_TC1_쇼핑URL을공유하면_갖고싶어요에_메타데이터제목과링크카드가채워진다() {
        // Given
        metadataProvider.fetchPreviewResult = LinkPreview(
            link: shoppingURL.absoluteString,
            title: "노이즈캔슬링 헤드폰 2세대 | 쇼핑몰",
            imageData: nil
        )
        let viewModel = makeViewModel(urls: [shoppingURL])

        // When
        viewModel.send(.onAppear)

        // Then
        XCTAssertEqual(viewModel.state.category, .wantToGet)
        XCTAssertEqual(viewModel.state.title, "노이즈캔슬링 헤드폰 2세대")
        XCTAssertEqual(metadataProvider.fetchedLinks, [shoppingURL.absoluteString])
        XCTAssertTrue(viewModel.state.showsLinkCard)
        guard case .loaded(let preview) = viewModel.state.linkPreview else {
            return XCTFail("링크 카드가 채워지지 않았다: \(viewModel.state.linkPreview)")
        }
        XCTAssertEqual(preview.domain, "shop.example.com")
    }

    func test_GH130_TC1_메타데이터제목이길면_작성문서처럼18자까지만채운다() {
        // Given
        metadataProvider.fetchPreviewResult = LinkPreview(
            link: shoppingURL.absoluteString,
            title: "아주아주아주아주 긴 상품 이름이 들어간 페이지 제목",
            imageData: nil
        )
        let viewModel = makeViewModel(urls: [shoppingURL])

        // When
        viewModel.send(.onAppear)

        // Then
        XCTAssertEqual(viewModel.state.title.count, ShareWishViewModel.titleMaxLength)
        XCTAssertEqual(ShareWishViewModel.titleMaxLength, WishFormViewModel.titleMaxLength)
    }

    // MARK: TC-2

    func test_GH130_TC2_Apple지도링크를공유하면_가고싶어요에_장소가채워진다() throws {
        // Given
        let url = try XCTUnwrap(URL(string: "https://maps.apple.com/?q=%EC%84%B1%EC%88%98%20%EC%9E%91%EC%9D%80%20%EC%B1%85%EB%B0%A9&ll=37.544,127.055"))
        placeResolver.result = seongsu
        let viewModel = makeViewModel(urls: [url])

        // When
        viewModel.send(.onAppear)
        viewModel.send(.tapSave)

        // Then
        XCTAssertEqual(viewModel.state.category, .wantToGo)
        XCTAssertEqual(placeResolver.queries, [MapPlaceQuery(name: "성수 작은 책방", latitude: 37.544, longitude: 127.055)])
        XCTAssertEqual(viewModel.state.place, seongsu)
        XCTAssertTrue(viewModel.state.showsPlaceCard)
        XCTAssertEqual(viewModel.state.title, "성수 작은 책방")
        XCTAssertEqual(repository.addedWishes.first?.place, seongsu)
        XCTAssertEqual(repository.addedWishes.first?.link, "")
    }

    func test_GH130_TC2_네이버지도공유글자를받으면_지도로분류하고_이름주소로장소를찾는다() {
        // Given
        let text = "[네이버 지도]\n성수 작은 책방\n서울 성동구 성수이로 00\nhttps://naver.me/abcd1234"

        // When
        let content = SharedContent(urls: [], texts: [text])

        // Then
        XCTAssertEqual(content.kind, .map)
        XCTAssertEqual(content.defaultCategory, .wantToGo)
        XCTAssertEqual(content.link, "https://naver.me/abcd1234")
        XCTAssertEqual(content.placeQuery, MapPlaceQuery(name: "성수 작은 책방", address: "서울 성동구 성수이로 00"))
    }

    func test_GH130_TC2_카카오맵공유는_머리말뒤이름을쓰고_지도호스트가아닌짧은링크는일반링크다() {
        // Given / When
        let kakao = SharedContent(urls: [], texts: ["[카카오맵] 성수 작은 책방\n서울 성동구 성수이로 00\nhttps://kko.to/xyz"])
        let placePage = SharedContent(urls: [URL(string: "https://place.map.kakao.com/12345")!], texts: [])
        let plainShort = SharedContent(urls: [URL(string: "https://naver.me/blogpost")!], texts: [])

        // Then
        XCTAssertEqual(kakao.kind, .map)
        XCTAssertEqual(kakao.placeQuery?.name, "성수 작은 책방")
        XCTAssertEqual(placePage.kind, .map)
        XCTAssertEqual(plainShort.kind, .link)
        XCTAssertEqual(plainShort.defaultCategory, .wantToGet)
    }

    // MARK: TC-3

    func test_GH130_TC3_링크없는텍스트를공유하면_하고싶어요에_첫줄이제목이다() {
        // Given
        let viewModel = makeViewModel(texts: ["주말에 한강 라면"])

        // When
        viewModel.send(.onAppear)

        // Then
        XCTAssertEqual(viewModel.state.category, .wantToDo)
        XCTAssertEqual(viewModel.state.title, "주말에 한강 라면")
        XCTAssertFalse(viewModel.state.showsLinkCard)
        XCTAssertTrue(metadataProvider.fetchedLinks.isEmpty)
    }

    // MARK: TC-4

    func test_GH130_TC4_제목이비면_담기버튼이꺼지고_눌러도저장하지않는다() {
        // Given
        let viewModel = makeViewModel(texts: ["주말에 한강 라면"])
        viewModel.send(.onAppear)

        // When
        viewModel.send(.inputTitle("   "))
        viewModel.send(.tapSave)

        // Then
        XCTAssertFalse(viewModel.state.canSave)
        XCTAssertTrue(repository.addedWishes.isEmpty)
        XCTAssertNil(viewModel.route)
    }

    // MARK: TC-5

    func test_GH130_TC5_갖고싶어요링크를_하고싶어요로바꿔담으면_링크를저장하지않는다() {
        // Given
        metadataProvider.fetchPreviewResult = LinkPreview(link: shoppingURL.absoluteString, title: "헤드폰", imageData: nil)
        let viewModel = makeViewModel(urls: [shoppingURL])
        viewModel.send(.onAppear)

        // When
        viewModel.send(.selectCategory(.wantToDo))
        viewModel.send(.tapSave)

        // Then
        XCTAssertFalse(viewModel.state.showsLinkCard)
        XCTAssertEqual(repository.addedWishes.count, 1)
        XCTAssertEqual(repository.addedWishes.first?.category, .wantToDo)
        XCTAssertEqual(repository.addedWishes.first?.link, "")
    }

    func test_GH130_TC5_갖고싶어요그대로담으면_링크와제목이저장된다() {
        // Given
        metadataProvider.fetchPreviewResult = LinkPreview(link: shoppingURL.absoluteString, title: "헤드폰", imageData: nil)
        let viewModel = makeViewModel(urls: [shoppingURL])
        viewModel.send(.onAppear)

        // When
        viewModel.send(.tapSave)

        // Then
        let saved = repository.addedWishes.first
        XCTAssertEqual(saved?.link, shoppingURL.absoluteString)
        XCTAssertEqual(saved?.title, "헤드폰")
        XCTAssertEqual(saved?.emoji, "🎁")
        XCTAssertNil(saved?.endDate)
        XCTAssertTrue(saved?.notifications.isEmpty ?? false)
        XCTAssertEqual(viewModel.route, .complete(toast: "👏 갖고 싶어요에 담았어요!"))
    }

    // MARK: TC-6

    func test_GH130_TC6_메타데이터가3초안에안오면_제목은비고링크는유지된다() {
        // Given
        metadataProvider.isDeferred = true
        let viewModel = makeViewModel(urls: [shoppingURL])
        viewModel.send(.onAppear)

        // When
        scheduler.fireAll()
        metadataProvider.complete(at: 0, with: LinkPreview(link: shoppingURL.absoluteString, title: "늦게 온 제목", imageData: nil))

        // Then
        XCTAssertEqual(scheduler.delays, [ShareWishViewModel.metadataTimeout])
        XCTAssertEqual(ShareWishViewModel.metadataTimeout, 3)
        XCTAssertEqual(viewModel.state.title, "")
        XCTAssertFalse(viewModel.state.canSave)

        viewModel.send(.inputTitle("헤드폰"))
        viewModel.send(.tapSave)
        XCTAssertEqual(repository.addedWishes.first?.link, shoppingURL.absoluteString)
    }

    func test_GH130_TC6_3초가지나는동안_링크카드는불러오는중으로남는다() {
        // Given
        metadataProvider.isDeferred = true
        let viewModel = makeViewModel(urls: [shoppingURL])

        // When
        viewModel.send(.onAppear)
        scheduler.fireAll()

        // Then
        XCTAssertEqual(viewModel.state.linkPreview, .loading(domain: "shop.example.com"))
        XCTAssertTrue(viewModel.state.showsLinkCard)
    }

    // MARK: TC-9

    func test_GH130_TC9_담으면_share_save클릭로그가_카테고리와함께1건전송된다() {
        // Given
        let viewModel = makeViewModel(texts: ["주말에 한강 라면"])
        viewModel.send(.onAppear)

        // When
        viewModel.send(.tapSave)

        // Then
        let clicks = events(.click, objectId: .shareSave)
        XCTAssertEqual(clicks.count, 1)
        XCTAssertEqual(clicks.first?.screen, .shareExtension)
        XCTAssertEqual(clicks.first?.parameters["object_type"] as? String, "button")
        XCTAssertEqual(clicks.first?.parameters["category"] as? String, Category.wantToDo.rawValue)
    }

    func test_GH130_TC9_저장에실패하면_로그없이_안내문구를보여준다() {
        // Given
        repository.addWishResult = .failure(.noDatabase)
        let viewModel = makeViewModel(texts: ["주말에 한강 라면"])
        viewModel.send(.onAppear)

        // When
        viewModel.send(.tapSave)

        // Then
        XCTAssertTrue(events(.click, objectId: .shareSave).isEmpty)
        XCTAssertNil(viewModel.route)
        XCTAssertEqual(viewModel.state.errorMessage, "담지 못했어요. 다시 시도해 주세요")
        XCTAssertTrue(viewModel.state.canSave)
    }

    // MARK: TC-10

    func test_GH130_TC10_시트가뜨면_share_sheet노출로그가_content_type과함께1건전송된다() throws {
        // Given
        let cases: [(urls: [URL], texts: [String], type: String)] = [
            ([shoppingURL], [], "link"),
            ([try XCTUnwrap(URL(string: "https://maps.apple.com/?q=cafe"))], [], "map"),
            ([], ["주말에 한강 라면"], "text")
        ]

        for item in cases {
            logManager = MockLogManager()
            let viewModel = makeViewModel(urls: item.urls, texts: item.texts)

            // When
            viewModel.send(.onAppear)
            viewModel.send(.onAppear)

            // Then
            let impressions = events(.impression, objectId: .shareSheet)
            XCTAssertEqual(impressions.count, 1, item.type)
            XCTAssertEqual(impressions.first?.screen, .shareExtension)
            XCTAssertEqual(impressions.first?.parameters["object_type"] as? String, "card")
            XCTAssertEqual(impressions.first?.parameters["content_type"] as? String, item.type)
        }
    }

    // MARK: TC-11

    func test_GH130_TC11_취소하면_share_cancel로그1건_저장없이닫는다() {
        // Given
        let viewModel = makeViewModel(texts: ["주말에 한강 라면"])
        viewModel.send(.onAppear)

        // When
        viewModel.send(.tapCancel)

        // Then
        XCTAssertEqual(events(.click, objectId: .shareCancel).count, 1)
        XCTAssertEqual(viewModel.route, .close)
        XCTAssertTrue(repository.addedWishes.isEmpty)
    }

    // MARK: TC-12

    func test_GH130_TC12_지도링크의장소를풀지못하면_장소없이링크를메모에남긴다() throws {
        // Given
        let url = try XCTUnwrap(URL(string: "https://maps.apple.com/?q=%EC%97%86%EB%8A%94%EA%B3%B3"))
        placeResolver.result = nil
        let viewModel = makeViewModel(urls: [url])

        // When
        viewModel.send(.onAppear)
        viewModel.send(.tapSave)

        // Then
        XCTAssertNil(viewModel.state.place)
        XCTAssertFalse(viewModel.state.showsPlaceCard)
        XCTAssertEqual(viewModel.state.memo, url.absoluteString)
        XCTAssertNil(repository.addedWishes.first?.place)
        XCTAssertEqual(repository.addedWishes.first?.memo, url.absoluteString)
    }

    func test_GH130_TC12_단서없는지도링크만오면_메타데이터제목으로장소를찾는다() throws {
        // Given
        let url = try XCTUnwrap(URL(string: "https://map.naver.com/p/entry/place/1234567"))
        metadataProvider.fetchPreviewResult = LinkPreview(link: url.absoluteString, title: "성수 작은 책방 : 네이버 지도", imageData: nil)
        placeResolver.result = seongsu
        let viewModel = makeViewModel(urls: [url])

        // When
        viewModel.send(.onAppear)

        // Then
        XCTAssertEqual(viewModel.state.category, .wantToGo)
        XCTAssertEqual(placeResolver.queries.last?.name, "성수 작은 책방")
        XCTAssertEqual(viewModel.state.place, seongsu)
        XCTAssertEqual(viewModel.state.memo, "")
    }

    // MARK: TC-13

    func test_GH130_TC13_앱잠금이켜져있고인증에실패하면_보여주지않고저장없이닫는다() {
        // Given
        isAppLockEnabled = true
        authenticationManager.authenticateResult = false
        let viewModel = makeViewModel(urls: [shoppingURL])

        // When
        viewModel.send(.onAppear)
        viewModel.send(.tapSave)

        // Then
        XCTAssertEqual(authenticationManager.authenticateCallCount, 1)
        XCTAssertEqual(viewModel.route, .close)
        XCTAssertTrue(viewModel.state.isLocked)
        XCTAssertTrue(logManager.sentEvents.isEmpty)
        XCTAssertTrue(metadataProvider.fetchedLinks.isEmpty)
        XCTAssertTrue(repository.addedWishes.isEmpty)
    }

    func test_GH130_TC13_앱잠금인증에성공하면_그때시작한다() {
        // Given
        isAppLockEnabled = true
        authenticationManager.authenticateResult = true
        let viewModel = makeViewModel(texts: ["주말에 한강 라면"])

        // When
        viewModel.send(.onAppear)

        // Then
        XCTAssertFalse(viewModel.state.isLocked)
        XCTAssertEqual(viewModel.state.title, "주말에 한강 라면")
        XCTAssertEqual(events(.impression, objectId: .shareSheet).count, 1)
    }

    func test_GH130_TC13_앱잠금이꺼져있으면_인증없이시작한다() {
        // Given
        let viewModel = makeViewModel(texts: ["주말에 한강 라면"])

        // When
        viewModel.send(.onAppear)

        // Then
        XCTAssertEqual(authenticationManager.authenticateCallCount, 0)
        XCTAssertFalse(viewModel.state.isLocked)
    }

    func test_GH130_TC13_잠금을켰지만기기암호가없으면_앱처럼잠그지않고시작한다() {
        // Given
        isAppLockEnabled = true
        authenticationManager.canAuthenticateResult = false
        let viewModel = makeViewModel(texts: ["주말에 한강 라면"])

        // When
        viewModel.send(.onAppear)

        // Then
        XCTAssertEqual(authenticationManager.authenticateCallCount, 0)
        XCTAssertFalse(viewModel.state.isLocked)
        XCTAssertNil(viewModel.route)
        XCTAssertEqual(viewModel.state.title, "주말에 한강 라면")
    }

    func test_GH130_TC11_담은뒤토스트중에취소를눌러도_취소로그없이_완료로끝난다() {
        // Given
        let viewModel = makeViewModel(texts: ["주말에 한강 라면"])
        viewModel.send(.onAppear)
        viewModel.send(.tapSave)

        // When
        viewModel.send(.tapCancel)

        // Then
        XCTAssertTrue(events(.click, objectId: .shareCancel).isEmpty)
        XCTAssertEqual(viewModel.route, .complete(toast: "👏 하고 싶어요에 담았어요!"))
    }

    func test_GH130_TC12_좌표만있는지도링크는_메타데이터제목으로장소를찾는다() throws {
        // Given
        let url = try XCTUnwrap(URL(string: "https://maps.apple.com/?ll=37.544,127.055"))
        metadataProvider.fetchPreviewResult = LinkPreview(link: url.absoluteString, title: "성수 작은 책방", imageData: nil)
        placeResolver.result = seongsu
        let viewModel = makeViewModel(urls: [url])

        // When
        viewModel.send(.onAppear)

        // Then
        XCTAssertEqual(viewModel.state.category, .wantToGo)
        XCTAssertEqual(placeResolver.queries.last?.name, "성수 작은 책방")
        // 좌표는 버리지 않고 같이 넘겨 그 자리를 쓴다
        XCTAssertEqual(placeResolver.queries.last?.latitude, 37.544)
        XCTAssertEqual(placeResolver.queries.last?.longitude, 127.055)
        XCTAssertEqual(viewModel.state.place, seongsu)
        XCTAssertEqual(viewModel.state.title, "성수 작은 책방")
    }

    func test_GH130_TC12_장소를찾는중에담으면_지도링크를메모에남긴다() {
        // Given
        let url = URL(string: "https://naver.me/abc123")!
        placeResolver.holdsCompletion = true
        let viewModel = makeViewModel(urls: [url], texts: ["[네이버 지도]\n성수 작은 책방\n서울 성동구 성수이로 00"])
        viewModel.send(.onAppear)
        XCTAssertTrue(viewModel.state.isResolvingPlace)

        // When
        viewModel.send(.tapSave)

        // Then
        let saved = repository.addedWishes.first
        XCTAssertEqual(saved?.title, "성수 작은 책방")
        XCTAssertNil(saved?.place)
        XCTAssertEqual(saved?.memo, url.absoluteString)
    }

    func test_GH130_TC12_긴지도링크를메모에남길때도_메모300자를넘지않는다() throws {
        // Given
        let longQuery = String(repeating: "a", count: 400)
        let url = try XCTUnwrap(URL(string: "https://maps.apple.com/?q=%EC%97%86%EB%8A%94%EA%B3%B3&t=\(longQuery)"))
        placeResolver.result = nil
        let viewModel = makeViewModel(urls: [url])

        // When
        viewModel.send(.onAppear)

        // Then
        XCTAssertEqual(viewModel.state.memo.count, ShareWishViewModel.memoMaxLength)
        XCTAssertTrue(url.absoluteString.hasPrefix(viewModel.state.memo))
    }

    func test_GH130_TC3_대괄호로시작하는보통글자는_지도머리말이아니면그대로제목이다() {
        // Given / When
        let content = SharedContent(urls: [], texts: ["[스타벅스] 아메리카노 쿠폰"])

        // Then
        XCTAssertEqual(content.kind, .text)
        XCTAssertEqual(content.textTitle, "[스타벅스] 아메리카노 쿠폰")
    }

    func test_GH130_TC2_같은글자가본문과첨부로두번와도_이름을주소로읽지않는다() throws {
        // Given / When
        let url = try XCTUnwrap(URL(string: "https://kko.to/abc123"))
        let content = SharedContent(urls: [url], texts: ["[카카오맵] 성수 작은 책방", "[카카오맵] 성수 작은 책방"])

        // Then
        XCTAssertEqual(content.kind, .map)
        XCTAssertEqual(content.placeQuery?.name, "성수 작은 책방")
        XCTAssertEqual(content.placeQuery?.address, "")
    }

    func test_GH130_TC3_글자속링크가한글그대로여도_제목에링크가남지않는다() throws {
        // Given / When
        let encoded = try XCTUnwrap(URL(string: "https://example.com/%EC%83%81%ED%92%88/123"))
        let content = SharedContent(urls: [encoded], texts: ["갖고 싶은 가방\nhttps://example.com/상품/123"])

        // Then
        XCTAssertEqual(content.kind, .link)
        XCTAssertEqual(content.textTitle, "갖고 싶은 가방")
    }
}
