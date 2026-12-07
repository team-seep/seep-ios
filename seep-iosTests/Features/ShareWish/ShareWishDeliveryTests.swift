import XCTest

@testable import seep_ios

/// 공유 확장이 담은 것을 앱이 이어받는 길 (GH-130) — App Group DB 저장(TC-15), 쌓아 둔 로그 전송(TC-14)
final class ShareWishDeliveryTests: XCTestCase {
    private let suiteName = "test.shareWishDelivery"
    private var userDefaults: UserDefaults!
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUp() {
        super.setUp()
        UserDefaults().removePersistentDomain(forName: suiteName)
        userDefaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suiteName)
        userDefaults = nil
        super.tearDown()
    }

    // MARK: TC-14

    func test_GH130_TC14_확장이쌓아둔로그는_앱이활성화되면_같은값으로한번씩보내고비운다() {
        // Given
        let queue = PendingLogQueue(userDefaults: userDefaults)
        let extensionLogManager = PendingLogManager(queue: queue)
        extensionLogManager.sendEvent(event: ImpressionEvent(
            screen: .shareExtension,
            objectType: .card,
            objectId: .shareSheet,
            extraParameters: [.contentType: "link"]
        ))
        extensionLogManager.sendEvent(event: ClickEvent(
            screen: .shareExtension,
            objectType: .button,
            objectId: .shareSave,
            extraParameters: [.category: Category.wantToGet.rawValue]
        ))
        let appLogManager = MockLogManager()

        // When
        queue.flush(to: appLogManager)
        queue.flush(to: appLogManager)

        // Then
        XCTAssertEqual(appLogManager.sentEvents.count, 2)
        let impression = appLogManager.sentEvents[0]
        XCTAssertEqual(impression.name, .impression)
        XCTAssertEqual(impression.screen, .shareExtension)
        XCTAssertEqual(impression.parameters["object_id"] as? String, "share_sheet")
        XCTAssertEqual(impression.parameters["object_type"] as? String, "card")
        XCTAssertEqual(impression.parameters["content_type"] as? String, "link")
        XCTAssertEqual(impression.parameters["screen"] as? String, "share_extension")
        let click = appLogManager.sentEvents[1]
        XCTAssertEqual(click.name, .click)
        XCTAssertEqual(click.parameters["object_id"] as? String, "share_save")
        XCTAssertEqual(click.parameters["category"] as? String, Category.wantToGet.rawValue)
        XCTAssertTrue(queue.pendingEvents.isEmpty)
    }

    // MARK: TC-15

    func test_GH130_TC15_확장저장소로담으면_카테고리맨위에저장되고_앱목록과동기화큐에보인다() throws {
        // Given
        let database = try AppDatabase.makeInMemory()
        let appRepository = WishRepositoryImpl(database: database)
        _ = try appRepository.addWish(Wish(id: "old", category: .wantToGet, title: "전에 담은 것")).get()
        let store = WidgetCheckStore(userDefaults: userDefaults)
        let sut = ShareWishRepositoryImpl(database: database, store: store, now: { [now] in now })

        // When
        let saved = try sut.addWish(Wish(
            id: "shared",
            emoji: "🎧",
            category: .wantToGet,
            title: "헤드폰",
            link: "https://shop.example.com/items/42"
        )).get()

        // Then
        let list = appRepository.fetchWishes(category: .wantToGet, sort: .manualOrder, isOnlyFinished: false)
        XCTAssertEqual(list.map(\.id), ["shared", "old"])
        XCTAssertEqual(saved.link, "https://shop.example.com/items/42")
        XCTAssertEqual(store.mutatedAt, now)
        let snapshot = try database.snapshot()
        XCTAssertEqual(snapshot.wishes.first { $0.id == "shared" }?.updatedAt, now)
        // 로그인 사용자는 앱의 다음 동기화가 이 줄을 서버로 올린다 (서버 저장)
        let pending = SyncStore(database: database).pendingDocuments(limit: 100)?.documents ?? []
        XCTAssertTrue(pending.contains { $0.collection == .wish && $0.id == "shared" })
    }

    func test_GH130_TC15_DB를열지못하면_실패를돌려주고_변경표시를남기지않는다() {
        // Given
        let store = WidgetCheckStore(userDefaults: userDefaults)
        let sut = ShareWishRepositoryImpl(database: nil, store: store)

        // When
        let result = sut.addWish(Wish(title: "헤드폰"))

        // Then
        guard case .failure(.noDatabase) = result else {
            return XCTFail("DB 가 없으면 noDatabase 여야 한다: \(result)")
        }
        XCTAssertNil(store.mutatedAt)
    }
}
