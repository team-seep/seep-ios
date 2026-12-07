import XCTest

@testable import seep_ios

/// 홈 잠든 위시 카드 → 보내주기 시트 → 되돌리기 (GH-132 R-4, R-8)
final class HomeLetGoFeatureTests: HomeFeatureTestCase {
    private var sut: HomeViewModel!
    private let calendar = Calendar.current
    private lazy var today: Date = {
        calendar.date(from: DateComponents(year: 2026, month: 10, day: 19, hour: 13)) ?? Date()
    }()
    private lazy var sleeping = Wish(id: "sleeping", emoji: "🎸", title: "기타 치기", createdAt: daysAgo(80))
    private lazy var other = Wish(id: "other", title: "새 위시", createdAt: daysAgo(1))

    override func setUp() {
        super.setUp()
        let fixedToday = today
        sut = makeSut(dateProvider: { fixedToday })
        repository.fetchWishResult = [sleeping, other]
    }

    override func tearDown() {
        sut = nil
        super.tearDown()
    }

    private func daysAgo(_ days: Int) -> Date {
        calendar.date(byAdding: .day, value: -days, to: today) ?? today
    }

    private func openSheet() throws -> LetGoSheetViewModel {
        load(sut, wishes: [sleeping, other])
        sut.send(.tapReleaseSleepingWish(sleeping))
        return try XCTUnwrap(letGoSheet, "보내주기 시트가 떠야 한다")
    }

    private var letGoSheet: LetGoSheetViewModel? {
        if case .letGo(let sheet) = sut.state.sheet { return sheet }
        return nil
    }

    /// 저장소가 보낸 위시를 목록에서 빼는 것처럼 목을 맞추고 보낸다
    private func letGo(_ sheet: LetGoSheetViewModel) {
        repository.fetchWishesResult = [other]
        repository.fetchNotFinishCountResult = 1
        sheet.send(.tapLetGo)
        sut.send(.sheetDismissed)
    }

    // MARK: TC-4

    func test_GH132_TC4_이제됐어요를누르면_지우지않고_그위시의보내주기시트가뜬다() throws {
        // When
        let sheet = try openSheet()

        // Then
        XCTAssertEqual(sheet.wish.id, "sleeping")
        XCTAssertTrue(repository.deleteWishCalledIds.isEmpty)
        XCTAssertTrue(repository.letGoWishCalls.isEmpty)
        XCTAssertNil(sut.state.releaseAlertWish)
    }

    func test_GH132_TC4_보내면_목록에서빠지고_되돌리기토스트가뜨고_잠든위시카드가사라진다() throws {
        // Given
        let sheet = try openSheet()
        XCTAssertEqual(sut.state.sleepingWishCard?.wish.id, "sleeping")

        // When
        letGo(sheet)

        // Then
        XCTAssertEqual(listedWishIds(of: sut), ["other"])
        XCTAssertEqual(sut.state.notFinishedCount, 1)
        XCTAssertNil(sut.state.sleepingWishCard)
        XCTAssertNil(sut.state.sheet)
        XCTAssertEqual(sut.state.toast?.message, "보내줬어요. 이룬 싶 탭에 남겨 둘게요")
        XCTAssertEqual(sut.state.toast?.undoLetGoWishId, "sleeping")
        XCTAssertTrue(repository.deleteWishCalledIds.isEmpty)
        XCTAssertNil(sut.state.releaseAlertWish)
    }

    func test_GH132_TC4_시트를그냥닫으면_아무것도바뀌지않는다() throws {
        // Given
        _ = try openSheet()

        // When
        sut.send(.sheetDismissed)

        // Then
        XCTAssertNil(sut.state.releaseAlertWish)
        XCTAssertTrue(repository.letGoWishCalls.isEmpty)
        XCTAssertTrue(repository.deleteWishCalledIds.isEmpty)
        XCTAssertEqual(listedWishIds(of: sut), ["sleeping", "other"])
    }

    // MARK: TC-5

    func test_GH132_TC5_그냥지울게요를누르면_시트가닫힌뒤기존지우기확인이뜨고_확인하면지우고_release로그를보낸다() throws {
        // Given
        let sheet = try openSheet()

        // When: 그냥 지울게요 → 시트 내려감
        sheet.send(.tapDelete)
        sut.send(.sheetDismissed)

        // Then
        XCTAssertEqual(sut.state.releaseAlertWish?.id, "sleeping")
        XCTAssertTrue(repository.deleteWishCalledIds.isEmpty)

        // When: 확인
        sut.send(.confirmReleaseSleepingWish(sleeping))

        // Then
        XCTAssertEqual(repository.deleteWishCalledIds, ["sleeping"])
        XCTAssertEqual(notificationManager.cancelledWishes.map(\.id), ["sleeping"])
        XCTAssertEqual(events(objectId: "release_sleeping_wish").count, 1)
        XCTAssertTrue(events(objectId: "let_go_wish").isEmpty)
        XCTAssertEqual(sut.state.toast?.message, "위시를 지웠어요")
        XCTAssertNil(sut.state.toast?.undoLetGoWishId)
    }

    // MARK: TC-6

    func test_GH132_TC6_토스트되돌리기를누르면_다시꺼내고_알림을다시걸고_목록에돌아온다() throws {
        // Given
        let sheet = try openSheet()
        letGo(sheet)
        let wishId = try XCTUnwrap(sut.state.toast?.undoLetGoWishId)

        // When
        repository.fetchWishesResult = [sleeping, other]
        sut.send(.undoLetGo(wishId: wishId))

        // Then
        XCTAssertEqual(repository.restoreLetGoWishCalledIds, ["sleeping"])
        XCTAssertEqual(notificationManager.reservedWishes.map(\.id), ["sleeping"])
        XCTAssertEqual(listedWishIds(of: sut), ["sleeping", "other"])
    }

    // MARK: TC-10

    func test_GH132_TC10_홈에서보내고되돌리면_let_go_wish와restore_let_go_wish가home으로1건씩전송된다() throws {
        // Given
        let sheet = try openSheet()
        sheet.send(.selectReason(.changedMind))

        // When
        letGo(sheet)
        sut.send(.undoLetGo(wishId: "sleeping"))
        sut.send(.undoLetGo(wishId: "sleeping"))

        // Then
        let letGoClicks = events(objectId: "let_go_wish")
        XCTAssertEqual(letGoClicks.count, 1)
        XCTAssertEqual(letGoClicks.first?.parameters[ParameterName.screen.rawValue] as? String, "home")
        XCTAssertEqual(letGoClicks.first?.parameters[ParameterName.reason.rawValue] as? String, "changed_mind")
        let restoreClicks = events(objectId: "restore_let_go_wish")
        XCTAssertEqual(restoreClicks.count, 1, "이미 꺼낸 위시를 다시 되돌리면 보내지 않는다")
        XCTAssertEqual(restoreClicks.first?.parameters[ParameterName.screen.rawValue] as? String, "home")
    }
}
