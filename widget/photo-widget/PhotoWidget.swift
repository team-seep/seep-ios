import SwiftUI
import WidgetKit

/// 싶 하나를 골라 사진과 D-day 로 크게 띄우는 위젯 (GH-216)
struct PhotoWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: WidgetKind.photo,
            intent: PhotoWidgetIntent.self,
            provider: PhotoWidgetProvider()
        ) { entry in
            PhotoWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("사진 위젯")
        .description("싶 하나를 골라 사진과 D-day로 크게 띄워요")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabledIfAvailable()
    }
}
