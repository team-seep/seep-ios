import Foundation

/// 이룬 싶 탭 [이룬 싶 | 보내준 싶] 전환 (GH-132 R-6)
enum FinishedList: Equatable {
    case finished
    case letGo
}

/// 보내준 싶 한 줄: 흐린 이모지 · `gray4` 제목 · "{일}일 보냄 · {칩}" · 한 줄이 있으면 “한 줄” (R-6)
struct LetGoRowModel: Equatable, Identifiable {
    let id: String
    let emoji: String
    let title: String
    let subtitle: String
    /// 따옴표까지 붙인 한 줄. 없으면 nil
    let note: String?
}

/// 보내준 싶 목록의 한 달 묶음 (R-6)
struct LetGoSection: Equatable, Identifiable {
    /// "2026-11"
    let id: String
    /// "2026년 11월"
    let title: String
    let rows: [LetGoRowModel]
}

/// 보내준 위시를 최근 보낸 순으로 보낸 달별로 묶는다 (GH-132 R-6, TC-8)
enum LetGoSectionBuilder {
    static func sections(letGoWishes: [Wish], calendar: Calendar = .current) -> [LetGoSection] {
        let wishes = letGoWishes
            .compactMap { wish in wish.letGo.map { (wish, $0) } }
            .filter { $0.0.isLetGo }
            .sorted { ($0.1.at, $0.0.id) > ($1.1.at, $1.0.id) }

        var sections: [LetGoSection] = []
        for (wish, letGo) in wishes {
            let components = calendar.dateComponents([.year, .month], from: letGo.at)
            let year = components.year ?? 0
            let month = components.month ?? 0
            let id = String(format: "%04d-%02d", year, month)
            let row = rowModel(wish: wish, letGo: letGo, calendar: calendar)
            if let last = sections.last, last.id == id {
                sections[sections.count - 1] = LetGoSection(id: id, title: last.title, rows: last.rows + [row])
            } else {
                sections.append(LetGoSection(
                    id: id,
                    title: DisplayDate.yearMonth(year: year, month: month, calendar: calendar),
                    rows: [row]
                ))
            }
        }
        return sections
    }

    /// "{일}일 보냄 · {칩}". 칩이 없으면 "{일}일 보냄"
    static func subtitle(letGo: WishLetGo, calendar: Calendar = .current) -> String {
        let dayText = Strings.Finished.LetGo.Row.dayFormat(calendar.component(.day, from: letGo.at))
        guard let reason = letGo.reason else { return dayText }
        return Strings.Finished.Row.detailFormat(dayText, reason.title)
    }

    private static func rowModel(wish: Wish, letGo: WishLetGo, calendar: Calendar) -> LetGoRowModel {
        let note = letGo.note.trimmingCharacters(in: .whitespacesAndNewlines)
        return LetGoRowModel(
            id: wish.id,
            emoji: wish.emoji,
            title: wish.title,
            subtitle: subtitle(letGo: letGo, calendar: calendar),
            note: note.isEmpty ? nil : Strings.Finished.Row.noteFormat(note)
        )
    }
}
