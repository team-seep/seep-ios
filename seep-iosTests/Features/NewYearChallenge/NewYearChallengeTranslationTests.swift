import XCTest

@testable import seep_ios

/// 새해 챌린지 문구 5개 언어 (GH-166 TC-18). 누락·자리표시자는 TranslationCatalogTests 가 모든 키를 같이 본다.
/// 여기서는 해(%@)와 개수(%d)를 함께 받는 헤드라인처럼 그 검사에 넣을 수 없는 "칠할 부분이 긴 문장 안에 있는지"를 본다
final class NewYearChallengeTranslationTests: XCTestCase {
    private static let languages = ["ko", "en", "ja", "zh-Hans", "zh-Hant"]

    private func values() throws -> [String: [String: String]] {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("seep-ios/Resources/Localization.xcstrings")
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try XCTUnwrap(json["strings"] as? [String: [String: Any]])
        var result: [String: [String: String]] = [:]
        for (key, entry) in strings where key.hasPrefix("challenge.newyear.") {
            let localizations = entry["localizations"] as? [String: [String: Any]] ?? [:]
            for (language, localization) in localizations {
                if let unit = localization["stringUnit"] as? [String: Any], let value = unit["value"] as? String {
                    result[key, default: [:]][language] = value
                } else if let plural = (localization["variations"] as? [String: Any])?["plural"] as? [String: [String: Any]],
                          let value = (plural["other"]?["stringUnit"] as? [String: Any])?["value"] as? String {
                    result[key, default: [:]][language] = value
                }
            }
        }
        return result
    }

    // MARK: GH-166 TC18

    func test_GH166_TC18_예시24개와_화면문구가_5개언어로있다() throws {
        // Given
        let values = try values()
        let templateKeys = ["do", "get", "go"].flatMap { category in (1...8).map { "challenge.newyear.template.\(category)_\($0)" } }

        // Then
        for key in templateKeys + ["challenge.newyear.card.caption_format", "challenge.newyear.write", "challenge.newyear.add"] {
            for language in Self.languages {
                XCTAssertFalse(values[key]?[language]?.isEmpty ?? true, "\(language) \(key)")
            }
        }
    }

    func test_GH166_TC18_언어마다_헤드라인굵은줄과개수가_긴문장안에있다() throws {
        // Given
        let values = try values()
        for language in Self.languages {
            let value: (String) -> String = { values["challenge.newyear.\($0)"]?[language] ?? "" }
            for prefix in ["", "complete."] {
                // When
                let full = String(format: value("\(prefix)headline_format"), "2027", 10)
                let bold = String(format: value("\(prefix)headline_bold_format"), 10)
                let highlight = String(format: value("headline_highlight_format"), 10)

                // Then
                XCTAssertTrue(full.hasSuffix(bold), "\(language) \(prefix): \(bold) ⊄ \(full)")
                XCTAssertTrue(bold.contains(highlight), "\(language) \(prefix): \(highlight) ⊄ \(bold)")
            }
            let title = String(format: value("card.title_format"), 3, 10)
            let count = String(format: value("card.count_format"), 3, 10)
            XCTAssertTrue(title.contains(count), "\(language): \(count) ⊄ \(title)")
        }
    }
}
