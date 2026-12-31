import Foundation

/// 이룬 싶 하나의 방법: 단계·예산·장소·한마디 (GH-221). 링크에 담기는 전부다.
/// 여기에 없는 값(메모·소감·사진·함께한 사람·상품 링크·날짜)은 나갈 길이 없다
struct HowToPlan: Equatable {
    /// 담은 날부터 이룬 날까지. 날짜 대신 크기만 보낸다
    struct Duration: Equatable {
        var years = 0
        var months = 0
        var days = 0
    }

    struct Budget: Equatable {
        struct Item: Equatable {
            let title: String
            let amount: Int
        }

        let currency: String
        /// 통화의 최소 단위. 항목이 있으면 항목 합계
        let total: Int
        /// 갖고 싶은 것은 비어 있다(목표 금액만)
        let items: [Item]
    }

    var emoji: String
    var title: String
    var category: Category
    var steps: [String] = []
    var duration: Duration?
    var budget: Budget?
    var place: WishPlace?
    var word: String?

    /// 작성 화면의 한도(18자)보다 넉넉하다. 새해 챌린지처럼 더 긴 제목으로 담긴 싶도 잘리지 않아야 한다
    static let titleMaxLength = TogetherText.titleMaxLength
    static let wordMaxLength = 80
}

extension HowToPlan.Duration {
    /// 하루가 안 되면 nil. 한 달이 넘으면 날은 버린다("5개월", "1년 2개월") (R-3)
    init?(from start: Date, to end: Date, calendar: Calendar) {
        let parts = calendar.dateComponents([.year, .month, .day], from: calendar.startOfDay(for: start), to: calendar.startOfDay(for: end))
        let years = parts.year ?? 0
        let months = parts.month ?? 0
        let days = parts.day ?? 0
        guard years >= 0, months >= 0, days >= 0, years + months + days > 0 else { return nil }
        self.init(years: years, months: months, days: years + months > 0 ? 0 : days)
    }

    func text(locale: Locale = AppLanguage.shared.locale) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        let formatter = DateComponentsFormatter()
        formatter.calendar = calendar
        formatter.unitsStyle = .full
        formatter.allowedUnits = [.year, .month, .day]
        return formatter.string(from: DateComponents(year: years, month: months, day: days)) ?? ""
    }
}
