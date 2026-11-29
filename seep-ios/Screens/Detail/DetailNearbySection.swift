import SwiftUI

/// 상세 "가는 김에" 섹션 (GH-134 R-1~R-6, R-10): 제목 + 전체 개수 + "지도에서 보기",
/// 가로로 넘기는 카드 캐러셀(다음 카드가 살짝 보이게), 아래 안내 한 줄.
/// 캐러셀은 문서 좌우 여백 24를 콘텐츠 여백으로 두고 기둥 끝까지 스크롤한다
struct DetailNearbySection: View {
    private enum Layout {
        static let horizontalInset: CGFloat = 24
        static let cardSpacing: CGFloat = 10
    }

    let nearby: DetailNearbyViewModel

    var body: some View {
        DocumentSection(
            title: Strings.Detail.Nearby.title,
            count: "\(nearby.state.totalCount)",
            actionTitle: Strings.Detail.Nearby.map,
            action: { nearby.send(.tapMap) }
        ) {
            VStack(alignment: .leading, spacing: 10) {
                carousel
                Text(verbatim: nearby.caption)
                    .font(.appleRegular(size: 12))
                    .foregroundStyle(Color.gray4)
            }
        }
    }

    private var carousel: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: Layout.cardSpacing) {
                ForEach(nearby.state.items) { item in
                    NearbyWishCard(
                        item: item,
                        distance: nearby.distanceLabel(item),
                        thumbnail: nearby.thumbnails[item.id],
                        onNeedThumbnail: { nearby.send(.loadThumbnail(wishId: item.id, maxPixelSize: $0)) },
                        onTap: { nearby.send(.tapCard(id: item.id)) }
                    )
                }
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .contentMargins(.horizontal, Layout.horizontalInset, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .onScrollPhaseChange { _, phase in
            // 사용자가 직접 끌 때만 센다 (TC-12)
            if phase == .interacting {
                nearby.send(.scroll)
            }
        }
        // 문서 좌우 여백을 넘어 기둥 끝까지 스크롤한다 (R-4, R-10)
        .padding(.horizontal, -Layout.horizontalInset)
    }
}

/// "가는 김에" 카드: 썸네일 100(사진 + 이모지 원 28 / `gray2` + 이모지 40) · 제목 SemiBold 14 · 거리 Medium 12 `gray4`.
/// `gray1` 바탕 + `gray2-5` 1pt 테두리, 라운드 12, 그림자 없음. 카드 전체가 버튼 하나다 (R-4, R-5)
private struct NearbyWishCard: View {
    private enum Layout {
        static let width: CGFloat = 148
        static let thumbnailHeight: CGFloat = 100
        static let cornerRadius: CGFloat = 12
        static let emojiSize: CGFloat = 40
        static let emojiCircleSize: CGFloat = 28
        static let emojiCircleFontSize: CGFloat = 16
        /// 세로 사진(3:4)도 aspect fill 로 흐려지지 않게 긴 변을 넉넉히 읽는다 (홈 그리드 `thumbnailScale`과 같음)
        static let thumbnailScale: CGFloat = 4.0 / 3.0
    }

    let item: NearbyWishItem
    let distance: String
    let thumbnail: CGImage?
    let onNeedThumbnail: (Int) -> Void
    let onTap: () -> Void

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 0) {
                thumbnailView
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: item.title)
                        .font(.appleSemiBold(size: 14))
                        .foregroundStyle(Color.gray5)
                        .lineLimit(1)
                    Text(verbatim: distance)
                        .font(.appleMedium(size: 12))
                        .foregroundStyle(Color.gray4)
                        .lineLimit(1)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(width: Layout.width)
            .background(Color.gray1)
            .clipShape(RoundedRectangle(cornerRadius: Layout.cornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: Layout.cornerRadius)
                    .strokeBorder(Color.gray2_5, lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: Layout.cornerRadius))
        }
        .buttonStyle(.plain)
        // VoiceOver: "{제목}, 여기서 {거리}" 버튼 하나 (R-5)
        .accessibilityElement(children: .combine)
        // 사진이 바뀌어 썸네일이 비면 화면에 떠 있는 카드도 다시 요청한다
        .task(id: ThumbnailRequest(fileName: item.photoFileName, isLoaded: thumbnail != nil)) {
            guard item.photoFileName != nil, thumbnail == nil else { return }
            onNeedThumbnail(Int((Layout.width * displayScale * Layout.thumbnailScale).rounded(.up)))
        }
    }

    private struct ThumbnailRequest: Equatable {
        let fileName: String?
        let isLoaded: Bool
    }

    @ViewBuilder
    private var thumbnailView: some View {
        if item.photoFileName != nil {
            Color.gray2
                .frame(height: Layout.thumbnailHeight)
                .overlay {
                    if let thumbnail {
                        Image(decorative: thumbnail, scale: displayScale)
                            .resizable()
                            .scaledToFill()
                            .allowsHitTesting(false)
                            .accessibilityIgnoresInvertColors()
                    }
                }
                .clipped()
                .overlay(alignment: .bottomLeading) {
                    Text(verbatim: item.emoji)
                        .font(.system(size: Layout.emojiCircleFontSize))
                        .frame(width: Layout.emojiCircleSize, height: Layout.emojiCircleSize)
                        .background(Color.gray1, in: Circle())
                        .padding(10)
                        .accessibilityHidden(true)
                }
        } else {
            Color.gray2
                .frame(height: Layout.thumbnailHeight)
                .overlay {
                    Text(verbatim: item.emoji)
                        .font(.system(size: Layout.emojiSize))
                        .accessibilityHidden(true)
                }
        }
    }
}
