import SwiftUI

/// 상세 문서의 섹션 하나 (단계·기록·모은 돈·링크·장소·편지·사진 …). 섹션마다 하위 ViewModel 을 받아 그린다.
/// 화면 본문(WishDetailContent)은 이벤트·확인창·시트·라우트를 맡고, 섹션 그리기는 여기로 나눴다 (R7)
struct WishDetailSectionView: View {
    let section: DetailSection
    let viewModel: WishDetailViewModel

    var body: some View {
        switch section {
        case .memo:
            EmptyView()
        case .chain:
            if let chain = viewModel.state.chain {
                DetailChainSection(chain: chain) { viewModel.send(.tapChainWish(id: $0)) }
            }
        case .companion:
            if let companions = viewModel.state.wish?.companions, !companions.isEmpty {
                // "변경"은 수정 문서로 바꾼다 — 수정 버튼이 있는 상세에서만 (GH-122)
                DocumentSection(
                    title: Strings.Companion.title,
                    actionTitle: viewModel.isEditVisible ? Strings.Companion.change : nil,
                    action: { viewModel.send(.tapEdit) }
                ) {
                    WishFormFlowLayout(spacing: 8) {
                        ForEach(companions) { person in
                            Button {
                                viewModel.send(.tapCompanion(person))
                            } label: {
                                CompanionChip(name: person.name, isSelected: false)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        case .steps:
            if let steps = viewModel.steps {
                let isSharing = viewModel.together?.state.isSharing ?? false
                DocumentSection(
                    title: isSharing ? Strings.Together.Detail.stepsTitle : Strings.Detail.Step.title,
                    count: steps.state.progress.map {
                        Strings.Detail.Section.stepCountFormat($0.doneCount, $0.totalCount)
                    },
                    // 같이 하는 단계는 '추가'로 수정 문서를 연다 (GH-201)
                    actionTitle: isSharing && viewModel.isEditVisible ? Strings.Together.Detail.stepsAdd : nil,
                    action: { viewModel.send(.tapEdit) }
                ) {
                    if isSharing, let progress = steps.state.progress {
                        ThinProgressBar(ratio: progress.ratio)
                    }
                    // 보내준 싶은 보기 전용 — 단계를 체크하지 않는다 (GH-132 R-7)
                    DetailStepsBody(steps: steps.state.steps) { stepId in
                        if !viewModel.isLetGo { steps.send(.tapStep(stepId)) }
                    }
                }
            }
        case .journal:
            if let journal = viewModel.journal {
                DetailJournalSection(journal: journal)
            }
        case .budget:
            if let wish = viewModel.state.wish {
                // "변경"은 수정 문서의 예산 블록으로 — 수정 버튼이 있는 상세에서만 (GH-181 R-4)
                DocumentSection(
                    title: Strings.Detail.Budget.title,
                    count: AmountFormatter.money(wish.targetAmount, currency: wish.currency),
                    actionTitle: viewModel.isEditVisible ? Strings.Detail.Budget.change : nil,
                    action: { viewModel.send(.tapEditBudget) }
                ) {
                    DetailBudgetBody(items: wish.budgetItems, currency: wish.currency)
                }
            }
        case .savings:
            if let savings = viewModel.savings, savings.state.isVisible, let progress = savings.state.progress {
                let isEditable = !viewModel.isLetGo
                DocumentSection(
                    title: Strings.Detail.Section.savings,
                    actionTitle: isEditable ? Strings.Detail.Section.savingsAdd : nil,
                    action: { savings.send(.tapAdd) }
                ) {
                    DetailSavingsBody(
                        progress: progress,
                        completedMessage: savings.state.completedMessage,
                        savings: savings.state.savings,
                        planRow: isEditable ? savings.state.planRow : nil,
                        onPlan: { savings.send(.tapPlan) },
                        onDelete: isEditable ? { savings.send(.tapDelete(savingId: $0)) } : nil
                    )
                }
            }
        case .link:
            if let link = viewModel.link, link.state.isVisible {
                DocumentSection(
                    title: Strings.Detail.Link.title,
                    actionTitle: Strings.Detail.Section.linkOpen,
                    action: { link.send(.tapCard) }
                ) {
                    DetailLinkBody(preview: link.state.preview) { link.send(.tapCard) }
                        .onAppear { link.send(.load) }
                }
            }
        case .place:
            if let place = viewModel.place {
                DocumentSection(
                    title: Strings.Detail.Place.title,
                    actionTitle: place.state.place == nil || viewModel.isLetGo ? nil : Strings.Detail.Section.placeChange,
                    action: { place.send(.tapPlace) }
                ) {
                    DetailPlaceBody(
                        place: place.state.place,
                        nearbyAlert: place.isNearbyAlertVisible ? .init(
                            isOn: place.state.isNearbyAlertOn,
                            onChange: { place.send(.toggleNearbyAlert($0)) }
                        ) : nil,
                        onAdd: { place.send(.tapPlace) },
                        onDelete: viewModel.isLetGo ? nil : { place.send(.tapDelete) }
                    )
                }
            }
        case .nearby:
            if let nearby = viewModel.nearby, nearby.state.isVisible {
                DetailNearbySection(nearby: nearby)
            }
        case .letter:
            DetailLetterSection(letter: viewModel.state.letter)
        case .finishPhoto, .finishPhotoAdd:
            if let finishPhoto = viewModel.finishPhoto {
                DetailFinishPhotoSection(
                    finishPhoto: finishPhoto,
                    onTapAlbum: viewModel.photo.flatMap { photo in
                        photo.isAlbumViewable ? { photo.send(.tapPhoto) } : nil
                    }
                )
            }
        case .photo:
            if let photo = viewModel.photo {
                // 편집·빈 자리는 이룬 싶 탭 상세에만 (GH-61 R-12, GH-206 R-7)
                DocumentSection(
                    title: Strings.Detail.Photo.title,
                    actionTitle: photo.isEditable && photo.hasPhoto ? Strings.Detail.Photo.edit : nil,
                    action: { photo.send(.tapEdit) }
                ) {
                    DetailPhotoBody(photo: photo)
                }
            }
        }
    }
}
