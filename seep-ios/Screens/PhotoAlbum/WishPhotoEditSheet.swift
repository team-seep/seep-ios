import SwiftUI

/// 이룬 싶 상세 사진 섹션 "편집" 시트 (GH-206 R-7). 문서의 사진 줄과 같은 줄을 쓴다
struct WishPhotoEditSheet: View {
    let viewModel: WishPhotoEditViewModel

    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toastCenter: ToastCenter?
    @State private var isPickerPresented = false

    var body: some View {
        let draft = viewModel.state.draft
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(Strings.PhotoAlbum.editTitle)
                    .font(.appleBold(size: 18))
                    .foregroundStyle(Color.gray5)
                Text(verbatim: "\(draft.photos.count)/\(WishPhotoNames.maxCount)")
                    .font(.appleMedium(size: 14))
                    .foregroundStyle(Color.gray4)
                Spacer(minLength: 8)
                TextActionButton(title: Strings.PhotoAlbum.add) { viewModel.send(.tapAdd) }
            }
            WishPhotoTray(
                items: viewModel.trayItems,
                isLoading: viewModel.state.isLoadingPhotos,
                onAdd: { viewModel.send(.tapAdd) },
                onRemove: { viewModel.send(.remove(id: $0)) },
                onMove: { viewModel.send(.move(id: $0, to: $1)) }
            )
            SeepCTA(title: Strings.WishForm.dateConfirm, fillsWidth: true) { viewModel.send(.tapDone) }
                .disabled(viewModel.state.isSaving)
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 16)
        .wishPhotosPicker(
            isPresented: $isPickerPresented,
            remainingCount: draft.remainingCount,
            onLoading: { viewModel.send(.loadingPhotos($0)) },
            onPick: { viewModel.send(.pickPhotos($0)) },
            onFailure: { viewModel.send(.pickFailed) }
        )
        .onChange(of: viewModel.route) { _, route in handle(route) }
    }

    private func handle(_ route: WishPhotoEditViewModel.Route?) {
        guard let route else { return }
        switch route {
        case .photoPicker:
            isPickerPresented = true
        case .toast(let message):
            toastCenter?.show(message)
        case .dismiss:
            dismiss()
        }
        viewModel.send(.routeHandled)
    }
}
