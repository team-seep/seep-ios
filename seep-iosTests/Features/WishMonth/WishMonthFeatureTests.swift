import XCTest

@testable import seep_ios

/// 싶 달력 (GH-207). 실제 저장소(메모리 DB)로 저장·표시를 함께 확인한다
final class WishMonthFeatureTests: ViewModelTestCase {
    private var database: AppDatabase!
    private var repository: WishRepositoryImpl!
    private var notificationManager: MockNotificationManager!
    private var preference: Preference!
    private var router: AppRouter!
    /// 기기 시간대. 저장소의 기간 기한 맞춤(`Calendar.current`)과 같은 날로 읽히게 한다
    private var calendar = Calendar(identifier: .gregorian)
    private var today: Date!

    override func setUpWithError() throws {
        try super.setUpWithError()
        calendar.firstWeekday = 1
        today = date(2026, 12, 22, hour: 10)
        database = try AppDatabase.makeInMemory()
        repository = WishRepositoryImpl(database: database)
        notificationManager = MockNotificationManager()
        preference = Preference(name: "test.wish.month")
        preference.celebratedBadgeIds = Set(BadgeCalculator.calculate(finishedWishes: []).map(\.type.rawValue))
        router = AppRouter(dependency: .init(wishRepository: repository, deepLinkStore: Preference(name: "test.wish.month.router")))
        router.mainDidAppear()
    }

    override func tearDown() {
        database = nil
        repository = nil
        notificationManager = nil
        preference = nil
        router = nil
        super.tearDown()
    }

    // MARK: GH-207 TC1

    func test_GH207_TC1_같은날싶두개면_이모지하나와더있는수가보이고_누르면모두보인다() throws {
        // Given
        try add(Wish(id: "a", emoji: "🎄", category: .wantToDo, title: "트리", endDate: endOfDay(12, 25), createdAt: date(2026, 1, 1)))
        try add(Wish(id: "b", emoji: "🍰", category: .wantToGo, title: "케이크", endDate: endOfDay(12, 25), createdAt: date(2026, 1, 2)))
        let sut = makeSut()

        // When
        sut.send(.onAppear)
        sut.send(.selectDay(date(2026, 12, 25)))

        // Then
        let cell = day(25, of: sut)
        XCTAssertEqual(cell?.emoji, "🎄")
        XCTAssertEqual(cell?.extraCount, 1)
        XCTAssertEqual(sut.state.dayWishes.map(\.id), ["a", "b"])
    }

    // MARK: GH-207 TC2

    func test_GH207_TC2_이룬싶은_기한이아니라이룬날에_흐리게보인다() throws {
        // Given
        try add(Wish(id: "a", emoji: "🍜", endDate: endOfDay(12, 10), finishDate: date(2026, 12, 5), isSuccess: true))
        let sut = makeSut()

        // When
        sut.send(.onAppear)

        // Then
        XCTAssertEqual(day(5, of: sut)?.emoji, "🍜")
        XCTAssertEqual(day(5, of: sut)?.isEmojiFinished, true)
        XCTAssertEqual(day(10, of: sut)?.wishCount, 0)
    }

    func test_GH207_TC2_같은날이면_이루기전싶이먼저다() throws {
        // Given: 이룬 싶을 먼저 담았다
        try add(Wish(id: "done", emoji: "🍜", finishDate: date(2026, 12, 25), isSuccess: true, createdAt: date(2026, 1, 1)))
        try add(Wish(id: "open", emoji: "🎄", endDate: endOfDay(12, 25), createdAt: date(2026, 2, 1)))
        let sut = makeSut()

        // When
        sut.send(.onAppear)
        sut.send(.selectDay(date(2026, 12, 25)))

        // Then
        XCTAssertEqual(day(25, of: sut)?.emoji, "🎄")
        XCTAssertEqual(day(25, of: sut)?.isEmojiFinished, false)
        XCTAssertEqual(sut.state.dayWishes.map(\.id), ["open", "done"])
    }

    // MARK: GH-207 TC3

    func test_GH207_TC3_기간기한싶은_말일칸에없고_기한만정한싶에센다() throws {
        // Given
        try add(Wish(id: "year", emoji: "🎹", endDate: endOfDay(12, 31), deadlineKind: .year))
        let sut = makeSut()

        // When
        sut.send(.onAppear)

        // Then
        XCTAssertEqual(day(31, of: sut)?.wishCount, 0)
        XCTAssertEqual(sut.state.periodWishes.map(\.id), ["year"])
        XCTAssertFalse(sut.state.isPeriodExpanded)

        // When
        sut.send(.togglePeriodWishes)

        // Then
        XCTAssertTrue(sut.state.isPeriodExpanded)
    }

    // MARK: GH-207 TC4, TC14, TC16

    func test_GH207_TC4_TC14_빈날에날짜없는싶을정하면_날짜기한으로저장되고_달력에보인다() throws {
        // Given: 로그인·서버 없이 로컬 DB 만 있다
        try add(Wish(id: "picnic", emoji: "🧺", title: "한강에서 피크닉"))
        let sut = makeSut()
        sut.send(.onAppear)
        sut.send(.selectDay(date(2026, 12, 26)))
        XCTAssertTrue(sut.state.isEmptyStateVisible)
        let pick = try openPick(sut)
        XCTAssertEqual(pick.title, "12월 26일 토요일, 뭐 할까요?")
        XCTAssertEqual(pick.confirmTitle, "12월 26일로 정하기")

        // When
        pick.send(.selectWish(id: "picnic"))
        pick.send(.tapConfirm)
        pick.send(.tapConfirm)
        sut.send(.sheetDismissed)

        // Then
        let saved = repository.fetchWish(id: "picnic")
        XCTAssertEqual(saved?.endDate, endOfDay(12, 26))
        XCTAssertEqual(saved?.deadlineKind, .date)
        XCTAssertEqual(day(26, of: sut)?.emoji, "🧺")
        XCTAssertEqual(sut.state.dayWishes.map(\.id), ["picnic"])
        XCTAssertEqual(sut.state.toast?.message, "🗓️ 12월 26일로 정했어요")
        XCTAssertNil(sut.state.sheet)
    }

    func test_GH207_TC16_정하기에성공하면_schedule로그가1건전송된다() throws {
        // Given
        try add(Wish(id: "picnic"))
        let sut = makeSut()
        sut.send(.onAppear)
        let pick = try openPick(sut)

        // When
        pick.send(.selectWish(id: "picnic"))
        pick.send(.tapConfirm)

        // Then
        let events = clickEvents(objectId: .scheduleWishOnDay)
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.screen, .wishCalendar)
        XCTAssertEqual(events.first?.extraParameters?[.objectType] as? LogObjectType, .button)
    }

    // MARK: GH-207 TC5

    func test_GH207_TC5_고르지않고닫으면_아무싶도바뀌지않는다() throws {
        // Given
        try add(Wish(id: "picnic"))
        let sut = makeSut()
        sut.send(.onAppear)
        let pick = try openPick(sut)
        XCTAssertFalse(pick.state.canConfirm)

        // When: 꺼진 버튼은 눌러도 저장하지 않는다
        pick.send(.tapConfirm)
        sut.send(.sheetDismissed)

        // Then
        XCTAssertNil(repository.fetchWish(id: "picnic")?.endDate)
        XCTAssertNil(sut.state.toast)
        XCTAssertNil(router.writeCategory)
        XCTAssertTrue(clickEvents(objectId: .scheduleWishOnDay).isEmpty)
    }

    // MARK: GH-207 TC6

    func test_GH207_TC6_지난날은_싶만보이고_이날할싶이없다() throws {
        // Given
        try add(Wish(id: "a", endDate: endOfDay(12, 21)))
        try add(Wish(id: "free"))
        let sut = makeSut()
        sut.send(.onAppear)
        XCTAssertTrue(sut.state.canAdd, "오늘은 넣을 수 있다")

        // When
        sut.send(.selectDay(date(2026, 12, 21)))
        sut.send(.tapAdd)

        // Then
        XCTAssertEqual(sut.state.dayWishes.map(\.id), ["a"])
        XCTAssertFalse(sut.state.canAdd)
        XCTAssertNil(sut.state.sheet)

        // When: 싶이 없는 지난 날
        sut.send(.selectDay(date(2026, 12, 20)))

        // Then
        XCTAssertFalse(sut.state.isEmptyStateVisible)
    }

    // MARK: GH-207 TC7, TC17

    func test_GH207_TC7_TC17_날짜없는싶이없으면_그날짜작성화면이바로열리고_write로그가1건전송된다() throws {
        // Given
        try add(Wish(id: "a", endDate: endOfDay(12, 26)))
        let sut = makeSut()
        sut.send(.onAppear)
        sut.send(.selectDay(date(2026, 12, 26)))

        // When
        sut.send(.tapAdd)

        // Then
        XCTAssertNil(sut.state.sheet)
        XCTAssertNotNil(router.writeCategory)
        XCTAssertEqual(router.writeDeadline, date(2026, 12, 26))
        XCTAssertEqual(clickEvents(objectId: .writeWishOnDay).map(\.screen), [.wishCalendar])
    }

    func test_GH207_TC17_시트의새로적기는_시트가닫힌뒤작성화면을열고_로그가1건전송된다() throws {
        // Given
        try add(Wish(id: "free"))
        let sut = makeSut()
        sut.send(.onAppear)
        let pick = try openPick(sut)

        // When
        pick.send(.tapWrite)

        // Then: 시트가 닫히기 전에는 열지 않는다
        XCTAssertEqual(pick.route, .dismiss)
        XCTAssertNil(router.writeCategory)

        // When
        sut.send(.sheetDismissed)

        // Then
        XCTAssertEqual(router.writeDeadline, date(2026, 12, 22))
        XCTAssertNotNil(router.writeCategory)
        XCTAssertEqual(clickEvents(objectId: .writeWishOnDay).count, 1)
    }

    // MARK: GH-207 TC8

    func test_GH207_TC8_보내준싶과지운싶은_보이지않는다() throws {
        // Given
        try add(Wish(id: "letGo", endDate: endOfDay(12, 25)))
        try add(Wish(id: "deleted", endDate: endOfDay(12, 25)))
        _ = try repository.letGoWish(wishId: "letGo", reason: nil, note: "").get()
        repository.deleteWish(id: "deleted")
        let sut = makeSut()

        // When
        sut.send(.onAppear)

        // Then
        XCTAssertEqual(day(25, of: sut)?.wishCount, 0)
    }

    // MARK: GH-207 TC9, TC10

    func test_GH207_TC9_알림이있는올해안싶을정하면_예전알림이지워지고_새날짜로다시예약된다() throws {
        // Given
        let scheduler = MockLocalNotificationScheduling()
        let manager = makeRealNotificationManager(scheduler: scheduler)
        let notification = SeepNotification(type: .targetDay, time: date(2026, 1, 1, hour: 9))
        try add(Wish(id: "year", title: "피아노", endDate: endOfDay(12, 31), deadlineKind: .year, notifications: [notification]))
        manager.reserveNotifications(wish: try XCTUnwrap(repository.fetchWish(id: "year")))
        let sut = makeSut(notificationManager: manager)
        sut.send(.onAppear)
        sut.send(.selectDay(date(2026, 12, 26)))
        let pick = try openPick(sut)

        // When
        pick.send(.selectWish(id: "year"))
        pick.send(.tapConfirm)

        // Then
        let saved = try XCTUnwrap(repository.fetchWish(id: "year")?.notifications.first)
        XCTAssertTrue(scheduler.removedIdentifiers.contains([saved.id]))
        XCTAssertEqual(scheduler.pending.count, 1)
        let components = (scheduler.pending[saved.id]?.trigger as? UNCalendarNotificationTrigger)?.dateComponents
        XCTAssertEqual([components?.month, components?.day, components?.hour], [12, 26, 9])
    }

    func test_GH207_TC10_알림이없는싶은_날짜를정해도_알림이생기지않는다() throws {
        // Given
        let scheduler = MockLocalNotificationScheduling()
        try add(Wish(id: "free"))
        let sut = makeSut(notificationManager: makeRealNotificationManager(scheduler: scheduler))
        sut.send(.onAppear)
        let pick = try openPick(sut)

        // When
        pick.send(.selectWish(id: "free"))
        pick.send(.tapConfirm)

        // Then
        XCTAssertNotNil(repository.fetchWish(id: "free")?.endDate)
        XCTAssertTrue(scheduler.pending.isEmpty)
        XCTAssertEqual(repository.fetchWish(id: "free")?.notifications.count, 0)
    }

    // MARK: GH-207 TC11

    func test_GH207_TC11_첫요일이월요일이면_월요일부터시작하고_날짜와요일이맞는다() {
        // Given
        calendar.firstWeekday = 2

        // When
        let sut = makeSut()
        sut.send(.onAppear)

        // Then: 2026년 12월 1일은 화요일
        XCTAssertEqual(WishMonth.weekdaySymbols(locale: Locale(identifier: "ko"), calendar: calendar), ["월", "화", "수", "목", "금", "토", "일"])
        XCTAssertEqual(sut.state.month.leadingBlankCount, 1)
        XCTAssertEqual(sut.state.month.days.count, 31)
        for (index, day) in sut.state.month.days.enumerated() {
            let column = (index + 1) % 7
            XCTAssertEqual(calendar.component(.weekday, from: day.date), (column + 1) % 7 + 1)
        }

        // When: 일요일부터인 기기
        calendar.firstWeekday = 1

        // Then
        XCTAssertEqual(makeSut().state.month.leadingBlankCount, 2)
        XCTAssertEqual(WishMonth.weekdaySymbols(locale: Locale(identifier: "ko"), calendar: calendar).first, "일")
    }

    // MARK: GH-207 TC12, TC16

    func test_GH207_TC12_TC16_저장에실패하면_오류를알리고_달력은그대로고_로그가없다() throws {
        // Given
        let failing = MockWishRepository()
        let wish = Wish(id: "free", emoji: "🧺")
        failing.activeWishesResult = [wish]
        failing.fetchWishResult = [wish]
        failing.updateDeadlineResult = .failure(.writeFailed)
        let sut = makeSut(repository: failing)
        sut.send(.onAppear)
        let before = sut.state.month
        let pick = try openPick(sut)

        // When
        pick.send(.selectWish(id: "free"))
        pick.send(.tapConfirm)

        // Then
        XCTAssertEqual(pick.route, .errorAlert(message: "저장하지 못했어요. 다시 시도해 주세요."))
        XCTAssertTrue(pick.state.canConfirm, "다시 시도할 수 있다")
        XCTAssertEqual(sut.state.month, before)
        XCTAssertTrue(notificationManager.cancelledWishes.isEmpty)
        XCTAssertTrue(notificationManager.reservedWishes.isEmpty)
        XCTAssertTrue(clickEvents(objectId: .scheduleWishOnDay).isEmpty)
    }

    func test_GH207_TC12_시트를연사이이룬싶은_날짜를바꾸지않고오류를알린다() throws {
        // Given
        try add(Wish(id: "free"))
        let sut = makeSut()
        sut.send(.onAppear)
        let pick = try openPick(sut)
        _ = try repository.finishWish(wish: Wish(id: "free")).get()

        // When
        pick.send(.selectWish(id: "free"))
        pick.send(.tapConfirm)

        // Then
        XCTAssertNil(repository.fetchWish(id: "free")?.endDate)
        XCTAssertEqual(pick.route, .errorAlert(message: "저장하지 못했어요. 다시 시도해 주세요."))
    }

    // MARK: GH-207 TC19

    func test_GH207_TC19_고르기시트에는_날짜없는싶과기간싶만_최근에담은순으로보인다() throws {
        // Given
        try add(Wish(id: "old", createdAt: date(2026, 1, 1)))
        try add(Wish(id: "period", endDate: endOfDay(12, 31), deadlineKind: .year, createdAt: date(2026, 3, 1)))
        try add(Wish(id: "new", category: .wantToGo, createdAt: date(2026, 5, 1)))
        try add(Wish(id: "dated", endDate: endOfDay(12, 25)))
        try add(Wish(id: "done", finishDate: date(2026, 12, 1), isSuccess: true))
        let sut = makeSut()
        sut.send(.onAppear)

        // When
        let pick = try openPick(sut)

        // Then
        XCTAssertEqual(pick.state.rows.map(\.id), ["new", "period", "old"])
        XCTAssertEqual(pick.state.rows.map { $0.periodStyle != nil }, [false, true, false])
    }

    // MARK: GH-207 TC20

    func test_GH207_TC20_체크하면_소감시트가뜨고_닫으면이룬날로옮겨가고토스트가뜬다() throws {
        // Given: 저장소는 이룬 날을 실제 오늘로 남긴다. 어느 날 돌려도 기한이 이룬 날과 겹치지 않게 실제 오늘 기준으로 잡는다
        let deadline = try XCTUnwrap(calendar.date(byAdding: .day, value: 3, to: calendar.startOfDay(for: Date())))
        try add(Wish(id: "tree", emoji: "🎄", endDate: deadline))
        let sut = makeSut()
        sut.send(.onAppear)
        sut.send(.selectDay(deadline))

        // When
        sut.send(.tapFinish(id: "tree"))

        // Then: 흐름이 끝날 때까지 원래 칸에 흐리게 남는다
        guard case .finishNote = sut.state.sheet else { return XCTFail("소감 시트가 떠야 한다") }
        XCTAssertEqual(notificationManager.cancelledWishes.map(\.id), ["tree"])
        XCTAssertEqual(sut.state.dayWishes.map(\.isFinished), [true])
        XCTAssertEqual(clickEvents(objectId: .finish).map(\.screen), [.wishCalendar])

        // When
        sut.send(.sheetDismissed)

        // Then
        XCTAssertNil(sut.state.sheet)
        XCTAssertTrue(sut.state.dayWishes.isEmpty)
        XCTAssertEqual(sut.state.toast?.message, "👏 이룬 싶에 담았어요")
        XCTAssertTrue(router.showsFinishedDot)
    }

    func test_GH207_TC20_다른곳에서이미이룬싶을체크하면_완료기록을덮어쓰지않는다() throws {
        // Given: 달력을 연 뒤 위젯·다른 기기에서 이뤘다
        try add(Wish(id: "tree", endDate: endOfDay(12, 25)))
        let sut = makeSut()
        sut.send(.onAppear)
        _ = try repository.finishWish(wish: Wish(id: "tree")).get()
        let finished = try XCTUnwrap(repository.fetchWish(id: "tree"))

        // When
        sut.send(.tapFinish(id: "tree"))

        // Then
        XCTAssertNil(sut.state.sheet)
        XCTAssertEqual(repository.fetchWish(id: "tree")?.finishDate, finished.finishDate)
        XCTAssertTrue(clickEvents(objectId: .finish).isEmpty)
    }

    func test_GH207_TC13_달력을연채로동기화되면_바로보인다() throws {
        // Given
        let sut = makeSut()
        sut.send(.onAppear)

        // When: 화면을 거치지 않고 DB 가 바뀐다
        try add(Wish(id: "picnic", emoji: "🧺", endDate: endOfDay(12, 26)))
        RunLoop.main.run(until: Date().addingTimeInterval(0.1)) // DB 변경 알림은 메인 큐로 온다

        // Then
        XCTAssertEqual(sut.state.month.days[25].emoji, "🧺")
    }

    func test_GH207_TC20_새배지를얻으면_소감시트뒤에축하시트가뜬다() throws {
        // Given
        preference.celebratedBadgeIds = []
        try add(Wish(id: "tree", endDate: endOfDay(12, 25)))
        let sut = makeSut()
        sut.send(.onAppear)

        // When
        sut.send(.tapFinish(id: "tree"))
        sut.send(.sheetDismissed)

        // Then
        guard case .badgeCelebration = sut.state.sheet else { return XCTFail("배지 축하 시트가 떠야 한다") }
        XCTAssertNil(sut.state.toast)

        // When
        sut.send(.sheetDismissed)

        // Then
        XCTAssertNil(sut.state.sheet)
        XCTAssertNotNil(sut.state.toast)
    }

    // MARK: GH-207 TC21

    func test_GH207_TC21_달을옮기면1일을_이번달이면오늘을고르고_오늘로돌아온다() {
        // Given
        let sut = makeSut()
        sut.send(.onAppear)
        XCTAssertEqual(sut.state.selectedDay, date(2026, 12, 22))

        // When: 해를 넘긴다
        sut.send(.moveMonth(by: 1))

        // Then
        XCTAssertEqual(sut.state.month.start, date(2027, 1, 1))
        XCTAssertEqual(sut.state.selectedDay, date(2027, 1, 1))
        XCTAssertTrue(sut.pageStarts.contains(date(2027, 1, 1)))

        // When
        sut.send(.moveMonth(by: -1))

        // Then
        XCTAssertEqual(sut.state.month.start, date(2026, 12, 1))
        XCTAssertEqual(sut.state.selectedDay, date(2026, 12, 22))

        // When
        sut.send(.moveMonth(by: -3))
        XCTAssertEqual(sut.state.month.start, date(2026, 9, 1))
        sut.send(.tapToday)

        // Then
        XCTAssertEqual(sut.state.month.start, date(2026, 12, 1))
        XCTAssertEqual(sut.state.selectedDay, date(2026, 12, 22))
        XCTAssertEqual(sut.state.month.days.filter(\.isToday).map(\.number), [22])
    }

    // MARK: GH-207 TC22

    func test_GH207_TC22_VoiceOver는_날짜와요일과싶수를읽는다() throws {
        // Given
        try add(Wish(id: "a", endDate: endOfDay(12, 25)))
        try add(Wish(id: "b", endDate: endOfDay(12, 25)))
        let sut = makeSut()

        // When
        sut.send(.onAppear)

        // Then
        XCTAssertEqual(day(25, of: sut)?.accessibilityLabel(calendar: calendar), "12월 25일 금요일, 싶 2개")
        XCTAssertEqual(day(26, of: sut)?.accessibilityLabel(calendar: calendar), "12월 26일 토요일")
    }

    // MARK: GH-207 TC24

    func test_GH207_TC24_아이패드에서는_달력이목록열에쌓이고_상세는옆열에열린다() throws {
        // Given
        try add(Wish(id: "tree", endDate: endOfDay(12, 25)))
        router.setRegularLayout(true)
        router.push(.wishCalendar)
        let sut = makeSut()
        sut.send(.onAppear)

        // When
        sut.send(.tapWish(id: "tree"))

        // Then
        XCTAssertEqual(router.wishPath, [.wishCalendar])
        XCTAssertEqual(router.padSelection, PadWishSelection(id: "tree", isFinished: false))
    }

    // MARK: Helpers

    private func makeSut(
        repository: WishRepository? = nil,
        notificationManager: NotificationManagerProtocol? = nil
    ) -> WishMonthViewModel {
        WishMonthViewModel(dependency: .init(
            wishRepository: repository ?? self.repository,
            notificationManager: notificationManager ?? self.notificationManager,
            logManager: logManager,
            preference: preference,
            photoStorage: MockWishPhotoStorage(),
            router: router,
            now: { [today] in today ?? Date() },
            calendar: calendar
        ))
    }

    private func makeRealNotificationManager(scheduler: MockLocalNotificationScheduling) -> NotificationManager {
        NotificationManager(
            scheduler: scheduler,
            nearbyAlertScheduler: MockNearbyAlertScheduler(),
            onThisDay: MockOnThisDayNotificationRefreshing(),
            now: { [today] in today ?? Date() }
        )
    }

    private func openPick(_ sut: WishMonthViewModel, file: StaticString = #filePath, line: UInt = #line) throws -> WishDayPickViewModel {
        sut.send(.tapAdd)
        guard case .pick(let viewModel) = sut.state.sheet else {
            XCTFail("고르기 시트가 떠야 한다", file: file, line: line)
            throw RepositoryError.targetNotFound
        }
        return viewModel
    }

    private func add(_ wish: Wish) throws {
        _ = try repository.addWish(wish).get()
    }

    private func day(_ number: Int, of sut: WishMonthViewModel) -> WishMonthDay? {
        sut.state.month.days.first { $0.number == number }
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)) ?? .distantPast
    }

    private func endOfDay(_ month: Int, _ day: Int) -> Date {
        date(2026, month, day, hour: 23).addingTimeInterval(59 * 60 + 59)
    }
}
