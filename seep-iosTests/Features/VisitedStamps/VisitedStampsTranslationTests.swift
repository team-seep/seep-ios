import XCTest

@testable import seep_ios

/// 도장첩·장소 지도 필터 문구 5개 언어 (GH-170 R-8, R-11, TC-17)
final class VisitedStampsTranslationTests: XCTestCase {
    private static let languages = ["ko", "en", "ja", "zh-Hans", "zh-Hant"]
    private static let keys = [
        "place_map.title", "place_map.count_format", "place_map.visited_count_format",
        "place_map.filter.want", "place_map.filter.visited", "place_map.empty", "place_map.visited_empty",
        "place_map.visited_date_format", "finished.visited_card.title_format", "finished.visited_card.count_highlight_format",
        "visited_stamps.title_format", "visited_stamps.title_bold_format", "visited_stamps.title_highlight_format",
        "visited_stamps.description", "visited_stamps.place_count_format", "visited_stamps.unknown_region", "visited_stamps.map"
    ]

    private func values() throws -> [String: [String: String]] {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("seep-ios/Resources/Localization.xcstrings")
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try XCTUnwrap(json["strings"] as? [String: [String: Any]])
        var result: [String: [String: String]] = [:]
        for key in Self.keys {
            let localizations = strings[key]?["localizations"] as? [String: [String: Any]] ?? [:]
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

    // MARK: GH-170 TC17

    func test_GH170_TC17_다녀온곳빈상태와필터_도장첩문구가_5개언어모두있다() throws {
        // Given
        let values = try values()

        // Then
        for key in Self.keys {
            for language in Self.languages {
                XCTAssertFalse((values[key]?[language] ?? "").isEmpty, "\(key) \(language)")
            }
        }
        XCTAssertEqual(values["place_map.title"]?["ko"], "장소 지도")
    }

    func test_GH170_TC17_칠할부분이_긴문장안에글자그대로들어있다() throws {
        // Given
        let values = try values()

        // Then
        for language in Self.languages {
            let full = try XCTUnwrap(values["visited_stamps.title_format"]?[language]).replacingOccurrences(of: "%d", with: "7")
            let bold = try XCTUnwrap(values["visited_stamps.title_bold_format"]?[language]).replacingOccurrences(of: "%d", with: "7")
            let highlight = try XCTUnwrap(values["visited_stamps.title_highlight_format"]?[language]).replacingOccurrences(of: "%d", with: "7")
            XCTAssertTrue(full.contains(bold), language)
            XCTAssertTrue(bold.contains(highlight), language)

            let card = try XCTUnwrap(values["finished.visited_card.title_format"]?[language])
                .replacingOccurrences(of: "%1$d", with: "7").replacingOccurrences(of: "%2$d", with: "3")
            let cardHighlight = try XCTUnwrap(values["finished.visited_card.count_highlight_format"]?[language])
                .replacingOccurrences(of: "%d", with: "7")
            XCTAssertTrue(card.contains(cardHighlight), language)
        }
    }
}
