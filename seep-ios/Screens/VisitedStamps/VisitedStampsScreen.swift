import SwiftUI

/// 다녀온 곳 도장첩 (GH-170 R-4 ~ R-6, R-10). 이룬 싶 탭 '다녀온 곳' 카드에서 쌓는다.
/// 헤드라인 → 설명 → 지역별 흰 카드(3열 이상 도장 그리드). 헤더 오른쪽 '지도로 보기'
struct VisitedStampsScreen: View {
    private enum Layout {
        static let horizontalInset: CGFloat = 20
        static let stampDiameter: CGFloat = 64
        /// 칸 폭이 이보다 넓어지면 열을 늘린다(최소 3열, R-5)
        static let columnWidthUnit: CGFloat = 112
    }

    @Environment(AppRouter.self) private var router
    @State private var viewModel = VisitedStampsViewModel()
    @State private var gridWidth: CGFloat = 0

    private var columns: [GridItem] {
        let count = max(3, Int(gridWidth / Layout.columnWidthUnit))
        return Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: count)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                headline
                    .padding(.horizontal, 22)
                    .padding(.top, 4)
                Text(Strings.VisitedStamps.description)
                    .font(.appleRegular(size: 14))
                    .foregroundStyle(Color.gray4)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 22)
                    .padding(.top, 8)
                VStack(spacing: 12) {
                    ForEach(viewModel.state.regions) { region in
                        regionCard(region)
                    }
                }
                .padding(.horizontal, Layout.horizontalInset)
                .padding(.top, 20)
                .padding(.bottom, 24)
            }
            .frame(maxWidth: SeepLayout.maxContentWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(Color.gray2.ignoresSafeArea())
        // 제목은 본문 헤드라인이 맡고, 바에는 시스템 뒤로 버튼과 '지도로 보기'만 둔다
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                mapButton
            }
        }
        .onAppear { viewModel.send(.onAppear) }
        .trackScreen(viewModel.screenName)
        .onChange(of: viewModel.route) { _, route in
            handle(route)
        }
    }

    /// "다녀온 곳에 / **도장 n개 찍었어요!**" — 개수만 seep-blue (R-4)
    private var headline: some View {
        let count = viewModel.state.totalCount
        let full = Strings.VisitedStamps.titleFormat(count)
        let bold = Strings.VisitedStamps.titleBoldFormat(count)
        let highlight = Strings.VisitedStamps.titleHighlightFormat(count)
        let light: (String) -> Text = { Text(verbatim: $0).font(.appleLight(size: 22)) }
        let heavy: (String) -> Text = { Text(verbatim: $0).font(.appleBold(size: 22)) }
        var text = light(full)
        if let boldRange = full.range(of: bold, options: .backwards),
           let highlightRange = full.range(of: highlight, range: boldRange) {
            text = light(String(full[..<boldRange.lowerBound]))
                + heavy(String(full[boldRange.lowerBound..<highlightRange.lowerBound]))
                + heavy(String(full[highlightRange])).foregroundStyle(Color.seepBlue)
                + heavy(String(full[highlightRange.upperBound..<boldRange.upperBound]))
                + light(String(full[boldRange.upperBound...]))
        }
        return text
            .lineSpacing(9)
            .foregroundStyle(Color.gray5)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    private var mapButton: some View {
        Button {
            viewModel.send(.tapMap)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "map")
                    .font(.system(size: 15, weight: .semibold))
                Text(Strings.VisitedStamps.map)
                    .font(.appleBold(size: 14))
            }
            .foregroundStyle(Color.seepBlue)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// "{지역} n곳" + 도장 그리드 (R-4)
    private func regionCard(_ region: VisitedStampRegion) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 6) {
                Text(verbatim: region.isUnknown ? Strings.VisitedStamps.unknownRegion : region.name)
                    .font(.appleBold(size: 16))
                    .foregroundStyle(Color.gray5)
                Text(verbatim: Strings.VisitedStamps.placeCountFormat(region.stamps.count))
                    .font(.appleRegular(size: 16))
                    .foregroundStyle(Color.gray4)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: columns, spacing: 18) {
                ForEach(region.stamps) { stamp in
                    stampCell(stamp)
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { gridWidth = $0 }
        }
        .padding(.horizontal, 14)
        .padding(.top, 16)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.gray1, in: RoundedRectangle(cornerRadius: 16))
    }

    private func stampCell(_ stamp: VisitedStamp) -> some View {
        Button {
            viewModel.send(.tapStamp(wishId: stamp.wishId))
        } label: {
            VStack(spacing: 0) {
                StampCircle(emoji: stamp.emoji, diameter: Layout.stampDiameter, tiltDegrees: stamp.tiltDegrees)
                    .padding(.top, 2)
                Text(verbatim: stamp.placeName)
                    .font(.appleBold(size: 14))
                    .foregroundStyle(Color.gray5)
                    .lineLimit(1)
                    .padding(.top, 10)
                Text(verbatim: stamp.finishDateText)
                    .font(.appleRegular(size: 13))
                    .foregroundStyle(Color.gray4)
                    .padding(.top, 2)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(stamp.placeName), \(stamp.finishDateText)"))
        .accessibilityAddTraits(.isButton)
    }

    // MARK: Route
    private func handle(_ route: VisitedStampsViewModel.Route?) {
        guard let route else { return }
        switch route {
        case .wishDetail(let id):
            router.push(.wishDetail(id: id, isFinished: true))
        case .visitedMap:
            router.push(.placeMap(filter: .visited))
        }
        viewModel.send(.routeHandled)
    }
}
