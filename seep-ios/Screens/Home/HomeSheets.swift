import PhotosUI
import SwiftUI

/// 정렬 시트: 완료일 가까운순 / 최근 생성순 / 내가 정한 순서 (높이 56 세 줄, 사이 gray2 선).
/// 고른 정렬은 seep-blue ExtraBold, 아래에 "내가 정한 순서" 안내 캡션 (GH-73 R-1)
struct SortOrderSheet: View {
    let selected: HomeSortOrder
    let onSelect: (HomeSortOrder) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(HomeSortOrder.allCases.enumerated()), id: \.element) { index, sortOrder in
                if index > 0 {
                    Rectangle()
                        .fill(Color.gray2)
                        .frame(height: 1)
                }
                row(sortOrder)
            }
            Text(Strings.Home.Filter.sortCaption)
                .font(.appleMedium(size: 12))
                .foregroundStyle(Color.gray4)
                .padding(.top, 8)
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 8)
    }

    private func row(_ sortOrder: HomeSortOrder) -> some View {
        let isSelected = sortOrder == selected
        return Button {
            onSelect(sortOrder)
        } label: {
            Text(verbatim: sortOrder.title)
                .font(isSelected ? .appleExtraBold(size: 16) : .appleSemiBold(size: 16))
                .foregroundStyle(isSelected ? Color.seepBlue : Color.gray5)
                .frame(maxWidth: .infinity, minHeight: 56)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// 완료 소감 시트: 이모지 40 · "{제목}, / **이루고 나니 어때요?**" · 설명 · 이룬 날 사진 칸 · 입력 칸 · 글자 수 · 남기기 · 다음에 할게요
/// (GH-25, GH-153 R-3)
struct FinishNoteSheet: View {
    @Bindable var viewModel: FinishNoteViewModel
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isFocused: Bool
    @State private var isPhotoPickerPresented = false
    @State private var pickedPhoto: PhotosPickerItem?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let letter = viewModel.state.openedLetter {
                openedLetter(letter)
            } else {
                Text(verbatim: viewModel.wish.emoji)
                    .font(.system(size: 40))
                    .padding(.top, 24)
                HeadlineText(
                    text: Strings.Home.FinishNote.titleFormat(viewModel.wish.title),
                    boldPart: Strings.Home.FinishNote.titleBold
                )
                .padding(.top, 10)
                Text(Strings.Home.FinishNote.description)
                    .font(.appleRegular(size: 14))
                    .foregroundStyle(Color.gray4)
                    .padding(.top, 6)
            }

            // 편지가 열린 시트에서는 편지 아래에 온다 (GH-153 R-4)
            FinishPhotoField(
                photoURL: viewModel.state.photoURL,
                onAdd: { viewModel.send(.tapAddPhoto) },
                onChange: { viewModel.send(.tapChangePhoto) },
                onDelete: { viewModel.send(.tapDeletePhoto) }
            )
            .padding(.top, 20)

            TextField(
                "",
                text: Binding(
                    get: { viewModel.state.noteText },
                    set: { viewModel.send(.inputNote($0)) }
                ),
                prompt: Text(Strings.Home.FinishNote.placeholder).foregroundStyle(Color.gray3)
            )
            .font(.appleRegular(size: 16))
            .foregroundStyle(Color.gray5)
            .focused($isFocused)
            .submitLabel(.done)
            .onSubmit { viewModel.send(.tapSave) }
            .accessibilityLabel(Text(Strings.Home.FinishNote.field))
            .padding(.horizontal, 16)
            .frame(height: 52)
            .background(Color.gray2, in: RoundedRectangle(cornerRadius: 12))
            .padding(.top, 20)

            Text(verbatim: viewModel.state.countText)
                .font(.appleMedium(size: 12))
                .foregroundStyle(Color.gray4)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.top, 8)

            chainRow
                .padding(.top, 20)

            SeepCTA(title: Strings.Home.FinishNote.save, isEnabled: viewModel.state.isSaveEnabled, fillsWidth: true) {
                viewModel.send(.tapSave)
            }
            .padding(.top, 22)

            Button {
                viewModel.send(.tapSkip)
            } label: {
                Text(Strings.Home.FinishNote.skip)
                    .font(.appleMedium(size: 14))
                    .foregroundStyle(Color.gray4)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 6)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
        .onAppear { viewModel.send(.onAppear) }
        .onDisappear { viewModel.send(.onDisappear) }
        .onChange(of: viewModel.route) { _, route in
            switch route {
            case .dismiss:
                dismiss()
            case .photoPicker:
                isPhotoPickerPresented = true
                viewModel.send(.routeHandled)
            case .errorAlert, nil:
                break
            }
        }
        .photosPicker(isPresented: $isPhotoPickerPresented, selection: $pickedPhoto, matching: .images)
        .onChange(of: pickedPhoto) { _, item in loadPickedPhoto(item) }
        .alert(
            errorMessage ?? "",
            // 닫으면 route 를 비운다. 같은 오류(사진 읽기 실패 등)가 다시 나도 알럿이 뜨게 (GH-153)
            isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { viewModel.send(.routeHandled) } }),
            actions: {
                Button(Strings.Home.ErrorAlert.confirm, role: .cancel) {}
            }
        )
    }

    private var errorMessage: String? {
        if case .errorAlert(let message) = viewModel.route { return message }
        return nil
    }

    /// 원본 데이터를 넘기고, 줄이기·저장은 저장소가 메인 스레드 밖에서 한다 (상세 사진과 같음, GH-36 R-3)
    private func loadPickedPhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        pickedPhoto = nil
        Task { @MainActor in
            if let data = try? await item.loadTransferable(type: Data.self) {
                viewModel.send(.pickPhoto(data))
            } else {
                viewModel.send(.pickFailed)
            }
        }
    }
}

/// 소감 시트의 이룬 날 사진 칸 (GH-153 R-3). "이룬 날 사진 · 선택" 줄 아래
/// 비어 있으면 `gray2` 상자 + 카메라 심볼 + "＋ 앨범에서 고르기"(seep-blue) + 보조 문구, 고르면 썸네일 + "바꾸기 · 지우기"
private struct FinishPhotoField: View {
    let photoURL: URL?
    let onAdd: () -> Void
    let onChange: () -> Void
    let onDelete: () -> Void

    private let boxHeight: CGFloat = 148
    /// 소감을 칠 때마다 시트가 다시 그려지므로 사진은 바뀔 때만 디코딩한다
    @State private var image: CGImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(Strings.Home.FinishNote.photoTitle)
                    .font(.appleMedium(size: 14))
                    .foregroundStyle(Color.gray5)
                Spacer(minLength: 12)
                Text(Strings.Home.FinishNote.photoOptional)
                    .font(.appleMedium(size: 12))
                    .foregroundStyle(Color.gray4)
            }
            if photoURL != nil {
                Color.gray2
                    .frame(height: boxHeight)
                    .overlay {
                        // 디코딩 전·실패면 회색 칸만 둔다. 고른 사진은 있으니 "바꾸기 · 지우기"는 보인다
                        if let image {
                            Image(decorative: image, scale: 1)
                                .resizable()
                                .scaledToFill()
                                .allowsHitTesting(false)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .accessibilityElement()
                    .accessibilityLabel(Text(Strings.Home.FinishNote.photoTitle))
                HStack(spacing: 4) {
                    Spacer(minLength: 0)
                    TextActionButton(title: Strings.Home.FinishNote.photoChange, action: onChange)
                    Text(verbatim: "·")
                        .font(.appleMedium(size: 14))
                        .foregroundStyle(Color.gray3)
                        .accessibilityHidden(true)
                    TextActionButton(title: Strings.Home.FinishNote.photoDelete, action: onDelete)
                }
                .frame(height: 28)
            } else {
                Button(action: onAdd) {
                    VStack(spacing: 6) {
                        Image(systemName: "camera")
                            .font(.system(size: 22, weight: .regular))
                            .foregroundStyle(Color.gray3)
                            .accessibilityHidden(true)
                        Text(Strings.Home.FinishNote.photoAdd)
                            .font(.appleSemiBold(size: 15))
                            .foregroundStyle(Color.seepBlue)
                            .padding(.top, 4)
                        Text(Strings.Home.FinishNote.photoCaption)
                            .font(.appleRegular(size: 12))
                            .foregroundStyle(Color.gray4)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity)
                    .frame(height: boxHeight)
                    .background(Color.gray2, in: RoundedRectangle(cornerRadius: 12))
                    .contentShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
        }
        .task(id: photoURL) {
            image = photoURL.flatMap { DetailImageDecoder.cgImage(url: $0, maxPixelSize: 800) }
        }
    }
}

/// 새 배지 축하 시트: "위시를 n개나 이뤘어요! / **새 배지를 받았어요**" · 배지 카드들 · 좋아요 · 배지 모아보기 (GH-35)
struct BadgeCelebrationSheet: View {
    let viewModel: BadgeCelebrationViewModel
    @Environment(\.dismiss) private var dismiss

    /// 카드가 이보다 높아지면 카드 영역만 스크롤한다 (카드 약 3장 반)
    private let maxCardsHeight: CGFloat = 400

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HeadlineText(
                text: Strings.Badge.Celebration.titleFormat(viewModel.finishedCount),
                boldPart: Strings.Badge.Celebration.titleBold
            )
            .padding(.top, 24)

            ViewThatFits(in: .vertical) {
                cards
                ScrollView { cards }
                    .frame(maxHeight: maxCardsHeight)
            }
            .padding(.top, 20)

            SeepCTA(title: Strings.Badge.Celebration.confirm, fillsWidth: true) {
                viewModel.send(.tapConfirm)
            }
            .padding(.top, 24)

            Button {
                viewModel.send(.tapViewBadges)
            } label: {
                Text(Strings.Badge.Celebration.viewBadges)
                    .font(.appleMedium(size: 14))
                    .foregroundStyle(Color.gray4)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 6)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
        .onAppear { viewModel.send(.onAppear) }
        .onChange(of: viewModel.route) { _, route in
            if route == .dismiss { dismiss() }
        }
    }

    private var cards: some View {
        VStack(spacing: 10) {
            ForEach(viewModel.badges, id: \.type) { badge in
                HStack(spacing: 16) {
                    HomeBadgeMedal(type: badge.type, diameter: 72)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: badge.type.name)
                            .font(.appleSemiBold(size: 16))
                            .foregroundStyle(Color.gray5)
                        Text(verbatim: Strings.Badge.Celebration.cardDescriptionFormat(
                            badge.type.conditionText,
                            badge.earnedDateText ?? ""
                        ))
                        .font(.appleMedium(size: 12))
                        .foregroundStyle(Color.gray4)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 20)
                .background(Color.gray2, in: RoundedRectangle(cornerRadius: 12))
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// 얻은 배지 메달: 흰 원 + tennis-green 3pt 링 + 숫자 / 카테고리 일러스트 / "D-day" (GH-35 R-1)
struct HomeBadgeMedal: View {
    let type: BadgeType
    let diameter: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.gray1)
            Circle()
                .strokeBorder(Color.tennisGreen, lineWidth: 3)
            switch type.medal {
            case .number(let number):
                Text(verbatim: "\(number)")
                    .font(.appleBold(size: 22))
                    .foregroundStyle(Color.gray5)
            case .category(let category):
                category.illustration
                    .resizable()
                    .scaledToFit()
                    .frame(width: (diameter * 36 / 56).rounded(), height: (diameter * 36 / 56).rounded())
            case .dday:
                Text(Strings.Badge.dday)
                    .font(.appleExtraBold(size: 14))
                    .foregroundStyle(Color.gray5)
            }
        }
        .frame(width: diameter, height: diameter)
        .accessibilityHidden(true)
    }
}

/// 완료 순간 열린 편지 (GH-61 R-5): "{n}일 전의 내가 / **편지를 보냈어요**" + 편지 카드 + "이루고 나니 어때요?"
private extension FinishNoteSheet {
    /// "다음엔 뭐 하고 싶어요? / ＋ 이어서 적기" (GH-84 R-1)
    var chainRow: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Color.gray2_5)
                .frame(height: 1)
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Strings.Home.FinishNote.chainTitle)
                        .font(.appleBold(size: 15))
                        .foregroundStyle(Color.gray5)
                    Text(Strings.Home.FinishNote.chainDescription)
                        .font(.appleRegular(size: 13))
                        .foregroundStyle(Color.gray4)
                }
                Spacer(minLength: 0)
                TextActionButton(title: Strings.Home.FinishNote.chainAction) {
                    viewModel.send(.tapChainNext)
                }
            }
            .padding(.top, 16)
        }
    }

    func openedLetter(_ letter: FinishNoteViewModel.OpenedLetter) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HeadlineText(text: letter.headline, boldPart: Strings.Home.FinishNote.letterTitleBold)
                .padding(.top, 24)
            VStack(alignment: .leading, spacing: 10) {
                Text(verbatim: letter.caption)
                    .font(.appleRegular(size: 12))
                    .foregroundStyle(Color.gray4)
                ScrollView {
                    Text(verbatim: letter.body)
                        .font(.appleRegular(size: 15))
                        .foregroundStyle(Color.gray5)
                        .lineSpacing(6)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 180)
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(20)
            .background(Color.gray2, in: RoundedRectangle(cornerRadius: 16))
            .padding(.top, 20)
            Text(Strings.Home.FinishNote.letterQuestion)
                .font(.appleMedium(size: 14))
                .foregroundStyle(Color.gray5)
                .padding(.top, 24)
        }
    }
}
