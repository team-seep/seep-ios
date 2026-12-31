import Foundation

// 상세 섹션 ViewModel 을 만들 때 넘길 Config·Dependency 를 고른다.
// 바뀐 값을 위시에 반영하는 콜백 연결은 WishDetailViewModel 이 맡는다 (R7 — 본문 400줄)
extension WishDetailViewModel.Dependency {
    func makeSteps(wish: Wish) -> DetailStepsViewModel {
        DetailStepsViewModel(
            config: .init(wish: wish),
            dependency: .init(wishRepository: wishRepository, logManager: logManager)
        )
    }

    func makeSavings(wish: Wish) -> WishSavingsViewModel {
        WishSavingsViewModel(
            config: .init(wish: wish),
            dependency: .init(
                wishRepository: wishRepository,
                notificationManager: notificationManager,
                logManager: logManager,
                now: now,
                calendar: calendar
            )
        )
    }

    func makeJournal(wish: Wish, isEditable: Bool) -> WishJournalViewModel {
        WishJournalViewModel(
            config: .init(wish: wish, isEditable: isEditable),
            dependency: .init(wishRepository: wishRepository, logManager: logManager, now: now)
        )
    }

    func makeCalendar(wish: Wish, isAddable: Bool) -> WishCalendarViewModel {
        WishCalendarViewModel(
            config: .init(wish: wish, isAddable: isAddable),
            dependency: .init(
                calendarManager: calendarManager,
                preference: preference,
                logManager: logManager
            )
        )
    }

    func makeLink(wish: Wish) -> DetailLinkViewModel {
        DetailLinkViewModel(
            config: .init(wish: wish),
            dependency: .init(
                linkMetadataProvider: linkMetadataProvider,
                linkPreviewCache: linkPreviewCache,
                logManager: logManager
            )
        )
    }

    func makePlace(wish: Wish, isNearbyAlertEditable: Bool) -> DetailPlaceViewModel {
        DetailPlaceViewModel(
            config: .init(wish: wish, isNearbyAlertEditable: isNearbyAlertEditable),
            dependency: .init(
                wishRepository: wishRepository,
                nearbyAlertScheduler: nearbyAlertScheduler,
                logManager: logManager
            )
        )
    }

    func makePhoto(wish: Wish, isEditable: Bool) -> WishPhotoViewModel {
        WishPhotoViewModel(
            config: .init(wish: wish, isEditable: isEditable),
            dependency: .init(
                wishRepository: wishRepository,
                photoStorage: photoStorage,
                logManager: logManager
            )
        )
    }

    func makeFinishPhoto(wish: Wish) -> WishFinishPhotoViewModel {
        WishFinishPhotoViewModel(
            config: .init(wish: wish),
            dependency: .init(
                wishRepository: wishRepository,
                photoStorage: photoStorage,
                logManager: logManager,
                calendar: calendar
            )
        )
    }

    func makeNearby(wish: Wish) -> DetailNearbyViewModel {
        DetailNearbyViewModel(
            config: .init(wish: wish),
            dependency: .init(
                wishRepository: wishRepository,
                photoStorage: photoStorage,
                logManager: logManager
            )
        )
    }

    func makeTogether(wish: Wish, isEditable: Bool) -> DetailTogetherViewModel {
        DetailTogetherViewModel(
            config: .init(wish: wish, isEditable: isEditable),
            dependency: .init(togetherManager: togetherManager, logManager: logManager)
        )
    }

    func makeCheer(wish: Wish) -> DetailCheerViewModel {
        DetailCheerViewModel(
            config: .init(wish: wish),
            dependency: .init(cheerManager: cheerManager, logManager: logManager, now: now)
        )
    }
}
