import XCTest

@testable import seep_ios

/// 사진 위젯이 그릴 내용과 위젯 편집 목록 (GH-216)
final class PhotoWidgetContentTests: XCTestCase {
    private var database: AppDatabase!
    private var repository: WidgetWishRepositoryImpl!
    private var wishes: WishRepositoryImpl!
    private var copies: Set<String> = []
    private let calendar = Calendar.current
    /// 2026-12-25 15:00
    private var now = Date()

    override func setUpWithError() throws {
        try super.setUpWithError()
        AppLanguage.shared.select(nil)
        database = try AppDatabase.makeInMemory()
        repository = WidgetWishRepositoryImpl(database: database)
        wishes = WishRepositoryImpl(database: database)
        now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: 15)))
    }

    override func tearDown() {
        database = nil
        repository = nil
        wishes = nil
        super.tearDown()
    }

    private func day(_ offset: Int) -> Date? {
        calendar.date(byAdding: .day, value: offset, to: now)
    }

    /// 사진이 있으면 파일 이름은 "{id}.jpg"이고 사본도 있는 것으로 본다
    private func add(
        _ id: String,
        title: String? = nil,
        endDate: Date? = nil,
        kind: DeadlineKind = .date,
        hasPhoto: Bool = true,
        createdDaysAgo: Int = 0
    ) throws {
        let fileName = hasPhoto ? "\(id).jpg" : ""
        if hasPhoto { copies.insert(fileName) }
        _ = try wishes.addWish(Wish(
            id: id,
            emoji: "🌊",
            category: .wantToGo,
            title: title ?? id,
            endDate: endDate,
            deadlineKind: kind,
            photoFileName: fileName,
            createdAt: day(-createdDaysAgo) ?? now
        )).get()
    }

    private func content(_ choice: PhotoWidgetChoice, isLocked: Bool = false) -> PhotoWidgetContent {
        PhotoWidgetContentBuilder(
            repository: repository,
            hasCopy: { self.copies.contains($0) },
            isLocked: isLocked,
            now: now,
            calendar: calendar
        ).content(for: choice)
    }

    private func item(_ choice: PhotoWidgetChoice, isLocked: Bool = false) -> PhotoWidgetItem? {
        guard case .wish(let item) = content(choice, isLocked: isLocked) else { return nil }
        return item
    }

    private func badgeText(_ item: PhotoWidgetItem?) -> String? {
        guard case .dday(let style) = item?.badge else { return nil }
        return style.badgeText
    }

    // MARK: GH-216 TC1

    func test_GH216_TC1_고른싶은_사진과제목과_홈과같은DDay뱃지와날짜줄을보인다() throws {
        // Given
        try add("jeju", title: "제주 한 달 살기", endDate: day(12))

        // When
        let item = try XCTUnwrap(item(.wish(id: "jeju")))

        // Then
        XCTAssertEqual(item.photoFileName, "jeju.jpg")
        XCTAssertEqual(item.title, "제주 한 달 살기")
        XCTAssertEqual(item.badge, .dday(DdayBadgeStyle(endDate: day(12), today: now)))
        XCTAssertEqual(badgeText(item), "D-12")
        XCTAssertEqual(item.dateText, "1월 6일 (수)까지")
        XCTAssertEqual(content(.wish(id: "jeju")).url, WidgetDeepLink.wish(id: "jeju", source: .photoWidget).url)
    }

    func test_GH216_TC1_느슨한기한은올해안_날짜없으면담은지n년이다() throws {
        // Given
        try add("year", endDate: DeadlineKind.year.periodEnd(from: now), kind: .year)
        try add("old", createdDaysAgo: 800)

        // When / Then
        XCTAssertEqual(badgeText(item(.wish(id: "year"))), "올해 안")
        XCTAssertEqual(badgeText(item(.wish(id: "old"))), "담은 지 2년")
        XCTAssertNil(item(.wish(id: "old"))?.dateText)
    }

    // MARK: GH-216 TC2

    func test_GH216_TC2_자동은_사진있는싶중_기한이가장가까운것이다() throws {
        // Given
        try add("d45", endDate: day(45))
        try add("d12", endDate: day(12))
        try add("d3-no-photo", endDate: day(3), hasPhoto: false)
        try add("passed", endDate: day(-1))

        // When / Then
        XCTAssertEqual(item(.automatic)?.wishId, "d12")
    }

    // MARK: GH-216 TC3

    func test_GH216_TC3_자동은_다가오는기한이없으면_최근에담은사진있는싶이다() throws {
        // Given
        try add("old", createdDaysAgo: 10)
        try add("recent-passed", endDate: day(-2), createdDaysAgo: 3)
        try add("newest-no-photo", hasPhoto: false, createdDaysAgo: 0)

        // When / Then
        XCTAssertEqual(item(.automatic)?.wishId, "recent-passed")
    }

    // MARK: GH-216 TC4

    func test_GH216_TC4_사진있는싶이없으면_같은순서로고르고_이모지로보인다() throws {
        // Given
        try add("d30", endDate: day(30), hasPhoto: false)
        try add("d5", endDate: day(5), hasPhoto: false)

        // When
        let item = try XCTUnwrap(item(.automatic))

        // Then
        XCTAssertEqual(item.wishId, "d5")
        XCTAssertNil(item.photoFileName)
    }

    func test_GH216_TC4_싶이없으면_빈상태이고_누르면홈이다() {
        // Given / When / Then
        XCTAssertEqual(content(.automatic), .empty)
        XCTAssertEqual(PhotoWidgetContent.empty.url, WidgetDeepLink.home(source: .photoWidget).url)
    }

    func test_GH216_TC4_사진을아직못받았으면_이모지로보인다() throws {
        // Given
        try add("jeju", endDate: day(12))
        copies = []

        // When / Then
        XCTAssertNil(try XCTUnwrap(item(.wish(id: "jeju"))).photoFileName)
    }

    // MARK: GH-216 TC5

    func test_GH216_TC5_고른싶을이루면_뱃지가이뤘어요이고_사진이남는다() throws {
        // Given
        try add("jeju", endDate: day(12))
        try add("other", endDate: day(1))
        _ = try wishes.finishWish(wish: XCTUnwrap(wishes.fetchWish(id: "jeju"))).get()

        // When
        let item = try XCTUnwrap(item(.wish(id: "jeju")))

        // Then
        XCTAssertEqual(item.badge, .finished)
        XCTAssertEqual(item.photoFileName, "jeju.jpg")
        XCTAssertNil(item.dateText)
    }

    func test_GH216_TC5_이룬싶링크는_이룬싶탭의상세를연다() throws {
        // Given
        try add("jeju")
        _ = try wishes.finishWish(wish: XCTUnwrap(wishes.fetchWish(id: "jeju"))).get()
        let router = AppRouter(dependency: .init(wishRepository: wishes, deepLinkStore: Preference(name: "test-gh216-router")))
        router.mainDidAppear()

        // When
        let handled = router.open(url: try XCTUnwrap(content(.wish(id: "jeju")).url))

        // Then
        XCTAssertEqual(handled, .wish(id: "jeju", source: .photoWidget))
        XCTAssertEqual(router.selectedTab, .finished)
        XCTAssertEqual(router.finishedPath, [.wishDetail(id: "jeju", isFinished: true)])
    }

    // MARK: GH-216 TC18
    func test_GH216_TC18_위젯안내를보던중_사진위젯을누르면_안내를닫고_상세를연다() throws {
        // Given
        try add("jeju")
        let url = try XCTUnwrap(content(.wish(id: "jeju")).url)
        let router = AppRouter(dependency: .init(wishRepository: wishes, deepLinkStore: Preference(name: "test-gh216-router")))
        router.mainDidAppear()
        router.push(.wishDetail(id: "jeju", isFinished: false))
        router.push(.widgetGuide)

        // When
        let handled = router.open(url: url)

        // Then
        XCTAssertEqual(handled, .wish(id: "jeju", source: .photoWidget))
        XCTAssertEqual(router.wishPath, [.wishDetail(id: "jeju", isFinished: false)])
    }

    func test_GH216_TC18_안내가아닌화면이나_작성중이면_사진위젯링크도_지금처럼버린다() throws {
        // Given
        try add("jeju")
        let url = try XCTUnwrap(content(.wish(id: "jeju")).url)
        let router = AppRouter(dependency: .init(wishRepository: wishes, deepLinkStore: Preference(name: "test-gh216-router")))
        router.mainDidAppear()

        // When / Then: 검색 화면
        router.push(.search(finishedOnly: false))
        XCTAssertNil(router.open(url: url))
        XCTAssertEqual(router.wishPath, [.search(finishedOnly: false)])

        // When / Then: 안내 위에 작성 화면
        router.wishPath = [.widgetGuide]
        router.writeCategory = .wantToDo
        XCTAssertNil(router.open(url: url))
        XCTAssertEqual(router.wishPath, [.widgetGuide])
        XCTAssertEqual(router.writeCategory, .wantToDo)

        // When / Then: 다른 싶을 고치는 중에는 위젯도 알림도 상세를 갈아 끼우지 않는다
        router.writeCategory = nil
        router.wishPath = [.wishDetail(id: "editing", isFinished: false)]
        router.isEditingDetail = true
        XCTAssertNil(router.open(url: url))
        XCTAssertNil(router.openFromNotification(url: url))
        XCTAssertEqual(router.wishPath, [.wishDetail(id: "editing", isFinished: false)])
    }

    // MARK: GH-216 TC6

    func test_GH216_TC6_고른싶을지우거나보내주면_다른싶을골라주세요이고_다른싶으로바꾸지않는다() throws {
        // Given
        for id in ["deleted", "let-go", "other"] { try add(id) }
        wishes.deleteWish(id: "deleted")
        _ = try wishes.letGoWish(wishId: "let-go", reason: nil, note: "").get()

        // When / Then
        for id in ["deleted", "let-go"] {
            XCTAssertEqual(content(.wish(id: id)), .pickAnother, id)
            // iOS 가 고른 값을 지워 자동으로 바꾸지 않게, 못 찾아도 같은 id 로 돌려준다
            let entity = catalog().entity(id: id)
            XCTAssertEqual(entity.id, id)
            XCTAssertEqual(entity.title, "다른 싶을 골라 주세요")
            XCTAssertEqual(PhotoWidgetIntent(wish: entity).choice, .wish(id: id))
        }
    }

    // MARK: GH-216 TC7

    private func catalog(isLocked: Bool = false) -> PhotoWishCatalog {
        PhotoWishCatalog(repository: repository, store: store, isLocked: isLocked, now: now, calendar: calendar)
    }

    private lazy var store: WidgetPhotoStore = {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("gh216-catalog-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        return WidgetPhotoStore(directory: directory)
    }()

    private func makeCopy(_ fileName: String) throws {
        let original = FileManager.default.temporaryDirectory.appendingPathComponent("gh216-\(UUID().uuidString).jpg")
        try PhotoWidgetTestImage.jpeg().write(to: original)
        addTeardownBlock { try? FileManager.default.removeItem(at: original) }
        XCTAssertTrue(store.makeCopy(of: original, fileName: fileName))
    }

    func test_GH216_TC7_편집목록은_이루지않은싶만_사진있는싶이먼저이고_제목으로찾는다() throws {
        // Given
        try add("no-photo", title: "기타 한 곡 완주", endDate: day(1), hasPhoto: false)
        try add("jeju", title: "제주 한 달 살기", endDate: day(12))
        try add("camera", title: "필름 카메라", endDate: day(45))
        try add("done")
        try add("let-go")
        _ = try wishes.finishWish(wish: XCTUnwrap(wishes.fetchWish(id: "done"))).get()
        _ = try wishes.letGoWish(wishId: "let-go", reason: nil, note: "").get()
        for id in ["jeju", "camera", "done", "let-go"] { try makeCopy("\(id).jpg") }

        // When
        let options = catalog().options()

        // Then
        XCTAssertEqual(options.map(\.id), ["jeju", "camera", "no-photo"])
        XCTAssertEqual(options.first?.title, "🌊 제주 한 달 살기")
        XCTAssertEqual(options.first?.subtitle, "가고 싶어요 · D-12")
        XCTAssertEqual(options.map { $0.imageData != nil }, [true, true, false])
        XCTAssertEqual(catalog().search(" 카메라 ").map(\.id), ["camera"])
        XCTAssertEqual(catalog().search("없는 싶").map(\.id), [])
    }

    // MARK: GH-216 TC8

    func test_GH216_TC8_앱잠금이면_자동은이모지_직접고른싶은사진이다() throws {
        // Given
        try add("jeju", endDate: day(12))
        try makeCopy("jeju.jpg")

        // When / Then
        XCTAssertEqual(item(.automatic, isLocked: true)?.wishId, "jeju")
        XCTAssertNil(try XCTUnwrap(item(.automatic, isLocked: true)).photoFileName)
        XCTAssertEqual(item(.wish(id: "jeju"), isLocked: true)?.photoFileName, "jeju.jpg")
        XCTAssertNil(catalog(isLocked: true).options().first?.imageData)
    }

    // MARK: GH-216 TC13

    func test_GH216_TC13_고르지않았거나자동을고르면_자동이다() {
        // Given / When / Then
        XCTAssertEqual(PhotoWidgetIntent().choice, .automatic)
        XCTAssertEqual(PhotoWidgetIntent(wish: .automatic).choice, .automatic)
        XCTAssertEqual(catalog().entity(id: PhotoWishEntity.automaticId).title, "🪄 자동")
    }

    // MARK: GH-216 TC15

    func test_GH216_TC15_새위젯kind는_기존위젯과겹치지않고_기존kind는그대로다() {
        // Given / When / Then
        XCTAssertEqual(WidgetKind.photo, "PhotoWidget")
        XCTAssertEqual(
            [WidgetKind.smallWrite, WidgetKind.smallRemain, WidgetKind.mediumHorizontal, WidgetKind.mediumVertical],
            ["SmallWriteWidget", "SmallRemainWidget", "MediumHorizontalWidget", "MediumVerticalWidget"]
        )
    }

    // MARK: GH-216 TC20

    func test_GH216_TC20_VoiceOver는_제목과남은날을읽는다() throws {
        // Given: (기한, 기한 종류, 기대 문구)
        let cases: [(id: String, endDate: Date?, kind: DeadlineKind, expected: String)] = [
            ("left", day(12), .date, "제주 한 달 살기, 12일 남음"),
            ("today", day(0), .date, "제주 한 달 살기, 오늘까지"),
            ("over", day(-3), .date, "제주 한 달 살기, 3일 지남"),
            ("far", day(500), .date, "제주 한 달 살기, 먼훗날"),
            ("year", DeadlineKind.year.periodEnd(from: now), .year, "제주 한 달 살기, 올해 안")
        ]
        for testCase in cases {
            try add(testCase.id, title: "제주 한 달 살기", endDate: testCase.endDate, kind: testCase.kind)
            // When / Then
            XCTAssertEqual(item(.wish(id: testCase.id))?.accessibilityLabel, testCase.expected)
        }
        _ = try wishes.finishWish(wish: XCTUnwrap(wishes.fetchWish(id: "left"))).get()
        XCTAssertEqual(item(.wish(id: "left"))?.accessibilityLabel, "제주 한 달 살기, 이뤘어요")
    }
}
