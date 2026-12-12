import SwiftUI

/// "캡처 n장으로 / 싶 m개를 만들었어요" 확인 시트 (GH-183 R-4 ~ R-6).
/// 줄마다 사진 썸네일 · 제목(그 자리에서 고친다) · 카테고리 칩 · 금액 칩 · 담기 체크
struct CaptureBatchSheet: View {
    let viewModel: CaptureBatchViewModel

    @Environment(ToastCenter.self) private var toastCenter: ToastCenter?
    @State private var isDiscardDialogPresented = false
    @FocusState private var focusedRowId: Int?

    private var state: CaptureBatchViewModel.State { viewModel.state }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, 20)
                .padding(.top, 28)
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(state.rows) { row in
                        CaptureBatchRowView(
                            row: row,
                            aiStatus: aiStatus(of: row),
                            isCategoryAutoChanged: row.isCategoryAutoChanged(writeCategory: viewModel.writeCategory),
                            focusedRowId: $focusedRowId,
                            onInputTitle: { viewModel.send(.inputTitle(rowId: row.id, $0)) },
                            onSelectCategory: { viewModel.send(.selectCategory(rowId: row.id, $0)) },
                            onRemoveAmount: { viewModel.send(.removeAmount(rowId: row.id)) },
                            onToggleCheck: {
                                focusedRowId = nil
                                viewModel.send(.toggleCheck(rowId: row.id))
                            }
                        )
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 20)
            }
            .scrollDismissesKeyboard(.interactively)
            footer
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
        }
        .frame(maxWidth: SeepLayout.maxContentWidth)
        .frame(maxWidth: .infinity)
        .background(Color.gray1)
        // 고친 제목이 있으면 끌어내려 닫지 않는다. 닫기는 "다음에 할게요"에서 버릴지 묻는다 (R-6)
        .interactiveDismissDisabled(state.hasEdits || state.isSaving)
        .onAppear { viewModel.send(.onAppear) }
        // 시트를 내리면 진행 중인 AI 분석을 멈춘다 (GH-197 R-7)
        .onDisappear { viewModel.send(.onDisappear) }
        .trackScreen(viewModel.screenName)
        .animation(.easeInOut(duration: 0.2), value: state.rows)
        .confirmationDialog(
            Strings.WishDocument.Discard.addTitle,
            isPresented: $isDiscardDialogPresented,
            titleVisibility: .visible
        ) {
            Button(Strings.WishDocument.Discard.confirm, role: .destructive) {
                viewModel.send(.confirmDiscard)
            }
            Button(Strings.WishDocument.Discard.keep, role: .cancel) {}
        }
        .onChange(of: viewModel.route) { _, route in
            handle(route)
        }
    }

    // MARK: 머리

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(headline)
                .font(.appleRegular(size: 22))
                .foregroundStyle(Color.gray5)
            titleText
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                // 기기 안 AI 가 본다는 표시 (GH-197 R-6)
                if state.isAIMode {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.gray4)
                        .accessibilityHidden(true)
                }
                Text(subtitle)
                    .font(.appleRegular(size: 14))
                    .foregroundStyle(Color.gray4)
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// 진행 중이면 "사진 n장 중", 끝나면 "사진 n장으로" — 글자 읽기는 GH-183 "캡처 n장으로" (GH-197 R-6)
    private var headline: String {
        guard state.isAIMode else { return Strings.CaptureBatch.headlineFormat(state.photoCount) }
        return state.isAnalyzing
            ? Strings.CaptureBatch.Ai.headlineProgressFormat(state.photoCount)
            : Strings.CaptureBatch.Ai.headlineDoneFormat(state.photoCount)
    }

    private var subtitle: String {
        guard state.isAIMode else { return Strings.CaptureBatch.subtitle }
        return state.isAnalyzing ? Strings.CaptureBatch.Ai.subtitleProgress : Strings.CaptureBatch.Ai.subtitleDone
    }

    private func aiStatus(of row: CaptureBatchRow) -> CaptureBatchRowView.AIStatus? {
        guard state.isAIMode else { return nil }
        guard row.isRecognizing else { return .done }
        return state.analyzingRowId == row.id ? .analyzing : .waiting
    }

    /// 담을 싶 수(진행 중이면 알아본 장 수)만 seep-blue
    private var titleText: Text {
        let count = state.isAnalyzing ? state.recognizedCount : state.checkedCount
        let full = state.isAnalyzing
            ? Strings.CaptureBatch.Ai.titleProgressFormat(count)
            : Strings.CaptureBatch.titleFormat(count)
        let bold: (String) -> Text = { Text(verbatim: $0).font(.appleBold(size: 22)).foregroundStyle(Color.gray5) }
        guard let range = full.range(of: String(count)) else { return bold(full) }
        return bold(String(full[..<range.lowerBound]))
            + Text(verbatim: String(full[range])).font(.appleBold(size: 22)).foregroundStyle(Color.seepBlue)
            + bold(String(full[range.upperBound...]))
    }

    // MARK: 아래

    private var footer: some View {
        VStack(spacing: 6) {
            // 다 알아볼 때까지 담지 못한다 (GH-197 R-7)
            if state.isAnalyzing {
                Text(Strings.CaptureBatch.Ai.saveHintFormat(state.recognizedCount, state.photoCount))
                    .font(.appleRegular(size: 12))
                    .foregroundStyle(Color.gray4)
                    .padding(.bottom, 4)
            }
            SeepCTA(
                title: Strings.CaptureBatch.saveFormat(state.checkedCount),
                isEnabled: state.isSaveEnabled,
                fillsWidth: true
            ) {
                focusedRowId = nil
                viewModel.send(.tapSave)
            }
            if state.isAnalyzing {
                // 남은 분석을 멈추고 직접 적는다 (GH-197 R-7)
                Button {
                    focusedRowId = nil
                    viewModel.send(.tapSkipWaiting)
                } label: {
                    Text(Strings.CaptureBatch.Ai.skip)
                        .font(.appleBold(size: 14))
                        .foregroundStyle(Color.seepBlue)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                // 디자인: 닫기는 회색 글자(gray4)
                Button {
                    focusedRowId = nil
                    viewModel.send(.tapLater)
                } label: {
                    Text(Strings.CaptureBatch.later)
                        .font(.appleMedium(size: 14))
                        .foregroundStyle(Color.gray4)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(state.isSaving)
            }
        }
    }

    // MARK: Route

    private func handle(_ route: CaptureBatchViewModel.Route?) {
        guard let route else { return }
        switch route {
        case .toast(let message):
            toastCenter?.show(message)
        case .confirmDiscard:
            isDiscardDialogPresented = true
        case .close, .saved:
            break // routeHandled에서 적기 문서에 알린다
        }
        viewModel.send(.routeHandled)
    }
}

/// 확인 시트 한 줄 (R-4). 바탕 `gray2` 라운드 12
private struct CaptureBatchRowView: View {
    /// 기기 안 AI 로 알아볼 때 줄 상태 (GH-197 R-6). 글자 읽기면 nil
    enum AIStatus {
        case waiting
        case analyzing
        case done
    }

    let row: CaptureBatchRow
    let aiStatus: AIStatus?
    /// 모델이 적기 화면과 다른 카테고리를 골랐다 — 칩을 seep-blue 로 (R-8)
    let isCategoryAutoChanged: Bool
    let focusedRowId: FocusState<Int?>.Binding
    let onInputTitle: (String) -> Void
    let onSelectCategory: (Category) -> Void
    let onRemoveAmount: () -> Void
    let onToggleCheck: () -> Void
    /// 글자를 찾아 저절로 켜질 때는 울리지 않게, 직접 누른 횟수로만 햅틱을 낸다
    @State private var checkTapCount = 0

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            CaptureBatchThumbnail(rowId: row.id, imageData: row.imageData)
            VStack(alignment: .leading, spacing: 8) {
                titleField
                if let aiStatus, aiStatus != .done {
                    aiProgress(aiStatus)
                } else if row.isRecognizing {
                    Text(Strings.CaptureBatch.recognizing)
                        .font(.appleRegular(size: 12))
                        .foregroundStyle(Color.gray4)
                } else if row.isNoTextVisible && !row.hasTitle {
                    Text(aiStatus == nil ? Strings.CaptureBatch.noText : Strings.CaptureBatch.Ai.unrecognized)
                        .font(.appleRegular(size: 12))
                        .foregroundStyle(Color.gray4)
                } else {
                    chips
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            checkButton
        }
        .padding(12)
        .background(Color.gray2, in: RoundedRectangle(cornerRadius: 12))
    }

    /// 작은 스피너 + "알아보는 중…" / "기다리는 중" (GH-197 R-6)
    private func aiProgress(_ status: AIStatus) -> some View {
        HStack(spacing: 6) {
            ProgressView()
                .controlSize(.mini)
                .tint(Color.seepBlue)
            Text(status == .analyzing ? Strings.CaptureBatch.Ai.analyzing : Strings.CaptureBatch.Ai.waiting)
                .font(.appleRegular(size: 12))
                .foregroundStyle(Color.gray4)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var titleField: some View {
        if row.isRecognizing && !row.isTitleEdited {
            if aiStatus == nil {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.gray2_5)
                    .frame(width: 120, height: 18)
                    .accessibilityHidden(true)
            } else {
                CaptureBatchShimmer()
                    .frame(width: 140, height: 18)
                    .accessibilityHidden(true)
            }
        } else {
            // 글자를 못 찾은 줄은 입력 칸 모양으로 둔다. 찾은 제목은 글자처럼 보이고 눌러서 고친다
            let isEmptyField = !row.hasRecognizedTitle || !row.hasTitle
            TextField(
                "",
                text: Binding(get: { row.title }, set: onInputTitle),
                prompt: Text(Strings.CaptureBatch.titlePlaceholder).foregroundStyle(Color.gray3)
            )
            .font(.appleBold(size: 16))
            .foregroundStyle(Color.gray5)
            .tint(Color.seepBlue)
            .submitLabel(.done)
            .focused(focusedRowId, equals: row.id)
            .padding(.horizontal, isEmptyField ? 10 : 0)
            .frame(minHeight: isEmptyField ? 36 : 24)
            .background {
                if isEmptyField {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.gray1)
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.gray2_5, lineWidth: 1))
                }
            }
            .accessibilityLabel(Text(Strings.writeHeaderTitle))
        }
    }

    private var chips: some View {
        HStack(spacing: 6) {
            Menu {
                ForEach([Category.wantToDo, .wantToGet, .wantToGo]) { category in
                    Button {
                        onSelectCategory(category)
                    } label: {
                        if category == row.category {
                            Label(category.title, systemImage: "checkmark")
                        } else {
                            Text(verbatim: category.title)
                        }
                    }
                }
            } label: {
                chipLabel(isHighlighted: isCategoryAutoChanged) {
                    HStack(spacing: 3) {
                        Text(verbatim: row.category.title)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                            .accessibilityHidden(true)
                    }
                }
            }
            .accessibilityLabel(Text(Strings.WishDocument.categoryMenu))
            .accessibilityValue(Text(verbatim: row.category.title))
            .accessibilityHint(isCategoryAutoChanged ? Text(Strings.CaptureBatch.Ai.categoryAutoHint) : Text(verbatim: ""))
            if let amount = row.amountChip {
                Button(action: onRemoveAmount) {
                    chipLabel {
                        Text(verbatim: Strings.CaptureBatch.amountFormat(AmountFormatter.money(amount.amount, currency: amount.currency)))
                    }
                }
                .buttonStyle(.plain)
                .accessibilityHint(Text(Strings.CaptureBatch.amountRemoveHint))
            }
        }
    }

    /// GH-143 칩 모양을 높이 24로 (디자인 메모). 자동으로 바뀐 카테고리는 seep-blue 테두리·글자 (GH-197 R-8)
    private func chipLabel<Label: View>(isHighlighted: Bool = false, @ViewBuilder _ label: () -> Label) -> some View {
        label()
            .font(.appleMedium(size: 12))
            .foregroundStyle(isHighlighted ? Color.seepBlue : Color.gray5)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .frame(minHeight: 24)
            .background(Color.gray1, in: RoundedRectangle(cornerRadius: 6))
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(isHighlighted ? Color.seepBlue : Color.gray2_5, lineWidth: 1)
            )
            .contentShape(Rectangle())
    }

    private var checkButton: some View {
        Button {
            checkTapCount += 1
            onToggleCheck()
        } label: {
            ZStack {
                if row.isChecked {
                    Circle().fill(Color.tennisGreen)
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color.onAccent)
                } else {
                    Circle().strokeBorder(Color.gray3, lineWidth: 1.5)
                }
            }
            .frame(width: 26, height: 26)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(row.isChecked || row.hasTitle ? 1 : 0.5)
        .accessibilityLabel(Text(Strings.CaptureBatch.checkAccessibility))
        .accessibilityValue(Text(verbatim: row.title))
        .accessibilityAddTraits(row.isChecked ? [.isButton, .isSelected] : .isButton)
        .sensoryFeedback(.selection, trigger: checkTapCount)
    }
}

/// 아직 알아보지 못한 줄의 조용한 자리표시. gray2 ↔ gray1 (GH-197 R-6). 동작 줄이기를 켜면 멈춘다
private struct CaptureBatchShimmer: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isBright = false

    var body: some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(Color.gray1)
            .opacity(isBright ? 1 : 0.35)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                    isBright = true
                }
            }
    }
}

/// 사진 썸네일 56×72, 라운드 8. 디코딩은 메인 스레드 밖에서
private struct CaptureBatchThumbnail: View {
    let rowId: Int
    let imageData: Data
    @State private var image: CGImage?

    var body: some View {
        RoundedRectangle(cornerRadius: 8)
            .fill(Color.gray2_5)
            .frame(width: 56, height: 72)
            .overlay {
                if let image {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .scaledToFill()
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .task(id: rowId) {
                let data = imageData
                image = await Task.detached(priority: .userInitiated) {
                    DetailImageDecoder.cgImage(data: data, maxPixelSize: 216)
                }.value
            }
            .accessibilityHidden(true)
    }
}

/// 새로 적기 문서 제목 아래 "캡처 여러 장으로 한 번에 담기" 줄 (GH-183 R-1).
/// 사진 아이콘 + seep-blue ExtraBold 14, 보조 gray4 12, gray2-5 1pt 테두리 라운드 12
struct CaptureBatchEntryRow: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: "photo.on.rectangle.angled")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Color.seepBlue)
                    .frame(width: 40, height: 40)
                    .background(Color.gray2, in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(Strings.WishDocument.CaptureBatch.entryTitle)
                        .font(.appleExtraBold(size: 14))
                        .foregroundStyle(Color.seepBlue)
                    Text(Strings.WishDocument.CaptureBatch.entryCaption)
                        .font(.appleRegular(size: 12))
                        .foregroundStyle(Color.gray4)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.gray2_5, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}
