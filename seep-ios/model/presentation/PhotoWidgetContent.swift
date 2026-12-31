import Foundation

/// 위젯 편집에서 고른 값 (GH-216 R-7, R-8)
enum PhotoWidgetChoice: Equatable {
    case automatic
    case wish(id: String)
}

/// 사진 위젯이 그릴 내용 (GH-216 R-2~R-4, R-9)
enum PhotoWidgetContent: Equatable {
    case wish(PhotoWidgetItem)
    /// 고른 싶을 지웠거나 보내줬다. 몰래 다른 싶으로 바꾸지 않는다 (R-9)
    case pickAnother
    /// 싶이 하나도 없다 (R-8)
    case empty

    var url: URL? {
        switch self {
        case .wish(let item):
            return WidgetDeepLink.wish(id: item.wishId, source: .photoWidget).url
        case .pickAnother, .empty:
            return WidgetDeepLink.home(source: .photoWidget).url
        }
    }
}

struct PhotoWidgetItem: Equatable {
    enum Badge: Equatable {
        case dday(DdayBadgeStyle)
        case finished
    }

    let wishId: String
    let emoji: String
    let title: String
    let badge: Badge
    /// 중형의 날짜 줄 "1월 6일 (수)까지". 날짜가 없거나 이룬 싶이면 nil (R-2)
    let dateText: String?
    /// 그릴 사본 파일 이름. nil 이면 이모지를 크게 보인다 (R-4, R-10)
    let photoFileName: String?
    /// "제주 한 달 살기, 12일 남음" (R-17)
    let accessibilityLabel: String

    init(
        wish: Wish,
        photoFileName: String?,
        now: Date,
        calendar: Calendar = .current,
        locale: Locale = AppLanguage.shared.locale
    ) {
        wishId = wish.id
        emoji = wish.emoji
        title = wish.title
        self.photoFileName = photoFileName

        let status: String
        if wish.isSuccess {
            badge = .finished
            dateText = nil
            status = Strings.Widget.Photo.finished
        } else {
            let style = DdayBadgeStyle(photoWidgetWish: wish, now: now, calendar: calendar)
            badge = .dday(style)
            dateText = wish.endDate.map { endDate in
                SoftDeadline(wish: wish, now: now, calendar: calendar)?.dateText(now: now, calendar: calendar, locale: locale)
                    ?? DdayText.make(endDate: endDate, now: now, calendar: calendar, locale: locale).dueText
            }
            status = style.spokenText
        }
        accessibilityLabel = Strings.Widget.Photo.accessibilityFormat(wish.title, status)
    }
}

extension DdayBadgeStyle {
    /// 홈 뱃지(`HomeDdayBadge`)와 같은 규칙: 느슨한 기한은 "올해 안", 날짜가 없으면 "담은 지 2년" (GH-216 R-3)
    init(photoWidgetWish wish: Wish, now: Date, calendar: Calendar = .current) {
        self.init(wish: wish, today: now, calendar: calendar)
        if let waitingSince = WaitingSince(wish: wish, now: now, calendar: calendar) {
            label = waitingSince.badgeText
        }
    }

    var badgeText: String {
        text(farFuture: Strings.homeInFarFurture, noDate: Strings.homeNoDeanline)
    }

    /// VoiceOver 는 "D-12" 대신 "12일 남음"으로 읽는다 (GH-216 R-17)
    fileprivate var spokenText: String {
        guard label == nil else { return badgeText }
        switch kind {
        case .imminent(days: 0):
            return Strings.Detail.Dday.untilToday
        case .imminent(let days), .relaxed(let days), .distant(let days):
            return Strings.Widget.Photo.daysLeftFormat(days)
        case .passed(let days):
            return Strings.Widget.Photo.daysOverFormat(days)
        case .farFuture, .noDate:
            return badgeText
        }
    }
}

/// 자동으로 보일 싶과 위젯 편집 목록의 순서 (GH-216 R-7, R-8). 자동은 이 순서의 맨 앞이다
enum PhotoWidgetOrder {
    /// 사진 있는 싶 먼저 → 오늘 이후 기한이 가까운 순(같은 날이면 먼저 담은 것) → 나머지(날짜 없음·기한 지남)는 최근에 담은 순
    static func sorted(_ wishes: [Wish], hasPhoto: (Wish) -> Bool, now: Date, calendar: Calendar = .current) -> [Wish] {
        let today = calendar.startOfDay(for: now)
        let keyed = wishes.map { wish in
            let day = wish.endDate.map { calendar.startOfDay(for: $0) }.flatMap { $0 >= today ? $0 : nil }
            return (wish: wish, hasPhoto: hasPhoto(wish), day: day)
        }
        return keyed.sorted { lhs, rhs in
            if lhs.hasPhoto != rhs.hasPhoto { return lhs.hasPhoto }
            switch (lhs.day, rhs.day) {
            case let (left?, right?):
                return left == right ? lhs.wish.createdAt < rhs.wish.createdAt : left < right
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                return lhs.wish.createdAt > rhs.wish.createdAt
            }
        }.map(\.wish)
    }
}

/// 고른 값 → 그릴 내용. 위젯 Provider 와 테스트가 같이 쓴다
struct PhotoWidgetContentBuilder {
    let repository: WidgetWishRepository
    /// 사본 파일이 있는지 (`WidgetPhotoStore.contains`)
    let hasCopy: (String) -> Bool
    /// 앱 잠금(GH-46)을 켰는지
    let isLocked: Bool
    let now: Date
    var calendar: Calendar = .current

    func content(for choice: PhotoWidgetChoice) -> PhotoWidgetContent {
        switch choice {
        case .wish(let id):
            guard let wish = repository.fetchWish(id: id), !wish.isLetGo else { return .pickAnother }
            return .wish(item(wish, showsPhoto: true))
        case .automatic:
            let wishes = repository.fetchUnfinishedWishes()
            guard let wish = PhotoWidgetOrder.sorted(wishes, hasPhoto: { hasCopy($0.photoFileName) }, now: now, calendar: calendar).first
            else { return .empty }
            // 고르지 않은 사진이 잠근 앱 밖 홈 화면에 나오지 않게 한다 (R-10)
            return .wish(item(wish, showsPhoto: !isLocked))
        }
    }

    private func item(_ wish: Wish, showsPhoto: Bool) -> PhotoWidgetItem {
        let photo = showsPhoto && hasCopy(wish.photoFileName) ? wish.photoFileName : nil
        return PhotoWidgetItem(wish: wish, photoFileName: photo, now: now, calendar: calendar)
    }
}
