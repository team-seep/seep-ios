import SwiftUI
import WidgetKit

/// 사진 꽉 채움 + 왼쪽 위 뱃지 + 아래 제목 (GH-216 R-2). 상태별 모습은 R-4, R-8, R-9
struct PhotoWidgetEntryView: View {
    let entry: PhotoWidgetEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            switch entry.content {
            case .wish(let item):
                PhotoWidgetWishView(item: item, photo: entry.photo, showsDate: family == .systemMedium)
            case .pickAnother:
                pickAnother
            case .empty:
                if family == .systemMedium {
                    EmptyView()
                } else {
                    smallEmpty
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .widgetURL(entry.content.url)
        .widgetBackground(background)
    }

    /// 중형 빈 상태의 버튼 바탕이 gray1 이라, 빈 상태만 다른 홈 위젯과 같은 gray2 를 쓴다
    private var background: Color {
        entry.content == .empty ? .gray2 : .gray1
    }

    /// 고른 싶을 지우거나 보내줬을 때 (R-9)
    private var pickAnother: some View {
        VStack(spacing: 4) {
            Text(verbatim: "🖼️")
                .font(.system(size: 40))
                .padding(.bottom, 8)
                .accessibilityHidden(true)
            Text(verbatim: Strings.Widget.Photo.pickAnother)
                .font(.appleBold(size: 13))
                .foregroundStyle(Color.gray5)
            Text(verbatim: Strings.Widget.Photo.editHint)
                .font(.appleRegular(size: 11))
                .foregroundStyle(Color.gray4)
        }
        .multilineTextAlignment(.center)
        .minimumScaleFactor(0.8)
        .padding(12)
    }

    /// 소형 빈 상태. 문구는 기존 중형 위젯과 같다 (R-8)
    private var smallEmpty: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: WidgetEmptyCopy.title)
                .font(.appleLight(size: 17))
            Text(verbatim: WidgetEmptyCopy.bold)
                .font(.appleBold(size: 17))
                .widgetAccentable()
        }
        .foregroundStyle(Color.gray5)
        .minimumScaleFactor(0.7)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct PhotoWidgetWishView: View {
    let item: PhotoWidgetItem
    let photo: CGImage?
    let showsDate: Bool

    var body: some View {
        ZStack {
            if let photo {
                // 틴트·투명 홈 화면에서는 위젯 배경이 빠져, 사진을 containerBackground 가 아니라 콘텐츠에 그린다 (R-6)
                Color.clear
                    .overlay {
                        Image(decorative: photo, scale: 1)
                            .resizable()
                            .widgetAccentedRenderingMode(.fullColor)
                            .scaledToFill()
                    }
                    .clipped()
                PhotoScrim()
            } else {
                Text(verbatim: item.emoji)
                    .font(.system(size: 56))
            }
            VStack(alignment: .leading, spacing: 2) {
                PhotoWidgetBadge(badge: item.badge, isOnPhoto: photo != nil)
                Spacer(minLength: 0)
                Text(verbatim: photo == nil ? item.title : "\(item.emoji) \(item.title)")
                    .font(.appleBold(size: 15))
                    .foregroundStyle(photo == nil ? Color.gray5 : Color.onAccent)
                if showsDate, let dateText = item.dateText {
                    Text(verbatim: dateText)
                        .font(.appleMedium(size: 12))
                        .foregroundStyle(photo == nil ? Color.gray4 : Color.onAccent)
                }
            }
            .lineLimit(1)
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: item.accessibilityLabel))
    }
}

private struct PhotoWidgetBadge: View {
    let badge: PhotoWidgetItem.Badge
    let isOnPhoto: Bool
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        Group {
            if renderingMode == .fullColor {
                switch badge {
                case .dday(let style):
                    DdayBadge(style: style, farFutureText: Strings.homeInFarFurture, noDateText: Strings.homeNoDeanline)
                case .finished:
                    label(Strings.Widget.Photo.finished) { Color.tennisGreen }
                }
            } else {
                // 색을 버리는 모드에서 불투명한 뱃지 배경은 글자를 덮는다.
                // 사진 위에서는 어두운 바탕을 이미지로 깔아 밝은 사진에서도 흰 글자가 읽히게 한다 (R-6)
                label(text) {
                    if isOnPhoto {
                        PhotoScrim(style: .solid)
                    } else {
                        Color.onAccent.opacity(0.25)
                    }
                }
            }
        }
        .minimumScaleFactor(0.8)
    }

    private var text: String {
        switch badge {
        case .dday(let style): return style.badgeText
        case .finished: return Strings.Widget.Photo.finished
        }
    }

    /// `DdayBadge`와 같은 크기
    private func label(_ text: String, @ViewBuilder background: () -> some View) -> some View {
        Text(verbatim: text)
            .font(.appleBold(size: 11))
            .foregroundStyle(Color.onAccent)
            .padding(EdgeInsets(top: 3, leading: 6, bottom: 1, trailing: 6))
            .background { background().clipShape(RoundedRectangle(cornerRadius: 4)) }
    }
}
