import SwiftUI
import SwiftData

struct HomeDashboardView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query private var profiles: [UserProfile]

    /// What the bowl last drew for today, so a new total can grow from it when Home is next on screen.
    @State private var displayedTodayTotal: Double?
    @State private var displayedDay: Date?
    @State private var isOnScreen = false
    @State private var strokeAnimation: Animation?

    let entries: [FoodEntry]
    let includeActiveCaloriesInMax: Bool
    let dailyActiveCaloriesBurned: Double
    let weeklyActiveCaloriesBurned: Double
    let activeCaloriesFallbackMessage: String
    let syncPhase: HealthSyncPhase
    let lastSyncedAt: Date?
    let lastSyncError: String?
    let hasCompletedQuickStart: Bool
    let onOpenQuickStart: () -> Void
    let onSyncNow: () async -> Void
    let onAllowHealthAccess: () async -> Void

    private var profile: UserProfile {
        if let existing = profiles.first {
            return existing
        }

        let fallbackProfile = UserProfile()
        modelContext.insert(fallbackProfile)
        return fallbackProfile
    }

    private var todayCalories: Double {
        CalorieSummaryCalculator.dailyTotal(from: entries, on: .now)
    }

    private var weeklyCalories: Double {
        CalorieSummaryCalculator.weeklyTotal(from: entries, around: .now)
    }

    private var burnAdjustmentMultiplier: Double {
        profile.nutritionGoal == .loseWeight ? 0.8 : 1.0
    }

    private var baseDailyTarget: Double {
        profile.dailyCalorieTarget
    }

    private var baseWeeklyTarget: Double {
        profile.weeklyCalorieTarget
    }

    private var adjustedDailyBonus: Double {
        includeActiveCaloriesInMax ? (dailyActiveCaloriesBurned * burnAdjustmentMultiplier) : 0
    }

    private var adjustedWeeklyBonus: Double {
        includeActiveCaloriesInMax ? (weeklyActiveCaloriesBurned * burnAdjustmentMultiplier) : 0
    }

    private var dailyTarget: Double {
        baseDailyTarget + adjustedDailyBonus
    }

    private var weeklyTarget: Double {
        baseWeeklyTarget + adjustedWeeklyBonus
    }

    private var weekLoggedDays: Int {
        StreakCalculator.weekLoggedDays(entries: entries, around: .now)
    }

    private var currentStreakDays: Int {
        StreakCalculator.currentDailyLoggingStreak(entries: entries)
    }

    var body: some View {
        List {
            if !hasCompletedQuickStart {
                Section("Quick Start") {
                    Text("Finish the 3-step privacy setup when you are ready.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .pasaRowBackground()
                    Button("Open Quick Start") {
                        onOpenQuickStart()
                    }
                    .pasaRowBackground()
                }
            }

            Section("Today") {
                dailyCard
                    .pasaRowBackground()
            }

            Section("Week") {
                weeklyCard
                    .pasaRowBackground()
            }

            Section {
                consistencyRows
            } header: {
                Text("Consistency")
            } footer: {
                Text("Weekly adherence matters as much as daily precision.")
            }

            Section {
                metabolismRows
            } header: {
                Text("Targets")
            } footer: {
                adjustedMaxFooter
            }

            Section("Sync") {
                NavigationLink {
                    SyncDetailsView(
                        phase: syncPhase,
                        lastSyncedAt: lastSyncedAt,
                        lastError: lastSyncError,
                        entries: entries,
                        includeActiveCaloriesInMax: includeActiveCaloriesInMax,
                        dailyActiveCaloriesBurned: dailyActiveCaloriesBurned,
                        weeklyActiveCaloriesBurned: weeklyActiveCaloriesBurned,
                        activeCaloriesFallbackMessage: activeCaloriesFallbackMessage,
                        onSyncNow: onSyncNow,
                        onAllowHealthAccess: onAllowHealthAccess
                    )
                } label: {
                    LabeledContent {
                        Text(SyncStatusFormatter.homeValue(for: syncPhase, now: .now))
                            .foregroundStyle(.secondary)
                    } label: {
                        Label {
                            Text("Apple Health")
                        } icon: {
                            SyncPhaseIcon(phase: syncPhase)
                        }
                    }
                }
                .pasaRowBackground()
            }
        }
        .pasaListBackground()
        .navigationTitle("Pasa")
        .onAppear {
            isOnScreen = true
            syncDisplayedToday()
        }
        .onDisappear { isOnScreen = false }
        .onChange(of: todayCalories) { _, _ in
            // Off screen, keep the old value so the stroke grows the next time Home appears.
            if isOnScreen { syncDisplayedToday() }
        }
    }

    /// Moves the bowl's today stroke to today's real total, with the motion `TodayStrokeAnimation` picks.
    private func syncDisplayedToday() {
        let now = Date.now
        let target = todayCalories
        let plan = TodayStrokeAnimation.plan(
            lastShown: displayedTodayTotal,
            lastShownDay: displayedDay,
            current: target,
            today: now,
            reduceMotion: reduceMotion
        )
        // The animation is read by `.animation(_:value:)` on the bowl when `displayedTodayTotal` changes,
        // which also works when this runs inside the tab's first-appearance update.
        switch plan {
        case .none: strokeAnimation = nil
        case .grow: strokeAnimation = .easeOut(duration: 0.5).delay(0.15)
        case .crossfade: strokeAnimation = .easeInOut(duration: 0.2)
        }
        displayedTodayTotal = target
        displayedDay = Calendar.current.startOfDay(for: now)
    }

    private func totalsText(total: Double, target: Double) -> some View {
        (Text(Int(total).formatted())
            + Text(" / \(Int(target).formatted()) cal").foregroundStyle(.secondary))
            .font(.title3.weight(.semibold))
            .fontDesign(.rounded)
            .contentTransition(.numericText(value: total))
            .animation(reduceMotion ? nil : .default, value: total)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var dailyCard: some View {
        let progress = max(0, min(1, todayCalories / max(dailyTarget, 1)))
        let remaining = dailyTarget - todayCalories
        return VStack(alignment: .leading, spacing: 8) {
            totalsText(total: todayCalories, target: dailyTarget)
            ProgressView(value: progress)
                .tint(todayCalories > dailyTarget ? Color.pasaAbove : Color.pasaDaily)
            if includeActiveCaloriesInMax {
                Text("Base \(Int(baseDailyTarget)) + bonus \(Int(adjustedDailyBonus.rounded())) (\(Int((burnAdjustmentMultiplier * 100).rounded()))% of \(Int(dailyActiveCaloriesBurned.rounded())) burned)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if remaining >= 0 {
                Text("Daily progress · \(Int(remaining).formatted()) left")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("Daily progress · \(Int(-remaining).formatted()) over")
                    .font(.caption)
                    .foregroundStyle(Color.pasaAbove)
            }
        }
    }

    private var weeklyCard: some View {
        let status = CalorieSummaryCalculator.weeklyStatus(total: weeklyCalories, target: weeklyTarget)
        let weekRange = CalorieSummaryCalculator.weekRange(for: .now)
        let remaining = CalorieSummaryCalculator.remainingWeeklyCalories(total: weeklyCalories, target: weeklyTarget)
        let week = SteamTallyWeekView.dailyTotals(from: entries, now: .now)

        return VStack(alignment: .leading, spacing: 8) {
            // At accessibility sizes the status moves to its own line instead of squeezing the totals.
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
            layout {
                totalsText(total: weeklyCalories, target: weeklyTarget)
                if !dynamicTypeSize.isAccessibilitySize { Spacer() }
                Text(weeklyStatusText(status))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(weeklyStatusColor(status))
                    .fixedSize(horizontal: false, vertical: true)
            }
            bowl(week: week)
            if includeActiveCaloriesInMax {
                Text("Base \(Int(baseWeeklyTarget)) + bonus \(Int(adjustedWeeklyBonus.rounded())) (\(Int((burnAdjustmentMultiplier * 100).rounded()))% of \(Int(weeklyActiveCaloriesBurned.rounded())) burned this week)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text("\(weekRange.start, format: .dateTime.month(.abbreviated).day()) – \(weekRange.end.addingTimeInterval(-1), format: .dateTime.month(.abbreviated).day()) · Remaining this week: \(Int(remaining).formatted()) cal")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func bowl(week: (totals: [Double?], todayIndex: Int)) -> some View {
        let shown = displayedTodayTotal ?? todayCalories
        let view = SteamTallyWeekView(
            dailyTotals: week.totals,
            todayTotal: shown,
            dailyTarget: dailyTarget,
            todayIndex: week.todayIndex
        )
        if reduceMotion {
            // A new id swaps the view, so the stroke fades to its new height instead of growing.
            ZStack {
                view
                    .id(Int(shown.rounded()))
                    .transition(.opacity)
            }
            .animation(strokeAnimation, value: shown)
        } else {
            view
                .animation(strokeAnimation, value: shown)
        }
    }

    @ViewBuilder
    private var consistencyRows: some View {
        LabeledContent {
            Text("\(currentStreakDays) day\(currentStreakDays == 1 ? "" : "s")")
        } label: {
            Label {
                Text("Current streak")
            } icon: {
                Image(systemName: "flame.fill")
                    .foregroundStyle(Color.pasaAbove)
            }
        }
        .pasaRowBackground()

        LabeledContent {
            Text("\(weekLoggedDays) of 7 days")
        } label: {
            Label {
                Text("Logged this week")
            } icon: {
                Image(systemName: "calendar")
                    .foregroundStyle(Color.pasaDaily)
            }
        }
        .pasaRowBackground()
    }

    @ViewBuilder
    private var metabolismRows: some View {
        LabeledContent {
            Text("\(Int(profile.estimatedBMR()).formatted()) cal/day")
        } label: {
            Label {
                Text("Estimated BMR")
            } icon: {
                Image(systemName: "bolt.fill")
                    .foregroundStyle(Color.pasaBelow)
            }
        }
        .pasaRowBackground()

        LabeledContent {
            Text("\(Int(profile.estimatedTDEE()).formatted()) cal/day")
        } label: {
            Label {
                Text("Estimated TDEE")
            } icon: {
                Image(systemName: "flame")
                    .foregroundStyle(Color.pasaBelow)
            }
        }
        .pasaRowBackground()

        if includeActiveCaloriesInMax && !activeCaloriesFallbackMessage.isEmpty {
            Text(activeCaloriesFallbackMessage)
                .font(.caption)
                .foregroundStyle(Color.pasaBelow)
                .pasaRowBackground()
        }
    }

    private var adjustedMaxFooter: some View {
        Group {
            if includeActiveCaloriesInMax {
                Text("Adjusted max uses base + \(Int((burnAdjustmentMultiplier * 100).rounded()))% of active calories burned so far.")
            } else {
                Text("Adjusted max is off. Daily/weekly max uses your base targets only.")
            }
        }
    }

    private func weeklyStatusText(_ status: WeeklyAggregateStatus) -> String {
        switch status {
        case .onTrack:
            return "On track this week"
        case .aboveTarget:
            return "Above weekly target"
        case .belowTarget:
            return "Below weekly target"
        }
    }

    private func weeklyStatusColor(_ status: WeeklyAggregateStatus) -> Color {
        switch status {
        case .onTrack:
            return Color.pasaDaily
        case .aboveTarget:
            return Color.pasaAbove
        case .belowTarget:
            return Color.pasaBelow
        }
    }
}
