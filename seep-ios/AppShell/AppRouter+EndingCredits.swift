import Foundation

/// 홈 토스트 "보기"로 여는 엔딩 크레딧. 토스트는 어느 탭에서든 보이므로 크레딧도 루트에서 띄운다 (GH-212 R-2)
extension AppRouter {
    /// 다른 시트·작성 화면이 떠 있으면 닫힌 뒤 연다
    func openEndingCredits(wishId: String) {
        waitingEndingCreditsWishId = wishId
        presentWaitingEndingCredits()
    }

    func presentWaitingEndingCredits() {
        guard let wishId = waitingEndingCreditsWishId,
              presentedModalCount == 0, writeCategory == nil, togetherInvite == nil else { return }
        waitingEndingCreditsWishId = nil
        // 기다리는 사이 완료를 취소했거나 지웠을 수 있어 열 때 읽는다
        guard let wish = dependency.wishRepository.fetchWish(id: wishId), wish.isSuccess else { return }
        endingCredits = EndingCreditsPresentation(wish: wish)
    }
}
