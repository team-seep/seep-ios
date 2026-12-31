import XCTest
import UserNotifications

@testable import seep_ios

/// 상세 "예산" 섹션·가고·하고 싶은 것의 모은 돈·적금 계획·목표 금액 맞추기 (GH-181)
final class WishBudgetDetailFeatureTests: ViewModelTestCase {
    private var mockRepository: MockWishRepository!
    private var mockNotificationManager: MockNotificationManager!
    private var preference: Preference!
    private var calendar: Calendar!
    /// 2026-10-20(화) 15:00 KST
    private var now: Date!

    override func setUp() {
        super.setUp()
        mockRepository = MockWishRepository()
        mockNotificationManager = MockNotificationManager()
        preference = Preference(name: "test-gh181-detail-\(UUID().uuidString)")
        calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul") ?? .current
        now = calendar.date(from: DateComponents(year: 2026, month: 10, day: 20, hour: 15))
    }

    override func tearDown() {
        mockRepository = nil
        mockNotificationManager = nil
        preference = nil
        calendar = nil
        now = nil
        super.tearDown()
    }

    private var tripItems: [WishBudgetItem] {
        [
            WishBudgetItem(id: "b-1", title: "항공권", amount: 320_000, order: 0),
            WishBudgetItem(id: "b-2", title: "숙소", amount: 900_000, order: 1),
            WishBudgetItem(id: "b-3", title: "렌터카", amount: 450_000, order: 2)
        ]
    }

    private func makeWish(
        category: seep_ios.Category = .wantToGo,
        targetAmount: Int = 1_670_000,
        budgetItems: [WishBudgetItem]? = nil,
        savings: [WishSaving] = [],
        plan: SavingPlan? = nil
    ) -> Wish {
        Wish(
            id: "wish-1",
            emoji: "✈️",
            category: category,
            title: "제주 3박 4일",
            targetAmount: targetAmount,
            savings: savings,
            budgetItems: budgetItems ?? tripItems,
            savingPlan: plan
        )
    }

    private func makeSavings(wish: Wish) -> WishSavingsViewModel {
        let now = self.now ?? Date()
        return WishSavingsViewModel(
            config: .init(wish: wish),
            dependency: .init(
                wishRepository: mockRepository,
                notificationManager: mockNotificationManager,
                logManager: logManager,
                now: { now },
                calendar: calendar
            )
        )
    }

    private func makeDetail(wish: Wish) -> WishDetailViewModel {
        mockRepository.fetchWishResult = [wish]
        let now = self.now ?? Date()
        return WishDetailViewModel(
            config: .init(wishId: wish.id, mode: .fromHome),
            dependency: .init(
                wishRepository: mockRepository,
                notificationManager: mockNotificationManager,
                logManager: logManager,
                preference: preference,
                photoStorage: MockWishPhotoStorage(),
                linkMetadataProvider: MockLinkMetadataProvider(),
                linkPreviewCache: MockLinkPreviewCache(),
                calendarManager: MockCalendarManager(),
                nearbyAlertScheduler: MockNearbyAlertScheduler(),
                togetherManager: MockTogetherManager(),
                cheerManager: MockCheerManager(),
                now: { now },
                calendar: calendar
            )
        )
    }

    private func saving(_ id: String, _ amount: Int) -> WishSaving {
        WishSaving(id: id, amount: amount, createdAt: now ?? Date())
    }

    // MARK: GH-181 TC2

    func test_GH181_TC2_예산항목이있는가고싶은곳_상세는_예산섹션이모은돈바로위에보인다() {
        // Given
        let wish = makeWish()

        // When
        let sections = DetailSectionBuilder.sections(for: wish)

        // Then
        XCTAssertEqual(sections, [.budget, .savings, .place])
        XCTAssertEqual(wish.budgetTotal, 1_670_000)
    }

    // MARK: GH-181 TC3

    func test_GH181_TC3_항목없이합계만있는하고싶은것_상세는_예산과모은돈섹션이보인다() {
        // Given
        let wish = makeWish(category: .wantToDo, targetAmount: 500_000, budgetItems: [])

        // When
        let sections = DetailSectionBuilder.sections(for: wish)
        let savings = makeSavings(wish: wish)

        // Then
        XCTAssertEqual(sections, [.budget, .savings])
        XCTAssertTrue(savings.state.isVisible)
        XCTAssertEqual(savings.state.progress?.remainingAmount, 500_000)
    }

    func test_GH181_TC3_갖고싶은것은_목표금액이있어도_예산섹션없이_모은돈만보인다() {
        // Given
        let wish = makeWish(category: .wantToGet, targetAmount: 769_000, budgetItems: tripItems)

        // When
        let sections = DetailSectionBuilder.sections(for: wish)

        // Then
        XCTAssertEqual(sections, [.savings])
    }

    // MARK: GH-181 TC4

    func test_GH181_TC4_예산1670000원인가고싶은곳에_620000원을기록하면_37퍼센트_1050000원남는다() {
        // Given
        let viewModel = makeSavings(wish: makeWish())
        mockRepository.addSavingResult = .success([saving("s-1", 620_000)])

        // When
        viewModel.send(.saveAmount(620_000))

        // Then
        XCTAssertEqual(mockRepository.addSavingCalls.map(\.amount), [620_000])
        let progress = viewModel.state.progress
        XCTAssertEqual(progress?.percent, 37)
        XCTAssertEqual(progress?.savedAmount, 620_000)
        XCTAssertEqual(progress?.remainingAmount, 1_050_000)
        XCTAssertNil(viewModel.route, "목표 미만이면 축하 토스트가 없다")
    }

    // MARK: GH-181 TC5

    func test_GH181_TC5_가고싶은곳에서_남은금액을다기록하면_떠날시간문구와_완료토스트() {
        // Given
        let first = saving("s-1", 620_000)
        let viewModel = makeSavings(wish: makeWish(savings: [first]))
        mockRepository.addSavingResult = .success([saving("s-2", 1_050_000), first])

        // When
        viewModel.send(.saveAmount(1_050_000))

        // Then
        XCTAssertEqual(viewModel.state.progress?.isCompleted, true)
        XCTAssertEqual(viewModel.state.completedMessage, Strings.Detail.Saving.completedGo)
        XCTAssertEqual(viewModel.route, .toast(Strings.Detail.Saving.Toast.completed))
    }

    func test_GH181_TC5_카테고리마다_다모았을때문구가다르다() {
        XCTAssertEqual(makeSavings(wish: makeWish(category: .wantToGo)).state.completedMessage, Strings.Detail.Saving.completedGo)
        XCTAssertEqual(makeSavings(wish: makeWish(category: .wantToDo)).state.completedMessage, Strings.Detail.Saving.completedDo)
        XCTAssertEqual(makeSavings(wish: makeWish(category: .wantToGet)).state.completedMessage, Strings.Detail.Saving.completed)
        XCTAssertNotEqual(Strings.Detail.Saving.completedGo, Strings.Detail.Saving.completedDo)
    }

    // MARK: GH-181 TC8

    func test_GH181_TC8_예산있는하고싶은것에_매달25일계획을저장하면_예상완료일줄이보이고_알림이예약된다() throws {
        // Given
        let wish = makeWish(category: .wantToDo, targetAmount: 1_000_000, budgetItems: [])
        let viewModel = makeSavings(wish: wish)
        let plan = try XCTUnwrap(SavingPlan(cycle: .monthly, day: 25, amount: 200_000))
        mockRepository.fetchWishResult = [wish]

        // When
        viewModel.send(.savePlan(plan))

        // Then
        XCTAssertNotNil(viewModel.state.planRow?.forecast)
        var planned = wish
        planned.savingPlan = plan
        XCTAssertTrue(SavingPlanNotification.isActive(wish: planned))
        let requests = SavingPlanNotification.requests(wish: planned)
        let trigger = requests.first?.trigger as? UNCalendarNotificationTrigger
        XCTAssertEqual(trigger?.dateComponents.day, 25)
        XCTAssertEqual(trigger?.dateComponents.hour, 11)
        XCTAssertEqual(mockNotificationManager.savingPlanUpdatedWishes.last?.savingPlan, plan)
    }

    // MARK: GH-181 TC13

    func test_GH181_TC13_목표금액이0으로덮인가고싶은곳_상세를열면_항목합계로맞춘다() {
        // Given 구버전이 수정하며 목표 금액을 0으로 저장했다
        let wish = makeWish(targetAmount: 0)

        // When
        let viewModel = makeDetail(wish: wish)

        // Then
        XCTAssertEqual(mockRepository.alignBudgetTargetCalls, ["wish-1"])
        XCTAssertEqual(viewModel.state.wish?.targetAmount, 1_670_000)
        XCTAssertTrue(viewModel.state.sections.contains(.savings))
    }

    func test_GH181_TC13_목표금액이합계와같으면_맞추지않는다() {
        // Given / When
        _ = makeDetail(wish: makeWish())

        // Then
        XCTAssertTrue(mockRepository.alignBudgetTargetCalls.isEmpty)
    }

    // MARK: GH-181 TC14

    func test_GH181_TC14_상세예산변경을누르면_edit_budget이한번가고_수정화면으로간다() {
        // Given
        let viewModel = makeDetail(wish: makeWish())

        // When
        viewModel.send(.tapEditBudget)

        // Then
        guard case .edit(let pushed) = viewModel.route else {
            return XCTFail("수정 화면 Route 가 없다")
        }
        XCTAssertEqual(pushed.id, "wish-1")
        let events = clickEvents(objectId: .editBudget)
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.screen, .wishDetail)
        XCTAssertTrue(clickEvents(objectId: .detailEdit).isEmpty)
    }

    func test_GH181_TC14_가고싶은곳에서_기록을누르면_add_saving에카테고리가같이간다() {
        // Given
        let viewModel = makeSavings(wish: makeWish())

        // When
        viewModel.send(.tapAdd)

        // Then
        let events = clickEvents(objectId: .addSaving)
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.extraParameters?[.category] as? String, seep_ios.Category.wantToGo.rawValue)
    }

    // MARK: GH-181 TC17

    func test_GH181_TC17_목표금액도항목도없는가고싶은곳_상세에는_예산과모은돈섹션이없다() {
        // Given
        let wish = makeWish(targetAmount: 0, budgetItems: [])

        // When
        let sections = DetailSectionBuilder.sections(for: wish)

        // Then
        XCTAssertFalse(sections.contains(.budget))
        XCTAssertFalse(sections.contains(.savings))
    }
}
