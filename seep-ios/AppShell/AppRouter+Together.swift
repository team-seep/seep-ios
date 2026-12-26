import Foundation

/// 수락 화면을 `seepFullScreenCover(item:)`로 띄우기 위한 값
struct TogetherInvitePresentation: Identifiable, Equatable {
    let token: String
    var id: String { token }
}

extension AppRouter {
    /// 초대 링크를 눌렀다. 쌓인 화면 위에는 바로 띄우고, 시트·작성 화면이 떠 있으면 입력을 잃지 않게 닫힌 뒤 띄운다
    func openTogetherInvite(token: String) {
        waitingTogetherToken = token
        presentWaitingTogetherInvite()
    }

    /// 떠 있던 시트·작성 화면이 닫힐 때마다 불린다
    func presentWaitingTogetherInvite() {
        guard let token = waitingTogetherToken, presentedModalCount == 0, writeCategory == nil, !isEditingDetail else { return }
        waitingTogetherToken = nil
        togetherInvite = TogetherInvitePresentation(token: token)
    }

    /// 로그인하기 전에 연 초대가 있으면 다시 띄운다. 로그인을 마쳤을 때 부른다
    func resumeTogetherInvite() {
        guard let store = dependency.deepLinkStore as? TogetherTokenStoring, !store.pendingTogetherToken.isEmpty else { return }
        let token = store.pendingTogetherToken
        store.pendingTogetherToken = ""
        openTogetherInvite(token: token)
    }

    /// 수락 화면 "마이 탭으로"
    func showSettingsForSignIn() {
        togetherInvite = nil
        if isRegularLayout {
            selectPadSection(.settings)
        } else {
            settingsPath = []
            selectedTab = .settings
        }
    }

    /// 수락 화면을 닫고 그 싶의 상세를 연다
    func showTogetherWish(id: String) {
        togetherInvite = nil
        openWishDetail(id: id)
    }

    /// 그 싶의 상세를 연다. 쌓여 있던 화면은 비운다 (수락 직후, 소식 토스트 "보기")
    func openWishDetail(id: String) {
        guard !isEditingDetail, let wish = dependency.wishRepository.fetchWish(id: id) else { return }
        wishesDidChange()
        // 뒤로 가면 그 싶이 보이는 목록이게 한다
        if !isRegularLayout, !wish.isSuccess { homeCategory = wish.category }
        showDetail(of: wish)
    }

    /// 이룬 싶은 이룬 싶 탭, 아니면 싶 탭에 상세를 연다
    func showDetail(of wish: Wish) {
        if isRegularLayout {
            // 아이패드에서는 그 위시의 사이드바 항목 + 상세 열을 연다 (GH-99 R-13)
            selectPadSection(wish.isSuccess ? .finished : .category(wish.category))
            padSelection = PadWishSelection(id: wish.id, isFinished: wish.isSuccess)
        } else if wish.isSuccess {
            selectedTab = .finished
            finishedPath = [.wishDetail(id: wish.id, isFinished: true)]
        } else {
            selectedTab = .wish
            wishPath = [.wishDetail(id: wish.id, isFinished: false)]
        }
    }

    /// 상세에서 "나도 이뤘어요": 싶 탭의 그 카테고리로 가서 평소 이루기 흐름(소감·배지)을 연다
    func requestFinish(_ wish: Wish) {
        pendingFinishWishId = wish.id
        wishPath = []
        showSavedWish(category: wish.category)
    }

    /// 홈이 맡아 둔 이루기를 가져간다. 한 번만 준다
    func takePendingFinish() -> String? {
        defer { pendingFinishWishId = nil }
        return pendingFinishWishId
    }
}
