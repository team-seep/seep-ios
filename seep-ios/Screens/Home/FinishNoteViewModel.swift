import Foundation
import Observation

extension FinishNoteViewModel {
    enum Action: Equatable {
        case onAppear
        case inputNote(String)
        /// 기대 비교 세 칸. 고른 칸을 다시 누르면 선택을 푼다 (GH-139 R-2)
        case selectFeeling(FinishFeeling)
        case tapSave
        /// 입력 칸의 Return. 소감을 쓴 경우에만 저장한다 — 칸만 고르고 소감을 쓰려다 Return 을 눌러 닫히지 않게 (GH-139)
        case submitNote
        case tapSkip
        /// "＋ 이어서 적기" — 입력한 소감은 저장하고 닫은 뒤 작성 화면을 연다 (GH-84 R-1)
        case tapChainNext
        /// 이룬 날 사진 칸 "＋ 앨범에서 고르기" (GH-153 R-3)
        case tapAddPhoto
        /// 고른 사진 "바꾸기"
        case tapChangePhoto
        /// 고른 사진 "지우기"
        case tapDeletePhoto
        /// 사진 고르기에서 고른 이미지 원본 데이터
        case pickPhoto(Data)
        /// 고른 사진을 읽지 못했다
        case pickFailed
        /// 시트가 닫혔다(버튼·끌어내림 모두). 저장하지 않은 사진 파일을 지운다 (GH-153 R-4)
        case onDisappear
        /// "민준님과 바꿔 보기" 스위치 (GH-223 R-1)
        case toggleExchange(Bool)
        case routeHandled
    }

    /// 완료 순간 열리는 "미래의 나에게" 편지 (GH-61 R-5)
    struct OpenedLetter: Equatable {
        /// "{n}일 전의 내가\n편지를 보냈어요" (n = 완료일 - 봉인일, 0이면 "오늘의 내가")
        let headline: String
        /// "{이모지} {제목} · {M월 d일}에 씀"
        let caption: String
        let body: String
    }

    /// 소감을 같이 이룬 상대와 바꿔 보는 스위치 (GH-223 R-1~R-4)
    struct Exchange: Equatable {
        let partnerName: String
        /// 상대가 이미 남겼다. 내가 남기면 바로 열린다
        let hasPartnerLeft: Bool
        var isOn = false
        /// 소감이 비어 있으면 켤 수 없다
        var canTurnOn = false
        /// 켠 채 저장하려는데 금칙어가 있다
        var hasForbiddenWord = false
    }

    struct State: Equatable {
        /// nil 이면 스위치를 그리지 않는다(혼자 싶·초대 중·상대가 나간 싶·비회원)
        var exchange: Exchange?
        /// 편지가 있으면 시트 위쪽에 연다. 없으면 지금 소감 시트 그대로 (R-5, TC-8)
        var openedLetter: OpenedLetter?
        /// 입력 칸에 보일 문자열 (최대 길이로 자른 값)
        var noteText = ""
        var countText = Strings.Home.FinishNote.countFormat(0, FinishNoteViewModel.maxLength)
        /// 고른 기대 비교. nil 이면 고르지 않음 (GH-139 R-2)
        var selectedFeeling: FinishFeeling?
        /// 소감이나 기대 비교 중 하나라도 있으면 켠다 (GH-139 R-3)
        var isSaveEnabled = false
        /// 고른 이룬 날 사진. nil 이면 빈 칸 (GH-153 R-3)
        var photoURL: URL?
        /// 고른 사진을 줄여 저장하는 중. 끝나기 전에 저장하면 사진이 빠지므로 저장·이어서 적기를 막는다
        var isPhotoSaving = false
    }

    enum Route: Equatable {
        case dismiss
        case errorAlert(message: String)
        case photoPicker
    }

    struct Config {
        let wish: Wish
    }

    struct Dependency {
        let wishRepository: WishRepository
        let photoStorage: WishPhotoStorage
        let logManager: LogManagerProtocol
        let noteRepository: TogetherNoteRepository
        let now: () -> Date
        let calendar: Calendar

        init(
            wishRepository: WishRepository = WishRepositoryImpl(),
            photoStorage: WishPhotoStorage = WishPhotoStorageImpl.shared,
            logManager: LogManagerProtocol = LogManager.shared,
            noteRepository: TogetherNoteRepository = TogetherNoteRepositoryImpl(),
            now: @escaping () -> Date = Date.init,
            calendar: Calendar = .current
        ) {
            self.wishRepository = wishRepository
            self.photoStorage = photoStorage
            self.logManager = logManager
            self.noteRepository = noteRepository
            self.now = now
            self.calendar = calendar
        }
    }
}

/// 완료 직후 "기대했던 것과 비교하면 어땠어요?" 세 칸 + 한 줄 소감 + 이룬 날 사진 시트 (GH-25 R-1~R-3, GH-139 R-2~R-4, GH-153 R-3~R-4)
@Observable
final class FinishNoteViewModel {
    /// 소감 최대 글자 수. 이모지 하나를 한 글자로 센다 (R-2)
    static let maxLength = 40

    let screenName: ScreenName = .finishNoteBottomSheet
    let wish: Wish
    private(set) var state = State()
    private(set) var route: Route?
    /// 저장에 성공한 위시. 홈 목록이 받아서 셀을 갱신한다
    @ObservationIgnored var onSave: ((Wish) -> Void)?
    /// 이어서 적을 앞 위시. 시트가 닫힌 뒤 홈이 작성 화면을 연다 (GH-84 R-1)
    @ObservationIgnored var onChainNext: ((Wish) -> Void)?

    private let dependency: Dependency
    /// 칸에 보이는 이룬 날 사진 파일. 고르면 바로 파일로 저장하고, 위시에는 "저장할게요"·"이어서 적기" 때 붙인다 (GH-153 R-4)
    private var pickedPhotoFileName: String?
    /// 이 시트가 위시에 붙인 사진 파일. 소감 저장만 실패해 시트가 열려 있을 때 다시 붙이거나 지우지 않으려고 기억한다
    private var attachedPhotoFileName: String?
    /// 시트가 닫혔는지. 닫힌 뒤 끝난 사진 저장은 붙일 곳이 없어 파일을 지운다
    private var isDismissed = false

    init(config: Config, dependency: Dependency = Dependency()) {
        self.wish = config.wish
        self.dependency = dependency
        if let together = config.wish.together, let partnerName = together.partnerName, together.notes.mine == nil {
            state.exchange = Exchange(partnerName: partnerName, hasPartnerLeft: together.notes.partner != .none)
        }
        state.openedLetter = Self.openedLetter(wish: config.wish, now: dependency.now(), calendar: dependency.calendar)
    }

    func send(_ action: Action) {
        switch action {
        case .onAppear:
            dependency.logManager.sendEvent(event: ImpressionEvent(
                screen: screenName,
                objectType: .card,
                objectId: .finishNoteSheet
            ))
            if state.openedLetter != nil {
                dependency.logManager.sendEvent(event: ImpressionEvent(
                    screen: screenName,
                    objectType: .card,
                    objectId: .futureLetter
                ))
            }
        case .inputNote(let text):
            apply(note: text)
        case .selectFeeling(let feeling):
            select(feeling: feeling)
        case .tapSave:
            save()
        case .submitNote:
            // 스위치가 있으면 소감을 다 쓰고 나서 켤 수 있게 키보드만 내린다 (GH-223)
            if state.exchange == nil, !Self.trimmed(state.noteText).isEmpty { save() }
        case .tapSkip:
            sendClickLog(objectId: .skipFinishNote)
            // 사진도 소감도 남기지 않는다. 고른 파일은 지우고, 앞선 저장에서 이미 붙인 사진도 뗀다 (GH-153 R-4)
            discardUnattachedPhoto()
            pickedPhotoFileName = nil
            detachAttachedPhoto()
            route = .dismiss
        case .tapChainNext:
            chainNext()
        case .tapAddPhoto:
            sendClickLog(objectId: .addFinishPhoto)
            route = .photoPicker
        case .tapChangePhoto:
            route = .photoPicker
        case .tapDeletePhoto:
            discardUnattachedPhoto()
            pickedPhotoFileName = nil
            state.photoURL = nil
            updateSaveEnabled()
        case .pickPhoto(let data):
            savePickedPhoto(imageData: data)
        case .pickFailed:
            route = .errorAlert(message: WishPhotoStorageError.invalidImage.localizedDescription)
        case .onDisappear:
            isDismissed = true
            discardUnattachedPhoto()
            pickedPhotoFileName = attachedPhotoFileName
        case .toggleExchange(let isOn):
            guard state.exchange?.canTurnOn == true else { return }
            state.exchange?.isOn = isOn
            state.exchange?.hasForbiddenWord = false
        case .routeHandled:
            route = nil
        }
    }

    private func apply(note: String) {
        let limited = String(note.prefix(Self.maxLength))
        state.noteText = limited
        state.countText = Strings.Home.FinishNote.countFormat(limited.count, Self.maxLength)
        let hasNote = !Self.trimmed(limited).isEmpty
        state.exchange?.canTurnOn = hasNote
        state.exchange?.hasForbiddenWord = false
        // 소감을 지우면 꺼진다 (GH-223 R-3)
        if !hasNote { state.exchange?.isOn = false }
        updateSaveEnabled()
    }

    private func select(feeling: FinishFeeling) {
        if state.selectedFeeling == feeling {
            state.selectedFeeling = nil
        } else {
            state.selectedFeeling = feeling
            // 고를 때만 남긴다. 푸는 동작은 세지 않는다 (TC-11)
            dependency.logManager.sendEvent(event: ClickEvent(
                screen: screenName,
                objectType: .button,
                objectId: .selectExpectation,
                extraParameters: [.expectation: feeling.rawValue]
            ))
        }
        updateSaveEnabled()
    }

    /// 소감·기대 비교·사진 중 하나만 있어도 저장할 수 있다 (GH-139 R-3, GH-153 R-4). 붙였던 사진을 지운 것도 저장할 변경이다
    private func updateSaveEnabled() {
        let hasChange = hasNoteInput
            || pickedPhotoFileName != nil
            || pickedPhotoFileName != attachedPhotoFileName
        state.isSaveEnabled = hasChange && !state.isPhotoSaving
    }

    /// 소감 쪽에 저장할 것이 있는지: 공백을 자른 소감이나 고른 기대 비교 (GH-139 R-3)
    private var hasNoteInput: Bool {
        !Self.trimmed(state.noteText).isEmpty || state.selectedFeeling != nil
    }

    private func save() {
        guard state.isSaveEnabled else { return }
        let hasNote = hasNoteInput
        guard let savedWish = saveMoment() else { return }
        // save_finish_note 는 "저장할게요"로 소감·기대 비교를 저장한 것만 센다(사진만이면 save_finish_photo, 이어서 적기는 chain_next_wish)
        if hasNote { sendClickLog(objectId: .saveFinishNote) }
        onSave?(savedWish)
        route = .dismiss
    }

    /// 앞선 저장에서 붙인 사진을 위시에서 떼고 파일을 지운다. 실패하면 붙인 채로 둔다(위시가 가리키는 파일이라 지우지 않는다)
    private func detachAttachedPhoto() {
        guard let attached = attachedPhotoFileName,
              case .success(let saved) = dependency.wishRepository.updateFinishPhoto(wishId: wish.id, fileName: "") else { return }
        dependency.photoStorage.deletePhoto(fileName: attached)
        attachedPhotoFileName = nil
        onSave?(saved)
    }

    /// 소감·기대 비교·사진이 있으면 저장하고(실패하면 이어 적지 않는다), 없으면 건너뛰기와 같다 (GH-84 R-1, GH-139 R-3, GH-153 R-4)
    private func chainNext() {
        guard !state.isPhotoSaving else { return }
        var previous = wish
        if state.isSaveEnabled {
            guard let savedWish = saveMoment() else { return }
            onSave?(savedWish)
            previous = savedWish
        }
        sendClickLog(objectId: .chainNextWish)
        onChainNext?(previous)
        route = .dismiss
    }

    /// 고른 사진을 붙이고 소감을 저장한다. 하나라도 실패하면 오류를 띄우고 nil — 시트는 열린 채라 다시 저장할 수 있다
    private func saveMoment() -> Wish? {
        let isExchanging = state.exchange?.isOn == true
        // 사진부터 붙이고 멈추지 않게 가장 먼저 본다 (GH-223 R-4)
        guard !isExchanging || !TogetherText.hasForbiddenWord(state.noteText) else {
            state.exchange?.hasForbiddenWord = true
            return nil
        }
        var savedWish: Wish?
        if pickedPhotoFileName != attachedPhotoFileName {
            let fileName = pickedPhotoFileName ?? ""
            switch dependency.wishRepository.updateFinishPhoto(wishId: wish.id, fileName: fileName) {
            case .success(let saved):
                if let previous = attachedPhotoFileName {
                    dependency.photoStorage.deletePhoto(fileName: previous)
                }
                attachedPhotoFileName = pickedPhotoFileName
                savedWish = saved
                // 소감 저장이 실패한 채 닫혀도 홈 목록이 붙인 사진을 알게 바로 넘긴다
                onSave?(saved)
                if !fileName.isEmpty {
                    sendClickLog(objectId: .saveFinishPhoto)
                }
            case .failure(let error):
                route = .errorAlert(message: error.localizedDescription)
                return nil
            }
        }
        let note = Self.trimmed(state.noteText)
        if hasNoteInput {
            switch dependency.wishRepository.updateFinishNote(wishId: wish.id, note: note, feeling: state.selectedFeeling) {
            case .success(let saved):
                savedWish = saved
            case .failure(let error):
                route = .errorAlert(message: error.localizedDescription)
                return nil
            }
        }
        if isExchanging {
            switch dependency.noteRepository.leave(wishId: wish.id, text: note) {
            case .success:
                sendClickLog(objectId: .sendTogetherNote)
                savedWish = dependency.wishRepository.fetchWish(id: wish.id) ?? savedWish
            case .failure(let error):
                route = .errorAlert(message: error.localizedDescription)
                return nil
            }
        }
        // 사진은 앞서 붙였고 소감이 비어 새로 쓸 것이 없으면, 저장된 위시로 닫는다
        return savedWish ?? dependency.wishRepository.fetchWish(id: wish.id) ?? wish
    }

    // MARK: 이룬 날 사진 (GH-153)

    private func savePickedPhoto(imageData: Data) {
        let photoStorage = dependency.photoStorage
        state.isPhotoSaving = true
        updateSaveEnabled()
        photoStorage.savePhoto(imageData: imageData, wishId: wish.id) { [weak self] result in
            // 저장이 끝나기 전에 시트가 닫혔으면(ViewModel 이 해제됐어도) 붙일 곳이 없는 파일이라 지운다
            guard let self, !isDismissed else {
                if case .success(let fileName) = result { photoStorage.deletePhoto(fileName: fileName) }
                return
            }
            state.isPhotoSaving = false
            updateSaveEnabled()
            switch result {
            case .success(let fileName):
                // 바꾸기: 아직 붙이지 않은 앞 사진은 남기지 않는다
                discardUnattachedPhoto()
                pickedPhotoFileName = fileName
                state.photoURL = dependency.photoStorage.photoURL(fileName: fileName)
                updateSaveEnabled()
            case .failure(let error):
                route = .errorAlert(message: error.localizedDescription)
            }
        }
    }

    /// 칸의 사진이 위시에 붙이지 않은 파일이면 지운다. 이미 붙였으면 위시의 사진이라 둔다
    private func discardUnattachedPhoto() {
        guard let fileName = pickedPhotoFileName, fileName != attachedPhotoFileName else { return }
        dependency.photoStorage.deletePhoto(fileName: fileName)
    }

    private func sendClickLog(objectId: LogObjectId) {
        dependency.logManager.sendEvent(event: ClickEvent(
            screen: screenName,
            objectType: .button,
            objectId: objectId
        ))
    }

    private static func openedLetter(wish: Wish, now: Date, calendar: Calendar) -> OpenedLetter? {
        guard wish.hasFutureLetter, let sealedAt = wish.futureLetterSealedAt else { return nil }
        let finishedAt = wish.finishDate ?? now
        let days = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: sealedAt),
            to: calendar.startOfDay(for: finishedAt)
        ).day ?? 0
        let headline = days > 0
            ? Strings.Home.FinishNote.letterTitleFormat(days)
            : Strings.Home.FinishNote.letterTitleToday
        let caption = Strings.Home.FinishNote.letterCardFormat(
            "\(wish.emoji) \(wish.title)".trimmingCharacters(in: .whitespaces),
            DisplayDate.monthDay(sealedAt)
        )
        return OpenedLetter(headline: headline, caption: caption, body: wish.futureLetter)
    }

    private static func trimmed(_ note: String) -> String {
        note.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
