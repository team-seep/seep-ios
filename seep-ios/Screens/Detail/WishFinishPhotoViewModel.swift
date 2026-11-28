import Foundation
import Observation

extension WishFinishPhotoViewModel {
    enum Action: Equatable {
        /// "담을 때 → 이룬 날" 섹션이 보였다 (노출 로그)
        case onAppear
        /// 섹션 "바꾸기" (R-7)
        case tapChange
        /// "＋ 이룬 날 사진 남기기" (R-8)
        case tapAdd
        /// 바꾸기 선택지 "다른 사진 고르기"
        case selectPickAnother
        /// 바꾸기 선택지 "이룬 날 사진 지우기"
        case selectDelete
        /// 사진 칸을 눌렀다. 전체 화면으로 본다 (R-7)
        case tapPhoto(Side)
        /// 사진 고르기에서 고른 이미지 원본 데이터
        case pickPhoto(Data)
        case pickFailed
        /// 상세가 위시를 다시 읽었다
        case reload(Wish)
        case routeHandled
    }

    enum Side: Equatable {
        case before
        case after
    }

    enum Route: Equatable {
        case changeMenu
        case photoPicker
        case viewer(URL)
        case errorAlert(String)
    }

    struct Config {
        let wish: Wish
    }

    struct State: Equatable {
        /// 이룬 싶일 때만 바꾸기·남기기를 한다 (R-7, R-8)
        var isFinished = false
        /// 담을 때 붙인 사진. 없으면 왼쪽 칸에 이모지를 크게 보인다 (R-6)
        var wishPhotoURL: URL?
        /// 이룬 날 사진 파일. 이름은 있는데 아직 안 받았으면 nil — 칸은 자리만 보인다
        var finishPhotoURL: URL?
        var emoji = ""
        /// 담은 날 (`DisplayDate.yearMonthDay`)
        var createdDateText = ""
        /// 이룬 날. 완료일이 없으면 빈 값
        var finishedDateText = ""
        /// "담은 지 {기간} 만에 이뤘어요" 전체 문장과 강조할 기간
        var duration: FinishDuration?
    }

    struct Dependency {
        let wishRepository: WishRepository
        let photoStorage: WishPhotoStorage
        let logManager: LogManagerProtocol
        let calendar: Calendar

        init(
            wishRepository: WishRepository = WishRepositoryImpl(),
            photoStorage: WishPhotoStorage = WishPhotoStorageImpl.shared,
            logManager: LogManagerProtocol = LogManager.shared,
            calendar: Calendar = .current
        ) {
            self.wishRepository = wishRepository
            self.photoStorage = photoStorage
            self.logManager = logManager
            self.calendar = calendar
        }
    }
}

/// 이룬 싶 상세 "담을 때 → 이룬 날" 섹션과 "＋ 이룬 날 사진 남기기" (GH-153 R-6~R-8).
/// 위시 사진(`WishPhotoViewModel`)과 따로 이룬 날 사진 한 장을 붙이고 바꾸고 지운다. 위시 사진 파일은 건드리지 않는다 (R-2)
@Observable
final class WishFinishPhotoViewModel {
    let screenName: ScreenName = .wishDetail
    private(set) var state = State()
    private(set) var route: Route?
    /// 저장한 이룬 날 사진 파일 이름(빈 값 = 지움). 상세가 위시에 반영한다
    @ObservationIgnored var onUpdate: ((String) -> Void)?

    private let wishId: String
    private var fileName: String
    private let dependency: Dependency
    /// 노출 로그는 상세를 연 동안 한 번만 보낸다 (TC-15)
    private var hasSentImpression = false

    /// 이름으로 본다. 다른 기기에서 받은 이름만 있고 파일은 아직 안 받았어도 사진이 있는 것이다 —
    /// 빈 자리로 보여 새 사진을 붙이면 서버의 원래 사진이 지워진다 (R-10과 같은 이유)
    var hasFinishPhoto: Bool {
        !fileName.isEmpty
    }

    init(config: Config, dependency: Dependency = Dependency()) {
        self.wishId = config.wish.id
        self.fileName = config.wish.finishPhotoFileName
        self.dependency = dependency
        apply(wish: config.wish)
    }

    func send(_ action: Action) {
        switch action {
        case .onAppear:
            sendImpressionIfNeeded()
        case .tapChange:
            guard state.isFinished, hasFinishPhoto else { return }
            route = .changeMenu
        case .tapAdd, .selectPickAnother:
            guard state.isFinished else { return }
            route = .photoPicker
        case .selectDelete:
            guard state.isFinished else { return }
            deletePhoto()
        case .tapPhoto(let side):
            let url = side == .before ? state.wishPhotoURL : state.finishPhotoURL
            if let url { route = .viewer(url) }
        case .pickPhoto(let data):
            savePhoto(imageData: data)
        case .pickFailed:
            route = .errorAlert(WishPhotoStorageError.invalidImage.localizedDescription)
        case .reload(let wish):
            fileName = wish.finishPhotoFileName
            apply(wish: wish)
        case .routeHandled:
            route = nil
        }
    }

    private func sendImpressionIfNeeded() {
        guard hasFinishPhoto, !hasSentImpression else { return }
        hasSentImpression = true
        dependency.logManager.sendEvent(event: ImpressionEvent(
            screen: screenName,
            objectType: .card,
            objectId: .finishPhotoPair
        ))
    }

    private func savePhoto(imageData: Data) {
        let photoStorage = dependency.photoStorage
        photoStorage.savePhoto(imageData: imageData, wishId: wishId) { [weak self] result in
            // 저장이 끝나기 전에 상세를 떠났으면 붙일 곳이 없는 파일이라 지운다
            guard let self else {
                if case .success(let savedFileName) = result { photoStorage.deletePhoto(fileName: savedFileName) }
                return
            }
            switch result {
            case .success(let savedFileName):
                applySavedPhoto(fileName: savedFileName)
            case .failure(let error):
                route = .errorAlert(error.localizedDescription)
            }
        }
    }

    private func applySavedPhoto(fileName savedFileName: String) {
        // 저장하는 사이 완료를 취소했으면(다른 화면·위젯 포함) 붙이지 않는다
        guard dependency.wishRepository.fetchWish(id: wishId)?.isSuccess == true else {
            dependency.photoStorage.deletePhoto(fileName: savedFileName)
            return
        }
        switch dependency.wishRepository.updateFinishPhoto(wishId: wishId, fileName: savedFileName) {
        case .success(let wish):
            // 바꾸기: 예전 이룬 날 사진 파일만 지운다. 위시 사진은 그대로 (R-2, TC-5)
            let previousFileName = fileName
            if !previousFileName.isEmpty, previousFileName != savedFileName {
                dependency.photoStorage.deletePhoto(fileName: previousFileName)
            }
            fileName = savedFileName
            apply(wish: wish)
            onUpdate?(savedFileName)
        case .failure(let error):
            // 위시에 붙이지 못한 파일은 남기지 않는다 (GH-36 R-3)
            dependency.photoStorage.deletePhoto(fileName: savedFileName)
            route = .errorAlert(error.localizedDescription)
        }
    }

    private func deletePhoto() {
        let previousFileName = fileName
        guard !previousFileName.isEmpty else { return }
        switch dependency.wishRepository.updateFinishPhoto(wishId: wishId, fileName: "") {
        case .success(let wish):
            dependency.photoStorage.deletePhoto(fileName: previousFileName)
            fileName = ""
            apply(wish: wish)
            onUpdate?("")
        case .failure(let error):
            route = .errorAlert(error.localizedDescription)
        }
    }

    private func apply(wish: Wish) {
        var newState = State()
        newState.isFinished = wish.isSuccess
        newState.wishPhotoURL = dependency.photoStorage.photoURL(fileName: wish.photoFileName)
        newState.finishPhotoURL = dependency.photoStorage.photoURL(fileName: fileName)
        newState.emoji = wish.emoji
        newState.createdDateText = DisplayDate.yearMonthDay(wish.createdAt, calendar: dependency.calendar)
        if let finishDate = wish.finishDate {
            newState.finishedDateText = DisplayDate.yearMonthDay(finishDate, calendar: dependency.calendar)
            newState.duration = FinishDuration(from: wish.createdAt, to: finishDate, calendar: dependency.calendar)
        }
        if newState != state {
            state = newState
        }
    }
}

/// "담은 지 **1년 8개월** 만에 이뤘어요" (R-6). 1년 이상은 년·개월, 그 아래는 개월, 한 달이 안 되면 일로 센다 (TC-7)
struct FinishDuration: Equatable {
    /// 문장 전체 (`detail.finish_photo.duration_format`)
    let text: String
    /// 문장 안에서 굵게 강조할 기간. 같은 날 이뤘으면 nil
    let period: String?

    init(from createdAt: Date, to finishDate: Date, calendar: Calendar) {
        let period = Self.period(from: createdAt, to: finishDate, calendar: calendar)
        self.period = period
        self.text = period.map(Strings.Detail.FinishPhoto.durationFormat) ?? Strings.Detail.FinishPhoto.durationSameDay
    }

    /// 달력 날짜로 센 기간 문자열. 같은 날(또는 완료일이 더 이르면) nil
    static func period(from createdAt: Date, to finishDate: Date, calendar: Calendar) -> String? {
        let start = calendar.startOfDay(for: createdAt)
        let end = calendar.startOfDay(for: finishDate)
        guard end > start else { return nil }
        let components = calendar.dateComponents([.year, .month, .day], from: start, to: end)
        let years = components.year ?? 0
        let months = components.month ?? 0
        if years > 0 {
            let yearText = Strings.Detail.FinishPhoto.yearsFormat(years)
            guard months > 0 else { return yearText }
            return Strings.Detail.FinishPhoto.yearsMonthsFormat(yearText, Strings.Detail.FinishPhoto.monthsFormat(months))
        }
        if months > 0 {
            return Strings.Detail.FinishPhoto.monthsFormat(months)
        }
        let days = calendar.dateComponents([.day], from: start, to: end).day ?? 0
        return Strings.Detail.FinishPhoto.daysFormat(days)
    }
}
