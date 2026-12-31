import XCTest

@testable import seep_ios

/// 크레딧 내용과 길이 (GH-212 R-3~R-6)
final class EndingCreditsContentTests: ViewModelTestCase {
    private typealias Fixture = EndingCreditsFixture

    private func credits(_ wish: Wish, hasPhoto: Bool = false, excluding: Set<EndingCredits.OptionalItem> = []) -> EndingCredits {
        EndingCredits(wish: wish, hasPhoto: hasPhoto, excluding: excluding, calendar: Fixture.calendar)
    }

    // MARK: GH-212 TC2

    func test_GH212_TC2_모든기록이있으면_정한순서대로항목이나온다() {
        // Given
        let wish = Fixture.fullWish()

        // When
        let sections = credits(wish, hasPhoto: true).sections

        // Then
        XCTAssertEqual(sections, [
            .title(emoji: "🏔️", title: "한라산 백록담 오르기"),
            .lead,
            .companions(["지우", "엄마"]),
            .steps(["단계1", "단계2", "단계3", "단계4"], moreCount: 0),
            .period(dates: "2026년 4월 16일~12월 19일", length: "247일"),
            .journals(["일지1", "일지2"]),
            .savings("320,000원"),
            .ending(hasPhoto: true, note: "다음엔 눈 올 때 또 오자")
        ])
    }

    // MARK: GH-212 TC3

    func test_GH212_TC3_제목만있으면_빈항목없이_제목_주연_기간_마지막장면만나온다() {
        // Given: 체크 안 한 단계와 0원, 공백 소감도 없는 것으로 본다
        var wish = Fixture.bareWish()
        wish.steps = Fixture.steps(count: 2, doneCount: 0)
        wish.finishNote = "  "

        // When
        let sections = credits(wish).sections

        // Then
        XCTAssertEqual(sections, [
            .title(emoji: "", title: "하늘 보기"),
            .lead,
            .period(dates: "2026년 4월 16일~12월 19일", length: "247일"),
            .ending(hasPhoto: false, note: nil)
        ])
    }

    // MARK: GH-212 TC4

    func test_GH212_TC4_10개중9개를체크했으면_8개와_외1개가나온다() {
        // Given
        var wish = Fixture.bareWish()
        wish.steps = Fixture.steps(count: 10, doneCount: 9)

        // When
        let sections = credits(wish).sections

        // Then
        XCTAssertTrue(sections.contains(.steps((1...8).map { "단계\($0)" }, moreCount: 1)))
        XCTAssertEqual(Strings.EndingCredits.stepsMoreFormat(1), "외 1개")
    }

    // MARK: GH-212 TC5

    func test_GH212_TC5_일지가5개면_첫째_셋째_다섯째가_오래된순으로나온다() {
        // Given
        var wish = Fixture.bareWish()
        wish.journals = Fixture.journals(count: 5)

        // When
        let sections = credits(wish).sections

        // Then
        XCTAssertTrue(sections.contains(.journals(["일지1", "일지3", "일지5"])))
    }

    // MARK: GH-212 TC6

    func test_GH212_TC6_담은날이룬날이같거나_이룬날이더이르면_하루만에다() {
        for createdAt in [Fixture.date(2026, 12, 19, hour: 1), Fixture.date(2026, 12, 25)] {
            // Given
            let wish = Fixture.bareWish(createdAt: createdAt)

            // When
            let sections = credits(wish).sections

            // Then
            XCTAssertTrue(sections.contains(.period(dates: "2026년 12월 19일", length: "하루 만에")), "\(sections)")
        }
    }

    // MARK: GH-212 TC7

    func test_GH212_TC7_편지_메모_장소_링크는_들어가지않는다() {
        // Given
        let wish = Fixture.fullWish()

        // When
        let text = String(describing: credits(wish, hasPhoto: true).sections)

        // Then
        for secret in ["비밀메모", "비밀편지", "비밀장소", "비밀주소", "secret.example.com"] {
            XCTAssertFalse(text.contains(secret), secret)
        }
    }

    // MARK: GH-212 TC8

    func test_GH212_TC8_길이는_짧아도10초_길어도25초이고_마지막2초는멈춘다() {
        // Given / When / Then
        let cases: [(distance: Double, duration: TimeInterval)] = [(100, 10), (900, 17), (20_000, 25)]
        for (distance, duration) in cases {
            let timeline = EndingCreditsTimeline(distance: distance)
            XCTAssertEqual(timeline.duration, duration, accuracy: 0.001)
            XCTAssertEqual(timeline.offset(at: 0), 0)
            XCTAssertEqual(timeline.offset(at: duration - 2), distance, accuracy: 0.001)
            XCTAssertEqual(timeline.offset(at: duration + 10), distance, accuracy: 0.001)
        }
    }

    // MARK: GH-212 TC13

    func test_GH212_TC13_함께한사람을빼면_이름과제목이없다() {
        // Given
        let wish = Fixture.fullWish()

        // When
        let sections = credits(wish, hasPhoto: true, excluding: [.companions]).sections

        // Then
        XCTAssertFalse(sections.contains { if case .companions = $0 { return true } else { return false } })
        XCTAssertFalse(String(describing: sections).contains("지우"))
        XCTAssertEqual(sections.count, 7)
    }

    func test_GH212_TC13_고를수있는항목을모두빼면_어느값도남지않는다() {
        // Given
        let wish = Fixture.fullWish()

        // When
        let sections = credits(wish, hasPhoto: true, excluding: Set(EndingCredits.OptionalItem.allCases)).sections

        // Then
        XCTAssertEqual(sections.count, 5)
        XCTAssertEqual(sections.last, .ending(hasPhoto: false, note: nil))
    }
}
