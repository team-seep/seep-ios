import Foundation
import Observation

/// 캡처 여러 장으로 한 번에 담기 확인 시트 (GH-183).
/// 고른 사진마다 기기 안에서 글자를 읽어 제목·금액을 미리 채우고, 켜진 줄을 한 번에 싶으로 저장한다.
/// 사진 파일은 "담기"를 누른 뒤에만 쓴다 — 닫으면 아무것도 남지 않는다 (R-6)
@Observable
final class CaptureBatchViewModel {
    static let titleMaxLength = WishFormViewModel.titleMaxLength
    /// 한 번에 고를 수 있는 사진 수 (R-2)
    static let maxPhotoCount = 10

    let screenName: ScreenName = .captureBatchBottomSheet
    private(set) var state: State
    private(set) var route: Route?
    /// 저장을 마쳤을 때 띄운 쪽(적기 문서)에 저장한 위시를 넘긴다. 닫기면 빈 배열
    @ObservationIgnored var onFinish: (([Wish]) -> Void)?

    private let config: Config
    private let dependency: Dependency
    private var hasStartedRecognition = false

    init(config: Config, dependency: Dependency = Dependency()) {
        self.config = config
        self.dependency = dependency
        state = State(rows: config.images.prefix(Self.maxPhotoCount).enumerated().map { index, data in
            CaptureBatchRow(id: index, imageData: data, category: config.category)
        })
    }

    func send(_ action: Action) {
        // 저장을 시작하면 줄은 그때 모습으로 담는다. 그사이 고친 건 받지 않는다
        if state.isSaving, action.isRowEdit { return }
        switch action {
        case .onAppear:
            startRecognition()
        case .inputTitle(let rowId, let title):
            inputTitle(rowId: rowId, title: title)
        case .selectCategory(let rowId, let category):
            updateRow(rowId) { row in
                guard row.category != category else { return }
                row.category = category
                row.isChanged = true
            }
        case .removeAmount(let rowId):
            updateRow(rowId) { row in
                row.amount = nil
                row.isChanged = true
            }
        case .toggleCheck(let rowId):
            // 제목이 빈 줄은 켤 수 없다 (R-4, TC-4)
            updateRow(rowId) { row in
                guard row.isChecked || row.hasTitle else { return }
                row.isChecked.toggle()
                row.isChanged = true
            }
        case .tapSave:
            save()
        case .tapLater:
            guard !state.isSaving else { return }
            route = state.hasEdits ? .confirmDiscard : .close
        case .confirmDiscard:
            guard !state.isSaving else { return }
            route = .close
        case .routeHandled:
            // 닫기·저장은 띄운 쪽(적기 문서)에 알린다. View는 send만 한다 (R9)
            let handled = route
            route = nil
            switch handled {
            case .close: onFinish?([])
            case .saved(let wishes): onFinish?(wishes)
            default: break
            }
        }
    }

    // MARK: 글자 읽기 (R-3)

    private func startRecognition() {
        guard !hasStartedRecognition else { return }
        hasStartedRecognition = true
        for row in state.rows {
            let rowId = row.id
            dependency.photoTextRecognizer.recognizeText(imageData: row.imageData) { [weak self] lines in
                self?.applyRecognition(rowId: rowId, lines: lines)
            }
        }
    }

    private func applyRecognition(rowId: Int, lines: [RecognizedTextLine]) {
        let suggestion = PhotoTextSuggester.suggest(lines: lines, currentCurrency: config.currency)
        let title = suggestion.titles
            .lazy
            .map { String($0.prefix(Self.titleMaxLength)).trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty }
        let isSaving = state.isSaving
        updateRow(rowId) { row in
            row.isRecognizing = false
            // 저장을 시작했으면 줄은 그때 모습으로 담는다 — 늦게 온 결과로 켜지거나 바뀌지 않게
            guard !isSaving else { return }
            row.amount = suggestion.amount
            row.hasRecognizedTitle = title != nil
            // 그사이 사용자가 고친 제목은 덮지 않는다
            guard !row.isTitleEdited, let title else { return }
            row.title = title
            row.isChecked = true
        }
    }

    // MARK: 입력 (R-4)

    private func inputTitle(rowId: Int, title: String) {
        let limited = String(title.replacingOccurrences(of: "\n", with: "").prefix(Self.titleMaxLength))
        updateRow(rowId) { row in
            guard row.title != limited else { return }
            row.title = limited
            row.isTitleEdited = true
            if !row.hasTitle { row.isChecked = false }
        }
    }

    private func updateRow(_ rowId: Int, _ change: (inout CaptureBatchRow) -> Void) {
        guard let index = state.rows.firstIndex(where: { $0.id == rowId }) else { return }
        change(&state.rows[index])
    }

    // MARK: 저장 (R-5)

    private struct Draft {
        let row: CaptureBatchRow
        let wishId: String
    }

    private func save() {
        guard !state.isSaving else { return }
        let drafts = state.rows
            .filter { $0.isChecked && $0.hasTitle }
            .map { Draft(row: $0, wishId: UUID().uuidString) }
        guard !drafts.isEmpty else { return }
        state.isSaving = true
        writePhotos(drafts, index: 0, fileNames: [])
    }

    /// 사진 파일을 한 장씩 쓴다. 하나라도 못 쓰면 쓴 파일을 지우고 멈춘다
    private func writePhotos(_ drafts: [Draft], index: Int, fileNames: [String]) {
        guard index < drafts.count else {
            insertWishes(drafts, fileNames: fileNames)
            return
        }
        let draft = drafts[index]
        let storage = dependency.photoStorage
        storage.savePhoto(imageData: draft.row.imageData, wishId: draft.wishId) { [weak self] result in
            guard let self else {
                // 시트가 먼저 사라졌다 — 쓴 파일이 위시 없이 남지 않게 지운다
                let written = (try? result.get()).map { fileNames + [$0] } ?? fileNames
                written.forEach(storage.deletePhoto(fileName:))
                return
            }
            switch result {
            case .success(let fileName):
                writePhotos(drafts, index: index + 1, fileNames: fileNames + [fileName])
            case .failure(let error):
                fail(message: error.localizedDescription, writtenFileNames: fileNames)
            }
        }
    }

    private func insertWishes(_ drafts: [Draft], fileNames: [String]) {
        let now = dependency.now()
        let wishes = zip(drafts, fileNames).enumerated().map { order, pair in
            let (draft, fileName) = pair
            let amount = draft.row.amountChip
            return Wish(
                id: draft.wishId,
                emoji: dependency.randomEmoji(),
                category: draft.row.category,
                title: draft.row.title.trimmingCharacters(in: .whitespacesAndNewlines),
                targetAmount: amount?.amount ?? 0,
                currency: amount?.currency ?? config.currency,
                photoFileName: fileName,
                // 최근 생성순에서도 고른 순서대로 위부터 보이게 첫 장이 가장 늦다 (R-5)
                createdAt: now.addingTimeInterval(-Double(order))
            )
        }
        switch dependency.wishRepository.addWishes(wishes) {
        case .success(let saved):
            state.isSaving = false
            sendSaveLog(saved: saved, drafts: drafts)
            route = .saved(saved)
        case .failure:
            // 저장소 오류는 안내 문구가 비어 있어 일시 오류 안내로 보인다
            fail(message: Strings.Common.temporaryError, writtenFileNames: fileNames)
        }
    }

    /// 일부만 저장되지 않게 이미 쓴 사진 파일까지 지운다 (R-5, TC-6)
    private func fail(message: String, writtenFileNames: [String]) {
        writtenFileNames.forEach(dependency.photoStorage.deletePhoto(fileName:))
        state.isSaving = false
        route = .toast(message)
    }

    private func sendSaveLog(saved: [Wish], drafts: [Draft]) {
        dependency.logManager.sendEvent(event: ClickEvent(
            screen: screenName,
            objectType: .button,
            objectId: .saveCaptureBatch,
            extraParameters: [
                .photoCount: state.photoCount,
                .wishCount: saved.count,
                // 글자로 채운 제목을 그대로 담은 수. 사용자가 고쳐 쓴 제목은 세지 않는다
                .titleCount: drafts.filter { $0.row.hasRecognizedTitle && !$0.row.isTitleEdited }.count
            ]
        ))
    }
}

extension CaptureBatchViewModel: Equatable {
    static func == (lhs: CaptureBatchViewModel, rhs: CaptureBatchViewModel) -> Bool {
        lhs === rhs
    }
}
