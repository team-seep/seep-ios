import Foundation

/// 앱을 열 때 한 번 띄우는 상대 소식 (GH-201). 싶 하나면 무엇을 했는지, 여러 개면 묶어서 알린다
struct TogetherNewsToast: Equatable {
    let message: String
    /// "보기"로 열 위시. 여러 개를 묶었으면 nil
    let wishId: String?

    init?(news: [TogetherNews]) {
        let news = news.filter { !$0.isEmpty }
        guard let first = news.first else { return nil }
        guard news.count == 1 else {
            message = Strings.Together.News.manyFormat(news.count)
            wishId = nil
            return
        }
        message = Self.message(for: first)
        wishId = first.wishId
    }

    /// 한 싶에서 여러 일이 있었으면 가장 큰 일 하나만 말한다
    private static func message(for news: TogetherNews) -> String {
        let name = TogetherName.display(news.partnerName)
        if news.hasLeft { return Strings.Together.Row.leftFormat(name) }
        if news.hasFinished { return Strings.Together.Finished.lineFormat(name) }
        if news.hasOpenedNote { return Strings.Together.News.noteOpenedFormat(name) }
        if news.hasNewNote { return Strings.Together.News.noteLeftFormat(name) }
        if news.checkedCount == 1 { return Strings.Together.News.checkedOneFormat(name) }
        if news.checkedCount > 1 { return Strings.Together.News.checkedFormat(name, news.checkedCount) }
        return Strings.Together.News.joinedFormat(name)
    }
}
