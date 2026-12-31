import AppIntents

/// 사진 위젯 설정: 어느 싶을 띄울지 (GH-216 R-7). 앱도 둔 위젯에서 고른 싶을 읽어야 해서 앱·위젯 두 타깃에 들어간다 (R-12)
struct PhotoWidgetIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "사진 위젯"
    static let description = IntentDescription("싶 하나를 골라 사진과 D-day로 크게 띄워요")

    @Parameter(title: "싶")
    var wish: PhotoWishEntity?

    init() {}

    init(wish: PhotoWishEntity?) {
        self.wish = wish
    }

    var choice: PhotoWidgetChoice {
        guard let wish, wish.id != PhotoWishEntity.automaticId else { return .automatic }
        return .wish(id: wish.id)
    }
}

/// 위젯 편집 목록의 한 줄: 싶 하나 또는 "자동"
struct PhotoWishEntity: AppEntity {
    static let automaticId = "automatic"
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "싶"
    static let defaultQuery = PhotoWishQuery()

    let id: String
    let title: String
    var subtitle: String?
    var imageData: Data?

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(title)",
            subtitle: subtitle.map { "\($0)" },
            image: imageData.map { DisplayRepresentation.Image(data: $0) }
        )
    }

    /// 한 번 고른 뒤에도 자동으로 돌아갈 수 있게 목록 맨 위에 둔다 (R-8)
    static var automatic: PhotoWishEntity {
        PhotoWishEntity(id: automaticId, title: "🪄 \(Strings.Widget.Photo.auto)", subtitle: Strings.Widget.Photo.autoDescription)
    }
}

struct PhotoWishQuery: EntityStringQuery {
    func entities(for identifiers: [PhotoWishEntity.ID]) async throws -> [PhotoWishEntity] {
        let catalog = PhotoWishCatalog()
        return identifiers.map(catalog.entity(id:))
    }

    func entities(matching string: String) async throws -> [PhotoWishEntity] {
        PhotoWishCatalog().search(string)
    }

    func suggestedEntities() async throws -> [PhotoWishEntity] {
        [.automatic] + PhotoWishCatalog().options()
    }

    func defaultResult() async -> PhotoWishEntity? {
        .automatic
    }
}

/// 위젯 편집에서 고를 수 있는 싶 (R-7)
struct PhotoWishCatalog {
    private static let thumbnailPixelSize = 120

    var repository: WidgetWishRepository = WidgetWishRepositoryImpl()
    var store: WidgetPhotoStore = .shared
    /// 앱 잠금을 켰으면 목록에 사진을 그리지 않는다. 고르지 않은 사진이 잠근 앱 밖에 나오지 않게 (R-10과 같은 이유)
    var isLocked: Bool = SharedAppLock.shared.isEnabled
    var now = Date()
    var calendar: Calendar = .current

    /// 이루지 않은 싶 모두, 사진 있는 싶 먼저
    func options() -> [PhotoWishEntity] {
        makeOptions(repository.fetchUnfinishedWishes())
    }

    /// 썸네일은 찾은 싶에만 만든다. 위젯 확장은 쓸 수 있는 메모리가 작다
    func search(_ text: String) -> [PhotoWishEntity] {
        let keyword = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return options() }
        return makeOptions(repository.fetchUnfinishedWishes().filter { $0.title.localizedStandardContains(keyword) })
    }

    private func makeOptions(_ wishes: [Wish]) -> [PhotoWishEntity] {
        PhotoWidgetOrder.sorted(
            wishes,
            hasPhoto: { store.contains($0.photoFileName) },
            now: now,
            calendar: calendar
        ).map(makeEntity)
    }

    /// 고른 싶을 이뤘거나 지웠어도 반드시 돌려준다. 못 찾았다고 빼면 iOS 가 고른 값을 지워 위젯이 자동으로 바뀐다 (R-9)
    func entity(id: String) -> PhotoWishEntity {
        guard id != PhotoWishEntity.automaticId else { return .automatic }
        guard let wish = repository.fetchWish(id: id), !wish.isLetGo else {
            return PhotoWishEntity(id: id, title: Strings.Widget.Photo.pickAnother)
        }
        return makeEntity(wish)
    }

    private func makeEntity(_ wish: Wish) -> PhotoWishEntity {
        let status = wish.isSuccess
            ? Strings.Widget.Photo.finished
            : DdayBadgeStyle(photoWidgetWish: wish, now: now, calendar: calendar).badgeText
        return PhotoWishEntity(
            id: wish.id,
            title: "\(wish.emoji) \(wish.title)",
            subtitle: [WriteCategoryAppEnum(category: wish.category).title, status].joined(separator: " · "),
            imageData: isLocked ? nil : store.thumbnailData(wish.photoFileName, maxPixelSize: Self.thumbnailPixelSize)
        )
    }
}
