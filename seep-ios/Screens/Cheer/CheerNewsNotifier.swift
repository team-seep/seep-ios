import Foundation

/// 앱을 열 때 "새 응원 n개가 왔어요"를 한 번 알린다 (GH-196). 토스트를 띄우는 일은 `SyncScheduler`가 한다
struct CheerNewsNotifier {
    var cheerManager: CheerManagerProtocol = CheerManager.shared
    var logManager: LogManagerProtocol = LogManager.shared

    /// 알릴 것(새 응원)이나 다시 그릴 것(서버에서 꺼진 링크)이 있으면 돌려준다
    func check() async -> CheerNews? {
        let news = await cheerManager.checkNews()
        return news.count > 0 || news.hasStoppedLink ? news : nil
    }

    /// 토스트가 떴다. 같은 응원으로 다시 띄우지 않는다
    func didShow(_ news: CheerNews) {
        cheerManager.markSeen(linkIds: news.linkIds)
        logManager.sendEvent(event: ImpressionEvent(
            screen: .wishDetail,
            objectType: .banner,
            objectId: .cheerNewToast,
            extraParameters: [.count: news.count]
        ))
    }
}

extension CheerNews {
    /// 새 응원이 없으면 nil
    var message: String? {
        count > 0 ? Strings.Cheer.Toast.newFormat(count) : nil
    }
}
