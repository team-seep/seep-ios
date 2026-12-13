import XCTest

@testable import seep_ios

/// 모델 답 → 제안 다듬기·금액 안전장치 (GH-197 R-3, R-4)
final class PhotoWishSuggestionTests: XCTestCase {
    private func suggestion(_ guess: PhotoWishGuess, currency: String = "KRW") -> PhotoWishSuggestion? {
        PhotoWishSuggestion(guess: guess, fallbackCategory: .wantToGet, currency: currency, titleMaxLength: 18)
    }

    // MARK: TC-3

    func test_GH197_TC3_통화표시가있는가격만금액이되고_없거나지어낸숫자는버린다() {
        let base = PhotoWishGuess(titles: ["무선 헤드폰"], category: .wantToGet, priceText: nil, recognized: true)
        XCTAssertNil(suggestion(base)?.amount)

        var withWon = base
        withWon.priceText = "89,000원"
        XCTAssertEqual(suggestion(withWon)?.amount, PhotoTextAmount(amount: 89_000, currency: "KRW"))

        var plainNumber = base
        plainNumber.priceText = "89000"
        XCTAssertNil(suggestion(plainNumber)?.amount)

        var zero = base
        zero.priceText = "0원"
        XCTAssertNil(suggestion(zero)?.amount)

        var overMax = base
        overMax.priceText = "₩999,999,999,999"
        XCTAssertNil(suggestion(overMax)?.amount)

        var dollar = base
        dollar.priceText = "$12.99"
        XCTAssertEqual(suggestion(dollar, currency: "USD")?.amount, PhotoTextAmount(amount: 1_299, currency: "USD"))
    }

    // MARK: TC-7

    func test_GH197_TC7_못알아봤거나제목이비면_제안이없다() {
        XCTAssertNil(suggestion(PhotoWishGuess(titles: ["의자"], category: .wantToGet, priceText: nil, recognized: false)))
        XCTAssertNil(suggestion(PhotoWishGuess(titles: ["  ", ""], category: .wantToGet, priceText: nil, recognized: true)))
    }

    func test_GH197_TC8_제목은18자로자르고겹치면빼며두개까지다() {
        let made = suggestion(PhotoWishGuess(
            titles: ["  아주 아주 긴 접이식 캠핑 의자 이름입니다  ", "캠핑 의자", "캠핑 의자", "의자"],
            category: nil,
            priceText: nil,
            recognized: true
        ))
        // 18자로 자르면 끝이 빈칸이라 다듬는다
        XCTAssertEqual(made?.titles, ["아주 아주 긴 접이식 캠핑 의자", "캠핑 의자"])
        // 카테고리를 못 고르면 적기 화면 카테고리
        XCTAssertEqual(made?.category, .wantToGet)
    }
}
