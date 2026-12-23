import Foundation
import WidgetKit

/// Today's water as a widget shows it. Volumes are millilitres.
nonisolated struct WaterProgress {
    var total: Double
    var target: Double
    var units: BodyUnits
    var quickAmounts: [Double]

    var fraction: Double { min(max(total / max(target, 1), 0), 1) }
}

nonisolated enum WaterWidgetState {
    case noSnapshot
    case disabled
    case ready(WaterProgress)

    static let sample = WaterWidgetState.ready(
        WaterProgress(total: 1_250, target: 2_900, units: .metric, quickAmounts: [250, 500])
    )
}

nonisolated struct WaterTimelineEntry: TimelineEntry {
    let date: Date
    let state: WaterWidgetState
}

nonisolated struct WaterTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> WaterTimelineEntry {
        WaterTimelineEntry(date: .now, state: .sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (WaterTimelineEntry) -> Void) {
        let entry = entries(at: [.now])[0]
        // The widget gallery shows a filled glass rather than a message.
        if context.isPreview, case .ready = entry.state {
            completion(entry)
        } else {
            completion(context.isPreview ? placeholder(in: context) : entry)
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WaterTimelineEntry>) -> Void) {
        let now = Date.now
        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))
        completion(Timeline(entries: entries(at: [now] + [tomorrow].compactMap(\.self)), policy: .atEnd))
    }

    private func entries(at dates: [Date]) -> [WaterTimelineEntry] {
        let store = WaterWidgetStore.shared
        // The inbox is read first: the app counts a log in the snapshot before removing its file, so this
        // order can't miss one.
        let pending = store.inbox.pending()
        let snapshot = store.snapshot()

        return dates.map { date in
            guard let snapshot else { return WaterTimelineEntry(date: date, state: .noSnapshot) }
            guard snapshot.isEnabled else { return WaterTimelineEntry(date: date, state: .disabled) }
            let progress = WaterProgress(
                total: snapshot.displayTotal(pending: pending, now: date),
                target: snapshot.displayTarget(now: date),
                units: snapshot.units,
                quickAmounts: snapshot.quickAmounts
            )
            return WaterTimelineEntry(date: date, state: .ready(progress))
        }
    }
}
