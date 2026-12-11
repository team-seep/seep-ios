import XCTest

@testable import seep_ios

/// 위시 상세 문서의 섹션 노출·순서 (GH-59 R-10).
final class DetailSectionBuilderTests: XCTestCase {
    private let steps = [WishStep(title: "가격 비교하기", order: 0)]

    // MARK: GH-59 TC4

    func test_GH59_TC4_메모가비면_메모섹션이없다() {
        // Given
        let empty = Wish(memo: "")
        let blank = Wish(memo: " \n ")

        // When
        let emptySections = DetailSectionBuilder.sections(for: empty)
        let blankSections = DetailSectionBuilder.sections(for: blank)

        // Then
        XCTAssertFalse(emptySections.contains(.memo))
        XCTAssertFalse(blankSections.contains(.memo))
        XCTAssertTrue(DetailSectionBuilder.sections(for: Wish(memo: "연말에 사기")).contains(.memo))
    }

    // MARK: GH-59 TC5

    func test_GH59_TC5_갖고싶어요는_모은돈링크까지_순서대로나온다() {
        // Given
        let wish = Wish(
            category: .wantToGet,
            steps: steps,
            targetAmount: 359_000,
            memo: "화이트로",
            link: "https://www.apple.com/kr/airpods-pro/"
        )

        // When
        let sections = DetailSectionBuilder.sections(for: wish)

        // Then
        XCTAssertEqual(sections, [.memo, .steps, .savings, .link])
    }

    func test_GH59_TC5_갖고싶어요도_목표금액링크가없으면_그섹션이없다() {
        // Given 링크 형식이 아닌 값도 상세에서는 숨긴다(WishLinkViewModel .detail 규칙)
        let wish = Wish(category: .wantToGet, targetAmount: 0, link: "not a link")

        // When
        let sections = DetailSectionBuilder.sections(for: wish)

        // Then
        XCTAssertEqual(sections, [])
    }

    func test_GH59_TC5_가고싶어요는_장소섹션이_사진앞에나온다() {
        // Given 다른 카테고리 값(링크)이 남아 있어도 보이지 않는다. 목표 금액은 GH-181 부터 가고 싶은 곳도 예산으로 보인다
        let wish = Wish(category: .wantToGo, steps: steps, memo: "아침 일찍", link: "https://a.com")

        // When
        let sections = DetailSectionBuilder.sections(for: wish)

        // Then
        XCTAssertEqual(sections, [.memo, .steps, .place])
    }

    func test_GH59_TC5_하고싶어요는_단계가없으면_섹션이없다() {
        // Given
        let wish = Wish(category: .wantToDo)

        // When
        let sections = DetailSectionBuilder.sections(for: wish)

        // Then
        XCTAssertEqual(sections, [])
    }

    // MARK: GH-61 TC17

    func test_GH61_TC17_사진파일이있을때만_사진섹션이_장소다음에나온다() {
        // Given
        let wish = Wish(category: .wantToGo, photoFileName: "wish-1-a.jpg")

        // When
        let withFile = DetailSectionBuilder.sections(for: wish, hasPhoto: true)
        let missingFile = DetailSectionBuilder.sections(for: wish, hasPhoto: false)

        // Then
        XCTAssertEqual(withFile, [.place, .photo])
        XCTAssertEqual(missingFile, [.place])
    }

    // MARK: GH-61 TC25

    func test_GH61_TC25_이룬싶탭상세는_사진이없어도사진빈자리가있다() {
        // Given
        let wish = Wish(category: .wantToDo, isSuccess: true)

        // When
        let sections = DetailSectionBuilder.sections(for: wish, hasPhoto: false, isPhotoEditable: true)

        // Then: 이룬 싶에 붙는 "＋ 이룬 날 사진 남기기"(GH-153 R-8)는 사진 빈자리 바로 아래에 따로 온다
        XCTAssertEqual(sections, [.photo, .finishPhotoAdd])
    }

    // MARK: GH-153 TC-6

    func test_GH153_TC6_이룬날사진이있는이룬싶은_담을때이룬날섹션이사진자리를대신한다() {
        // Given
        let wish = Wish(category: .wantToGo, isSuccess: true, photoFileName: "w-p.jpg", finishPhotoFileName: "w-a.jpg")

        // When
        let sections = DetailSectionBuilder.sections(for: wish, isPhotoEditable: true)

        // Then
        XCTAssertTrue(sections.contains(.finishPhoto))
        XCTAssertFalse(sections.contains(.photo))
        XCTAssertFalse(sections.contains(.finishPhotoAdd))
        XCTAssertEqual(sections, [.place, .finishPhoto])
    }

    func test_GH153_TC6_이룬날사진이없는이룬싶은_사진섹션그대로고_남기기한줄이아래에온다() {
        // Given
        let wish = Wish(category: .wantToGo, isSuccess: true, photoFileName: "w-p.jpg")

        // When
        let sections = DetailSectionBuilder.sections(for: wish)

        // Then
        XCTAssertFalse(sections.contains(.finishPhoto))
        XCTAssertEqual(sections, [.place, .photo, .finishPhotoAdd])
    }

    func test_GH153_TC6_이름만받고파일은아직없어도_두칸섹션이고_남기기한줄은없다() {
        // Given: 다른 기기에서 이름만 받고 파일은 아직 없는 상태. 빈 자리로 보여 덮어쓰면 서버의 원래 사진이 지워진다
        let wish = Wish(isSuccess: true, finishPhotoFileName: "w-a.jpg")

        // When
        let sections = DetailSectionBuilder.sections(for: wish, hasPhoto: false, isPhotoEditable: true)

        // Then
        XCTAssertEqual(sections, [.finishPhoto])
    }

    func test_GH153_TC6_안이룬싶은_이룬날사진섹션이둘다없다() {
        // Given
        let wish = Wish(isSuccess: false, photoFileName: "w-p.jpg", finishPhotoFileName: "w-a.jpg")

        // When
        let sections = DetailSectionBuilder.sections(for: wish)

        // Then
        XCTAssertEqual(sections, [.photo])
    }
}
