import SwiftUI

/// 여러 개 골라 지우기·보내기 모드 (GH-86 R-3~R-5, GH-125 R-1).
/// 헤드라인 "…을 / **골라 주세요**" · 카테고리 탭 · "취소 · n개 선택됨 · 전체 선택" · 체크 리스트 · 하단 [삭제] [n개 보내기]
struct HomeSelectionView: View {
    let viewModel: HomeViewModel

    private var state: HomeViewModel.State { viewModel.state }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                header
                VStack(spacing: HomeLayout.listSpacing) {
                    ForEach(state.selectableItems) { item in
                        HomeSelectionRow(item: item, isSelected: state.selectedIds.contains(item.id))
                            .onTapGesture { viewModel.send(.tapWish(item.wish)) }
                    }
                }
                .padding(.horizontal, HomeLayout.horizontalInset)
                .padding(.top, 8)
                .padding(.bottom, 100)
            }
            .frame(maxWidth: HomeLayout.maxContentWidth)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(Color.gray2.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            actionButtons
        }
        .sensoryFeedback(.selection, trigger: state.selectedIds)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 0) {
                HeadlineText(text: title, boldPart: Strings.Home.Select.titleBold)
                    .padding(.top, 28)
                    .padding(.leading, HomeHeaderLayout.headlineLeading)
                Spacer(minLength: 12)
                HomeIllustrationView(category: state.category)
                    .padding(.top, 8)
                    .padding(.trailing, HomeHeaderLayout.illustrationTrailingInset)
            }
            .frame(height: 140, alignment: .top)

            HomeCategoryTabs(selected: state.category) { viewModel.send(.selectCategory($0)) }
                .padding(.horizontal, 12)
                .padding(.top, 6)

            HStack(spacing: 0) {
                textButton(Strings.Home.Select.cancel, color: Color.gray4, isBold: false) {
                    viewModel.send(.cancelSelection)
                }
                Spacer(minLength: 8)
                Text(Strings.Home.Select.countFormat(state.selectedIds.count))
                    .font(.appleBold(size: 15))
                    .foregroundStyle(Color.gray5)
                Spacer(minLength: 8)
                textButton(Strings.Home.Select.all, color: Color.seepBlue, isBold: true) {
                    viewModel.send(.selectAll)
                }
            }
            .padding(.horizontal, HomeLayout.horizontalInset)
        }
    }

    /// [삭제] · [n개 보내기]. 0개면 둘 다 비활성 (GH-125 R-1, TC-1)
    private var actionButtons: some View {
        SelectionActionButtons(
            primaryTitle: Strings.Home.Select.sendFormat(state.selectedIds.count),
            isEnabled: state.canActOnSelection,
            onDelete: { viewModel.send(.tapDeleteSelected) },
            onPrimary: { viewModel.send(.tapShareSelected) }
        )
    }

    private func textButton(_ title: String, color: Color, isBold: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: title)
                .font(isBold ? .appleExtraBold(size: 14) : .appleMedium(size: 14))
                .foregroundStyle(color)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var title: String {
        switch state.category {
        case .wantToDo: return Strings.Home.Select.Title.wantToDo
        case .wantToGet: return Strings.Home.Select.Title.wantToGet
        case .wantToGo: return Strings.Home.Select.Title.wantToGo
        }
    }
}

/// 선택 모드 한 줄. 체크 원 자리에 선택 표시, 고르면 seep-blue 테두리 (GH-86 R-3)
private struct HomeSelectionRow: View {
    let item: HomeWishItem
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 14) {
            Text(verbatim: item.wish.emoji)
                .font(.system(size: 36))
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 4) {
                    HomeWishTitle(title: item.wish.title, isFinished: item.wish.isSuccess, lineLimit: 1)
                    if item.isPinned {
                        HomePinIcon()
                    }
                }
                // 경과 뱃지("Added 11 months ago")와 태그가 한 줄에 못 들어가면 태그가 빠진다 (GH-133 R-1)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 7) {
                        HomeDdayBadge(endDate: item.wish.endDate, deadlineKind: item.wish.deadlineKind, waitingSince: item.waitingSince)
                        if let tag = item.tagText {
                            TagBadges(text: tag, extraCount: item.extraTagCount)
                        }
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    HomeDdayBadge(endDate: item.wish.endDate, deadlineKind: item.wish.deadlineKind, waitingSince: item.waitingSince)
                }
            }
            .layoutPriority(1)
            Spacer(minLength: 0)
            SelectionCheckCircle(isSelected: isSelected)
                .padding(.trailing, 16)
        }
        .padding(.leading, 14)
        .frame(height: HomeLayout.listRowHeight)
        .selectionCard(isSelected: isSelected)
    }
}

// MARK: 고르기 모드 공용 모양 — 홈 선택 모드와 새해 챌린지 "내가 담은 위시" 편집·가져오기가 같이 쓴다 (GH-178 R-14, R-15)

/// 줄 오른쪽 선택 표시. 고르면 seep-blue 원 + 체크, 아니면 gray3 테두리 원
struct SelectionCheckCircle: View {
    let isSelected: Bool

    var body: some View {
        ZStack {
            if isSelected {
                Circle().fill(Color.seepBlue)
                Image(systemName: "checkmark")
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundStyle(Color.gray1)
            } else {
                Circle().strokeBorder(Color.gray3, lineWidth: 2)
            }
        }
        .frame(width: 26, height: 26)
        .accessibilityHidden(true)
    }
}

extension View {
    /// 고르기 줄 카드: gray1 바탕, 고르면 seep-blue 테두리, 줄 전체가 하나의 버튼으로 읽힌다
    func selectionCard(isSelected: Bool) -> some View {
        background(Color.gray1, in: RoundedRectangle(cornerRadius: 12))
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: 12).strokeBorder(Color.seepBlue, lineWidth: 2)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 12))
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

/// 고르기 모드 아래 버튼: [삭제] 폭 110 흰 캡슐 + 빨간 글씨 · [주 버튼] 나머지 폭 tennis-green. 고른 게 없으면 둘 다 비활성
struct SelectionActionButtons: View {
    let primaryTitle: String
    let isEnabled: Bool
    let onDelete: () -> Void
    let onPrimary: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onDelete) {
                Text(Strings.Home.Select.delete)
                    .font(.appleExtraBold(size: 17))
                    .foregroundStyle(isEnabled ? Color.optionRed : Color.gray3)
                    .frame(width: 110, height: 50)
                    .background(Color.gray1, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(!isEnabled)

            Button(action: onPrimary) {
                Text(verbatim: primaryTitle)
                    .font(.appleExtraBold(size: 17))
                    .foregroundStyle(Color.onAccent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, 12)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(isEnabled ? Color.tennisGreen : Color.ctaDisabled, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(!isEnabled)
        }
        .padding(.horizontal, HomeLayout.horizontalInset)
        .padding(.bottom, 12)
        .frame(maxWidth: HomeLayout.maxContentWidth)
    }
}
