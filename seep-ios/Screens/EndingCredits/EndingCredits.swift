import Foundation

/// 이룬 싶 하나의 엔딩 크레딧 내용 (GH-212 R-3). 화면과 영상이 같은 항목을 쓴다.
/// 편지·메모·장소·링크·보낸 이유는 개인적이거나 위치가 드러날 수 있어 넣지 않는다 (R-4)
struct EndingCredits: Equatable {
    /// 크레딧 한 덩어리. 순서는 고정이고, 값이 없으면 제목까지 통째로 빠진다
    enum Section: Equatable {
        case title(emoji: String, title: String)
        case lead
        case companions([String])
        /// moreCount: 8개를 넘어 "외 n개"로 줄인 수. 0 이면 줄을 그리지 않는다
        case steps([String], moreCount: Int)
        case period(dates: String, length: String)
        case journals([String])
        case savings(String)
        case ending(hasPhoto: Bool, note: String?)
    }

    /// 영상에 넣을지 고를 수 있는 항목. 시트에 보이는 순서 (R-10)
    enum OptionalItem: CaseIterable {
        case companions
        case journals
        case photo
        case note
        case savings
    }

    static let maxStepCount = 8
    static let maxJournalCount = 3

    let sections: [Section]

    /// hasPhoto: 이룬 날 사진을 실제로 보일 수 있는지. 아직 받지 못한 사진은 이름이 있어도 뺀다
    init(wish: Wish, hasPhoto: Bool, excluding: Set<OptionalItem> = [], calendar: Calendar = .current) {
        var sections: [Section] = [.title(emoji: wish.emoji, title: wish.title), .lead]

        let companions = wish.companions.map(\.name)
        if !companions.isEmpty, !excluding.contains(.companions) {
            sections.append(.companions(companions))
        }

        let doneSteps = wish.steps.filter(\.isDone).sorted { $0.order < $1.order }.map(\.title)
        if !doneSteps.isEmpty {
            let shown = Array(doneSteps.prefix(Self.maxStepCount))
            sections.append(.steps(shown, moreCount: doneSteps.count - shown.count))
        }

        if let period = EndingCreditsPeriod(wish: wish, calendar: calendar) {
            sections.append(.period(
                dates: period.dates,
                length: period.days > 0 ? Strings.EndingCredits.daysFormat(period.days) : Strings.EndingCredits.sameDay
            ))
        }

        let journals = Self.pickedJournals(wish.journals)
        if !journals.isEmpty, !excluding.contains(.journals) {
            sections.append(.journals(journals))
        }

        if let savings = Self.savingsText(wish: wish), !excluding.contains(.savings) {
            sections.append(.savings(savings))
        }

        sections.append(.ending(
            hasPhoto: hasPhoto && !excluding.contains(.photo),
            note: excluding.contains(.note) ? nil : Self.note(wish: wish)
        ))
        self.sections = sections
    }

    /// 이 싶에 값이 있어 "영상에 넣을 것" 시트에 보일 항목 (R-10)
    static func availableItems(wish: Wish, hasPhoto: Bool) -> [OptionalItem] {
        OptionalItem.allCases.filter { item in
            switch item {
            case .companions: return !wish.companions.isEmpty
            case .journals: return !wish.journals.isEmpty
            case .photo: return hasPhoto
            case .note: return note(wish: wish) != nil
            case .savings: return savingsText(wish: wish) != nil
            }
        }
    }

    /// 기록 합계. 0이면 nil
    static func savingsText(wish: Wish) -> String? {
        let total = wish.savings.reduce(0) { $0 + $1.amount }
        return total > 0 ? AmountFormatter.money(total, currency: wish.currency) : nil
    }

    private static func note(wish: Wish) -> String? {
        let note = wish.finishNote.trimmingCharacters(in: .whitespacesAndNewlines)
        return note.isEmpty ? nil : note
    }

    /// 오래된 것부터 최대 3개. 넘으면 처음·가운데·마지막
    private static func pickedJournals(_ journals: [WishJournal]) -> [String] {
        let texts = journals.sorted { $0.createdAt < $1.createdAt }.map(\.text)
        guard texts.count > maxJournalCount else { return texts }
        return [texts[0], texts[texts.count / 2], texts[texts.count - 1]]
    }
}

/// 담은 날부터 이룬 날까지. 상세 줄의 일수와 크레딧 "촬영 기간"이 같이 쓴다 (GH-212 R-1, R-3)
struct EndingCreditsPeriod: Equatable {
    /// 달력 날짜 차이. 같은 날이면 0
    let days: Int
    /// "2026년 4월 16일~12월 19일". 같은 날이면 하루만
    let dates: String

    /// 이룬 날이 기록되지 않은 옛 싶은 기간을 알 수 없어 nil
    init?(wish: Wish, calendar: Calendar = .current) {
        guard let finishDate = wish.finishDate else { return nil }
        // 기기 시계를 되돌려 이룬 날이 더 이르면 같은 날로 본다
        let start = min(wish.createdAt, finishDate)
        days = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: start),
            to: calendar.startOfDay(for: finishDate)
        ).day ?? 0
        dates = days > 0
            ? DisplayDate.yearMonthDayInterval(from: start, to: finishDate, calendar: calendar)
            : DisplayDate.yearMonthDay(finishDate, calendar: calendar)
    }
}
