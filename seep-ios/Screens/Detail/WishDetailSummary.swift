import Foundation

/// 위시 상세 문서 머리(제목 블록·D-day 줄·메타 줄·메모)에 보일 문구 (GH-59 R-2~R-5, R-12).
/// UIKit 없이 위시 → 문구로만 바꿔 유닛 테스트한다.
struct WishDetailSummary: Equatable {
    struct DdayLine: Equatable {
        /// "D-61" · "D-Day" · "D+5" · "일정없음" · "먼훗날"
        let text: String
        let tone: DdayTone
        /// 단어(일정없음·먼훗날)면 작게 쓴다
        let isWord: Bool
        /// "12월 20일 (일)까지" · "오늘까지" · "10월 15일 (목)이었어요".
        /// 날짜 없는 진행 중 싶은 "2024년 11월에 담았어요 · 2년째" (GH-133 R-3). 그 밖에 날짜 없음이면 nil
        let dateText: String?
    }

    enum MetaItem: Equatable {
        case category(String)
        case notification(String)
        case hashtag(String)
    }

    let emoji: String
    let title: String
    let ddayLine: DdayLine
    /// 카테고리 · 알림 요약 · #해시태그. 없는 항목은 빠진다 (R-4)
    let metaItems: [MetaItem]
    /// 비어 있으면 nil — 메모 칸을 숨긴다 (R-5)
    let memo: String?

    init(wish: Wish, now: Date = Date(), calendar: Calendar = .current, locale: Locale = AppLanguage.shared.locale) {
        self.emoji = wish.emoji
        self.title = wish.title
        if wish.isLetGo, let letGo = wish.letGo {
            // 보내준 싶은 D-day 대신 보낸 날을 쓴다. 단어 줄이라 상단 바에는 붙지 않는다 (GH-132 R-7)
            self.ddayLine = DdayLine(
                text: Strings.LetGo.Detail.sentFormat(DisplayDate.yearMonthDay(letGo.at, locale: locale, calendar: calendar)),
                tone: .letGo,
                isWord: true,
                dateText: nil
            )
        } else if let waitingSince = WaitingSince(wish: wish, now: now, calendar: calendar) {
            // 날짜 없는 진행 중 싶은 "일정없음" 옆에 담은 지 얼마나 됐는지 (GH-133 R-3)
            let line = Self.ddayLine(endDate: nil, now: now, calendar: calendar, locale: locale)
            self.ddayLine = DdayLine(
                text: line.text,
                tone: line.tone,
                isWord: line.isWord,
                dateText: waitingSince.detailText(locale: locale, calendar: calendar)
            )
        } else {
            self.ddayLine = Self.ddayLine(endDate: wish.endDate, kind: wish.deadlineKind, now: now, calendar: calendar, locale: locale)
        }
        self.metaItems = Self.metaItems(wish: wish, calendar: calendar, locale: locale)
        let memo = wish.memo.trimmingCharacters(in: .whitespacesAndNewlines)
        self.memo = memo.isEmpty ? nil : wish.memo
    }

    /// D-day 줄. 작성·수정 문서 머리도 같은 줄을 쓴다 (GH-70 R-2).
    /// 기간 기한이면 "올해 안에" + "12월 31일까지", 지났으면 "올해가 지났어요" + "2026년 안에 하기로 했어요" (GH-118 R-5, R-6)
    static func ddayLine(
        endDate: Date?,
        kind: DeadlineKind = .date,
        now: Date = Date(),
        calendar: Calendar = .current,
        locale: Locale = AppLanguage.shared.locale
    ) -> DdayLine {
        let style = DdayStyle(endDate: endDate, now: now, calendar: calendar)
        if let soft = SoftDeadline(endDate: endDate, kind: kind, now: now, calendar: calendar) {
            // 색은 날짜 기한과 같은 규칙을 기간 마지막 날에 쓴다(지나면 보라). 단어라 작게 쓰고 상단 바에는 넣지 않는다
            return DdayLine(
                text: soft.lineText,
                tone: style.tone,
                isWord: true,
                dateText: soft.dateText(now: now, calendar: calendar, locale: locale)
            )
        }
        return DdayLine(
            text: style.text,
            tone: style.tone,
            isWord: style.isWord,
            dateText: dateText(style: style, endDate: endDate, calendar: calendar, locale: locale)
        )
    }

    /// 스크롤해 제목이 지나가면 상단 바 제목 옆에 붙일 작은 D-day. 일정없음·먼훗날은 붙이지 않는다 (R-8)
    var navigationDday: DdayLine? {
        return ddayLine.isWord ? nil : ddayLine
    }

    /// 메타 줄을 한 문자열로 (접근성 라벨)
    var metaText: String {
        return metaItems.map { item in
            switch item {
            case .category(let text), .notification(let text), .hashtag(let text):
                return text
            }
        }
        .joined(separator: " · ")
    }

    /// 날짜는 로케일 템플릿으로 쓴다. 한국어는 "12월 20일 (일)", 올해를 넘는 먼훗날은 "2027년 1월 3일 (일)" (GH-100 TC-4)
    private static func dateText(style: DdayStyle, endDate: Date?, calendar: Calendar, locale: Locale) -> String? {
        guard let endDate else { return nil }

        switch style.kind {
        case .noDeadline:
            return nil
        case .today:
            return Strings.Detail.Dday.untilToday
        case .past:
            return Strings.Detail.Dday.pastFormat(DisplayDate.monthDayWeekday(endDate, locale: locale, calendar: calendar))
        case .remaining:
            return Strings.Detail.Dday.untilFormat(DisplayDate.monthDayWeekday(endDate, locale: locale, calendar: calendar))
        case .farFuture:
            return Strings.Detail.Dday.untilFormat(DisplayDate.yearMonthDayWeekday(endDate, locale: locale, calendar: calendar))
        }
    }

    private static func metaItems(wish: Wish, calendar: Calendar, locale: Locale) -> [MetaItem] {
        var items: [MetaItem] = [.category(categoryText(wish.category))]

        if let first = wish.notifications.first {
            let firstText = "\(notificationTypeText(first.type)) \(DisplayDate.string(first.time, template: "jmm", locale: locale, calendar: calendar))"
            let extraCount = wish.notifications.count - 1
            items.append(.notification(
                extraCount > 0 ? Strings.Detail.Meta.notificationMoreFormat(firstText, extraCount) : firstText
            ))
        }

        // 태그를 모두 "#여행 #독서"처럼 한 칸에 보인다 (GH-136 R-5)
        let tags = wish.tags
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if !tags.isEmpty {
            items.append(.hashtag(tags.map { "#" + HashtagType.displayName(for: $0) }.joined(separator: " ")))
        }
        return items
    }

    private static func categoryText(_ category: Category) -> String {
        switch category {
        case .wantToDo:
            return Strings.commonCategoryWantToDo
        case .wantToGet:
            return Strings.commonCategoryWantToGet
        case .wantToGo:
            return Strings.commonCategoryWantToGo
        }
    }

    private static func notificationTypeText(_ type: SeepNotification.NotificationType) -> String {
        switch type {
        case .targetDay:
            return Strings.notificationTypeTargatDay
        case .dayAgo:
            return Strings.notificationTypeBeforeDay
        case .twoDayAgo:
            return Strings.notificationTypeBeforeTwoDay
        case .weekAgo:
            return Strings.notificationTypeBeforeWeek
        case .everyDay:
            return Strings.notificationTypeEveryday
        }
    }
}
