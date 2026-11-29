import Foundation

/// 새해 챌린지 시즌 예시 위시 (GH-166 R-7). 카테고리마다 8개, 제목은 앱 언어로 읽는다
struct NewYearChallengeTemplate: Equatable, Identifiable {
    let id: String
    let emoji: String
    let category: Category
    let title: String

    /// 한 번에 보여 주는 예시 수 (R-7)
    static let pageSize = 5

    static func all(category: Category) -> [NewYearChallengeTemplate] {
        switch category {
        case .wantToDo:
            return [
                .init(id: "do_1", emoji: "🌅", category: category, title: Strings.Challenge.Newyear.Template.do1),
                .init(id: "do_2", emoji: "🏃", category: category, title: Strings.Challenge.Newyear.Template.do2),
                .init(id: "do_3", emoji: "🗣️", category: category, title: Strings.Challenge.Newyear.Template.do3),
                .init(id: "do_4", emoji: "🍳", category: category, title: Strings.Challenge.Newyear.Template.do4),
                .init(id: "do_5", emoji: "🧘", category: category, title: Strings.Challenge.Newyear.Template.do5),
                .init(id: "do_6", emoji: "📚", category: category, title: Strings.Challenge.Newyear.Template.do6),
                .init(id: "do_7", emoji: "🎸", category: category, title: Strings.Challenge.Newyear.Template.do7),
                .init(id: "do_8", emoji: "🎬", category: category, title: Strings.Challenge.Newyear.Template.do8)
            ]
        case .wantToGet:
            return [
                .init(id: "get_1", emoji: "🎧", category: category, title: Strings.Challenge.Newyear.Template.get1),
                .init(id: "get_2", emoji: "👟", category: category, title: Strings.Challenge.Newyear.Template.get2),
                .init(id: "get_3", emoji: "📷", category: category, title: Strings.Challenge.Newyear.Template.get3),
                .init(id: "get_4", emoji: "📔", category: category, title: Strings.Challenge.Newyear.Template.get4),
                .init(id: "get_5", emoji: "🪴", category: category, title: Strings.Challenge.Newyear.Template.get5),
                .init(id: "get_6", emoji: "☕", category: category, title: Strings.Challenge.Newyear.Template.get6),
                .init(id: "get_7", emoji: "📱", category: category, title: Strings.Challenge.Newyear.Template.get7),
                .init(id: "get_8", emoji: "🧳", category: category, title: Strings.Challenge.Newyear.Template.get8)
            ]
        case .wantToGo:
            return [
                .init(id: "go_1", emoji: "🏝️", category: category, title: Strings.Challenge.Newyear.Template.go1),
                .init(id: "go_2", emoji: "🗻", category: category, title: Strings.Challenge.Newyear.Template.go2),
                .init(id: "go_3", emoji: "🌸", category: category, title: Strings.Challenge.Newyear.Template.go3),
                .init(id: "go_4", emoji: "🏕️", category: category, title: Strings.Challenge.Newyear.Template.go4),
                .init(id: "go_5", emoji: "🌌", category: category, title: Strings.Challenge.Newyear.Template.go5),
                .init(id: "go_6", emoji: "🖼️", category: category, title: Strings.Challenge.Newyear.Template.go6),
                .init(id: "go_7", emoji: "🚆", category: category, title: Strings.Challenge.Newyear.Template.go7),
                .init(id: "go_8", emoji: "🔭", category: category, title: Strings.Challenge.Newyear.Template.go8)
            ]
        }
    }

    /// `offset`부터 `pageSize`개. 끝을 넘으면 처음으로 돈다 (R-7, TC-8)
    static func page(category: Category, offset: Int) -> [NewYearChallengeTemplate] {
        let templates = all(category: category)
        guard !templates.isEmpty else { return [] }
        return (0..<min(pageSize, templates.count)).map { templates[(offset + $0) % templates.count] }
    }
}
