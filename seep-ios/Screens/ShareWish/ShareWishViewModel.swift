import Foundation
import Observation

/// 공유 시트 "싶에 담기" (GH-130). 다른 앱에서 공유한 링크·지도·글자를 제목·링크·장소가 채워진 위시로 바로 담는다.
/// 공유 확장 타깃에서 돌지만, 테스트가 앱 모듈에서 돌도록 앱 타깃에도 들어간다
@Observable
final class ShareWishViewModel {
    /// 작성 문서와 같은 제목·메모 길이 (`WishFormViewModel.titleMaxLength`·`memoMaxLength`)
    static let titleMaxLength = 18
    static let memoMaxLength = 300
    /// 링크 메타데이터를 기다리는 최대 시간 (R-4)
    static let metadataTimeout: TimeInterval = 3

    let screenName: ScreenName = .shareExtension
    private(set) var state: State
    private(set) var route: Route?
    private let config: Config
    private let dependency: Dependency

    private var hasStarted = false
    private var isTitleEdited = false
    private var isMetadataSettled = false
    private var hasSaved = false

    init(config: Config, dependency: Dependency = Dependency()) {
        self.config = config
        self.dependency = dependency
        self.state = State(category: config.content.defaultCategory, emoji: dependency.randomEmoji())
    }

    func send(_ action: Action) {
        switch action {
        case .onAppear:
            appear()
        case .selectCategory(let category):
            state.category = category
        case .inputTitle(let title):
            isTitleEdited = true
            state.title = String(title.prefix(Self.titleMaxLength))
        case .inputMemo(let memo):
            state.memo = String(memo.prefix(Self.memoMaxLength))
        case .tapEmoji:
            state.emoji = dependency.randomEmoji()
        case .tapSave:
            save()
        case .tapCancel:
            // 담은 뒤 토스트가 떠 있는 동안에는 취소를 받지 않는다(이미 저장됨)
            guard !hasSaved else { return }
            sendClickLog(objectId: .shareCancel)
            route = .close
        case .routeHandled:
            route = nil
        }
    }

    // MARK: - 시작

    private func appear() {
        guard !hasStarted else { return }
        hasStarted = true

        // 싶 데이터에 쓰는 동작이라 앱과 같은 잠금 정책을 따른다. 실패·취소면 담지 않고 닫는다 (R-8)
        // 잠금을 켠 뒤 기기 암호를 지웠으면 앱처럼 잠그지 않는다 (GH-46 R-11, AppLockOverlayViewModel.isLockAvailable)
        guard dependency.isAppLockEnabled(), dependency.authenticationManager.canAuthenticate() else {
            start()
            return
        }
        state.isLocked = true
        dependency.authenticationManager.authenticate(reason: Strings.ShareExtension.lockReason) { [weak self] isSuccess in
            guard let self else { return }
            guard isSuccess else {
                route = .close
                return
            }
            state.isLocked = false
            start()
        }
    }

    private func start() {
        let content = config.content
        dependency.logManager.sendEvent(event: ImpressionEvent(
            screen: screenName,
            objectType: .card,
            objectId: .shareSheet,
            extraParameters: [.contentType: content.kind.rawValue]
        ))

        switch content.kind {
        case .text:
            prefillTitle(content.textTitle)
        case .map:
            // 찾을 말이 없으면(짧은 링크·떨군 핀) 메타데이터 제목이 온 뒤 찾는다
            if let query = content.placeQuery, query.hasSearchTerm {
                prefillTitle(query.name)
                resolvePlace(query)
            }
        case .link:
            break
        }

        if let link = content.link {
            fetchMetadata(link: link)
        }
    }

    // MARK: - 링크 메타데이터 (R-4)

    private func fetchMetadata(link: String) {
        state.linkPreview = .loading(domain: WishLinkInput.domain(of: link))
        dependency.linkMetadataProvider.fetchPreview(link: link) { [weak self] preview in
            self?.applyMetadata(preview, link: link)
        }
        // 늦으면 빈 제목(글자가 있으면 그 첫 줄)으로 시작한다. 카드는 응답이 오면 그때 채운다
        dependency.schedule(Self.metadataTimeout) { [weak self] in
            self?.settleMetadata(title: nil)
        }
    }

    private func applyMetadata(_ preview: LinkPreview?, link: String) {
        state.linkPreview = preview.map { .loaded($0) } ?? .failed(domain: WishLinkInput.domain(of: link))
        let title = preview?.title.map(Self.cleanedTitle).flatMap { $0.isEmpty ? nil : $0 }
        settleMetadata(title: title)
        // 지도 링크에 찾을 말이 없으면(naver.me 같은 짧은 주소, 좌표만 있는 핀) 페이지 제목으로 장소를 찾는다.
        // 좌표가 있으면 그대로 둬서 그 자리를 쓴다
        if config.content.kind == .map, config.content.placeQuery?.hasSearchTerm != true {
            if let title {
                var query = config.content.placeQuery ?? MapPlaceQuery()
                query.name = title
                resolvePlace(query)
            } else {
                keepLinkInMemo()
            }
        }
    }

    /// 메타데이터를 기다리는 것을 끝낸다. 처음 한 번만 제목을 채운다 (응답 또는 3초 중 먼저 온 것)
    private func settleMetadata(title: String?) {
        guard !isMetadataSettled else { return }
        isMetadataSettled = true
        prefillTitle(title ?? config.content.textTitle)
    }

    /// 사용자가 아직 손대지 않은 빈 제목만 채운다
    private func prefillTitle(_ title: String) {
        guard !isTitleEdited, state.title.isEmpty else { return }
        state.title = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.titleMaxLength))
    }

    /// "상품 이름 | 쇼핑몰", "장소 : 네이버 지도"처럼 사이트 이름이 붙은 페이지 제목에서 앞부분만 남긴다
    static func cleanedTitle(_ title: String) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        for separator in [" | ", " : ", " - ", " — ", " – "] {
            if let range = trimmed.range(of: separator) {
                let head = trimmed[..<range.lowerBound].trimmingCharacters(in: .whitespaces)
                if !head.isEmpty { return head }
            }
        }
        return trimmed
    }

    // MARK: - 장소 (R-5)

    private func resolvePlace(_ query: MapPlaceQuery) {
        state.isResolvingPlace = true
        dependency.placeResolver.resolve(query) { [weak self] place in
            guard let self else { return }
            state.isResolvingPlace = false
            guard let place else {
                keepLinkInMemo()
                return
            }
            state.place = place
            prefillTitle(place.name)
        }
    }

    /// 장소를 풀지 못하면 장소 없이 링크만 메모에 남긴다 (R-5)
    private func keepLinkInMemo() {
        guard state.memo.isEmpty, let memo = linkMemo else { return }
        state.memo = memo
    }

    /// 메모에 남길 공유 링크 (메모 길이 제한 안에서)
    private var linkMemo: String? {
        config.content.link.map { String($0.prefix(Self.memoMaxLength)) }
    }

    // MARK: - 저장

    private func save() {
        guard state.canSave else { return }
        state.isSaving = true
        state.errorMessage = nil
        let category = state.category
        // 갖고 싶어요가 아니면 링크를 저장하지 않는다 (R-5, GH-29 R-1)
        let link = WishLinkInput(text: config.content.link ?? "").storedLink(category: category)
        // 장소는 가고 싶어요에서만 (GH-31 R-1)
        let place = category == .wantToGo ? state.place : nil
        var memo = state.memo.trimmingCharacters(in: .whitespacesAndNewlines)
        // 장소를 찾는 중에 담았거나 장소 없이 담으면, 지도 링크가 사라지지 않게 메모에 남긴다 (R-5)
        if config.content.kind == .map, place == nil, link.isEmpty, memo.isEmpty, let linkMemo {
            memo = linkMemo
        }
        let wish = Wish(
            emoji: state.emoji,
            category: category,
            title: state.title.trimmingCharacters(in: .whitespacesAndNewlines),
            currency: dependency.defaultCurrency(),
            memo: memo,
            link: link,
            place: place,
            createdAt: dependency.now()
        )

        // 날짜 없는 위시라 알림을 예약하지 않는다 (R-6)
        switch dependency.repository.addWish(wish) {
        case .success(let saved):
            hasSaved = true
            sendClickLog(objectId: .shareSave, extraParameters: [.category: saved.category.rawValue])
            route = .complete(toast: Self.savedToast(category: saved.category))
        case .failure:
            state.isSaving = false
            state.errorMessage = Strings.ShareExtension.saveFailed
        }
    }

    private static func savedToast(category: Category) -> String {
        switch category {
        case .wantToDo: return Strings.ShareExtension.Toast.wantToDo
        case .wantToGet: return Strings.ShareExtension.Toast.wantToGet
        case .wantToGo: return Strings.ShareExtension.Toast.wantToGo
        }
    }

    private func sendClickLog(objectId: LogObjectId, extraParameters: [ParameterName: Any]? = nil) {
        dependency.logManager.sendEvent(event: ClickEvent(
            screen: screenName,
            objectType: .button,
            objectId: objectId,
            extraParameters: extraParameters
        ))
    }
}
