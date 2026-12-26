import Foundation

/// 싶을 이루는 흐름에서 홈과 싶 달력이 같이 쓰는 부분: 완료 저장 → 소감 시트 → 배지 축하 (GH-25, GH-35, GH-207 R-5)
struct WishFinisher {
    let wishRepository: WishRepository
    let notificationManager: NotificationManagerProtocol
    let photoStorage: WishPhotoStorage
    let preference: Preference
    let logManager: LogManagerProtocol
    let now: () -> Date
    let calendar: Calendar

    /// 완료로 저장하고 예약 알림·지난 이룬 날 사진 파일을 정리한다
    func finish(_ wish: Wish) -> Result<Wish, RepositoryError> {
        // 목록이 들고 있던 값은 오래됐을 수 있어(동기화로 들어온 지난 이룬 날 사진 이름) 저장된 값으로 정리한다 (GH-153)
        let staleFinishPhoto = (wishRepository.fetchWish(id: wish.id) ?? wish).finishPhotoFileName
        return wishRepository.finishWish(wish: wish).map { result in
            // 목록이 들고 있던 값은 상세에서 바뀌기 전일 수 있어(예: 방금 봉인한 편지) 저장소에서 다시 읽는다 (GH-61 R-5)
            let finishedWish = wishRepository.fetchWish(id: result.id).flatMap { $0.isSuccess ? $0 : nil } ?? result
            notificationManager.cancelNotifications(wish: finishedWish)
            // 지난 완료가 남긴 이룬 날 사진 파일 (GH-153). 저장소는 이름만 지운다
            if !staleFinishPhoto.isEmpty {
                photoStorage.deletePhoto(fileName: staleFinishPhoto)
            }
            return finishedWish
        }
    }

    func makeFinishNote(wish: Wish) -> FinishNoteViewModel {
        FinishNoteViewModel(
            config: .init(wish: wish),
            dependency: .init(
                wishRepository: wishRepository,
                photoStorage: photoStorage,
                logManager: logManager,
                now: now,
                calendar: calendar
            )
        )
    }

    /// 아직 축하하지 않은 배지가 있으면 축하함에 넣고 축하 시트를 만든다 (GH-35 R-6, R-7, R-9)
    func makeBadgeCelebration(badges: [Badge]) -> BadgeCelebrationViewModel? {
        let celebratedIds = preference.celebratedBadgeIds
        let newBadges = badges.filter { $0.isEarned && !celebratedIds.contains($0.type.rawValue) }
        guard let first = newBadges.first else { return nil }
        preference.celebratedBadgeIds.formUnion(newBadges.map(\.type.rawValue))
        return BadgeCelebrationViewModel(
            config: .init(badges: newBadges, finishedCount: first.finishedCount),
            dependency: .init(logManager: logManager)
        )
    }
}
