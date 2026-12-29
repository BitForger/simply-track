import SwiftUI
import SwiftData

struct HomeDashboardView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @Query private var profiles: [UserProfile]

    /// What the bowl last drew for today, so a new total can grow from it when Home is next on screen.
    @State private var displayedTodayTotal: Double?
    @State private var displayedDay: Date?
    @State private var isOnScreen = false
    @State private var strokeAnimation: Animation?
    /// A snapshot, refreshed on appear, when the app becomes active and when entries change while it's empty.
    @State private var recentFoods: [FoodSuggestion] = []
    @State private var lastLogged: LoggedEntryNotice?
    @State private var lastLoggedWater: LoggedEntryNotice?
    @State private var showingWaterAmount = false
    @AppStorage(BodyUnits.defaultsKey) private var storedUnits = ""
    @AppStorage(DayWeather.defaultsKey) private var weatherData: Data?
    @AppStorage(FirstUseDay.defaultsKey) private var firstUseDay: Double = 0
    @AppStorage(OnboardingGate.startingTargetKey) private var skippedSetup = false
    @AppStorage(OnboardingGate.asksForBodyKey) private var asksForBody = false

    let entries: [FoodEntry]
    let includeActiveCaloriesInMax: Bool
    let dailyActiveCaloriesBurned: Double
    let weeklyActiveCaloriesBurned: Double
    /// Active calories for each day of this week, Sunday first. Each day is judged against its own bonus.
    let weeklyActiveCaloriesByDay: [Double]
    let activeCaloriesFallbackMessage: String
    let syncPhase: HealthSyncPhase
    let lastSyncedAt: Date?
    let lastSyncError: String?
    let onPersonalizeTarget: () -> Void
    let onAddEntry: () -> Void
    let savesNewFoodsByDefault: Bool
    let onLog: (AddFoodEntryPayload) -> UUID
    let onUndoLog: (UUID) -> Void
    let onSyncNow: () async -> Void
    let onAllowHealthAccess: () async -> Void
    let waterEntries: [WaterEntry]
    /// The day whose water is shown.
    let today: Date
    let onLogWater: (Double, Date) -> UUID
    let onUndoWater: (UUID) -> Void

    private var units: BodyUnits { BodyUnits.resolve(storedUnits) }

    /// The stand-in is never saved; it only covers the moment before a profile exists.
    private var profile: UserProfile {
        ProfileStore.best(in: profiles) ?? UserProfile(
            dailyCalorieTarget: ProfileStore.startingDailyTarget,
            weeklyCalorieTarget: ProfileStore.startingWeeklyTarget,
            useHealthSync: false
        )
    }

    /// Setup was skipped and the placeholder is still in place, so there's nothing personal to show yet.
    private var showsStartingTarget: Bool {
        skippedSetup
            && ProfileStore.hasDefaultBody(profile)
            && profile.dailyCalorieTarget == ProfileStore.startingDailyTarget
    }

    /// Restored targets, with the body details still to be entered on this device.
    private var lacksBodyDetails: Bool {
        showsStartingTarget || (asksForBody && ProfileStore.hasDefaultBody(profile))
    }

    private var firstTrackedIndex: Int {
        FirstUseDay.trackedIndex(firstUseDay: firstUseDay)
    }

    private var todayCalories: Double {
        CalorieSummaryCalculator.dailyTotal(from: entries, on: .now)
    }

    private var weeklyCalories: Double {
        CalorieSummaryCalculator.weeklyTotal(from: entries, around: .now)
    }

    private var burnAdjustmentMultiplier: Double {
        profile.nutritionGoal.burnMultiplier
    }

    private var baseDailyTarget: Double {
        profile.dailyCalorieTarget
    }

    private var baseWeeklyTarget: Double {
        profile.weeklyCalorieTarget
    }

    private var adjustedDailyBonus: Double {
        dailyTarget - baseDailyTarget
    }

    private var adjustedWeeklyBonus: Double {
        includeActiveCaloriesInMax ? (weeklyActiveCaloriesBurned * burnAdjustmentMultiplier) : 0
    }

    private var dailyTarget: Double {
        CalorieSummaryCalculator.dailyLimit(
            target: baseDailyTarget,
            goal: profile.nutritionGoal,
            activeCalories: dailyActiveCaloriesBurned,
            includesActiveCalories: includeActiveCaloriesInMax
        )
    }

    private var weeklyTarget: Double {
        baseWeeklyTarget + adjustedWeeklyBonus
    }

    /// This week's totals and logged days, with each finished day judged against its own limit.
    private var weekData: (totals: [Double?], todayIndex: Int, loggedDays: Set<Int>) {
        SteamTallyWeekView.dailyTotals(from: entries, now: .now)
    }

    /// The burn bonus earned on each day, Sunday first. Zero when Adjusted max is off.
    private var dayBonuses: [Double] {
        (0..<7).map { index in
            guard includeActiveCaloriesInMax, weeklyActiveCaloriesByDay.indices.contains(index) else { return 0 }
            return weeklyActiveCaloriesByDay[index] * burnAdjustmentMultiplier
        }
    }

    private func consistency(for week: (totals: [Double?], todayIndex: Int, loggedDays: Set<Int>)) -> WeekConsistency {
        WeekConsistencyCalculator.summarize(
            dayTotals: week.totals.map { $0 ?? 0 },
            loggedDays: week.loggedDays,
            todayIndex: week.todayIndex,
            dailyTarget: baseDailyTarget,
            weeklyTarget: baseWeeklyTarget,
            dayBonuses: dayBonuses,
            firstTrackedIndex: firstTrackedIndex
        )
    }

    private var weekLoggedDays: Int {
        StreakCalculator.weekLoggedDays(entries: entries, around: .now)
    }

    private var currentStreakDays: Int {
        StreakCalculator.currentDailyLoggingStreak(entries: entries)
    }

    /// Nil while water isn't tracked, which hides the row in Sync details.
    private var healthWaterToday: Int? {
        guard profile.tracksWater else { return nil }
        return WaterTargetCalculator.entries(waterEntries, on: .now).filter { $0.source == FoodEntrySource.healthKit }.count
    }

    var body: some View {
        List {
            let week = weekData
            let summary = consistency(for: week)

            Section("Today") {
                dailyCard(week: week, summary: summary)
                    .pasaRowBackground()
            }
            .listSectionSpacing(QuickLogLayout.sectionSpacing)

            Section {
                RecentFoodChips(recents: recentFoods, onLog: logRecent, onLogMeal: onAddEntry)
            }
            .listSectionSpacing(QuickLogLayout.sectionSpacing)

            if let lastLogged {
                Section {
                    LoggedEntryRow(notice: lastLogged, onUndo: undoLastLog)
                }
                .listSectionSpacing(QuickLogLayout.sectionSpacing)
            }

            if profile.tracksWater {
                waterSection
            }

            Section("Week") {
                weekRows(summary: summary, todayIndex: week.todayIndex)
            }

            Section {
                consistencyRows(summary: summary)
            } header: {
                Text("Consistency")
            } footer: {
                Text("Steady days add up. Pasa only flags the week if it's heading over.")
            }

            Section {
                metabolismRows
            } header: {
                Text("Targets")
            } footer: {
                adjustedMaxFooter
            }

            if HealthKitService.isHealthDataAvailable {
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
                            onAllowHealthAccess: onAllowHealthAccess,
                            healthWaterToday: healthWaterToday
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
        }
        .pasaListBackground()
        .navigationTitle("Pasa")
        .sheet(isPresented: $showingWaterAmount) {
            WaterAmountSheet(units: units, onSave: logWater)
                .tint(.accentColor)
        }
        .onAppear {
            isOnScreen = true
            syncDisplayedToday()
            refreshRecents()
        }
        .onDisappear {
            isOnScreen = false
            lastLogged = nil
            lastLoggedWater = nil
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refreshRecents() }
        }
        .onChange(of: entries.count) { _, _ in
            if recentFoods.isEmpty { refreshRecents() }
            if let lastLogged, !entries.contains(where: { $0.id == lastLogged.entryID }) {
                self.lastLogged = nil
            }
        }
        .onChange(of: waterEntries.count) { _, _ in
            if let lastLoggedWater, !waterEntries.contains(where: { $0.id == lastLoggedWater.entryID }) {
                self.lastLoggedWater = nil
            }
        }
        .onChange(of: todayCalories) { _, _ in
            // Off screen, keep the old value so the stroke grows the next time Home appears.
            if isOnScreen { syncDisplayedToday() }
        }
    }

    private func refreshRecents() {
        recentFoods = FoodSuggestionService.recents(from: entries, now: .now)
    }

    private func logRecent(_ food: FoodSuggestion) {
        let payload = food.payload(consumedAt: .now, saveToCatalog: savesNewFoodsByDefault)
        let id = onLog(payload)
        withAnimation {
            lastLogged = LoggedEntryNotice(entryID: id, name: payload.foodName, calories: payload.calories)
        }
        AccessibilityNotification.Announcement("Logged \(payload.foodName), \(Int(payload.calories)) calories").post()
    }

    private func undoLastLog() {
        guard let notice = lastLogged else { return }
        onUndoLog(notice.entryID)
        withAnimation { lastLogged = nil }
        AccessibilityNotification.Announcement("Removed \(notice.name)").post()
    }

    private var waterSection: some View {
        Section("Water") {
            WaterCard(
                total: WaterTargetCalculator.dailyTotal(from: waterEntries, on: today),
                target: WaterTargetCalculator.target(
                    for: profile,
                    activeCaloriesToday: dailyActiveCaloriesBurned,
                    weather: DayWeather.cached(weatherData, on: today)
                ).total,
                units: units,
                onLog: { logWater(milliliters: $0, consumedAt: .now) },
                onOther: { showingWaterAmount = true }
            )
            .pasaRowBackground()

            if let lastLoggedWater {
                LoggedEntryRow(notice: lastLoggedWater, onUndo: undoLastWater)
            }
        }
    }

    private func logWater(milliliters: Double, consumedAt: Date) {
        let id = onLogWater(milliliters, consumedAt)
        withAnimation {
            lastLoggedWater = LoggedEntryNotice(entryID: id, name: WaterVolume.text(milliliters: milliliters, units: units))
        }
        AccessibilityNotification.Announcement("Logged \(WaterVolume.spokenText(milliliters: milliliters, units: units)) of water").post()
    }

    private func undoLastWater() {
        guard let notice = lastLoggedWater else { return }
        onUndoWater(notice.entryID)
        withAnimation { lastLoggedWater = nil }
        AccessibilityNotification.Announcement("Removed \(notice.name) of water").post()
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

    private func totalsText(total: Double, target: Double, font: Font = .title3) -> some View {
        (Text(Int(total).formatted())
            + Text(" / \(Int(target).formatted()) cal").foregroundStyle(.secondary))
            .font(font.weight(.semibold))
            .fontDesign(.rounded)
            .contentTransition(.numericText(value: total))
            .animation(reduceMotion ? nil : .default, value: total)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Today's number is the headline. The bowl and the on-target count sit under it so the day and the
    /// days of the week read as one thing.
    private func dailyCard(
        week: (totals: [Double?], todayIndex: Int, loggedDays: Set<Int>),
        summary: WeekConsistency
    ) -> some View {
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
                Text("\(Int(remaining).formatted()) left today")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("\(Int(-remaining).formatted()) over today")
                    .font(.caption)
                    .foregroundStyle(Color.pasaAbove)
            }
            bowl(week: week)
            onTargetCaption(summary: summary, todayIndex: week.todayIndex)
            if !summary.notLoggedDays.isEmpty {
                Text("Not logged: \(notLoggedNames(summary.notLoggedDays))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if showsStartingTarget {
                Text("\(Int(baseDailyTarget).formatted()) is a placeholder until you set your own.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Personalize Target", action: onPersonalizeTarget)
                    .buttonStyle(.bordered)
            }
        }
    }

    /// "2 of 3 days on target this week". A zero count reads in gray, since forest means on track.
    @ViewBuilder
    private func onTargetCaption(summary: WeekConsistency, todayIndex: Int) -> some View {
        if summary.hasTargets {
            if todayIndex == 0 {
                Text("First day of the week")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if summary.loggedCompletedDays > 0 {
                Text("\(onTargetCountText(summary)) on target this week")
                    .font(.caption)
                    .foregroundStyle(summary.onTargetDays > 0 ? Color.pasaDaily : Color.secondary)
            } else {
                Text("No full days logged yet")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func onTargetCountText(_ summary: WeekConsistency) -> String {
        "\(summary.onTargetDays) of \(summary.loggedCompletedDays) day\(summary.loggedCompletedDays == 1 ? "" : "s")"
    }

    private func notLoggedNames(_ days: [Int]) -> String {
        let names = Calendar.gregorianSundayStartWeekdayNames
        return days.map { names[$0] }.joined(separator: ", ")
    }

    /// The week stays quiet: a total, what's left, and a concern row only when the week is heading over
    /// or already above its target. Being under the weekly total mid-week is never flagged.
    @ViewBuilder
    private func weekRows(summary: WeekConsistency, todayIndex: Int) -> some View {
        let weekRange = CalorieSummaryCalculator.weekRange(for: .now)
        let dateRange = "\(weekRange.start.formatted(.dateTime.month(.abbreviated).day())) – \(weekRange.end.addingTimeInterval(-1).formatted(.dateTime.month(.abbreviated).day()))"
        let remaining = CalorieSummaryCalculator.remainingWeeklyCalories(total: weeklyCalories, target: weeklyTarget)
        let isAbove = summary.hasTargets && summary.weekState == .above

        VStack(alignment: .leading, spacing: 6) {
            LabeledContent {
                totalsText(total: weeklyCalories, target: weeklyTarget, font: .body)
            } label: {
                Text("This week")
            }
            if includeActiveCaloriesInMax {
                Text("Base \(Int(baseWeeklyTarget)) + bonus \(Int(adjustedWeeklyBonus.rounded())) (\(Int((burnAdjustmentMultiplier * 100).rounded()))% of \(Int(weeklyActiveCaloriesBurned.rounded())) burned this week)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(isAbove ? dateRange : "\(Int(remaining).formatted()) left · \(dateRange)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .pasaRowBackground()

        if summary.hasTargets, summary.weekState != .fine {
            VStack(alignment: .leading, spacing: 6) {
                Label(
                    summary.weekState == .above ? "Above weekly target" : "Heading over weekly target",
                    systemImage: "exclamationmark.circle"
                )
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.pasaAbove)
                Text(weekConcernDetail(summary: summary, todayIndex: todayIndex))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .pasaRowBackground()
        }
    }

    private func weekConcernDetail(summary: WeekConsistency, todayIndex: Int) -> String {
        switch summary.weekState {
        case .above:
            return "\(Int((weeklyCalories - weeklyTarget).rounded()).formatted()) over this week."
        case .headingOver:
            let fits = summary.fitPerDayRounded.formatted()
            return todayIndex == 6 ? "About \(fits) fits today." : "About \(fits) a day fits the rest of the week."
        case .fine:
            return ""
        }
    }

    @ViewBuilder
    private func bowl(week: (totals: [Double?], todayIndex: Int, loggedDays: Set<Int>)) -> some View {
        let shown = displayedTodayTotal ?? todayCalories
        let view = SteamTallyWeekView(
            dailyTotals: week.totals,
            todayTotal: shown,
            dailyLimits: dayBonuses.map { baseDailyTarget + $0 },
            loggedDays: week.loggedDays,
            todayIndex: week.todayIndex,
            firstTrackedIndex: firstTrackedIndex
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
    private func consistencyRows(summary: WeekConsistency) -> some View {
        if summary.hasTargets, summary.loggedCompletedDays > 0 {
            LabeledContent {
                Text(onTargetCountText(summary))
            } label: {
                Label {
                    Text("On target this week")
                } icon: {
                    Image(systemName: "checkmark.circle")
                        .foregroundStyle(summary.onTargetDays > 0 ? Color.pasaDaily : Color.secondary)
                }
            }
            .pasaRowBackground()
        }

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
            Text(lacksBodyDetails ? "Not set" : "\(Int(profile.estimatedBMR().rounded()).formatted()) cal/day")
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
            Text(lacksBodyDetails ? "Not set" : "\(Int(profile.estimatedTDEE().rounded()).formatted()) cal/day")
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
}
