import PhotosUI
import SwiftUI

/// 작성·수정 문서 (GH-70 W1 "문서에 바로 쓰기").
/// 상세와 같은 흰 문서에 이모지·제목만 두고, 나머지 칸은 하단 더하기 칩으로 꺼낸다.
/// 작성은 `WishFormScreen` 안에서, 수정은 상세가 제자리에서 이 뷰로 바꾼다 (R-14).
/// 상단 바(`WishDocumentToolbar`)는 띄운 쪽이 한 곳에서 선언한다 — 상세는 읽기·편집 바를 같은 자리에서 바꾼다 (GH-171)
struct WishDocumentEditor: View {
    enum Layout {
        static let horizontalInset: CGFloat = 24
        static let blockSpacing: CGFloat = 40
    }

    /// 키보드·확인창이 내려가는 시간. 그 뒤에 띄운 쪽에 끝났다고 알린다 (GH-171)
    private static let settleDelay: Duration = .milliseconds(350)

    let viewModel: WishFormViewModel
    let onFinish: (Wish?) -> Void

    @FocusState private var focus: WishFormField?
    @Environment(ToastCenter.self) private var toastCenter: ToastCenter?
    @Environment(AppRouter.self) private var router: AppRouter?
    @State private var isAddStepAlertPresented = false
    @State private var newStepTitle = ""
    @State private var isDiscardDialogPresented = false
    @State private var isPhotoPickerPresented = false
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var isRewriteLetterAlertPresented = false
    /// 캡처 여러 장 고르기 (GH-183 R-2)
    @State private var isCaptureBatchPickerPresented = false
    @State private var captureBatchItems: [PhotosPickerItem] = []
    /// 마지막으로 띄운 시트가 캡처 확인 시트였다. 내려가는 동안에도 높이(large)를 그대로 둔다
    @State private var wasCaptureBatchSheet = false
    /// 끝내기를 시작했다. 내려가길 기다리는 동안 또 와도 한 번만 알린다
    @State private var isFinishing = false

    private var state: WishFormViewModel.State { viewModel.state }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                head
                if !viewModel.visibleBlocks.isEmpty {
                    WishDocumentBlocks(viewModel: viewModel, focus: $focus)
                        .padding(.top, Layout.blockSpacing)
                }
            }
            .padding(.horizontal, Layout.horizontalInset)
            .padding(.top, 8)
            .padding(.bottom, 40)
            // 넓은 화면(듀오 안쪽)은 600pt 기둥 가운데 (GH-12)
            .frame(maxWidth: SeepLayout.maxContentWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.gray1)
        // 키보드가 올라오면 칩 줄이 키보드 바로 위에 붙는다 (R-6)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WishDocumentChipBar(viewModel: viewModel, focus: $focus)
        }
        .navigationBarTitleDisplayMode(.inline)
        // 끝내는 중(키보드·확인창이 내려가길 기다리는 동안)에는 칩·시트를 새로 열지 않게 막는다 (GH-171)
        .allowsHitTesting(!isFinishing)
        .animation(.easeInOut(duration: 0.2), value: viewModel.visibleBlocks)
        .animation(.easeInOut(duration: 0.3), value: state.isTooltipVisible)
        .onAppear {
            viewModel.send(.onAppear)
            // 작성은 제목에 바로 커서 (R-11). 전체 화면이 다 올라온 뒤에 준다
            if !viewModel.isEditing {
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(450))
                    guard !isFinishing else { return }
                    focus = .title
                }
            }
        }
        .task(id: state.isTooltipVisible) {
            guard state.isTooltipVisible else { return }
            try? await Task.sleep(for: .seconds(3))
            viewModel.send(.hideTooltip)
        }
        .trackScreen(viewModel.screenName)
        // 캡처 확인 시트는 줄이 많아 처음부터 크게 띄운다 (GH-183 R-4)
        .seepSheet(item: sheetBinding, detent: captureBatchDetent ? .large : .mediumLarge) { sheet in
            sheetContent(sheet)
        }
        .alert(Strings.Detail.Step.AddAlert.title, isPresented: $isAddStepAlertPresented) {
            TextField(Strings.Detail.Step.AddAlert.placeholder, text: $newStepTitle)
            Button(Strings.commonCancel, role: .cancel) { newStepTitle = "" }
            Button(Strings.Detail.Step.AddAlert.confirm) {
                viewModel.send(.addStep(newStepTitle))
                newStepTitle = ""
            }
        }
        .confirmationDialog(
            viewModel.isEditing ? Strings.WishDocument.Discard.editTitle : Strings.WishDocument.Discard.addTitle,
            isPresented: $isDiscardDialogPresented,
            titleVisibility: .visible
        ) {
            Button(Strings.WishDocument.Discard.confirm, role: .destructive) {
                viewModel.send(.confirmDiscard)
            }
            Button(Strings.WishDocument.Discard.keep, role: .cancel) {}
        }
        .alert(Text(Strings.Detail.Letter.RewriteAlert.title), isPresented: $isRewriteLetterAlertPresented) {
            Button(role: .cancel) {} label: { Text(Strings.commonCancel) }
            Button { viewModel.send(.confirmRewriteLetter) } label: { Text(Strings.Detail.Letter.RewriteAlert.confirm) }
        } message: {
            Text(Strings.Detail.Letter.RewriteAlert.message)
        }
        .photosPicker(isPresented: $isPhotoPickerPresented, selection: $pickedPhoto, matching: .images)
        .onChange(of: pickedPhoto) { _, item in loadPickedPhoto(item) }
        .photosPicker(
            isPresented: $isCaptureBatchPickerPresented,
            selection: $captureBatchItems,
            maxSelectionCount: CaptureBatchViewModel.maxPhotoCount,
            selectionBehavior: .ordered,
            matching: .images
        )
        .onChange(of: captureBatchItems) { _, items in loadCaptureBatchPhotos(items) }
        .onChange(of: state.sheet?.id) { _, id in
            if let id { wasCaptureBatchSheet = id == WishFormSheet.captureBatchId }
        }
        .onChange(of: viewModel.route) { _, route in
            handle(route)
        }
    }

    // MARK: 머리 (R-2 ~ R-4)

    private var head: some View {
        VStack(alignment: .leading, spacing: 0) {
            emojiView
                .padding(.bottom, 12)
            HStack(alignment: .center, spacing: 8) {
                TextField(
                    "",
                    text: titleBinding,
                    prompt: Text(verbatim: state.titlePlaceholder).foregroundStyle(Color.gray3),
                    axis: .vertical
                )
                .font(.appleBold(size: 26))
                .foregroundStyle(Color.gray5)
                .tint(Color.seepBlue)
                .lineLimit(1...2)
                .submitLabel(.done)
                .focused($focus, equals: .title)
                .accessibilityLabel(Text(Strings.writeHeaderTitle))
                // 사진을 알아보는 동안에도 언제든 직접 적을 수 있다 (GH-197 R-9)
                if state.isPhotoAIAnalyzing {
                    WishPhotoAIProgressPill()
                        .transition(.opacity)
                }
            }
            if state.isPhotoAIAnalyzing {
                Text(Strings.WishDocument.PhotoAi.noWaitFormat(state.title.count, WishFormViewModel.titleMaxLength))
                    .font(.appleRegular(size: 12))
                    .foregroundStyle(Color.gray4)
                    .padding(.top, 4)
                    .transition(.opacity)
            }
            if let error = state.titleError {
                WishFormError(message: error)
            }
            if state.isDeadlineEnabled, let deadline = state.deadline {
                Button {
                    focus = nil
                    viewModel.send(.tapDate)
                } label: {
                    DocumentDdayLine(line: WishDetailSummary.ddayLine(endDate: deadline, kind: state.deadlineKind))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.top, 6)
            }
            metaLine
                .padding(.top, 12)
            // 제목을 한 글자라도 적으면 사라진다 (GH-183 R-1)
            if viewModel.isCaptureBatchEntryVisible {
                CaptureBatchEntryRow {
                    focus = nil
                    viewModel.send(.tapCaptureBatch)
                }
                .padding(.top, 20)
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.easeInOut(duration: 0.2), value: viewModel.isCaptureBatchEntryVisible)
        .animation(.easeInOut(duration: 0.2), value: state.isPhotoAIAnalyzing)
    }

    private var emojiView: some View {
        HStack(alignment: .center, spacing: 10) {
            Group {
                if state.emoji.isEmpty {
                    Assets.Images.imgEmojiEmpty.swiftUIImage
                        .resizable()
                        .scaledToFill()
                        .frame(width: 52, height: 52)
                        .clipShape(Circle())
                } else {
                    Text(verbatim: state.emoji)
                        .font(.system(size: 44))
                        .frame(height: 52)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                focus = nil
                viewModel.send(.tapEmoji)
            }
            // 길게 누르면 무작위 (R-3)
            .onLongPressGesture(minimumDuration: 0.4) {
                viewModel.send(.tapRandomEmoji)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(Strings.WishForm.emojiAccessibility))
            .accessibilityValue(Text(verbatim: state.emoji))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { viewModel.send(.tapEmoji) }
            .accessibilityAction(named: Text(Strings.WishForm.randomEmojiAccessibility)) {
                viewModel.send(.tapRandomEmoji)
            }

            if state.isTooltipVisible {
                Text(Strings.WishDocument.randomTooltip)
                    .font(.appleBold(size: 11))
                    .foregroundStyle(Color.gray1)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(Color.gray5, in: RoundedRectangle(cornerRadius: 5))
                    .transition(.opacity)
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: state.emoji)
    }

    /// 카테고리 ▾ · #태그 (R-4)
    private var metaLine: some View {
        HStack(spacing: 8) {
            Menu {
                ForEach([Category.wantToDo, .wantToGet, .wantToGo]) { category in
                    Button {
                        viewModel.send(.selectCategory(category))
                    } label: {
                        if category == state.category {
                            Label(category.title, systemImage: "checkmark")
                        } else {
                            Text(verbatim: category.title)
                        }
                    }
                }
            } label: {
                HStack(spacing: 3) {
                    Text(verbatim: state.category.title)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(Color.gray4)
                .frame(minHeight: 32)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(Text(Strings.WishDocument.categoryMenu))
            .accessibilityValue(Text(verbatim: state.category.title))
            Text(verbatim: "·")
                .foregroundStyle(Color.gray3)
            Button {
                focus = nil
                viewModel.send(.tapHashtag)
            } label: {
                Text(verbatim: hashtagText ?? Strings.WishDocument.hashtagEmpty)
                    .foregroundStyle(hashtagText == nil ? Color.gray3 : Color.gray4)
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .font(.appleRegular(size: 14))
        .sensoryFeedback(.impact(weight: .light), trigger: state.category)
    }

    /// 메타 줄 태그 문구 "#여행 #일상 #독서" (GH-136 R-2)
    private var hashtagText: String? {
        let tags = state.tagSelection.tags
        guard !tags.isEmpty else { return nil }
        return tags.map { "#" + HashtagType.displayName(for: $0) }.joined(separator: " ")
    }

    // MARK: 시트

    private var sheetBinding: Binding<WishFormSheet?> {
        Binding(
            get: { viewModel.state.sheet },
            set: { sheet in
                if sheet == nil { viewModel.send(.dismissSheet) }
            }
        )
    }

    @ViewBuilder
    private func sheetContent(_ sheet: WishFormSheet) -> some View {
        switch sheet {
        case .emoji:
            EmojiPickerSheet(recentStore: EmojiRecentStore()) { emoji in
                viewModel.send(.selectEmoji(emoji))
            }
        case .date:
            WishDeadlineSheet(
                rows: viewModel.deadlineOptionRows,
                onSelect: { viewModel.send(.selectDeadlineOption($0)) },
                onClose: { viewModel.send(.dismissSheet) }
            )
        case .datePicker:
            VStack(spacing: 12) {
                DatePicker(
                    "",
                    selection: Binding(
                        get: { viewModel.state.deadline ?? Date() },
                        set: { viewModel.send(.inputDeadline($0)) }
                    ),
                    displayedComponents: .date
                )
                .datePickerStyle(.wheel)
                .labelsHidden()
                SeepCTA(title: Strings.WishForm.dateConfirm, fillsWidth: true) {
                    viewModel.send(.dismissSheet)
                }
                // 날짜를 없애면 알림도 같이 꺼진다 (R-7)
                TextActionButton(title: Strings.WishDocument.dateRemove) {
                    viewModel.send(.removeBlock(.date))
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 8)
        case .notification(let config):
            NotificationEditorSheet(
                config: config,
                onSave: { viewModel.send(.saveNotification($0, index: $1)) },
                onDelete: { viewModel.send(.deleteNotification(index: $0)) }
            )
        case .placeSearch:
            PlaceSearchSheet(onSelect: { viewModel.send(.selectPlace($0)) })
        case .letter(let letterViewModel):
            FutureLetterSheet(viewModel: letterViewModel)
        case .companion(let companionViewModel):
            CompanionSheet(viewModel: companionViewModel)
        case .captureBatch(let captureBatchViewModel):
            CaptureBatchSheet(viewModel: captureBatchViewModel)
        case .hashtag:
            WishHashtagSheet(
                selection: state.tagSelection,
                customInput: state.customTagInput,
                error: state.tagError,
                suggestedTags: state.suggestedTags,
                onToggle: { viewModel.send(.selectHashtag($0)) },
                onInputCustom: { viewModel.send(.inputCustomHashtag($0)) },
                onSubmitCustom: { viewModel.send(.submitCustomHashtag) },
                onRemove: { viewModel.send(.removeTag($0)) },
                onSelectRecent: { viewModel.send(.selectRecentTag($0)) },
                onDone: { viewModel.send(.dismissSheet) }
            )
        }
    }

    // MARK: Route

    private func handle(_ route: WishFormViewModel.Route?) {
        guard let route else { return }
        switch route {
        case .toast(let message):
            toastCenter?.show(message)
        case .addStepAlert:
            focus = nil
            newStepTitle = ""
            isAddStepAlertPresented = true
        case .finish(let wish):
            finish(with: wish)
        case .focus(let field):
            // 칸이 문서에 들어간 다음 커서를 준다
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(100))
                guard !isFinishing else { return }
                focus = field
            }
        case .confirmDiscard:
            focus = nil
            isDiscardDialogPresented = true
        case .photoPicker:
            focus = nil
            isPhotoPickerPresented = true
        case .rewriteLetterAlert:
            isRewriteLetterAlertPresented = true
        case .dismissKeyboard:
            focus = nil
        case .captureBatchPicker:
            focus = nil
            isCaptureBatchPickerPresented = true
        case .finishCaptureBatch(let summary):
            showCaptureBatchToast(summary)
            // 확인 시트가 막 내려가기 시작했다 — 다 내려간 뒤 닫는다 (GH-171)
            finish(with: summary.representative, isModalDismissing: true)
        }
        viewModel.send(.routeHandled)
    }

    /// 키보드·확인창·시트가 다 내려간 뒤에 띄운 쪽에 알린다.
    /// 내려가는 중에 편집기를 지우면 키보드 높이 여백이 남거나, 떠 있던 창이 닫힌 기록(presentedModalCount)이 빠진다 (GH-171).
    /// 확인창 버튼 동작은 확인창이 다 내려간 뒤에 불리므로 버리기는 다음 차례로만 미룬다
    private func finish(with wish: Wish?, isModalDismissing: Bool = false) {
        guard !isFinishing else { return }
        isFinishing = true
        let isKeyboardOrModalUp = isModalDismissing || focus != nil || state.sheet != nil || isDiscardDialogPresented
            || isAddStepAlertPresented || isRewriteLetterAlertPresented || isPhotoPickerPresented || isCaptureBatchPickerPresented
        focus = nil
        isDiscardDialogPresented = false
        isAddStepAlertPresented = false
        isRewriteLetterAlertPresented = false
        isPhotoPickerPresented = false
        isCaptureBatchPickerPresented = false
        if state.sheet != nil { viewModel.send(.dismissSheet) }
        Task { @MainActor in
            if isKeyboardOrModalUp {
                try? await Task.sleep(for: Self.settleDelay)
            } else {
                await Task.yield()
            }
            onFinish(wish)
        }
    }
}

// MARK: - 제목·사진 입력

extension WishDocumentEditor {
    /// 제목 입력. 줄바꿈은 받지 않고 키보드를 내린다 (줄바꿈 키 = 완료)
    private var titleBinding: Binding<String> {
        Binding(
            get: { state.title },
            set: { text in
                if text.contains("\n") {
                    focus = nil
                    viewModel.send(.inputTitle(text.replacingOccurrences(of: "\n", with: "")))
                } else {
                    viewModel.send(.inputTitle(text))
                }
            }
        )
    }

    private func loadPickedPhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        pickedPhoto = nil
        Task { @MainActor in
            if let data = try? await item.loadTransferable(type: Data.self) {
                viewModel.send(.pickPhoto(data))
            } else {
                viewModel.send(.pickPhotoFailed)
            }
        }
    }
}

// MARK: - 캡처 여러 장으로 한 번에 담기 (GH-183)

extension WishDocumentEditor {
    /// 고른 순서대로 원본을 읽는다. 못 읽은 사진은 빼고 넘긴다 (GH-183 R-2)
    private func loadCaptureBatchPhotos(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        captureBatchItems = []
        Task { @MainActor in
            var images: [Data] = []
            for item in items {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    images.append(data)
                }
            }
            viewModel.send(.pickCaptureBatchPhotos(images))
        }
    }

    /// 캡처 확인 시트는 줄이 많아 처음부터 크게. 닫히는 동안(state.sheet == nil)에도 높이가 바뀌지 않게 한다
    private var captureBatchDetent: Bool {
        if case .captureBatch = state.sheet { return true }
        return state.sheet == nil && wasCaptureBatchSheet
    }

    /// 닫힌 뒤 홈에서도 보이도록 공용 토스트에 띄운다. 다른 카테고리에 들어간 게 있으면 오른쪽 버튼으로 그 카테고리에 간다 (GH-183 R-7)
    private func showCaptureBatchToast(_ summary: CaptureBatchSummary) {
        guard let toastCenter else { return }
        if let text = summary.otherCategoryText, let category = summary.otherCategory {
            toastCenter.show(summary.message, actionTitle: text) { [router] in
                router?.showSavedWish(category: category)
            }
        } else {
            toastCenter.show(summary.message)
        }
    }
}

/// 작성·수정 문서 상단 바 (GH-70 R-10, R-14). 닫기(작성 ✕ / 수정 "취소") · 저장(작성 "저장" / 수정 "완료").
/// 편집기 밖에서 한 곳에서만 선언한다 — 상세는 읽기 바(`DetailToolbar`)와 같은 자리에서 바꿔 끼운다 (GH-171).
/// 키보드 내리기는 편집기가 끝내기(`finish`)·버리기 확인·저장 못 함(`dismissKeyboard`) 때 한다
struct WishDocumentToolbar: ToolbarContent {
    let isEditing: Bool
    let isSaveActive: Bool
    let onClose: () -> Void
    let onSave: () -> Void

    /// ViewModel 값은 띄운 쪽 body 에서 읽어 넘긴다(관찰이 그 화면에 걸리게)
    init(viewModel: WishFormViewModel) {
        isEditing = viewModel.isEditing
        isSaveActive = viewModel.state.saveButtonState == .active
        onClose = { viewModel.send(.tapClose) }
        onSave = { viewModel.send(.tapSave) }
    }

    var body: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button(action: onClose) {
                if isEditing {
                    Text(Strings.WishDocument.cancel)
                        .foregroundStyle(Color.gray5)
                } else {
                    Image(systemName: "xmark")
                        .foregroundStyle(Color.gray5)
                }
            }
            .accessibilityLabel(Text(isEditing ? Strings.WishDocument.cancel : Strings.WishForm.close))
        }
        ToolbarItem(placement: .confirmationAction) {
            // 제목이 비어 있어도 눌러서 안내를 볼 수 있게 끄지 않고 흐리게만 그린다 (R-10)
            Button(action: onSave) {
                Text(isEditing ? Strings.WishDocument.done : Strings.WishDocument.save)
            }
            .tint(isSaveActive ? Color.seepBlue : Color.gray3)
        }
    }
}

/// 해시태그 시트: 기본 태그 여러 개 + 직접 입력 + 전에 쓴 태그 (GH-70 R-4, GH-136 R-2). 칩을 눌러도 닫히지 않고 '확인'으로 닫는다
private struct WishHashtagSheet: View {
    let selection: WishTagSelection
    let customInput: String
    let error: String?
    let suggestedTags: [String]
    let onToggle: (HashtagType) -> Void
    let onInputCustom: (String) -> Void
    let onSubmitCustom: () -> Void
    let onRemove: (String) -> Void
    let onSelectRecent: (String) -> Void
    let onDone: () -> Void

    @FocusState private var focus: WishFormField?

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .firstTextBaseline) {
                Text(Strings.WishDocument.HashtagSheet.title)
                    .font(.appleBold(size: 18))
                    .foregroundStyle(Color.gray5)
                Spacer(minLength: 8)
                Text(Strings.WishDocument.HashtagSheet.countFormat(selection.tags.count, WishTagSelection.maxCount))
                    .font(.appleMedium(size: 14))
                    .foregroundStyle(Color.gray4)
            }
            ScrollView {
                WishFormHashtags(
                    selection: selection,
                    customInput: customInput,
                    error: error,
                    suggestedTags: suggestedTags,
                    focus: $focus,
                    onToggle: onToggle,
                    onInputCustom: onInputCustom,
                    onSubmitCustom: onSubmitCustom,
                    onRemove: onRemove,
                    onSelectRecent: onSelectRecent
                )
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            SeepCTA(title: Strings.WishForm.dateConfirm, fillsWidth: true, action: onDone)
        }
        .padding(.horizontal, 20)
        .padding(.top, 28)
        .padding(.bottom, 16)
    }
}
