import Foundation

extension ShareWishViewModel {
    enum Action: Equatable {
        /// 시트가 떴다. 앱 잠금이 켜져 있으면 먼저 인증한다 (R-8)
        case onAppear
        case selectCategory(Category)
        case inputTitle(String)
        case inputMemo(String)
        /// 이모지를 누르면 무작위로 다시 고른다. 확장은 빠르게 담는 것이 목적이라 고르기 시트는 없다 (R-6)
        case tapEmoji
        case tapSave
        case tapCancel
        case routeHandled
    }

    struct State: Equatable {
        /// 앱 잠금 인증을 기다리는 중. 그동안 내용을 보여 주지 않는다 (R-8)
        var isLocked = false
        var category: Category
        var emoji: String
        var title = ""
        var memo = ""
        var linkPreview: WishFormLinkPreview = .hidden
        var place: WishPlace?
        var isResolvingPlace = false
        var isSaving = false
        var errorMessage: String?

        /// 링크 카드는 갖고 싶어요에서만 (R-5, GH-29 R-1)
        var showsLinkCard: Bool {
            category == .wantToGet && linkPreview != .hidden
        }

        /// 장소 카드는 가고 싶어요에서만 (R-5, GH-31 R-1)
        var showsPlaceCard: Bool {
            category == .wantToGo && (place != nil || isResolvingPlace)
        }

        /// 제목이 비면 담기 버튼이 꺼진다 (R-4)
        var canSave: Bool {
            !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSaving && !isLocked
        }

        var saveTitle: String {
            switch category {
            case .wantToDo: return Strings.ShareExtension.Save.wantToDo
            case .wantToGet: return Strings.ShareExtension.Save.wantToGet
            case .wantToGo: return Strings.ShareExtension.Save.wantToGo
            }
        }

        var titlePlaceholder: String {
            switch category {
            case .wantToDo: return Strings.writePlaceholderTitleCategoryWantToDo
            case .wantToGet: return Strings.writePlaceholderTitleCategoryWantToGet
            case .wantToGo: return Strings.writePlaceholderTitleCategoryWantToGo
            }
        }
    }

    enum Route: Equatable {
        /// 담지 않고 닫는다(취소·인증 실패)
        case close
        /// 담았다. 토스트를 0.8초 보여 준 뒤 닫는다 (R-7)
        case complete(toast: String)
    }

    struct Config {
        let content: SharedContent
    }

    struct Dependency {
        let repository: ShareWishRepository
        let linkMetadataProvider: LinkMetadataProviding
        let placeResolver: MapPlaceResolving
        let authenticationManager: AuthenticationManagerProtocol
        let isAppLockEnabled: () -> Bool
        let logManager: LogManagerProtocol
        /// 메타데이터를 기다리는 시간이 지나면 부른다. 테스트는 바로 부르거나 붙잡아 둔다 (R-4)
        let schedule: (TimeInterval, @escaping () -> Void) -> Void
        let randomEmoji: () -> String
        let defaultCurrency: () -> String
        let now: () -> Date

        init(
            repository: ShareWishRepository = ShareWishRepositoryImpl(),
            linkMetadataProvider: LinkMetadataProviding = LinkMetadataProvider(),
            placeResolver: MapPlaceResolving = MapPlaceResolver(),
            authenticationManager: AuthenticationManagerProtocol = AuthenticationManager.shared,
            isAppLockEnabled: @escaping () -> Bool = { SharedAppLock.shared.isEnabled },
            logManager: LogManagerProtocol = PendingLogManager(),
            schedule: @escaping (TimeInterval, @escaping () -> Void) -> Void = { delay, work in
                DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
            },
            randomEmoji: @escaping () -> String = EmojiCatalog.randomEmoji,
            defaultCurrency: @escaping () -> String = { AmountFormatter.defaultCurrency() },
            now: @escaping () -> Date = Date.init
        ) {
            self.repository = repository
            self.linkMetadataProvider = linkMetadataProvider
            self.placeResolver = placeResolver
            self.authenticationManager = authenticationManager
            self.isAppLockEnabled = isAppLockEnabled
            self.logManager = logManager
            self.schedule = schedule
            self.randomEmoji = randomEmoji
            self.defaultCurrency = defaultCurrency
            self.now = now
        }
    }
}
