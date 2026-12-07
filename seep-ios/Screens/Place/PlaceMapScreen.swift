import SwiftUI
import MapKit

/// 장소 지도 (GH-31 R-6~R-9, GH-64 TC-38·TC-1001~1002). 위치 권한을 쓰지 않는다 — 현재 위치 표시 없음.
/// 싶 탭(가고 싶어요)에서 `.placeMap`으로 쌓는다. 상세 "가는 김에"에서 열면 그 위시 핀에 맞춰 연다 (GH-134 R-6).
/// 위쪽 세그먼트로 '가고 싶은 곳'·'다녀온 곳'(도장 핀)을 오간다. 도장첩 '지도로 보기'는 '다녀온 곳'으로 연다 (GH-170 R-8 ~ R-13)
struct PlaceMapScreen: View {
    private enum Layout {
        static let horizontalInset: CGFloat = 20
        /// 아이패드 목록 열 폭
        static let listWidth: CGFloat = 340
        /// 목록에서 고른 핀으로 옮길 때 카메라 높이(m)
        static let focusDistance: CLLocationDistance = 3000
    }

    @Environment(AppRouter.self) private var router
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var viewModel: PlaceMapScreenViewModel
    @State private var position: MapCameraPosition = .automatic
    /// 이미 맞춘 영역 요청. 같은 요청으로 다시 옮기지 않는다
    @State private var appliedFitId: Int?

    init(focusWishId: String? = nil, filter: PlaceMapFilter = .want) {
        _viewModel = State(initialValue: PlaceMapScreenViewModel(config: .init(focusWishId: focusWishId, filter: filter)))
    }

    var body: some View {
        Group {
            // 아이패드(regular)는 목록 · 지도를 나란히 (GH-99 R-10)
            if sizeClass == .regular {
                HStack(spacing: 0) {
                    PlaceMapList(
                        wishes: viewModel.state.wishes,
                        filter: viewModel.state.filter,
                        selectedWishId: viewModel.state.selectedWishId,
                        onSelect: { viewModel.send(.selectListWish(wishId: $0)) }
                    )
                    .frame(width: Layout.listWidth)
                    Rectangle()
                        .fill(Color.gray2_5)
                        .frame(width: 1)
                    mapWithOverlays
                }
            } else {
                mapWithOverlays
            }
        }
        .background(Color.gray1)
        .navigationTitle(Strings.PlaceMap.title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { viewModel.send(.onAppear) }
        .trackScreen(viewModel.screenName)
        .onChange(of: viewModel.state.cameraFit, initial: true) { _, fit in
            guard let fit, fit.id != appliedFitId else { return }
            appliedFitId = fit.id
            fitAllPins()
        }
        .onChange(of: viewModel.state.cameraFocus, initial: true) { _, focus in
            guard let focus, let coordinate = viewModel.state.wishes.first(where: { $0.id == focus.wishId })?.placeCoordinate else { return }
            withAnimation(.easeInOut(duration: 0.4)) {
                position = .camera(MapCamera(centerCoordinate: coordinate, distance: Layout.focusDistance))
            }
        }
        .onChange(of: viewModel.route) { _, route in
            handle(route)
        }
    }

    private var mapWithOverlays: some View {
        ZStack {
            map
            overlays
        }
    }

    private var map: some View {
        Map(position: $position, selection: selectionBinding) {
            ForEach(viewModel.state.wishes, id: \.id) { wish in
                if let coordinate = wish.placeCoordinate {
                    Annotation(wish.title, coordinate: coordinate, anchor: .bottom) {
                        pin(for: wish)
                            .zIndex(wish.id == viewModel.state.selectedWishId ? 1 : 0)
                    }
                    .annotationTitles(.hidden)
                    .tag(wish.id)
                }
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
    }

    @ViewBuilder
    private func pin(for wish: Wish) -> some View {
        let isSelected = wish.id == viewModel.state.selectedWishId
        switch viewModel.state.filter {
        case .want:
            EmojiPin(emoji: wish.emoji, isSelected: isSelected)
        case .visited:
            StampPin(emoji: wish.emoji, isSelected: isSelected, tiltDegrees: VisitedStamp.tiltDegrees(wishId: wish.id))
        }
    }

    private var overlays: some View {
        VStack(alignment: .leading, spacing: 0) {
            PlaceMapFilterTrack(selected: viewModel.state.filter) { viewModel.send(.selectFilter($0)) }
                .padding(.top, 12)
            HStack {
                if viewModel.state.count > 0 {
                    countBadge
                }
                Spacer()
            }
            .padding(.top, 10)
            Spacer()
            if let wish = viewModel.state.selectedWish {
                selectedCard(wish)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .padding(.bottom, 16)
            }
        }
        .padding(.horizontal, Layout.horizontalInset)
        .overlay {
            if viewModel.state.isEmpty {
                Text(viewModel.state.filter == .visited ? Strings.PlaceMap.visitedEmpty : Strings.PlaceMap.empty)
                    .font(.appleMedium(size: 15))
                    .foregroundStyle(Color.gray5)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 14)
                    .background(Color.gray1, in: RoundedRectangle(cornerRadius: 12))
                    .padding(.horizontal, Layout.horizontalInset)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: viewModel.state.selectedWishId)
    }

    @ViewBuilder
    private func selectedCard(_ wish: Wish) -> some View {
        switch viewModel.state.filter {
        case .want:
            PlaceMapWishCard(wish: wish, ddayStyle: DdayBadgeStyle(wish: wish)) {
                viewModel.send(.tapCard)
            }
        case .visited:
            PlaceMapVisitedCard(wish: wish) {
                viewModel.send(.tapCard)
            }
        }
    }

    /// "가고 싶은 곳 n곳" / "다녀온 곳 n곳" — 숫자만 Bold seep-blue (GH-170 R-8)
    private var countBadge: some View {
        countText
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Color.gray1, in: Capsule())
            .accessibilityLabel(Text(verbatim: countString))
    }

    private var countString: String {
        let count = viewModel.state.count
        switch viewModel.state.filter {
        case .want: return Strings.PlaceMap.countFormat(count)
        case .visited: return Strings.PlaceMap.visitedCountFormat(count)
        }
    }

    private var countText: Text {
        let count = viewModel.state.count
        let text = countString
        let normal: (String) -> Text = { Text(verbatim: $0).font(.appleMedium(size: 14)).foregroundStyle(Color.gray5) }
        guard let range = text.range(of: "\(count)", options: .backwards) else { return normal(text) }
        return normal(String(text[..<range.lowerBound]))
            + Text(verbatim: "\(count)").font(.appleBold(size: 14)).foregroundStyle(Color.seepBlue)
            + normal(String(text[range.upperBound...]))
    }

    private var selectionBinding: Binding<String?> {
        Binding(
            get: { viewModel.state.selectedWishId },
            set: { viewModel.send(.selectPin(wishId: $0)) }
        )
    }

    private func fitAllPins() {
        let coordinates = viewModel.state.wishes.compactMap(\.placeCoordinate)
        guard let region = PlaceMapCamera.region(for: coordinates) else { return }
        position = .region(region)
    }

    // MARK: Route
    private func handle(_ route: PlaceMapScreenViewModel.Route?) {
        guard let route else { return }
        switch route {
        case .wishDetail(let id, let isFinished):
            router.push(.wishDetail(id: id, isFinished: isFinished))
        }
        viewModel.send(.routeHandled)
    }
}

/// 아이패드 목록 열: 핀이 있는 위시. 고른 줄은 seep-blue 테두리, 핀을 고르면 그 줄로 스크롤한다 (GH-99 R-10, TC-11).
/// '다녀온 곳'이면 장소 이름 아래에 이룬 날을 둔다 (GH-170 R-10)
private struct PlaceMapList: View {
    let wishes: [Wish]
    let filter: PlaceMapFilter
    let selectedWishId: String?
    let onSelect: (String) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(wishes, id: \.id) { wish in
                        Button {
                            onSelect(wish.id)
                        } label: {
                            row(wish)
                        }
                        .buttonStyle(.plain)
                        .padSelectionBorder(isSelected: wish.id == selectedWishId)
                        .id(wish.id)
                    }
                }
                .padding(20)
            }
            .onChange(of: selectedWishId) { _, id in
                guard let id else { return }
                withAnimation { proxy.scrollTo(id, anchor: .center) }
            }
        }
        .background(Color.gray2)
    }

    private func row(_ wish: Wish) -> some View {
        HStack(spacing: 12) {
            Text(verbatim: wish.emoji)
                .font(.system(size: 30))
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: wish.title)
                    .font(.appleBold(size: 15))
                    .foregroundStyle(Color.gray5)
                    .lineLimit(1)
                if let placeName = wish.place?.name {
                    Text(verbatim: placeName)
                        .font(.appleRegular(size: 13))
                        .foregroundStyle(Color.gray4)
                        .lineLimit(1)
                }
                if filter == .visited {
                    Text(verbatim: Strings.PlaceMap.visitedDateFormat(
                        DisplayDate.fixed(VisitedStampBook.finishDate(of: wish), pattern: "yy.MM.dd")
                    ))
                    .font(.appleRegular(size: 12))
                    .foregroundStyle(Color.ddayGreenText)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 64)
        .background(Color.gray1, in: RoundedRectangle(cornerRadius: 12))
        .contentShape(RoundedRectangle(cornerRadius: 12))
    }
}

/// '가고 싶은 곳'·'다녀온 곳' 세그먼트 (GH-170 R-8). 작성 화면 카테고리 트랙과 같은 모양:
/// `category-track` 바탕, 선택 칸 `seep-blue`·흰 ExtraBold 14, 비선택 `category-text-off`
private struct PlaceMapFilterTrack: View {
    let selected: PlaceMapFilter
    let onSelect: (PlaceMapFilter) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(PlaceMapFilter.allCases, id: \.self) { filter in
                let isSelected = filter == selected
                Button {
                    onSelect(filter)
                } label: {
                    Text(verbatim: title(filter))
                        .font(isSelected ? .appleExtraBold(size: 14) : .appleMedium(size: 14))
                        .foregroundStyle(isSelected ? Color.onAccent : Color.categoryTextOff)
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(Color.seepBlue)
                                    .shadow(color: .black.opacity(0.15), radius: 1.5, y: 2)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(.horizontal, 6)
        .frame(height: 48)
        .background(Color.categoryTrack, in: Capsule())
        .shadow(color: Color.gray5.opacity(0.08), radius: 6, y: 2)
        .animation(.easeInOut(duration: 0.2), value: selected)
        .sensoryFeedback(.impact(weight: .light), trigger: selected)
    }

    private func title(_ filter: PlaceMapFilter) -> String {
        switch filter {
        case .want: return Strings.PlaceMap.Filter.want
        case .visited: return Strings.PlaceMap.Filter.visited
        }
    }
}
