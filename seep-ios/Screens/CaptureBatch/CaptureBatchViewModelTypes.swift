import Foundation

/// 캡처 확인 시트의 한 줄 = 고른 사진 한 장 = 만들 싶 하나 (GH-183 R-4)
struct CaptureBatchRow: Identifiable, Equatable {
    /// 고른 순서(0부터)
    let id: Int
    let imageData: Data
    var title = ""
    /// 사진 속 글자를 읽는 중(AI 모드면 알아보는 중이거나 차례를 기다리는 중). 끝나면 제목·금액을 채운다 (R-3, GH-197 R-6)
    var isRecognizing = true
    /// 글자(AI 모드면 모델)로 제목 후보를 찾았다. 저장 로그 `title_count`로 센다
    var hasRecognizedTitle = false
    /// 사용자가 이 줄 제목을 고쳤다. 늦게 온 인식 결과가 덮지 않는다
    var isTitleEdited = false
    /// 사용자가 카테고리·금액 칩·체크를 바꿨다. 닫을 때 버릴지 묻는다 (R-6)
    var isChanged = false
    var category: Category
    /// 모델이 고른 카테고리 (GH-197 R-8). 저장 로그 `ai_category_changed_count`로 센다
    var aiCategory: Category?
    /// 사용자가 카테고리를 직접 골랐다. 늦게 온 결과가 덮지 않는다
    var isCategoryEdited = false
    /// 사진에서 찾은 금액. 사용자가 칩을 누르면 nil (R-4)
    var amount: PhotoTextAmount?
    var isChecked = false

    /// 금액 칩은 갖고 싶어요일 때만 보이고 저장된다 (R-4, TC-3)
    var amountChip: PhotoTextAmount? { category == .wantToGet ? amount : nil }
    /// "사진에서 글자를 못 찾았어요" (R-4)
    var isNoTextVisible: Bool { !isRecognizing && !hasRecognizedTitle }
    /// 모델이 적기 화면 카테고리와 다른 카테고리를 골랐다 — "자동으로 바뀜" 표시 (GH-197 R-8)
    func isCategoryAutoChanged(writeCategory: Category) -> Bool {
        !isCategoryEdited && aiCategory != nil && category == aiCategory && category != writeCategory
    }
    var hasTitle: Bool { !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// 사진은 줄(id)마다 바뀌지 않는다. 글자 하나 칠 때마다 원본 바이트까지 비교하지 않게 뺀다
    static func == (lhs: CaptureBatchRow, rhs: CaptureBatchRow) -> Bool {
        lhs.id == rhs.id
            && lhs.title == rhs.title
            && lhs.isRecognizing == rhs.isRecognizing
            && lhs.hasRecognizedTitle == rhs.hasRecognizedTitle
            && lhs.isTitleEdited == rhs.isTitleEdited
            && lhs.isChanged == rhs.isChanged
            && lhs.category == rhs.category
            && lhs.aiCategory == rhs.aiCategory
            && lhs.isCategoryEdited == rhs.isCategoryEdited
            && lhs.amount == rhs.amount
            && lhs.isChecked == rhs.isChecked
    }
}

extension CaptureBatchViewModel.Action {
    var isRowEdit: Bool {
        switch self {
        case .inputTitle, .selectCategory, .removeAmount, .toggleCheck: return true
        default: return false
        }
    }
}

extension CaptureBatchViewModel {
    enum Action: Equatable {
        /// 시트가 떴다 — 장마다 글자 읽기를 시작한다 (R-3)
        case onAppear
        /// 시트가 내려갔다 — 진행 중인 AI 분석을 멈춘다 (GH-197 R-7)
        case onDisappear
        case inputTitle(rowId: Int, String)
        case selectCategory(rowId: Int, Category)
        /// 금액 칩을 눌러 뺀다 (R-4)
        case removeAmount(rowId: Int)
        case toggleCheck(rowId: Int)
        /// "기다리지 않고 직접 적기" — 남은 분석을 멈추고 남은 줄을 빈 제목 줄로 (GH-197 R-7)
        case tapSkipWaiting
        case tapSave
        /// "다음에 할게요" (R-6)
        case tapLater
        /// 버리기 확인에서 "버리기" (R-6)
        case confirmDiscard
        case routeHandled
    }

    struct State: Equatable {
        var rows: [CaptureBatchRow]
        /// 사진 파일·위시를 쓰는 중. 두 번 눌러도 한 번만 저장한다
        var isSaving = false
        /// 기기 안 AI 가 사진을 직접 본다 (GH-197 R-1). 시트를 열 때 정한다. false 면 글자 읽기(GH-183) 그대로
        var isAIMode = false
        /// 지금 알아보는 줄. 나머지 끝나지 않은 줄은 차례를 기다린다 (GH-197 R-6)
        var analyzingRowId: Int?

        var photoCount: Int { rows.count }
        var checkedCount: Int { rows.filter(\.isChecked).count }
        /// 다 알아본 장 수 (GH-197 R-6 "k장을 알아봤어요")
        var recognizedCount: Int { rows.filter { !$0.isRecognizing }.count }
        /// AI 가 아직 알아보는 중. 다 끝날 때까지 담지 못한다 (GH-197 R-7)
        var isAnalyzing: Bool { isAIMode && rows.contains(where: \.isRecognizing) }
        var isSaveEnabled: Bool { checkedCount > 0 && !isSaving && !isAnalyzing }
        /// 손댄 줄(제목·카테고리·금액·체크)이 있으면 끌어내려 닫지 못하게 하고 "다음에 할게요"에서 버릴지 묻는다 (R-6)
        var hasEdits: Bool { rows.contains { $0.isTitleEdited || $0.isChanged } }
    }

    enum Route: Equatable {
        /// 저장 실패 안내 (R-5)
        case toast(String)
        /// "적던 내용을 버릴까요?" (R-6)
        case confirmDiscard
        /// 아무것도 저장하지 않고 닫는다 (R-6)
        case close
        /// 저장한 위시, 고른 순서대로 (R-5, R-7)
        case saved([Wish])
    }

    struct Config {
        /// 고른 사진 원본, 고른 순서대로 (R-2)
        let images: [Data]
        /// 줄의 기본 카테고리 = 적기 화면에서 고른 카테고리 (R-4)
        let category: Category
        /// 금액 후보를 읽을 기본 통화이자 금액 없는 위시의 통화 (기기 지역 통화)
        let currency: String
    }

    struct Dependency {
        let wishRepository: WishRepository
        let photoStorage: WishPhotoStorage
        let photoTextRecognizer: PhotoTextRecognizing
        /// 기기 안 AI (GH-197). 지원 안 되면 `isAvailable == false`
        let photoWishRecognizer: PhotoWishRecognizing
        /// 사진 한 장을 기다리는 최대 시간 (GH-197 R-5)
        let photoAITimeout: Duration
        let logManager: LogManagerProtocol
        let randomEmoji: () -> String
        let now: () -> Date

        init(
            wishRepository: WishRepository = WishRepositoryImpl(),
            photoStorage: WishPhotoStorage = WishPhotoStorageImpl.shared,
            photoTextRecognizer: PhotoTextRecognizing = PhotoTextRecognizer(),
            photoWishRecognizer: PhotoWishRecognizing = PhotoWishRecognizerFactory.make(),
            photoAITimeout: Duration = PhotoWishAnalysis.defaultTimeout,
            logManager: LogManagerProtocol = LogManager.shared,
            randomEmoji: @escaping () -> String = EmojiCatalog.randomEmoji,
            now: @escaping () -> Date = Date.init
        ) {
            self.wishRepository = wishRepository
            self.photoStorage = photoStorage
            self.photoTextRecognizer = photoTextRecognizer
            self.photoWishRecognizer = photoWishRecognizer
            self.photoAITimeout = photoAITimeout
            self.logManager = logManager
            self.randomEmoji = randomEmoji
            self.now = now
        }
    }
}

/// 한 번에 담은 뒤 적기 화면을 닫으며 보일 것 (R-7)
struct CaptureBatchSummary: Equatable {
    /// 닫은 뒤 보여 줄 홈 카테고리를 정하는 위시. 적기 화면 카테고리에 들어간 것이 있으면 그중 첫 위시, 없으면 첫 위시
    let representative: Wish
    /// "👏 싶 m개를 담았어요"
    let message: String
    /// 토스트 오른쪽 "k개는 {카테고리}에" / "k개는 다른 카테고리에". 모두 같은 카테고리면 nil
    let otherCategoryText: String?
    /// 토스트 오른쪽을 누르면 갈 카테고리(여럿이면 고른 순서상 첫 번째)
    let otherCategory: Category?

    /// 저장한 위시가 없으면 nil
    init?(saved: [Wish], writeCategory: Category) {
        guard let first = saved.first else { return nil }
        let representative = saved.first { $0.category == writeCategory } ?? first
        let others = saved.filter { $0.category != representative.category }
        self.representative = representative
        message = Strings.CaptureBatch.Toast.savedFormat(saved.count)
        let otherCategories = others.reduce(into: [Category]()) { result, wish in
            if !result.contains(wish.category) { result.append(wish.category) }
        }
        otherCategory = otherCategories.first
        switch otherCategories.count {
        case 0:
            otherCategoryText = nil
        case 1:
            otherCategoryText = Strings.CaptureBatch.Toast.otherCategoryFormat(others.count, otherCategories[0].title)
        default:
            otherCategoryText = Strings.CaptureBatch.Toast.otherCategoriesFormat(others.count)
        }
    }
}
