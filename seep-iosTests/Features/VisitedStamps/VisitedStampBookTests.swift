import XCTest

@testable import seep_ios

/// 도장 조건·지역 묶기·기울기 (GH-170 R-1, R-4)
final class VisitedStampBookTests: XCTestCase {
    private typealias F = StampFixture
    private let korean = Locale(identifier: "ko_KR")
    private let english = Locale(identifier: "en_US")

    // MARK: GH-170 TC2

    func test_GH170_TC2_장소없는가고싶어요_장소붙은하고싶어요_미완료는_도장이아니다() {
        // Given
        let wishes = [
            Wish(id: "no-place", category: .wantToGo, finishDate: F.date(2026, 11, 1), isSuccess: true),
            F.stamp(id: "do", category: .wantToDo),
            F.stamp(id: "open", isSuccess: false)
        ]

        // When
        let stamps = VisitedStampBook.stamps(from: wishes)

        // Then
        XCTAssertEqual(stamps, [])
        XCTAssertNil(VisitedStampBook.summary(from: wishes))
    }

    // MARK: GH-170 TC4

    func test_GH170_TC4_제주3_서울2_일본2면_제주다음에서울일본중최근이룬쪽이오고_개수가맞다() {
        // Given — 일본에서 가장 최근에 이뤘다
        let wishes = [
            F.stamp(id: "j1", region: "제주", finished: F.date(2026, 1, 1)),
            F.stamp(id: "j2", region: "제주", finished: F.date(2026, 2, 1)),
            F.stamp(id: "j3", region: "제주", finished: F.date(2026, 3, 1)),
            F.stamp(id: "s1", region: "서울", finished: F.date(2026, 4, 1)),
            F.stamp(id: "s2", region: "서울", finished: F.date(2026, 5, 1)),
            F.stamp(id: "t1", region: "일본", finished: F.date(2026, 6, 1)),
            F.stamp(id: "t2", region: "일본", finished: F.date(2025, 1, 1))
        ]

        // When
        let regions = VisitedStampBook.regions(VisitedStampBook.stamps(from: wishes), locale: korean)

        // Then
        XCTAssertEqual(regions.map(\.name), ["제주", "일본", "서울"])
        XCTAssertEqual(regions.map(\.stamps.count), [3, 2, 2])
        // 카드 안은 최근 이룬 순
        XCTAssertEqual(regions[0].stamps.map(\.wishId), ["j3", "j2", "j1"])
    }

    func test_GH170_TC4_아직지역을모르는도장은_어딘가카드로묶여맨뒤에온다() {
        // Given
        let wishes = [
            F.stamp(id: "u1", region: "", finished: F.date(2026, 9, 1)),
            F.stamp(id: "u2", region: "", finished: F.date(2026, 9, 2)),
            F.stamp(id: "s1", region: "서울", finished: F.date(2026, 1, 1))
        ]

        // When
        let regions = VisitedStampBook.regions(VisitedStampBook.stamps(from: wishes), locale: korean)

        // Then
        XCTAssertEqual(regions.map(\.key), ["KR-서울", ""])
        XCTAssertTrue(regions[1].isUnknown)
    }

    // MARK: GH-170 TC10

    func test_GH170_TC10_같은위시의기울기는_열때마다같고_마이너스6에서6도사이다() {
        // Given
        let ids = (0..<200).map { "wish-\($0)-\(UUID().uuidString)" }

        // When
        let first = ids.map { VisitedStamp.tiltDegrees(wishId: $0) }
        let second = ids.map { VisitedStamp.tiltDegrees(wishId: $0) }

        // Then
        XCTAssertEqual(first, second)
        XCTAssertTrue(first.allSatisfy { (-6...6).contains($0) })
        // 실행마다 바뀌는 hashValue 가 아닌 고정 해시라 같은 id 는 언제나 같은 값이다
        XCTAssertEqual(VisitedStamp.tiltDegrees(wishId: "A"), VisitedStamp.tiltDegrees(wishId: "A"))
        XCTAssertGreaterThan(Set(first).count, 5)
    }

    // MARK: GH-170 TC4 · 언어가 섞인 지역

    func test_GH170_TC4_앱언어를바꿔저장된서울과Seoul_일본과Japan은_한카드로묶이고_지금언어이름으로보인다() {
        // Given
        let wishes = [
            F.stamp(id: "a", region: "서울", finished: F.date(2026, 1, 1)),
            F.stamp(id: "b", region: "Seoul", finished: F.date(2026, 2, 1)),
            F.stamp(id: "c", region: "일본", finished: F.date(2026, 3, 1)),
            F.stamp(id: "d", region: "Japan", finished: F.date(2026, 4, 1)),
            F.stamp(id: "e", region: "日本", finished: F.date(2026, 5, 1))
        ]
        let stamps = VisitedStampBook.stamps(from: wishes)

        // When
        let korean = VisitedStampBook.regions(stamps, locale: korean)
        let english = VisitedStampBook.regions(stamps, locale: english)

        // Then
        XCTAssertEqual(korean.map(\.name), ["일본", "서울"])
        XCTAssertEqual(korean.map(\.stamps.count), [3, 2])
        XCTAssertEqual(english.map(\.name), ["Japan", "Seoul"])
    }

    func test_GH170_TC1_n개지역은_알아낸지역만세고_어딘가는세지않는다() {
        // Given
        let wishes = [
            F.stamp(id: "a", region: "서울"),
            F.stamp(id: "b", region: "Seoul"),
            F.stamp(id: "c", region: "")
        ]

        // When
        let summary = VisitedStampBook.summary(from: wishes, locale: korean)

        // Then
        XCTAssertEqual(summary?.count, 3)
        XCTAssertEqual(summary?.regionCount, 1)
        XCTAssertEqual(VisitedStampBook.summary(from: [F.stamp(id: "u", region: "")], locale: korean)?.regionCount, 0)
    }
}
