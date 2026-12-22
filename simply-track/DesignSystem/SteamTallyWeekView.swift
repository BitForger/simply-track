//
//  SteamTallyWeekView.swift
//  simply-track
//
//  Created by Noah on 12/19/26.
//

import SwiftUI

struct SteamTallyWeekView: View, Animatable {
    /// Totals for the days before today and the real total for today. Today's value here is only used
    /// for the accessibility description; the stroke is drawn from `todayTotal`.
    let dailyTotals: [Double?]
    /// The total drawn for today. This is the animatable value: `Canvas` redraws on every frame from
    /// the interpolated number, so the stroke grows and turns terracotta as it crosses the dashed line.
    var todayTotal: Double
    /// Each day's limit: the daily target plus that day's burn bonus. A stroke is forest within its day's
    /// limit and terracotta over it.
    let dailyLimits: [Double]
    /// Days with at least one entry. A finished day that isn't in here draws as a dot, like a future day.
    let loggedDays: Set<Int>
    let todayIndex: Int
    /// Days before this one with nothing logged draw nothing: Pasa wasn't in use yet.
    let firstTrackedIndex: Int

    init(
        dailyTotals: [Double?],
        todayTotal: Double? = nil,
        dailyLimits: [Double],
        loggedDays: Set<Int>,
        todayIndex: Int,
        firstTrackedIndex: Int = 0
    ) {
        self.dailyTotals = dailyTotals
        let fallback = dailyTotals.indices.contains(todayIndex) ? (dailyTotals[todayIndex] ?? 0) : 0
        self.todayTotal = todayTotal ?? fallback
        self.dailyLimits = dailyLimits
        self.loggedDays = loggedDays
        self.todayIndex = todayIndex
        self.firstTrackedIndex = firstTrackedIndex
    }

    private func limit(for index: Int) -> Double {
        dailyLimits.indices.contains(index) ? dailyLimits[index] : 0
    }

    /// The dashed line marks today's limit, the number on the Today card, and every stroke is scaled to it.
    private var scaleTarget: Double { limit(for: todayIndex) }

    var animatableData: Double {
        get { todayTotal }
        set { todayTotal = newValue }
    }

    private static let dayLetters = ["S", "M", "T", "W", "T", "F", "S"]
    private static let dayCount = 7
    private static let viewHeight: CGFloat = 132
    private static let rimHeight: CGFloat = 9
    private static let strokeWidth: CGFloat = 8
    private static let targetFraction = 0.78

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .caption2) private var letterRowHeight: CGFloat = 16

    private var isAccessibilitySize: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        Group {
            if isAccessibilitySize {
                // The bowl is too shallow for letters at these sizes, so they sit in a row under it.
                VStack(spacing: 6) {
                    bowlCanvas.frame(height: Self.viewHeight)
                    letterRow
                }
            } else {
                ZStack(alignment: .bottom) {
                    bowlCanvas
                    dayLetterRow
                }
                .frame(height: Self.viewHeight)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("This week")
        .accessibilityValue(accessibilityDescription)
    }

    private var bowlCanvas: some View {
        Canvas { context, size in
            drawBowl(in: &context, size: size)
            drawSteam(in: &context, size: size)
        }
    }

    // MARK: - Layout

    /// Where everything sits. At default sizes the bowl is narrow and holds the day letters. At
    /// accessibility sizes it is wide and shallow, so the strokes are far enough apart for large
    /// letters placed under the rim.
    struct Geometry {
        let bowlWidth: CGFloat
        let bowlRadius: CGFloat
        let bowlLeft: CGFloat
        let rimY: CGFloat
        let strokeSpan: CGFloat
        let strokeLeft: CGFloat
        let baseY: CGFloat
        let maxHeight: CGFloat

        init(size: CGSize, isAccessibilitySize: Bool = false) {
            // Capped so a wide card (iPad, landscape) can't push the rim above the 132 pt canvas.
            bowlWidth = min(size.width * (isAccessibilitySize ? 0.90 : 0.52), isAccessibilitySize ? 400 : 224)
            bowlRadius = bowlWidth / 2
            bowlLeft = (size.width - bowlWidth) / 2
            if isAccessibilitySize {
                rimY = size.height - bowlRadius * 0.30
            } else {
                rimY = size.height - SteamTallyWeekView.rimHeight - bowlRadius * 0.55
            }
            strokeSpan = bowlWidth * 0.76
            strokeLeft = (size.width - strokeSpan) / 2
            baseY = rimY - 5
            maxHeight = max(0, baseY - SteamTallyWeekView.strokeWidth / 2)
        }

        func strokeX(for index: Int) -> CGFloat {
            let step = strokeSpan / CGFloat(SteamTallyWeekView.dayCount - 1)
            return strokeLeft + step * CGFloat(index)
        }
    }

    private var letterRow: some View {
        GeometryReader { proxy in
            let geometry = Geometry(size: CGSize(width: proxy.size.width, height: Self.viewHeight), isAccessibilitySize: true)
            ForEach(0..<Self.dayCount, id: \.self) { index in
                Text(Self.dayLetters[index])
                    .font(.caption2)
                    .fontWeight(index == todayIndex ? .semibold : .regular)
                    .foregroundStyle(index == todayIndex ? Color.primary : Color.secondary)
                    .position(x: geometry.strokeX(for: index), y: proxy.size.height / 2)
            }
        }
        .frame(height: letterRowHeight)
        // A caption2 "W" at the largest sizes is wider than the gap between days. VoiceOver reads full
        // day names from the bowl's accessibility value.
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
    }

    private var dayLetterRow: some View {
        GeometryReader { proxy in
            let geometry = Geometry(size: proxy.size)
            ForEach(0..<Self.dayCount, id: \.self) { index in
                Text(Self.dayLetters[index])
                    .font(.caption2)
                    .fontWeight(index == todayIndex ? .semibold : .regular)
                    .foregroundStyle(Color.pasaBowlLabel.opacity(index == todayIndex ? 1 : 0.75))
                    .position(
                        x: geometry.strokeX(for: index),
                        y: geometry.rimY + Self.rimHeight + (proxy.size.height - geometry.rimY - Self.rimHeight) * 0.4
                    )
            }
        }
    }

    // MARK: - Drawing

    private func drawBowl(in context: inout GraphicsContext, size: CGSize) {
        let geometry = Geometry(size: size, isAccessibilitySize: isAccessibilitySize)
        let bowlHeight = size.height - geometry.rimY
        let bowlRect = CGRect(x: geometry.bowlLeft, y: geometry.rimY - bowlHeight, width: geometry.bowlWidth, height: bowlHeight * 2)
        let lowerHalf = CGRect(x: 0, y: geometry.rimY, width: size.width, height: bowlHeight)
        context.drawLayer { layer in
            layer.clip(to: Path(lowerHalf))
            layer.fill(Path(ellipseIn: bowlRect), with: .color(.pasaBowl))
        }
    }

    private func drawSteam(in context: inout GraphicsContext, size: CGSize) {
        let geometry = Geometry(size: size, isAccessibilitySize: isAccessibilitySize)
        let targetY = geometry.baseY - geometry.maxHeight * Self.targetFraction
        var targetLine = Path()
        targetLine.move(to: CGPoint(x: geometry.strokeLeft - 8, y: targetY))
        targetLine.addLine(to: CGPoint(x: geometry.strokeLeft + geometry.strokeSpan + 8, y: targetY))
        context.stroke(
            targetLine,
            with: .color(.secondary),
            style: StrokeStyle(lineWidth: 1, dash: [2, 4])
        )

        for index in 0..<Self.dayCount {
            drawDay(index, in: &context, geometry: geometry, targetY: targetY)
        }

        // Last, so the strokes rise from behind the rim.
        let rimWidth = geometry.bowlWidth + 12
        let rimRect = CGRect(
            x: (size.width - rimWidth) / 2,
            y: geometry.rimY - Self.rimHeight / 2,
            width: rimWidth,
            height: Self.rimHeight
        )
        context.fill(Path(roundedRect: rimRect, cornerRadius: Self.rimHeight / 2), with: .color(.pasaBowlRim))
    }

    private func drawDay(_ index: Int, in context: inout GraphicsContext, geometry: Geometry, targetY: CGFloat) {
        let positionX = geometry.strokeX(for: index)
        let style = StrokeStyle(lineWidth: Self.strokeWidth, lineCap: .round)
        let faint = Color.primary.opacity(0.12)

        if index < firstTrackedIndex, !loggedDays.contains(index) { return }

        let total: Double
        if index == todayIndex {
            total = todayTotal
        } else if index < dailyTotals.count, let past = dailyTotals[index], loggedDays.contains(index) {
            total = past
        } else {
            // Raised a point so most of the dot shows above the rim.
            let dot = CGRect(x: positionX - 3, y: geometry.baseY - 4, width: 6, height: 6)
            context.fill(Path(ellipseIn: dot), with: .color(faint))
            return
        }

        if index == todayIndex {
            context.stroke(strokePath(x: positionX, baseY: geometry.rimY, topY: targetY), with: .color(faint), style: style)
        }

        let height = Self.strokeHeight(total: total, target: scaleTarget, maxHeight: geometry.maxHeight)
        let color: Color = total <= limit(for: index) ? .pasaDaily : .pasaAbove
        context.stroke(
            strokePath(x: positionX, baseY: geometry.rimY, topY: geometry.baseY - height),
            with: .color(color),
            style: style
        )
    }

    private func strokePath(x: CGFloat, baseY: CGFloat, topY: CGFloat) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: x, y: baseY))
        path.addLine(to: CGPoint(x: x, y: topY))
        return path
    }

    static func strokeHeight(total: Double, target: Double, maxHeight: CGFloat) -> CGFloat {
        guard target > 0 else { return 0 }
        let scaled = maxHeight * targetFraction * CGFloat(total / target)
        return max(0, min(maxHeight, scaled))
    }

    // MARK: - Accessibility

    private var accessibilityDescription: String {
        Self.accessibilityDescription(
            dailyTotals: dailyTotals,
            dailyLimits: dailyLimits,
            loggedDays: loggedDays,
            todayIndex: todayIndex,
            firstTrackedIndex: firstTrackedIndex
        )
    }

    /// One phrase per day that has happened: "Tuesday not logged" for a finished day with no entries.
    static func accessibilityDescription(
        dailyTotals: [Double?],
        dailyLimits: [Double],
        loggedDays: Set<Int>,
        todayIndex: Int,
        firstTrackedIndex: Int = 0,
        weekdayNames: [String] = Calendar.gregorianSundayStartWeekdayNames
    ) -> String {
        let descriptions: [String] = (0..<dayCount).compactMap { index in
            guard index < dailyTotals.count, let total = dailyTotals[index] else { return nil }
            if index < firstTrackedIndex, !loggedDays.contains(index) { return nil }
            if index < todayIndex, !loggedDays.contains(index) {
                return "\(weekdayNames[index]) not logged"
            }
            let formattedTotal = total.formatted(.number.precision(.fractionLength(0)))
            var description = "\(weekdayNames[index]) \(formattedTotal) calories"
            let limit = dailyLimits.indices.contains(index) ? dailyLimits[index] : 0
            let difference = total - limit
            if limit > 0, difference > 0 {
                description += ", \(difference.formatted(.number.precision(.fractionLength(0)))) over target"
            }
            return description
        }
        return descriptions.joined(separator: ", ")
    }
}

// MARK: - Weekly Data

extension SteamTallyWeekView {
    /// `totals` is nil for days after today. `loggedDays` holds the indexes (Sunday = 0) of days with an entry.
    static func dailyTotals(
        from entries: [FoodEntry],
        now: Date = .now
    ) -> (totals: [Double?], todayIndex: Int, loggedDays: Set<Int>) {
        let calendar = Calendar.gregorianSundayStart
        let weekStart = CalorieSummaryCalculator.weekRange(for: now, calendar: calendar).start
        let today = calendar.startOfDay(for: now)
        var todayIndex = 0
        var totals: [Double?] = []
        var loggedDays: Set<Int> = []

        for offset in 0..<dayCount {
            guard let day = calendar.date(byAdding: .day, value: offset, to: weekStart) else {
                totals.append(nil)
                continue
            }
            if day > today {
                totals.append(nil)
            } else {
                totals.append(CalorieSummaryCalculator.dailyTotal(from: entries, on: day, calendar: calendar))
                if entries.contains(where: { calendar.isDate($0.consumedAt, inSameDayAs: day) }) {
                    loggedDays.insert(offset)
                }
                todayIndex = offset
            }
        }
        return (totals, todayIndex, loggedDays)
    }
}

#Preview {
    SteamTallyWeekView(
        dailyTotals: [1980, 2240, 1850, 1710, 1240, nil, nil],
        dailyLimits: Array(repeating: 1900, count: 7),
        loggedDays: [0, 1, 2, 3, 4],
        todayIndex: 4
    )
    .padding()
}
