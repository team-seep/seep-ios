import SwiftUI

/// 상세의 읽기 문서: 제목 블록 → 함께 칩(GH-201) · 둘의 한마디(GH-223) → 시작 상태 → 기한 카드 → 메모 → 섹션들.
/// 이벤트·확인창·시트·라우트는 화면 본문(WishDetailContent)이 맡는다 (R7)
struct WishDetailDocument: View {
    private enum Layout {
        static let horizontalInset: CGFloat = 24
        static let sectionSpacing: CGFloat = 40
        static let bodySpacing: CGFloat = 28
    }

    let viewModel: WishDetailViewModel
    let summary: WishDetailSummary
    /// 큰 제목이 끝나는 자리. 상단 바가 축소 제목을 보일 때를 정한다
    @Binding var titleBottom: CGFloat

    var body: some View {
        let sections = viewModel.state.sections
        return VStack(alignment: .leading, spacing: 0) {
            DocumentTitleBlock(summary: summary)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.frame(in: .scrollView).maxY
                } action: { maxY in
                    titleBottom = maxY
                }
            if let partnerName = viewModel.together?.state.partnerName {
                DetailTogetherChip(partnerName: partnerName, isFinished: viewModel.together?.state.isFinished ?? false)
                    .padding(.top, 14)
                if viewModel.together?.state.isPartnerFinished == true {
                    DetailPartnerFinishedLine(partnerName: partnerName) { viewModel.send(.tapFinishToo) }
                        .padding(.top, 6)
                }
                if let note = viewModel.together?.state.note {
                    DetailNoteSection(
                        note: note,
                        partnerName: partnerName,
                        onLeave: { viewModel.together?.send(.tapLeaveNote) },
                        onWithdraw: { viewModel.together?.send(.tapWithdrawNote) }
                    )
                    .padding(.top, 24)
                }
            }
            if let startStatus = viewModel.state.startStatus {
                DetailStartStatusLine(
                    status: startStatus,
                    isEditable: viewModel.isStartEditable,
                    onStart: { viewModel.send(.tapStart) },
                    onUndo: { viewModel.send(.tapUnstart) }
                )
                .padding(.top, 20)
            }
            if let deadlineOver = viewModel.state.deadlineOver {
                DetailDeadlineOverCard(
                    card: deadlineOver,
                    onPostpone: { viewModel.send(.tapPostponeDeadline) },
                    onClear: { viewModel.send(.tapClearDeadline) }
                )
                .padding(.top, 20)
            }
            if sections.contains(.memo), let memo = summary.memo {
                VStack(alignment: .leading, spacing: 10) {
                    if viewModel.together?.state.isSharing == true {
                        // 상대에게 안 보이는 글임을 알린다 (GH-201)
                        Text(Strings.Together.Detail.memoLabel)
                            .font(.appleMedium(size: 14))
                            .foregroundStyle(Color.gray4)
                    }
                    DocumentBody(text: memo)
                }
                .padding(.top, Layout.bodySpacing)
            }
            VStack(alignment: .leading, spacing: Layout.sectionSpacing) {
                // 초대 줄은 단계 바로 아래에 둔다. 단계가 없으면 단계가 있을 자리에 그린다 (GH-201)
                let bodySections = sections.filter { $0 != .memo }
                let leading = bodySections.prefix { $0 == .chain || $0 == .companion || $0 == .steps }
                ForEach(leading, id: \.self) { section in
                    if section == .steps {
                        VStack(alignment: .leading, spacing: 12) {
                            WishDetailSectionView(section: section, viewModel: viewModel)
                            togetherRow
                        }
                    } else {
                        WishDetailSectionView(section: section, viewModel: viewModel)
                    }
                }
                if !leading.contains(.steps) {
                    togetherRow
                }
                ForEach(bodySections.dropFirst(leading.count), id: \.self) { section in
                    WishDetailSectionView(section: section, viewModel: viewModel)
                }
            }
            .padding(.top, Layout.sectionSpacing)
        }
        .padding(.horizontal, Layout.horizontalInset)
        .padding(.top, 8)
        .padding(.bottom, 40)
    }

    @ViewBuilder
    private var togetherRow: some View {
        if let together = viewModel.together, let row = together.state.row {
            DetailTogetherRow(
                row: row,
                isWorking: together.state.isWorking,
                onInvite: { together.send(.tapInvite) },
                onResend: { together.send(.tapResend) },
                onCancel: { together.send(.tapCancelInvite) }
            )
        }
    }
}
