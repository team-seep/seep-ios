import Foundation

/// 알림·친구가 보낸 링크로 화면 열기. 본체가 600줄을 넘지 않게 따로 둔다 (R7)
extension AppRouter {
    /// 적금 계획 알림을 눌렀을 때 (GH-121 R-6). 위젯 링크와 달리 탭에 쌓인 화면(다른 위시 상세 등)이 있어도 비우고 그 위시 상세를 연다.
    /// 시트·작성 화면이 떠 있으면 입력 중일 수 있어 위젯 링크처럼 버린다. 메인이 뜨기 전이면 맡아 둔다
    @discardableResult
    func openFromNotification(url: URL) -> WidgetDeepLink? {
        if isMainReady, presentedModalCount == 0, writeCategory == nil,
           case .wish(let id, _) = WidgetDeepLink(string: url.absoluteString),
           dependency.wishRepository.fetchWish(id: id) != nil {
            wishPath = []
            finishedPath = []
            settingsPath = []
            padSectionPath = []
        }
        return open(url: url)
    }

    /// 친구가 이룬 방법 링크 (GH-221 R-12). 쓰던 화면이 있으면 닫힌 뒤 채워진 작성 화면을 연다 (R-15).
    /// 열 수 없는 링크면 아무것도 열지 않고 알린다
    func openHowTo(code: String) -> Bool {
        guard let plan = HowToLink.decode(code) else {
            brokenHowToToken += 1
            return false
        }
        // 이미 이 방법으로 채워진 작성 화면이 떠 있으면 저장·닫기 뒤에 또 열지 않는다
        if writeCategory != nil, writeHowTo == plan { return true }
        waitingHowTo = plan
        presentWaitingHowTo()
        return true
    }

    /// 떠 있던 시트·작성 화면이 닫힐 때마다 불린다. 메신저에서 직접 누른 링크라 위젯 링크처럼 버리지 않는다
    func presentWaitingLinks() {
        presentWaitingTogetherInvite()
        presentWaitingHowTo()
    }

    private func presentWaitingHowTo() {
        guard let plan = waitingHowTo, presentedModalCount == 0, writeCategory == nil, togetherInvite == nil,
              !isEditingDetail else { return }
        waitingHowTo = nil
        writeHowTo = plan
        writeCategory = plan.category
    }
}
