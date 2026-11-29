import XCTest

@testable import seep_ios

/// 새해 챌린지 설정 읽기·기간·진행도 (GH-166 R-1, 서버 저장 절)
final class NewYearChallengeConfigTests: XCTestCase {
    private let calendar = NewYearChallengeFixture.calendar

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        NewYearChallengeFixture.date(year, month, day, hour: hour)
    }

    // MARK: GH-166 TC2

    func test_GH166_TC2_기간전날과다음날에는_꺼져있고_첫날과마지막날은_켜져있다() {
        // Given
        let challenge = NewYearChallengeFixture.challenge

        // When / Then
        XCTAssertFalse(challenge.isActive(now: date(2026, 12, 25, hour: 23), calendar: calendar))
        XCTAssertTrue(challenge.isActive(now: date(2026, 12, 26, hour: 0), calendar: calendar))
        XCTAssertTrue(challenge.isActive(now: date(2027, 1, 15, hour: 23), calendar: calendar))
        XCTAssertFalse(challenge.isActive(now: date(2027, 1, 16, hour: 0), calendar: calendar))
    }

    // MARK: GH-166 TC3

    func test_GH166_TC3_키없음·형식오류·enabled_false면_켜진챌린지가없다() {
        // Given
        let inputs = [
            "",
            "{",
            #"{"enabled":true,"id":"newyear2027","start":"2026-12-26","end":"2027-01-15"}"#,
            #"{"enabled":true,"id":"newyear2027","start":"2026-13-01","end":"2027-01-15","goal":10}"#,
            #"{"enabled":true,"id":"newyear2027","start":"2027-01-16","end":"2027-01-15","goal":10}"#,
            #"{"enabled":true,"id":"","start":"2026-12-26","end":"2027-01-15","goal":10}"#,
            #"{"enabled":true,"id":"newyear2027","start":"2026-12-26","end":"2027-01-15","goal":0}"#
        ]

        // When / Then
        for input in inputs {
            XCTAssertNil(NewYearChallenge.parse(input), input)
        }
        let disabled = NewYearChallenge.parse(NewYearChallengeFixture.json.replacingOccurrences(of: "true", with: "false"))
        XCTAssertNotNil(disabled)
        XCTAssertEqual(disabled?.isActive(now: NewYearChallengeFixture.inPeriod, calendar: calendar), false)
        XCTAssertNil(NewYearChallenge.active(
            remoteConfigRepository: StubRemoteConfigRepository(period: nil, newYearChallenge: disabled),
            now: NewYearChallengeFixture.inPeriod,
            calendar: calendar
        ))
    }

    func test_GH166_TC3_정상설정은_id·기간·목표·대상연도를_읽는다() {
        // When
        let challenge = NewYearChallengeFixture.challenge

        // Then
        XCTAssertEqual(challenge.id, "newyear2027")
        XCTAssertEqual(challenge.goal, 10)
        XCTAssertEqual(challenge.targetYear, 2027)
        XCTAssertEqual(challenge.endDate(calendar: calendar), calendar.date(from: DateComponents(year: 2027, month: 1, day: 15)))
    }

    // MARK: GH-166 TC4

    func test_GH166_TC4_기간전3개·기간안4개중1개삭제1개완료면_진행도는3이다() throws {
        // Given: 실제 저장소(메모리 DB)
        let database = try AppDatabase.makeInMemory()
        let repository = WishRepositoryImpl(database: database)
        for index in 0..<3 {
            _ = try repository.addWish(NewYearChallengeFixture.wish("before-\(index)", createdAt: date(2026, 12, 20 + index))).get()
        }
        let inPeriod = (0..<4).map { NewYearChallengeFixture.wish("in-\($0)", category: .wantToGo, createdAt: date(2026, 12, 26 + $0)) }
        for wish in inPeriod {
            _ = try repository.addWish(wish).get()
        }
        repository.deleteWish(id: "in-1")
        _ = try repository.finishWish(wish: inPeriod[2]).get()

        // When
        let progress = NewYearChallengeProgress.make(
            challenge: NewYearChallengeFixture.challenge,
            wishRepository: repository,
            calendar: calendar
        )

        // Then: 삭제 제외, 완료 포함, 기간 전 제외. 먼저 담은 순
        XCTAssertEqual(progress.count, 3)
        XCTAssertEqual(progress.wishes.map(\.id), ["in-0", "in-2", "in-3"])
        XCTAssertFalse(progress.isCompleted)
    }

    func test_GH166_TC4_마지막날밤에만든위시는세고_다음날0시는세지않는다() throws {
        // Given
        let database = try AppDatabase.makeInMemory()
        let repository = WishRepositoryImpl(database: database)
        _ = try repository.addWish(NewYearChallengeFixture.wish("last", createdAt: date(2027, 1, 15, hour: 23))).get()
        _ = try repository.addWish(NewYearChallengeFixture.wish("after", createdAt: date(2027, 1, 16, hour: 0))).get()
        _ = try repository.addWish(NewYearChallengeFixture.wish("first", createdAt: date(2026, 12, 26, hour: 0))).get()

        // When
        let progress = NewYearChallengeProgress.make(
            challenge: NewYearChallengeFixture.challenge,
            wishRepository: repository,
            calendar: calendar
        )

        // Then
        XCTAssertEqual(progress.wishes.map(\.id), ["first", "last"])
    }

    // MARK: GH-166 TC10 (R-10)

    func test_GH166_TC10_목표를넘겨도_진행표시는목표에서멈춘다() {
        // Given
        let progress = NewYearChallengeProgress(wishes: NewYearChallengeFixture.wishesInPeriod(12), goal: 10)

        // Then
        XCTAssertEqual(progress.count, 12)
        XCTAssertEqual(progress.displayCount, 10)
        XCTAssertTrue(progress.isCompleted)
    }
}

/// 기기 달력이 그레고리력이 아니어도 설정 날짜(그레고리력)로 판정한다 (GH-166 독립 리뷰)
final class NewYearChallengeCalendarTests: XCTestCase {
    func test_GH166_TC2_불교력·일본연호기기에서도_기간판정과진행도범위가_그레고리력기준이다() throws {
        for identifier in [Calendar.Identifier.buddhist, .japanese] {
            // Given
            var calendar = Calendar(identifier: identifier)
            calendar.timeZone = TimeZone(identifier: "Asia/Seoul") ?? .current
            let challenge = NewYearChallengeFixture.challenge

            // When
            let range = try XCTUnwrap(challenge.dateRange(calendar: calendar))

            // Then
            XCTAssertTrue(challenge.isActive(now: NewYearChallengeFixture.inPeriod, calendar: calendar), "\(identifier)")
            XCTAssertFalse(challenge.isActive(now: NewYearChallengeFixture.date(2027, 1, 16), calendar: calendar), "\(identifier)")
            XCTAssertEqual(range.from, NewYearChallengeFixture.date(2026, 12, 26, hour: 0))
            XCTAssertEqual(range.to, NewYearChallengeFixture.date(2027, 1, 16, hour: 0))
        }
    }
}
