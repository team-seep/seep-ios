import XCTest

@testable import seep_ios

/// 이룬 싶 상세 "담을 때 → 이룬 날" (GH-153 R-6~R-9)
final class WishFinishPhotoFeatureTests: ViewModelTestCase {
    private var repository: MockWishRepository!
    private var storage: MockWishPhotoStorage!
    private var calendar: Calendar!
    private var updates: [String] = []

    override func setUp() {
        super.setUp()
        repository = MockWishRepository()
        storage = MockWishPhotoStorage()
        calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul") ?? .current
        updates = []
    }

    override func tearDown() {
        repository = nil
        storage = nil
        calendar = nil
        super.tearDown()
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)) ?? Date()
    }

    private func makeWish(photoFileName: String = "wish-1-p.jpg", finishPhotoFileName: String = "wish-1-a.jpg", isSuccess: Bool = true) -> Wish {
        Wish(
            id: "wish-1",
            emoji: "🏝️",
            category: .wantToGo,
            title: "제주도 한 달 살기",
            finishDate: isSuccess ? date(2026, 11, 22) : nil,
            isSuccess: isSuccess,
            photoFileName: photoFileName,
            finishPhotoFileName: finishPhotoFileName,
            createdAt: date(2025, 3, 2)
        )
    }

    private func makeViewModel(wish: Wish) -> WishFinishPhotoViewModel {
        repository.fetchWishResult = [wish]
        let viewModel = WishFinishPhotoViewModel(
            config: .init(wish: wish),
            dependency: .init(wishRepository: repository, photoStorage: storage, logManager: logManager, calendar: calendar)
        )
        viewModel.onUpdate = { [unowned self] in updates.append($0) }
        return viewModel
    }

    private func impressionObjectIds() -> [String] {
        logManager.sentEvents
            .filter { $0.name == .impression }
            .compactMap { $0.parameters[ParameterName.objectId.rawValue] as? String }
    }

    // MARK: TC-5

    func test_GH153_TC5_이룬날사진만바꾸면_위시사진파일은남고_옛이룬날사진파일만지워진다() {
        // Given
        storage.existingFileNames = ["wish-1-p.jpg", "wish-1-a.jpg"]
        storage.savePhotoResult = .success("wish-1-b.jpg")
        let viewModel = makeViewModel(wish: makeWish())

        // When
        viewModel.send(.tapChange)
        let changeRoute = viewModel.route
        viewModel.send(.routeHandled)
        viewModel.send(.selectPickAnother)
        let pickRoute = viewModel.route
        viewModel.send(.pickPhoto(Data([0x01])))

        // Then
        XCTAssertEqual(changeRoute, .changeMenu)
        XCTAssertEqual(pickRoute, .photoPicker)
        XCTAssertEqual(repository.updateFinishPhotoCalls.map(\.fileName), ["wish-1-b.jpg"])
        XCTAssertTrue(repository.updatePhotosCalls.isEmpty)
        XCTAssertEqual(storage.deletedFileNames, ["wish-1-a.jpg"])
        XCTAssertTrue(storage.existingFileNames.contains("wish-1-p.jpg"))
        XCTAssertEqual(updates, ["wish-1-b.jpg"])
        XCTAssertNotNil(viewModel.state.finishPhotoURL)
    }

    func test_GH153_TC5_저장이실패하면_새파일을지우고_옛사진은그대로다() {
        // Given
        storage.existingFileNames = ["wish-1-a.jpg"]
        storage.savePhotoResult = .success("wish-1-b.jpg")
        repository.updateFinishPhotoResult = .failure(.noDatabase)
        let viewModel = makeViewModel(wish: makeWish(photoFileName: ""))

        // When
        viewModel.send(.pickPhoto(Data([0x01])))

        // Then
        XCTAssertEqual(storage.deletedFileNames, ["wish-1-b.jpg"])
        XCTAssertTrue(storage.existingFileNames.contains("wish-1-a.jpg"))
        XCTAssertTrue(updates.isEmpty)
        guard case .errorAlert = viewModel.route else {
            return XCTFail("오류 알럿이 떠야 한다")
        }
    }

    func test_GH153_TC5_남기기를누르면_사진고르기가열리고_고르면저장된다() {
        // Given
        storage.savePhotoResult = .success("wish-1-a.jpg")
        let viewModel = makeViewModel(wish: makeWish(finishPhotoFileName: ""))
        XCTAssertFalse(viewModel.hasFinishPhoto)

        // When
        viewModel.send(.tapAdd)
        let route = viewModel.route
        viewModel.send(.pickPhoto(Data([0x01])))

        // Then
        XCTAssertEqual(route, .photoPicker)
        XCTAssertEqual(repository.updateFinishPhotoCalls.map(\.fileName), ["wish-1-a.jpg"])
        XCTAssertTrue(storage.deletedFileNames.isEmpty)
        XCTAssertTrue(viewModel.hasFinishPhoto)
    }

    func test_GH153_TC5_안이룬싶에서는_남기기바꾸기를하지않는다() {
        // Given
        let viewModel = makeViewModel(wish: makeWish(finishPhotoFileName: "", isSuccess: false))

        // When
        viewModel.send(.tapAdd)
        viewModel.send(.tapChange)

        // Then
        XCTAssertNil(viewModel.route)
    }

    func test_GH153_TC5_사진을저장하는사이_완료가취소됐으면_붙이지않고파일을지운다() {
        // Given
        storage.defersSaveCompletion = true
        storage.savePhotoResult = .success("wish-1-b.jpg")
        let viewModel = makeViewModel(wish: makeWish(finishPhotoFileName: ""))
        viewModel.send(.tapAdd)
        viewModel.send(.pickPhoto(Data([0x01])))

        // When: 저장이 끝나기 전에 완료 취소
        repository.fetchWishResult = [makeWish(finishPhotoFileName: "", isSuccess: false)]
        storage.finishPendingSaves()

        // Then
        XCTAssertTrue(repository.updateFinishPhotoCalls.isEmpty)
        XCTAssertEqual(storage.deletedFileNames, ["wish-1-b.jpg"])
        XCTAssertTrue(updates.isEmpty)
    }

    // MARK: TC-6 (캡션·빈 칸)

    func test_GH153_TC6_두칸캡션은_만든날과이룬날이고_담을때사진이없으면왼쪽칸이비어이모지를쓴다() {
        // Given
        storage.existingFileNames = ["wish-1-a.jpg"]

        // When
        let viewModel = makeViewModel(wish: makeWish(photoFileName: ""))

        // Then
        XCTAssertNil(viewModel.state.wishPhotoURL)
        XCTAssertNotNil(viewModel.state.finishPhotoURL)
        XCTAssertEqual(viewModel.state.emoji, "🏝️")
        XCTAssertEqual(viewModel.state.createdDateText, DisplayDate.yearMonthDay(date(2025, 3, 2), calendar: calendar))
        XCTAssertEqual(viewModel.state.finishedDateText, DisplayDate.yearMonthDay(date(2026, 11, 22), calendar: calendar))
    }

    func test_GH153_TC6_사진칸을누르면_그사진을전체화면으로본다() {
        // Given
        storage.existingFileNames = ["wish-1-p.jpg", "wish-1-a.jpg"]
        let viewModel = makeViewModel(wish: makeWish())

        // When
        viewModel.send(.tapPhoto(.after))

        // Then
        XCTAssertEqual(viewModel.route, viewModel.state.finishPhotoURL.map { .viewer($0) })
    }

    func test_GH153_TC6_이름만있고파일을아직못받았으면_사진이있는것으로보고_오른쪽칸은자리만보인다() {
        // Given: 파일 없음
        let viewModel = makeViewModel(wish: makeWish())

        // When
        viewModel.send(.tapAdd)
        let addRoute = viewModel.route
        viewModel.send(.routeHandled)
        viewModel.send(.tapPhoto(.after))

        // Then: 남기기가 아니라 바꾸기 대상이고, 아직 볼 사진이 없다
        XCTAssertTrue(viewModel.hasFinishPhoto)
        XCTAssertNil(viewModel.state.finishPhotoURL)
        XCTAssertEqual(addRoute, .photoPicker)
        XCTAssertNil(viewModel.route)
    }

    // MARK: TC-7

    func test_GH153_TC7_2025년3월2일에담아_2026년11월22일에이루면_1년8개월이다() {
        // Given / When
        let period = FinishDuration.period(from: date(2025, 3, 2), to: date(2026, 11, 22), calendar: calendar)
        let duration = FinishDuration(from: date(2025, 3, 2), to: date(2026, 11, 22), calendar: calendar)

        // Then
        XCTAssertEqual(period, "1년 8개월")
        XCTAssertEqual(duration.text, "담은 지 1년 8개월 만에 이뤘어요")
        XCTAssertEqual(duration.period, "1년 8개월")
    }

    func test_GH153_TC7_30일미만이면_n일이고_한달넘으면_개월이고_딱1년이면_1년이다() {
        XCTAssertEqual(FinishDuration.period(from: date(2026, 11, 1), to: date(2026, 11, 22), calendar: calendar), "21일")
        XCTAssertEqual(FinishDuration.period(from: date(2026, 11, 21, hour: 23), to: date(2026, 11, 22, hour: 1), calendar: calendar), "1일")
        XCTAssertEqual(FinishDuration.period(from: date(2026, 8, 2), to: date(2026, 11, 22), calendar: calendar), "3개월")
        XCTAssertEqual(FinishDuration.period(from: date(2025, 11, 22), to: date(2026, 11, 22), calendar: calendar), "1년")
    }

    func test_GH153_TC7_같은날이루면_담은날바로이뤘어요다() {
        // Given / When
        let duration = FinishDuration(from: date(2026, 11, 22, hour: 9), to: date(2026, 11, 22, hour: 20), calendar: calendar)

        // Then
        XCTAssertNil(duration.period)
        XCTAssertEqual(duration.text, "담은 날 바로 이뤘어요")
    }

    // MARK: TC-15

    func test_GH153_TC15_이룬날사진이있는상세섹션이보이면_finish_photo_pair노출로그가1건전송된다() {
        // Given
        storage.existingFileNames = ["wish-1-a.jpg"]
        let viewModel = makeViewModel(wish: makeWish())

        // When: 섹션이 다시 그려져도 한 번만
        viewModel.send(.onAppear)
        viewModel.send(.onAppear)

        // Then
        XCTAssertEqual(impressionObjectIds(), ["finish_photo_pair"])
        XCTAssertEqual(logManager.sentEvents.first?.screen, .wishDetail)
    }

    func test_GH153_TC15_이룬날사진이없으면_노출로그를보내지않는다() {
        // Given
        let viewModel = makeViewModel(wish: makeWish(finishPhotoFileName: ""))

        // When
        viewModel.send(.onAppear)

        // Then
        XCTAssertTrue(impressionObjectIds().isEmpty)
    }

    // MARK: TC-17

    func test_GH153_TC17_바꾸기에서_이룬날사진지우기를고르면_이름이비고_파일이지워지고_위시사진은그대로다() {
        // Given
        storage.existingFileNames = ["wish-1-p.jpg", "wish-1-a.jpg"]
        let viewModel = makeViewModel(wish: makeWish())

        // When
        viewModel.send(.selectDelete)

        // Then
        XCTAssertEqual(repository.updateFinishPhotoCalls.map(\.fileName), [""])
        XCTAssertEqual(storage.deletedFileNames, ["wish-1-a.jpg"])
        XCTAssertTrue(storage.existingFileNames.contains("wish-1-p.jpg"))
        XCTAssertEqual(updates, [""])
        XCTAssertFalse(viewModel.hasFinishPhoto)
    }
}

/// 상세 완료 취소와 이룬 날 사진 (GH-153 R-9)
final class WishFinishPhotoCancelFeatureTests: ViewModelTestCase {
    private var repository: MockWishRepository!
    private var storage: MockWishPhotoStorage!
    private var preference: Preference!

    override func setUp() {
        super.setUp()
        repository = MockWishRepository()
        storage = MockWishPhotoStorage()
        preference = Preference(name: "test-gh153-cancel-\(UUID().uuidString)")
    }

    override func tearDown() {
        repository = nil
        storage = nil
        preference = nil
        super.tearDown()
    }

    private func makeViewModel(wish: Wish) -> WishDetailViewModel {
        repository.fetchWishResult = [wish]
        return WishDetailViewModel(
            config: .init(wishId: wish.id, mode: .fromFinish),
            dependency: .init(
                wishRepository: repository,
                notificationManager: MockNotificationManager(),
                logManager: logManager,
                preference: preference,
                photoStorage: storage,
                linkMetadataProvider: MockLinkMetadataProvider(),
                linkPreviewCache: MockLinkPreviewCache(),
                calendarManager: MockCalendarManager(),
                nearbyAlertScheduler: MockNearbyAlertScheduler(),
                togetherManager: MockTogetherManager(),
                cheerManager: MockCheerManager()
            )
        )
    }

    // MARK: TC-8

    func test_GH153_TC8_이룬날사진이있는싶의완료를취소하면_이름이비고_파일이지워지고_확인문구에사진안내가있다() {
        // Given
        storage.existingFileNames = ["wish-1-p.jpg", "wish-1-a.jpg"]
        let wish = Wish(id: "wish-1", title: "제주", isSuccess: true, photoFileName: "wish-1-p.jpg", finishPhotoFileName: "wish-1-a.jpg")
        let viewModel = makeViewModel(wish: wish)

        // When
        viewModel.send(.selectMoreItem(.cancelFinish))
        let confirmRoute = viewModel.route
        viewModel.send(.routeHandled)
        viewModel.send(.confirmCancelFinish)

        // Then
        XCTAssertEqual(confirmRoute, .confirmCancelFinish(deletesFinishPhoto: true))
        XCTAssertEqual(repository.cancelFinishCalledIds, ["wish-1"])
        XCTAssertEqual(viewModel.state.wish?.finishPhotoFileName, "")
        XCTAssertEqual(storage.deletedFileNames, ["wish-1-a.jpg"])
        XCTAssertTrue(storage.existingFileNames.contains("wish-1-p.jpg"))
        XCTAssertEqual(viewModel.route, .close)
    }

    func test_GH153_TC8_이룬날사진이없으면_확인문구에사진안내가없고_파일을지우지않는다() {
        // Given
        let viewModel = makeViewModel(wish: Wish(id: "wish-1", title: "제주", isSuccess: true))

        // When
        viewModel.send(.selectMoreItem(.cancelFinish))
        let confirmRoute = viewModel.route
        viewModel.send(.routeHandled)
        viewModel.send(.confirmCancelFinish)

        // Then
        XCTAssertEqual(confirmRoute, .confirmCancelFinish(deletesFinishPhoto: false))
        XCTAssertTrue(storage.deletedFileNames.isEmpty)
    }

    func test_GH153_TC6_상세섹션에서_이룬날사진이있으면_finishPhoto가보이고_지우면_남기기한줄로바뀐다() {
        // Given
        storage.existingFileNames = ["wish-1-a.jpg"]
        let viewModel = makeViewModel(wish: Wish(id: "wish-1", category: .wantToGo, title: "제주", isSuccess: true, finishPhotoFileName: "wish-1-a.jpg"))
        XCTAssertEqual(viewModel.state.sections, [.place, .finishPhoto])

        // When
        viewModel.finishPhoto?.send(.selectDelete)

        // Then
        XCTAssertEqual(viewModel.state.sections, [.place, .photo, .finishPhotoAdd])
    }
}
