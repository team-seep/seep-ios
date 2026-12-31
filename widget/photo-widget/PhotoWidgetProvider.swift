import CoreGraphics
import WidgetKit

struct PhotoWidgetEntry: TimelineEntry {
    let date: Date
    let content: PhotoWidgetContent
    var photo: CGImage?

    static var preview: PhotoWidgetEntry {
        let now = Date()
        let wish = Wish(
            emoji: "🌴",
            title: Strings.Widget.Preview.travelWish,
            endDate: Calendar.current.date(byAdding: .day, value: 12, to: now)
        )
        return PhotoWidgetEntry(date: now, content: .wish(PhotoWidgetItem(wish: wish, photoFileName: nil, now: now)))
    }
}

struct PhotoWidgetProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> PhotoWidgetEntry {
        .preview
    }

    /// 위젯 고르기 화면에서는 내 싶으로 보여 주고, 싶이 없으면 예시를 쓴다
    func snapshot(for configuration: PhotoWidgetIntent, in context: Context) async -> PhotoWidgetEntry {
        let entry = makeEntry(choice: configuration.choice)
        return context.isPreview && entry.content == .empty ? .preview : entry
    }

    func timeline(for configuration: PhotoWidgetIntent, in context: Context) async -> Timeline<PhotoWidgetEntry> {
        let entry = makeEntry(choice: configuration.choice)
        // D-n 이 바뀌는 자정에 다시 그린다 (GH-216 R-3)
        return Timeline(entries: [entry], policy: .after(LockScreenDdayPicker.nextRefreshDate(after: entry.date)))
    }

    private func makeEntry(choice: PhotoWidgetChoice) -> PhotoWidgetEntry {
        let now = Date()
        let store = WidgetPhotoStore.shared
        let content = PhotoWidgetContentBuilder(
            repository: WidgetWishRepositoryImpl(),
            hasCopy: store.contains,
            isLocked: SharedAppLock.shared.isEnabled,
            now: now
        ).content(for: choice)
        var photo: CGImage?
        if case .wish(let item) = content {
            photo = item.photoFileName.flatMap(store.image)
        }
        return PhotoWidgetEntry(date: now, content: content, photo: photo)
    }
}
