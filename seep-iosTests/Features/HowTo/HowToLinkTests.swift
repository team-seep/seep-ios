import XCTest

@testable import seep_ios

/// 어떻게 이뤘어요 링크 만들기·풀기 (GH-221). 웹(`firebase/tests/howToPage.test.js`)과 같은 테스트 값을 쓴다
final class HowToLinkTests: XCTestCase {
    private struct Vectors: Decodable {
        struct Valid: Decodable {
            let name: String
            let code: String
            let plan: Plan
        }

        struct Invalid: Decodable {
            let name: String
            let code: String
        }

        struct Plan: Decodable {
            struct Duration: Decodable { let years, months, days: Int }
            struct Item: Decodable { let title: String; let amount: Int }
            struct Budget: Decodable { let currency: String; let total: Int; let items: [Item] }
            struct Place: Decodable { let name, address: String; let latitude, longitude: Double }

            let emoji, title, category: String
            let steps: [String]
            let duration: Duration?
            let budget: Budget?
            let place: Place?
            let word: String?

            var expected: HowToPlan {
                HowToPlan(
                    emoji: emoji,
                    title: title,
                    category: ["do": .wantToDo, "get": .wantToGet, "go": .wantToGo][category] ?? .wantToDo,
                    steps: steps,
                    duration: duration.map { .init(years: $0.years, months: $0.months, days: $0.days) },
                    budget: budget.map { .init(currency: $0.currency, total: $0.total, items: $0.items.map { .init(title: $0.title, amount: $0.amount) }) },
                    place: place.map { WishPlace(name: $0.name, address: $0.address, latitude: $0.latitude, longitude: $0.longitude) },
                    word: word
                )
            }
        }

        let limits: [String: Int]
        let currencies: [String]
        let valid: [Valid]
        let invalid: [Invalid]
    }

    private func loadVectors() throws -> Vectors {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "howToVectors", withExtension: "json"))
        return try JSONDecoder().decode(Vectors.self, from: Data(contentsOf: url))
    }

    // MARK: TC-8

    func test_GH221_TC8_웹과같은테스트값을풀면_내용과순서가같다() throws {
        // Given
        let vectors = try loadVectors()
        XCTAssertFalse(vectors.valid.isEmpty)

        for vector in vectors.valid {
            // When
            let plan = HowToLink.decode(vector.code)

            // Then
            XCTAssertEqual(plan, vector.plan.expected, vector.name)
        }
    }

    func test_GH221_TC8_만든링크를다시풀면_같은내용이다() throws {
        // Given
        for vector in try loadVectors().valid {
            let plan = vector.plan.expected

            // When
            let url = try XCTUnwrap(HowToLink.url(for: plan), vector.name)

            // Then: 내용은 # 뒤에만 있다
            XCTAssertEqual(url.host(), WidgetDeepLink.togetherHost)
            XCTAssertEqual(url.path(), "/r")
            XCTAssertNil(url.query())
            guard case .howTo(let code) = WidgetDeepLink(string: url.absoluteString) else { return XCTFail(vector.name) }
            XCTAssertEqual(HowToLink.decode(code), plan, vector.name)
        }
    }

    func test_GH221_TC8_예전에적은긴글은_한도에맞춰잘라보낸다() throws {
        // Given
        let plan = HowToPlan(
            emoji: "",
            title: String(repeating: "가", count: 50),
            category: .wantToGo,
            steps: ["  두 줄\n단계  "],
            place: WishPlace(name: String(repeating: "나", count: 100), address: "", latitude: 1, longitude: 2)
        )

        // When
        let decoded = try XCTUnwrap(HowToLink.encode(plan).flatMap(HowToLink.decode))

        // Then
        XCTAssertEqual(decoded.title.count, 40)
        XCTAssertEqual(decoded.steps, ["두 줄 단계"])
        XCTAssertEqual(decoded.place?.name.count, 60)
    }

    // MARK: TC-10

    func test_GH221_TC10_한도와통화가_웹과같다() throws {
        // Given
        let vectors = try loadVectors()

        // Then: 웹(`codec.js`)도 같은 값과 비교한다. 한쪽만 바꾸면 어느 쪽이든 실패한다
        XCTAssertEqual(vectors.currencies, AmountFormatter.supportedCurrencies)
        XCTAssertEqual(vectors.limits, [
            "code": HowToLink.Limit.code,
            "json": HowToLink.Limit.json,
            "emoji": TogetherText.emojiMaxLength,
            "title": HowToPlan.titleMaxLength,
            "steps": WishStep.maxCount,
            "stepTitle": WishStep.maxTitleLength,
            "budgetItems": WishBudgetItem.maxCount,
            "budgetItemTitle": WishBudgetItem.titleMaxLength,
            "amount": WishSaving.maxAmount,
            "placeName": HowToLink.Limit.placeName,
            "placeAddress": HowToLink.Limit.placeAddress,
            "word": HowToPlan.wordMaxLength
        ])
    }

    func test_GH221_TC10_깨졌거나한도를넘은링크는_풀지않는다() throws {
        // Given
        let vectors = try loadVectors()
        XCTAssertGreaterThan(vectors.invalid.count, 30)

        for vector in vectors.invalid {
            // When / Then
            XCTAssertNil(HowToLink.decode(vector.code), vector.name)
        }
    }

    // MARK: TC-11

    func test_GH221_TC11_유니버설링크와앱스킴을_같은링크로읽는다() {
        // Given
        let link = WidgetDeepLink.howTo(code: "v1.a_b-c")

        // When / Then
        XCTAssertEqual(WidgetDeepLink(string: "https://\(WidgetDeepLink.togetherHost)/r#v1.a_b-c"), link)
        XCTAssertEqual(WidgetDeepLink(string: "seep://how-to?code=v1.a_b-c"), link)
        XCTAssertEqual(link.url.flatMap { WidgetDeepLink(string: $0.absoluteString) }, link)
        XCTAssertNil(WidgetDeepLink(string: "https://example.com/r#v1.a_b-c"))
        XCTAssertNil(WidgetDeepLink(string: "https://\(WidgetDeepLink.togetherHost)/r/x#v1.a"))
    }
}
