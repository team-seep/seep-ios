import XCTest

@testable import seep_ios

/// 싶 달력 입구(홈 버튼)와 달력에서 연 작성 화면 (GH-207 R-1, R-8, R-9)
final class WishMonthWriteFeatureTests: HomeFeatureTestCase {
    private let day = Calendar.current.startOfDay(for: Date()).addingTimeInterval(4 * 86_400)

    // MARK: GH-207 TC15

    func test_GH207_TC15_홈달력버튼을누르면_달력이쌓이고_open로그가1건전송된다() {
        // Given
        let sut = makeSut()
        load(sut, wishes: [])

        // When
        sut.send(.tapWishCalendar)

        // Then
        XCTAssertEqual(router.wishPath, [.wishCalendar])
        XCTAssertEqual(clickEvents(objectId: .openWishCalendar).map(\.screen), [.home])
    }

    // MARK: GH-207 TC18

    func test_GH207_TC18_달력에서연작성은_날짜가들어가있고_알림은꺼져있고_날짜기한으로저장된다() throws {
        // Given
        let form = makeForm(deadline: day)
        XCTAssertTrue(form.state.isDeadlineEnabled)
        XCTAssertFalse(form.state.isNotificationEnabled)
        XCTAssertFalse(form.hasChanges, "미리 넣은 날짜만 있으면 닫을 때 묻지 않는다")
        XCTAssertFalse(form.isCaptureBatchEntryVisible, "캡처로 담으면 고른 날이 사라진다")

        // When
        form.send(.selectEmoji("🧺"))
        form.send(.inputTitle("피크닉"))
        form.send(.tapSave)

        // Then
        waitUntil { form.route != nil }
        guard case .finish(let saved?) = form.route else { return XCTFail("저장돼야 한다") }
        XCTAssertEqual(saved.endDate, day.endOfDay)
        XCTAssertEqual(saved.deadlineKind, .date)
        XCTAssertTrue(saved.notifications.isEmpty)
    }

    func test_GH207_TC18_저장하면_달력에남고_날짜를비운다() {
        // Given
        router.mainDidAppear()
        router.push(.wishCalendar)
        router.homeCategory = .wantToGo
        router.openWrite(on: day)
        XCTAssertEqual(router.writeCategory, .wantToGo)
        XCTAssertEqual(router.writeDeadline, day)
        let token = router.wishesChangedToken

        // When: 문서에서 카테고리를 바꿔 저장했다
        router.writeDidFinish(savedWish: Wish(id: "w", category: .wantToDo))

        // Then
        XCTAssertNil(router.writeCategory)
        XCTAssertNil(router.writeDeadline)
        XCTAssertEqual(router.wishPath, [.wishCalendar])
        XCTAssertEqual(router.homeCategory, .wantToGo)
        XCTAssertGreaterThan(router.wishesChangedToken, token)
    }

    func test_GH207_TC18_시트가떠있으면_닫힌뒤에_그날짜로열린다() {
        // Given
        router.modalDidAppear()

        // When
        router.openWrite(on: day)

        // Then
        XCTAssertNil(router.writeCategory)

        // When
        router.modalDidDisappear()

        // Then
        XCTAssertNotNil(router.writeCategory)
        XCTAssertEqual(router.writeDeadline, day)
    }

    func test_GH207_TC18_미뤄둔사이단축어로적기를열면_고른날은싣지않는다() {
        // Given
        router.mainDidAppear()
        router.modalDidAppear()
        router.openWrite(on: day)

        // When
        router.openFromIntent(.add(.wantToGet, source: .shortcut))

        // Then
        XCTAssertNil(router.writeDeadline)
        XCTAssertFalse(router.writeKeepsCurrentScreen)
    }

    // MARK: Helpers

    private func makeForm(deadline: Date?) -> WishFormViewModel {
        WishFormViewModel(
            config: .init(mode: .add(.wantToDo), deadline: deadline),
            dependency: .init(
                wishRepository: repository,
                notificationManager: notificationManager,
                logManager: logManager,
                userDefaults: UserDefaultsUtils(name: "test-gh207-wish-form"),
                linkMetadataProvider: MockLinkMetadataProvider(),
                linkPreviewCache: MockLinkPreviewCache(),
                photoStorage: photoStorage,
                photoTextRecognizer: MockPhotoTextRecognizer(),
                photoWishRecognizer: MockPhotoWishRecognizer(),
                linkPreviewDelay: nil
            )
        )
    }
}
