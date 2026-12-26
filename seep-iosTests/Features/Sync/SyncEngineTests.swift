import XCTest

@testable import seep_ios

/// 동기화 v1 (GH-93 R-32 ~ R-39, 설계 §5·§6). 기기 두 대 = 메모리 DB 두 개 + 메모리 서버 하나
final class SyncEngineTests: XCTestCase {
    // 확장 파일(SyncEngineTests+MultiDevice)에서도 쓰므로 private 이 아니다
    var server: FakeSyncServer!
    var photoServer: FakePhotoServer!
    var deviceA: SyncTestDevice!
    var deviceB: SyncTestDevice!
    let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    override func setUpWithError() throws {
        try super.setUpWithError()
        server = FakeSyncServer()
        photoServer = FakePhotoServer()
        deviceA = try SyncTestDevice(server: server, photoServer: photoServer, clock: start)
        deviceB = try SyncTestDevice(server: server, photoServer: photoServer, clock: start.addingTimeInterval(5))
    }

    override func tearDown() {
        server = nil
        photoServer = nil
        deviceA = nil
        deviceB = nil
        super.tearDown()
    }

    func signInBoth(uid: String = "uid-1") async {
        let outcomeA = await deviceA.engine.startSession(uid: uid) { _, _ in }
        let outcomeB = await deviceB.engine.startSession(uid: uid) { _, _ in }
        XCTAssertEqual(outcomeA, .merged)
        XCTAssertEqual(outcomeB, .merged)
    }

    // MARK: TC-23

    func test_GH93_TC23_앱과위젯어느경로로쓰든_아웃박스에줄이쌓인다() throws {
        // Given / When: 앱 저장소로 위시·단계·태그·저금·일지, 위젯 저장소로 단계 체크
        _ = try deviceA.repository.addWish(Wish(id: "w1", title: "제주", steps: [WishStep(id: "s1", title: "항공권", order: 0)], tags: ["여행"])).get()
        _ = try deviceA.repository.addSaving(wishId: "w1", amount: 1_000).get()
        _ = try deviceA.repository.addJournal(wishId: "w1", text: "오늘 검색").get()

        // Then
        XCTAssertEqual(deviceA.outboxTables(), ["wish", "wishStep", "wishTag", "wishSaving", "wishJournal"])

        // When: 위젯 프로세스의 쓰기만 따로
        deviceA.store.clearOutbox()
        let widgetRepository = WidgetCheckRepositoryImpl(database: deviceA.database)
        _ = try widgetRepository.checkStep(wishId: "w1", stepId: "s1").get()

        // Then
        XCTAssertTrue(deviceA.outboxTables().contains("wishStep"))
    }

    func test_GH93_TC23_태그가있는280기기에서올리면_v7v8v10이돌고_기존태그가큐에들어간다() throws {
        // Given: 2.8.0 기기 — v9(태그)까지만 돈 DB에 태그 달린 위시.
        // 지금 레코드에는 v9 뒤에 생긴 컬럼(v12 startedAt)이 있어 저장소로 쓰지 않고 그때 스키마대로 SQL 로 넣는다 (GH-143)
        let database = try AppDatabase.makeInMemory(migratedUpTo: "v9", seedSQL: [
            "INSERT INTO wish (id, category, title, hashtag, createdAt, updatedAt) VALUES ('w1', 'category_want_to_do', '제주', '여행', 100, 10)",
            "INSERT INTO wishTag (id, wishId, name, \"order\", createdAt, updatedAt) VALUES ('t1', 'w1', '여행', 0, 10, 10)"
        ])

        // When: 넣은 뒤 남은 마이그레이션(v7·v8·v10·v12)이 돈다
        try database.migrateToLatest()

        // Then: 트리거(v7)가 생기기 전에 쓴 위시는 큐에 없고, 태그만 v10이 넣는다
        let queued = SyncStore(database: database).pendingDocuments(limit: 100)?.documents.map(\.collection) ?? []
        XCTAssertEqual(queued, [.wishTag])
    }

    // MARK: TC-24

    func test_GH93_TC24_push가성공하면_아웃박스가비고_실패하면그대로남는다() async throws {
        // Given
        await signInBoth()
        _ = try deviceA.repository.addWish(Wish(id: "w1", title: "제주")).get()

        // When: 실패
        server.failPush = true
        let failed = await deviceA.engine.sync(trigger: .localChange)

        // Then
        XCTAssertEqual(failed.failedStage, "push")
        XCTAssertEqual(deviceA.store.pendingCount(), 1)

        // When: 성공
        server.failPush = false
        let succeeded = await deviceA.engine.sync(trigger: .localChange)

        // Then
        XCTAssertNil(succeeded.failedStage)
        XCTAssertEqual(succeeded.pushed, 1)
        XCTAssertEqual(deviceA.store.pendingCount(), 0)
        XCTAssertNotNil(server.documents[.wish]?["w1"])
    }

    // MARK: GH-146 TC-12

    func test_GH146_TC12_A와A의체크위젯에서단계를체크하고동기화하면_B에서doneAt이같고잔디에들어간다() async throws {
        // Given
        await signInBoth()
        _ = try deviceA.repository.addWish(Wish(id: "w1", title: "제주", steps: [
            WishStep(id: "s1", title: "항공권", order: 0),
            WishStep(id: "s2", title: "숙소", order: 1)
        ])).get()
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)

        // When: A 앱에서 한 단계, A 의 체크 위젯에서 한 단계를 체크하고 동기화
        deviceA.tick(60)
        _ = try deviceA.repository.toggleStep(wishId: "w1", stepId: "s1").get()
        let widgetNow = deviceA.clock.addingTimeInterval(30)
        let suiteName = "test.syncEngine.gh146"
        UserDefaults().removePersistentDomain(forName: suiteName)
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let widget = WidgetCheckRepositoryImpl(
            database: deviceA.database,
            store: WidgetCheckStore(userDefaults: UserDefaults(suiteName: suiteName)),
            now: { widgetNow }
        )
        _ = try widget.checkStep(wishId: "w1", stepId: "s2").get()
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)

        // Then
        let stepsA = try deviceA.database.snapshot().steps.sorted { $0.order < $1.order }
        let stepsB = try deviceB.database.snapshot().steps.sorted { $0.order < $1.order }
        XCTAssertEqual(stepsA.compactMap(\.doneAt).count, 2)
        XCTAssertEqual(stepsB.map(\.doneAt), stepsA.map(\.doneAt))
        let activitiesB = deviceB.repository.fetchActivities(from: .distantPast, to: .distantFuture)
        XCTAssertTrue(activitiesB.contains { $0.kind == .stepDone(stepTitle: "항공권") && $0.date == stepsA[0].doneAt })
        XCTAssertTrue(activitiesB.contains { $0.kind == .stepDone(stepTitle: "숙소") && $0.date == widgetNow })
    }

    func test_GH146_TC12_v11전앱이풀었다다시체크하면_서버doneAt을그대로따르고_기기마다같다() async throws {
        // Given: B(새 앱)에서 체크해 서버에 doneAt 이 있다
        await signInBoth()
        _ = try deviceB.repository.addWish(Wish(id: "w1", title: "제주", steps: [WishStep(id: "s1", title: "항공권", order: 0)])).get()
        deviceB.tick(60)
        _ = try deviceB.repository.toggleStep(wishId: "w1", stepId: "s1").get()
        let firstCheck = try XCTUnwrap(try deviceB.database.snapshot().steps.first?.doneAt)
        await deviceB.engine.sync(trigger: .manual)

        // When: v11 전 앱(doneAt 을 모름)이 풀었다가 다시 체크한다 — 서버는 merge 라 doneAt 을 그대로 둔다
        func oldAppWrite(isDone: Int64, at seconds: Double) throws {
            var fields = try XCTUnwrap(server.documents[.wishStep]?["s1"]?.fields)
            fields["isDone"] = .integer(isDone)
            fields["updatedAt"] = .double(seconds)
            server.put(.wishStep, id: "s1", fields: fields)
        }
        try oldAppWrite(isDone: 0, at: firstCheck.timeIntervalSinceReferenceDate + 86_400)
        await deviceB.engine.sync(trigger: .manual)
        // 안 된 단계는 doneAt 이 남아 있어도 잔디에 세지 않는다
        XCTAssertTrue(deviceB.repository.fetchActivities(from: .distantPast, to: .distantFuture).allSatisfy { $0.kind == .added })
        try oldAppWrite(isDone: 1, at: firstCheck.timeIntervalSinceReferenceDate + 2 * 86_400)
        await deviceB.engine.sync(trigger: .manual)
        await deviceA.engine.sync(trigger: .manual)

        // Then: 알려진 한계(R-10) — 다시 체크한 날을 알 수 없어 서버의 처음 체크 시각을 쓰고, 두 기기가 같은 날을 본다
        XCTAssertEqual(try deviceB.database.snapshot().steps.first?.doneAt, firstCheck)
        XCTAssertEqual(try deviceA.database.snapshot().steps.first?.doneAt, firstCheck)
    }

    // MARK: GH-143 TC13

    func test_GH143_TC13_A에서시작했어요를누르고동기화하면_B에서같은시작시각과하는중으로보이고_되돌리기도반영된다() async throws {
        // Given
        await signInBoth()
        _ = try deviceA.repository.addWish(Wish(id: "w1", title: "서핑")).get()
        _ = try deviceA.repository.addWish(Wish(id: "w2", title: "기타")).get()
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)

        // When
        deviceA.tick(60)
        let startedAt = try XCTUnwrap(deviceA.repository.updateStarted(wishId: "w1", isStarted: true).get().startedAt)
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)

        // Then: 시작 시각이 같고, 칩 수·n일째가 같다
        let wishesA = deviceA.repository.fetchWishes(category: .wantToDo, sort: .deadlineOrder, isOnlyFinished: false)
        let wishesB = deviceB.repository.fetchWishes(category: .wantToDo, sort: .deadlineOrder, isOnlyFinished: false)
        XCTAssertEqual(deviceB.repository.fetchWish(id: "w1")?.startedAt, startedAt)
        XCTAssertEqual(wishesB.filter(\.isInProgress).map(\.id), ["w1"])
        XCTAssertEqual(wishesB.filter(\.isInProgress).count, wishesA.filter(\.isInProgress).count)
        let today = start.addingTimeInterval(86_400 * 3)
        XCTAssertEqual(
            wishesB.compactMap { WishStartStatus.inProgressDays(of: $0, now: today) },
            wishesA.compactMap { WishStartStatus.inProgressDays(of: $0, now: today) }
        )

        // When: A에서 되돌린다
        deviceA.tick(60)
        _ = try deviceA.repository.updateStarted(wishId: "w1", isStarted: false).get()
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)

        // Then
        XCTAssertNil(deviceB.repository.fetchWish(id: "w1")?.startedAt)
    }

    // MARK: GH-139 TC14

    func test_GH139_TC14_A에서좋았어요를고르고동기화하면_B에서같은값이고_모아보기집계가A와같다() async throws {
        // Given: 같은 계정의 A·B에 이룬 싶 셋
        await signInBoth()
        for id in ["w1", "w2", "w3"] {
            let wish = try deviceA.repository.addWish(Wish(id: id, title: id)).get()
            _ = try deviceA.repository.finishWish(wish: wish).get()
        }
        _ = try deviceA.repository.updateFinishNote(wishId: "w2", note: "", feeling: .same).get()
        _ = try deviceA.repository.updateFinishNote(wishId: "w3", note: "무난", feeling: .worse).get()
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)

        // When: A에서 이룬 순간 "좋았어요"를 고르고 동기화
        deviceA.tick(60)
        _ = try deviceA.repository.updateFinishNote(wishId: "w1", note: "최고", feeling: .better).get()
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)

        // Then
        XCTAssertEqual(deviceB.repository.fetchWish(id: "w1")?.finishFeeling, .better)
        XCTAssertEqual(deviceB.repository.fetchWish(id: "w1")?.finishNote, "최고")
        XCTAssertEqual(server.documents[.wish]?["w1"]?.fields["finishFeeling"], .text("better"))
        let summaryA = ExpectationSummary.make(finishedWishes: deviceA.repository.fetchAllFinishedWishes())
        let summaryB = ExpectationSummary.make(finishedWishes: deviceB.repository.fetchAllFinishedWishes())
        XCTAssertNotNil(summaryB)
        XCTAssertEqual(summaryB, summaryA)
        XCTAssertEqual(summaryB?.betterCount, 1)
    }

    func test_GH139_TC20_구버전앱이완료를취소해서버에옛답이남으면_받은기기가비우고서버에서도지운다() async throws {
        // Given: A에서 좋았어요로 이룬 싶
        await signInBoth()
        let wish = try deviceA.repository.addWish(Wish(id: "w1", title: "라멘")).get()
        _ = try deviceA.repository.finishWish(wish: wish).get()
        _ = try deviceA.repository.updateFinishNote(wishId: "w1", note: "", feeling: .better).get()
        await deviceA.engine.sync(trigger: .manual)

        // When: v13 전 앱이 완료를 취소해 올린다 — 모르는 finishFeeling 은 보내지 않아 서버에 그대로 남는다
        var fields = try XCTUnwrap(server.documents[.wish]?["w1"]?.fields)
        fields["isSuccess"] = .integer(0)
        fields["finishDate"] = .null
        fields["finishNote"] = .text("")
        fields["updatedAt"] = .double(900_000_000)
        server.put(.wish, id: "w1", fields: fields)
        await deviceB.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)

        // Then: 받은 기기는 비우고, 다시 올려 서버의 옛 답도 지운다
        XCTAssertEqual(deviceB.repository.fetchWish(id: "w1")?.isSuccess, false)
        XCTAssertNil(deviceB.repository.fetchWish(id: "w1")?.finishFeeling)
        XCTAssertEqual(server.documents[.wish]?["w1"]?.fields["finishFeeling"], .text(""))
        XCTAssertEqual(server.documents[.wish]?["w1"]?.fields["updatedAt"], .double(900_000_000))
    }

    // MARK: GH-118 TC13

    func test_GH118_TC13_A에서기한을올해안에로정하고동기화하면_B에서같은종류와마감_뱃지_알림설정으로보인다() async throws {
        // Given
        await signInBoth()
        _ = try deviceA.repository.addWish(Wish(id: "w1", title: "서핑", notifications: [])).get()
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)

        // When: A에서 올해 안에로 정하고 알림을 단다
        deviceA.tick(60)
        let end = (Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 31)) ?? start).endOfDay
        let original = try XCTUnwrap(deviceA.repository.fetchWish(id: "w1"))
        var edited = original
        edited.endDate = end
        edited.deadlineKind = .year
        edited.notifications = [SeepNotification(id: "n1", type: .weekAgo, time: Date(timeIntervalSinceReferenceDate: 0))]
        _ = try deviceA.repository.updateWish(edited).get()
        await deviceA.engine.sync(trigger: .manual)
        let report = await deviceB.engine.sync(trigger: .manual)

        // Then
        let wishA = try XCTUnwrap(deviceA.repository.fetchWish(id: "w1"))
        let wishB = try XCTUnwrap(deviceB.repository.fetchWish(id: "w1"))
        XCTAssertEqual(wishB.deadlineKind, .year)
        XCTAssertEqual(wishB.endDate, end)
        XCTAssertEqual(wishB.notifications.map(\.id), wishA.notifications.map(\.id))
        let today = end.addingTimeInterval(-86_400 * 40)
        XCTAssertEqual(DdayBadgeStyle(wish: wishB, today: today), DdayBadgeStyle(wish: wishA, today: today))
        // 받은 기기는 바뀐 위시의 알림을 다시 예약한다(받기 후처리, 설계 §6.1)
        XCTAssertEqual(report.changedWishIds, ["w1"])

        // When: A에서 기한을 없앤다
        deviceA.tick(60)
        _ = try deviceA.repository.updateDeadline(wishId: "w1", endDate: nil, kind: .year).get()
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)

        // Then
        XCTAssertEqual(deviceB.repository.fetchWish(id: "w1")?.deadlineKind, .date)
        XCTAssertNil(deviceB.repository.fetchWish(id: "w1")?.endDate)
        XCTAssertEqual(deviceB.repository.fetchWish(id: "w1")?.notifications, [])
    }

    // MARK: GH-121 TC11

    func test_GH121_TC11_A에서적금계획을정하고동기화하면_B에서같은계획과다모이는날이보이고_넣는날알림이다시예약된다() async throws {
        // Given
        await signInBoth()
        _ = try deviceA.repository.addWish(Wish(id: "w1", category: .wantToGet, title: "에어팟", targetAmount: 359_000)).get()
        _ = try deviceA.repository.addSaving(wishId: "w1", amount: 150_000).get()
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)
        let reservedBefore = deviceB.notifications.reservedWishes.count

        // When
        deviceA.tick(60)
        let plan = try XCTUnwrap(SavingPlan(cycle: .weekly, day: 6, amount: 30_000))
        _ = try deviceA.repository.updateSavingPlan(wishId: "w1", plan: plan).get()
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)

        // Then: 계획 값·다 모이는 날이 같다
        let wishA = try XCTUnwrap(deviceA.repository.fetchWish(id: "w1"))
        let wishB = try XCTUnwrap(deviceB.repository.fetchWish(id: "w1"))
        XCTAssertEqual(wishB.savingPlan, plan)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul") ?? .current
        let today = start.addingTimeInterval(86_400)
        let forecast: (Wish) -> SavingPlanForecast? = { wish in
            let progress = WishSavingProgress(targetAmount: wish.targetAmount, savings: wish.savings)
            return wish.savingPlan.flatMap {
                SavingPlanForecast(plan: $0, remainingAmount: progress?.remainingAmount ?? 0, deadline: nil, now: today, calendar: calendar)
            }
        }
        XCTAssertNotNil(forecast(wishB))
        XCTAssertEqual(forecast(wishB), forecast(wishA))

        // Then: B 는 받은 위시로 알림을 다시 예약한다(계획 알림은 reserveNotifications 안에서 맞춘다)
        let reserved = deviceB.notifications.reservedWishes.dropFirst(reservedBefore)
        XCTAssertEqual(reserved.filter { $0.id == "w1" }.map(\.savingPlan), [plan])
        XCTAssertTrue(reserved.filter { $0.id == "w1" }.allSatisfy(SavingPlanNotification.isActive))

        // When: A 에서 계획을 지운다
        deviceA.tick(60)
        _ = try deviceA.repository.updateSavingPlan(wishId: "w1", plan: nil).get()
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)

        // Then
        XCTAssertNil(deviceB.repository.fetchWish(id: "w1")?.savingPlan)
        XCTAssertEqual(deviceB.notifications.reservedWishes.last?.savingPlan, nil)
    }

    // MARK: GH-126 TC13

    /// B 기기: 실제 알림 관리자 + 근처 알림 스케줄러, 시스템(알림 센터·위치 권한)만 목
    private func makeNearbyDeviceB(center: MockNearbyAlertCenter) throws -> SyncTestDevice {
        try SyncTestDevice(server: server, photoServer: photoServer, clock: start.addingTimeInterval(5)) { repository in
            NotificationManager(
                scheduler: MockLocalNotificationScheduling(),
                nearbyAlertScheduler: NearbyAlertScheduler(center: center, wishRepository: repository),
                onThisDay: MockOnThisDayNotificationRefreshing()
            )
        }
    }

    private func turnOnNearbyAlertOnA() throws {
        let place = WishPlace(name: "블루보틀 성수 카페", address: "서울 성동구 아차산로 7", latitude: 37.5478, longitude: 127.0451)
        _ = try deviceA.repository.addWish(Wish(id: "w1", emoji: "☕️", category: .wantToGo, title: "성수 블루보틀", place: place)).get()
        deviceA.tick(60)
        _ = try deviceA.repository.updateNearbyAlert(wishId: "w1", isOn: true).get()
    }

    func test_GH126_TC13_A에서근처알림을켜고동기화하면_B에서켜짐으로받고_B에근처알림이1건예약된다() async throws {
        // Given: B 는 위치·알림 권한 허용
        let center = MockNearbyAlertCenter()
        deviceB = try makeNearbyDeviceB(center: center)
        await signInBoth()

        // When
        try turnOnNearbyAlertOnA()
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)

        // Then
        XCTAssertEqual(deviceB.repository.fetchWish(id: "w1")?.nearbyAlertOn, true)
        XCTAssertEqual(deviceB.repository.fetchNearbyAlertWishes().map(\.id), ["w1"])
        for _ in 0..<50 where center.addedRequests.isEmpty {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertEqual(center.addedRequests.map(\.identifier), ["nearby-w1"])
        XCTAssertEqual(Set(center.pending.keys), ["nearby-w1"])
    }

    func test_GH126_TC13_B가위치권한을거부했으면_켜짐으로받되_예약은0건이다() async throws {
        // Given
        let center = MockNearbyAlertCenter()
        center.locationStatus = .denied
        deviceB = try makeNearbyDeviceB(center: center)
        await signInBoth()

        // When
        try turnOnNearbyAlertOnA()
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)
        try await Task.sleep(nanoseconds: 300_000_000)

        // Then
        XCTAssertEqual(deviceB.repository.fetchWish(id: "w1")?.nearbyAlertOn, true)
        XCTAssertTrue(center.addedRequests.isEmpty)
    }

    func test_GH126_TC13_A에서끄고동기화하면_B의근처알림예약이지워진다() async throws {
        // Given
        let center = MockNearbyAlertCenter()
        deviceB = try makeNearbyDeviceB(center: center)
        await signInBoth()
        try turnOnNearbyAlertOnA()
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)
        for _ in 0..<50 where center.pending.isEmpty {
            try await Task.sleep(nanoseconds: 20_000_000)
        }

        // When
        deviceA.tick(60)
        _ = try deviceA.repository.updateNearbyAlert(wishId: "w1", isOn: false).get()
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)

        // Then
        XCTAssertEqual(deviceB.repository.fetchWish(id: "w1")?.nearbyAlertOn, false)
        XCTAssertTrue(center.pending.isEmpty)
    }

    // MARK: TC-34

    func test_GH93_TC34_더새앱이쓴문서는아는필드만적용하고_다시올려도모르는필드를지우지않는다() async throws {
        // Given: 더 새 앱이 모르는 필드와 함께 쓴 위시
        await signInBoth()
        _ = try deviceA.repository.addWish(Wish(id: "w1", title: "제주")).get()
        await deviceA.engine.sync(trigger: .manual)
        var fields = try XCTUnwrap(server.documents[.wish]?["w1"]?.fields)
        fields["futureField"] = .text("v99 에서 추가")
        fields["title"] = .text("새 앱이 고침")
        fields["updatedAt"] = .double(900_000_000)
        server.put(.wish, id: "w1", fields: fields)

        // When
        await deviceB.engine.sync(trigger: .manual)

        // Then: 아는 필드는 적용
        XCTAssertEqual(deviceB.repository.fetchWish(id: "w1")?.title, "새 앱이 고침")

        // When: B 가 고쳐서 다시 올린다
        deviceB.clock = Date(timeIntervalSinceReferenceDate: 900_000_100)
        var wish = try XCTUnwrap(deviceB.repository.fetchWish(id: "w1"))
        wish.memo = "B 메모"
        _ = try deviceB.repository.updateWish(wish).get()
        await deviceB.engine.sync(trigger: .localChange)

        // Then: 모르는 필드는 서버에 남는다
        XCTAssertEqual(server.documents[.wish]?["w1"]?.fields["futureField"], .text("v99 에서 추가"))
        XCTAssertEqual(server.documents[.wish]?["w1"]?.fields["memo"], .text("B 메모"))
    }

    // MARK: TC-35

    func test_GH93_TC35_한사이클마다_sync_push와sync_pull이1건씩_실패하면sync_error가1건간다() async throws {
        // Given
        await signInBoth()
        let before = deviceA.logManager.sentEvents.count

        // When
        await deviceA.engine.sync(trigger: .manual)

        // Then
        let events = deviceA.logManager.sentEvents.dropFirst(before)
        XCTAssertEqual(events.filter { $0.name == .syncPush }.count, 1)
        XCTAssertEqual(events.filter { $0.name == .syncPull }.count, 1)
        XCTAssertEqual(events.first { $0.name == .syncPush }?.extraParameters?[.trigger] as? String, "manual")

        // When: 실패
        _ = try deviceA.repository.addWish(Wish(id: "w1", title: "제주")).get()
        server.failPush = true
        let failedBefore = deviceA.logManager.sentEvents.count
        await deviceA.engine.sync(trigger: .manual)

        // Then
        let failedEvents = deviceA.logManager.sentEvents.dropFirst(failedBefore)
        XCTAssertEqual(failedEvents.filter { $0.name == .syncError }.count, 1)
        XCTAssertEqual(failedEvents.first?.extraParameters?[.errorType] as? String, "push")
    }

    // MARK: 로그인 전

    func test_GH93_TC23_로그인전에는_서버에붙지않고아웃박스를비운다() async throws {
        // Given
        _ = try deviceA.repository.addWish(Wish(id: "w1", title: "제주")).get()

        // When
        let report = await deviceA.engine.sync(trigger: .launch)

        // Then
        XCTAssertTrue(report.isSkipped)
        XCTAssertEqual(server.pushCallCount, 0)
        XCTAssertEqual(deviceA.store.pendingCount(), 0)
    }
}
