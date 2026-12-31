import XCTest

@testable import seep_ios

/// 어떻게 이뤘는지 보내기 시트와 상세의 입구 (GH-221)
final class SendHowToFeatureTests: ViewModelTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul") ?? .current
        return calendar
    }()
    private let finishDate = Date(timeIntervalSince1970: 1_792_540_800) // 2026-10-20

    private func makeWish(
        category: seep_ios.Category = .wantToGo,
        steps: [WishStep]? = nil,
        budgetItems: [WishBudgetItem] = [
            WishBudgetItem(title: "숙소", amount: 70_000, order: 0),
            WishBudgetItem(title: "택시", amount: 20_000, order: 1)
        ],
        daysTaken: Int = 153
    ) -> Wish {
        var wish = Wish(
            id: "w1",
            emoji: "🌅",
            category: category,
            title: "성산일출봉 해돋이",
            finishDate: finishDate,
            steps: steps ?? ["숙소 잡기", "시간 찾기", "연차 내기", "오르기"].enumerated().map { order, title in
                WishStep(id: "s\(order)", title: title, isDone: order != 2, order: order)
            },
            targetAmount: 90_000,
            memo: "비밀메모",
            tags: ["비밀태그"],
            companions: [WishCompanion(personId: "p1", name: "비밀친구")],
            budgetItems: budgetItems,
            isSuccess: true,
            finishNote: "비밀소감",
            link: "https://secret.example.com",
            place: WishPlace(name: "성산일출봉", address: "서귀포시", latitude: 33.4581, longitude: 126.9425),
            photoFileName: "secret.jpg",
            createdAt: calendar.date(byAdding: .day, value: -daysTaken, to: finishDate) ?? finishDate
        )
        wish.futureLetter = "비밀편지"
        return wish
    }

    private func makeSut(_ wish: Wish? = nil) -> SendHowToSheetViewModel {
        SendHowToSheetViewModel(config: .init(wish: wish ?? makeWish()), dependency: .init(logManager: logManager, calendar: calendar))
    }

    /// 공유 시트로 나간 글에서 링크를 풀어 본다
    private func sharedPlan(_ sut: SendHowToSheetViewModel) -> HowToPlan? {
        guard case .share(let text) = sut.route, let link = text.split(separator: "\n").last,
              case .howTo(let code) = WidgetDeepLink(string: String(link)) else { return nil }
        return HowToLink.decode(code)
    }

    // MARK: TC-1

    func test_GH221_TC1_시트를열면_체크한단계만골라져있고_예산과장소는꺼져있다() {
        // Given / When
        let sut = makeSut()

        // Then
        XCTAssertEqual(sut.state.steps.map(\.isSelected), [true, true, false, true])
        XCTAssertTrue(sut.state.includesDuration)
        XCTAssertFalse(sut.state.includesBudget)
        XCTAssertFalse(sut.state.includesPlace)
        XCTAssertEqual(sut.state.duration, .init(years: 0, months: 5, days: 0))
        XCTAssertEqual(sut.state.budget?.total, 90_000)
    }

    func test_GH221_TC1_단계를넣고빼면_고른것만원래순서로나간다() {
        // Given
        let sut = makeSut()

        // When
        sut.send(.toggleStep(id: "s0"))
        sut.send(.toggleStep(id: "s2"))
        sut.send(.tapSend)

        // Then
        XCTAssertEqual(sharedPlan(sut)?.steps, ["시간 찾기", "연차 내기", "오르기"])
    }

    // MARK: TC-2

    func test_GH221_TC2_이룬싶의메뉴에만_보내기가있다() {
        // Given
        func items(mode: DetailMode, isFinished: Bool, isLetGo: Bool = false) -> [DetailMoreMenu.Item] {
            DetailMoreMenu.items(context: .init(
                mode: mode, isCalendarVisible: false, isCalendarAdded: false, hasPhoto: false, isFinished: isFinished, isLetGo: isLetGo
            ))
        }

        // When / Then
        XCTAssertTrue(items(mode: .fromFinish, isFinished: true).contains(.sendHowTo))
        XCTAssertTrue(items(mode: .fromHome, isFinished: true).contains(.sendHowTo))
        XCTAssertFalse(items(mode: .fromHome, isFinished: false).contains(.sendHowTo))
        XCTAssertFalse(items(mode: .fromFinish, isFinished: false, isLetGo: true).contains(.sendHowTo))
    }

    func test_GH221_TC2_안이룬싶과보내준싶은_시트를열수없다() {
        // Given
        var open = makeWish()
        open.isSuccess = false
        var letGo = open
        letGo.letGo = WishLetGo(at: finishDate, reason: nil, note: "")

        // When / Then
        XCTAssertTrue(SendHowToSheetViewModel.canSend(makeWish()))
        XCTAssertFalse(SendHowToSheetViewModel.canSend(open))
        XCTAssertFalse(SendHowToSheetViewModel.canSend(letGo))
    }

    // MARK: TC-3

    func test_GH221_TC3_오늘담아오늘이뤘으면_걸린시간줄이없다() {
        XCTAssertNil(makeSut(makeWish(daysTaken: 0)).state.duration)
        XCTAssertEqual(makeSut(makeWish(daysTaken: 1)).state.duration?.text(), "1일")
        XCTAssertEqual(makeSut(makeWish(daysTaken: 153)).state.duration?.text(), "5개월")
        XCTAssertEqual(makeSut(makeWish(daysTaken: 430)).state.duration?.text(), "1년 2개월")
    }

    // MARK: TC-4

    func test_GH221_TC4_보낼것이없으면_안내만보이고_공유하지않는다() {
        // Given
        let sut = makeSut(makeWish(steps: []))
        XCTAssertTrue(sut.state.includesDuration)

        // When
        sut.send(.tapSend)

        // Then: 걸린 시간만으로는 보내지 않는다
        XCTAssertEqual(sut.state.issue, .empty)
        XCTAssertNil(sut.route)
        XCTAssertTrue(logManager.sentEvents.isEmpty)

        // When
        sut.send(.inputWord("장갑 챙기세요"))
        sut.send(.tapSend)

        // Then
        XCTAssertNil(sut.state.issue)
        XCTAssertEqual(sharedPlan(sut)?.word, "장갑 챙기세요")
    }

    // MARK: TC-5 · TC-6

    func test_GH221_TC5_메모소감사진사람링크는_링크에없다() throws {
        // Given: 고를 수 있는 것을 모두 켠다
        let sut = makeSut()
        sut.send(.toggleBudget(true))
        sut.send(.togglePlace(true))
        sut.send(.inputWord("한마디"))

        // When
        sut.send(.tapSend)

        // Then
        let plan = try XCTUnwrap(sharedPlan(sut))
        let text = String(describing: plan)
        for secret in ["비밀", "secret"] {
            XCTAssertFalse(text.contains(secret), secret)
        }
        XCTAssertEqual(plan.budget?.items.map(\.title), ["숙소", "택시"])
        XCTAssertEqual(plan.place?.name, "성산일출봉")
    }

    func test_GH221_TC6_예산과장소를끈채보내면_금액과주소와좌표가없다() throws {
        // Given
        let sut = makeSut()

        // When
        sut.send(.tapSend)

        // Then
        let plan = try XCTUnwrap(sharedPlan(sut))
        XCTAssertNil(plan.budget)
        XCTAssertNil(plan.place)
    }

    func test_GH221_TC6_갖고싶은것은_목표금액만보내고_장소줄이없다() throws {
        // Given: 카테고리를 바꾸기 전에 적은 항목이 숨어 있다
        let sut = makeSut(makeWish(category: .wantToGet))
        XCTAssertNil(sut.state.place)

        // When
        sut.send(.toggleBudget(true))
        sut.send(.tapSend)

        // Then
        let budget = try XCTUnwrap(sharedPlan(sut)?.budget)
        XCTAssertEqual(budget.total, 90_000)
        XCTAssertTrue(budget.items.isEmpty)
    }

    // MARK: TC-7

    func test_GH221_TC7_금칙어가있으면_보내지않고_그줄을알려준다() {
        // Given
        let sut = makeSut()

        // When
        sut.send(.inputWord("지랄 맞게 추워요"))
        sut.send(.tapSend)

        // Then
        XCTAssertEqual(sut.state.issue, .forbidden(.word))
        XCTAssertNil(sut.route)
        XCTAssertTrue(logManager.sentEvents.isEmpty)

        // When: 고치면 안내가 사라진다
        sut.send(.inputWord("꽤 추워요"))

        // Then
        XCTAssertNil(sut.state.issue)
    }

    func test_GH221_TC7_뺀줄의금칙어는보지않고_넣은줄만본다() {
        // Given
        let sut = makeSut(makeWish(
            steps: [WishStep(id: "a", title: "숙소 잡기", isDone: true, order: 0), WishStep(id: "b", title: "존나 걷기", order: 1)],
            budgetItems: [WishBudgetItem(title: "존나 비싼 숙소", amount: 1_000, order: 0)]
        ))

        // When
        sut.send(.tapSend)

        // Then
        XCTAssertNotNil(sut.route)

        // When
        sut.send(.routeHandled)
        sut.send(.toggleBudget(true))
        sut.send(.tapSend)

        // Then
        XCTAssertEqual(sut.state.issue, .forbidden(.budget))

        // When
        sut.send(.toggleStep(id: "b"))
        sut.send(.tapSend)

        // Then
        XCTAssertEqual(sut.state.issue, .forbidden(.step(id: "b")))
        XCTAssertNil(sut.route)
    }

    // MARK: TC-19

    func test_GH221_TC19_링크보내기를누르면_단계수만담은로그가1건간다() {
        // Given
        let sut = makeSut()
        sut.send(.inputWord("한마디"))

        // When
        sut.send(.tapSend)

        // Then
        XCTAssertEqual(logManager.sentEvents.count, 1)
        let parameters = logManager.sentEvents.first?.parameters ?? [:]
        XCTAssertEqual(parameters["screen"] as? String, "how_to_share")
        XCTAssertEqual(parameters["object_type"] as? String, "button")
        XCTAssertEqual(parameters["object_id"] as? String, "send_how_to")
        XCTAssertEqual(parameters["count"] as? Int, 3)
        XCTAssertEqual(parameters.count, 4)
    }
}
