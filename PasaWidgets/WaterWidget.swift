import SwiftUI
import WidgetKit

struct WaterWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Water", provider: WaterTimelineProvider()) { entry in
            WaterWidgetView(entry: entry)
        }
        .configurationDisplayName("Water")
        .description("Today's water, with one-tap logging.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

#Preview("Small", as: .systemSmall) {
    WaterWidget()
} timeline: {
    WaterTimelineEntry(date: .now, state: .sample)
    WaterTimelineEntry(date: .now, state: .disabled)
    WaterTimelineEntry(date: .now, state: .noSnapshot)
}

#Preview("Medium", as: .systemMedium) {
    WaterWidget()
} timeline: {
    WaterTimelineEntry(date: .now, state: .sample)
}

#Preview("Rectangular", as: .accessoryRectangular) {
    WaterWidget()
} timeline: {
    WaterTimelineEntry(date: .now, state: .sample)
}

#Preview("Circular", as: .accessoryCircular) {
    WaterWidget()
} timeline: {
    WaterTimelineEntry(date: .now, state: .sample)
}
