import Foundation
import Observation

extension LeaveNoteSheetViewModel {
    enum Action: Equatable {
        case inputNote(String)
        /// "남길게요". 키보드 완료 키는 키보드만 내린다
        case tapLeave
        case routeHandled
    }

    struct State: Equatable {
        var noteText = ""
        var errorMessage: String?

        var countText: String { Strings.Home.FinishNote.countFormat(noteText.count, FinishNoteViewModel.maxLength) }
        var canLeave: Bool { TogetherText.cleanedNote(noteText) != nil }
    }

    enum Route: Equatable {
        case dismiss
    }

    struct Config {
        let wishId: String
        /// 적어 둔 소감. 있으면 채워 둔다
        let finishNote: String
    }

    struct Dependency {
        let noteRepository: TogetherNoteRepository
        let logManager: LogManagerProtocol
    }
}

/// 이룬 싶 상세의 '한마디 남기기' 시트 (GH-223 R-6). 저장하면 소감 원본도 같이 바뀐다
@Observable
final class LeaveNoteSheetViewModel {
    let screenName: ScreenName = .wishDetail
    private(set) var state = State()
    private(set) var route: Route?
    @ObservationIgnored var onLeave: (() -> Void)?

    private let config: Config
    private let dependency: Dependency

    init(config: Config, dependency: Dependency) {
        self.config = config
        self.dependency = dependency
        state.noteText = String(config.finishNote.prefix(FinishNoteViewModel.maxLength))
    }

    func send(_ action: Action) {
        switch action {
        case .inputNote(let text):
            state.noteText = String(text.prefix(FinishNoteViewModel.maxLength))
            state.errorMessage = nil
        case .tapLeave:
            leave()
        case .routeHandled:
            route = nil
        }
    }

    private func leave() {
        guard route == nil, let note = TogetherText.cleanedNote(state.noteText) else { return }
        guard !TogetherText.hasForbiddenWord(note) else {
            state.errorMessage = Strings.Together.Note.sheetForbidden
            return
        }
        switch dependency.noteRepository.leave(wishId: config.wishId, text: note) {
        case .success:
            dependency.logManager.sendEvent(event: ClickEvent(screen: screenName, objectType: .button, objectId: .sendTogetherNote))
            onLeave?()
            route = .dismiss
        case .failure(let error):
            state.errorMessage = error.localizedDescription
        }
    }
}

/// 시트 바인딩에 넣기 위한 감싸개
struct LeaveNotePresentation: Identifiable, Equatable {
    let id = UUID()
    let viewModel: LeaveNoteSheetViewModel

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
}
