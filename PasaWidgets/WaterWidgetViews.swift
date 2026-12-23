import AppIntents
import SwiftUI
import WidgetKit

struct WaterWidgetView: View {
    @Environment(\.widgetFamily) private var family

    let entry: WaterTimelineEntry

    var body: some View {
        content
            // Widgets can't scroll, so larger text stops growing here.
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .containerBackground(Color.pasaCard, for: .widget)
    }

    @ViewBuilder
    private var content: some View {
        switch entry.state {
        case .ready(let progress):
            switch family {
            case .systemMedium: MediumWaterView(progress: progress)
            case .accessoryCircular: CircularWaterView(progress: progress)
            case .accessoryRectangular: RectangularWaterView(progress: progress)
            default: SmallWaterView(progress: progress)
            }
        case .disabled:
            WaterMessageView(message: "Turn on water in Pasa's Settings", family: family)
        case .noSnapshot:
            WaterMessageView(message: "Open Pasa to start", family: family)
        }
    }
}

extension WaterProgress {
    fileprivate func number(_ milliliters: Double) -> String {
        WaterVolume.numberText(milliliters: milliliters, units: units)
    }

    fileprivate var spoken: String {
        "Water, \(WaterVolume.spokenText(milliliters: total, units: units)) of \(WaterVolume.spokenText(milliliters: target, units: units))"
    }

    /// Compared as shown, so a total that reads as the target never reads as short.
    fileprivate var remaining: Int {
        WaterVolume.displayValue(milliliters: target, units: units)
            - WaterVolume.displayValue(milliliters: total, units: units)
    }
}

/// The glass in color, or in the system's foreground where widgets are tinted or vibrant.
private struct ProgressGlass: View {
    @Environment(\.widgetRenderingMode) private var renderingMode

    let fraction: Double

    var body: some View {
        WaterGlass(
            fraction: fraction,
            color: renderingMode == .fullColor ? .pasaWater : .primary,
            emptyOpacity: renderingMode == .fullColor ? 0.15 : 0.25
        )
    }
}

private struct LogButton: View {
    @Environment(\.widgetRenderingMode) private var renderingMode

    let title: String
    let amount: Double
    let units: BodyUnits
    let isFilled: Bool

    var body: some View {
        // A solid capsule would swallow its label once the system tints both.
        let fullColor = renderingMode == .fullColor
        let background = fullColor
            ? Color.pasaWater.opacity(isFilled ? 1 : 0.11)
            : Color.primary.opacity(isFilled ? 0.25 : 0.12)
        let foreground = fullColor ? (isFilled ? Color.pasaOnAccent : Color.pasaWater) : Color.primary

        Button(intent: LogWaterIntent(milliliters: amount)) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .fontDesign(.rounded)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(foreground)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: 36)
                .background(background, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Log \(WaterVolume.spokenText(milliliters: amount, units: units)) of water")
    }
}

struct SmallWaterView: View {
    let progress: WaterProgress

    var body: some View {
        VStack(spacing: 8) {
            HStack(alignment: .top, spacing: 6) {
                ProgressGlass(fraction: progress.fraction)
                    .frame(maxHeight: 68)
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(progress.number(progress.total))
                        .font(.title2.weight(.semibold))
                        .fontDesign(.rounded)
                        .contentTransition(.numericText(value: progress.total))
                        .widgetAccentable()
                    Text("of \(WaterVolume.text(milliliters: progress.target, units: progress.units))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .layoutPriority(1)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(progress.spoken)
            Spacer(minLength: 0)
            if let amount = progress.quickAmounts.first {
                LogButton(
                    title: "+ \(WaterVolume.text(milliliters: amount, units: progress.units))",
                    amount: amount,
                    units: progress.units,
                    isFilled: true
                )
            }
        }
    }
}

struct MediumWaterView: View {
    let progress: WaterProgress

    var body: some View {
        HStack(spacing: 18) {
            ProgressGlass(fraction: progress.fraction)
                .frame(maxHeight: 114)
            VStack(alignment: .leading, spacing: 2) {
                VStack(alignment: .leading, spacing: 2) {
                    (Text(progress.number(progress.total))
                        + Text(" \(WaterVolume.unit(progress.units))").foregroundStyle(.secondary))
                        .font(.title2.weight(.semibold))
                        .fontDesign(.rounded)
                        .contentTransition(.numericText(value: progress.total))
                        .widgetAccentable()
                    if progress.remaining > 0 {
                        Text("\(progress.remaining.formatted()) left today")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Target reached")
                            .font(.caption)
                            .foregroundStyle(Color.pasaWater)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(progress.spoken)
                HStack(spacing: 8) {
                    ForEach(Array(progress.quickAmounts.prefix(2).enumerated()), id: \.offset) { index, amount in
                        LogButton(
                            title: "+ \(progress.number(amount))",
                            amount: amount,
                            units: progress.units,
                            isFilled: index == 0
                        )
                    }
                }
                .padding(.top, 10)
            }
        }
    }
}

struct RectangularWaterView: View {
    let progress: WaterProgress

    var body: some View {
        HStack(spacing: 8) {
            ProgressGlass(fraction: progress.fraction)
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 0) {
                Text("Water")
                    .font(.headline)
                    .widgetAccentable()
                Text("\(progress.number(progress.total)) of \(WaterVolume.text(milliliters: progress.target, units: progress.units))")
                    .contentTransition(.numericText(value: progress.total))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(progress.spoken)
    }
}

struct CircularWaterView: View {
    let progress: WaterProgress

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            ProgressGlass(fraction: progress.fraction)
                .padding(10)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(progress.spoken)
    }
}

/// Water off, or nothing published yet. A tap opens the app.
struct WaterMessageView: View {
    let message: String
    let family: WidgetFamily

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "drop")
                    .font(.title2)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(message)
        case .accessoryRectangular:
            Text(message)
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
        default:
            VStack(spacing: 8) {
                Image(systemName: "drop.fill")
                    .font(.title2)
                    .foregroundStyle(Color.pasaWater)
                    .widgetAccentable()
                    .accessibilityHidden(true)
                Text(message)
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
            }
        }
    }
}
