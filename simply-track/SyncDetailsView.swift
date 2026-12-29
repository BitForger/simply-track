import SwiftUI

/// The icon for the Apple Health sync row.
struct SyncPhaseIcon: View {
    let phase: HealthSyncPhase

    var body: some View {
        switch phase {
        case .synced:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.pasaWeekly)
        case .syncing:
            ProgressView().controlSize(.small)
        case .neverSynced:
            Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(Color.pasaWeekly)
        case .needsAccess:
            Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Color.pasaBelow)
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.pasaAbove)
        case .off:
            Image(systemName: "heart.slash").foregroundStyle(.secondary)
        }
    }
}

/// Opened from the Sync row on Home: Apple Health status, a sync action and iCloud state.
struct SyncDetailsView: View {
    @Environment(PersistenceStatus.self) private var persistenceStatus
    @AppStorage("useCloudKitPersistence") private var useCloudKitPersistence = false

    let phase: HealthSyncPhase
    let lastSyncedAt: Date?
    let lastError: String?
    let entries: [FoodEntry]
    let includeActiveCaloriesInMax: Bool
    let dailyActiveCaloriesBurned: Double
    let weeklyActiveCaloriesBurned: Double
    let activeCaloriesFallbackMessage: String
    let onSyncNow: () async -> Void
    let onAllowHealthAccess: () async -> Void
    var healthWaterToday: Int? = nil

    private var isOff: Bool { phase == .off }

    private var healthEntriesToday: Int {
        entries.filter { $0.isFromAppleHealth && Calendar.current.isDateInToday($0.consumedAt) }.count
    }

    private var statusText: String {
        switch phase {
        case .off: return "Off"
        case .needsAccess: return "Needs access"
        case .syncing: return "Syncing…"
        case .neverSynced: return "Not synced yet"
        case .synced: return "Synced"
        case .failed: return "Couldn't sync"
        }
    }

    private var activeCaloriesText: String {
        if !activeCaloriesFallbackMessage.isEmpty { return "Unavailable" }
        return "\(Int(dailyActiveCaloriesBurned.rounded()).formatted()) today · \(Int(weeklyActiveCaloriesBurned.rounded()).formatted()) this week"
    }

    var body: some View {
        List {
            healthSection
            iCloudSection
        }
        .pasaListBackground()
        .navigationTitle("Sync")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var healthSection: some View {
        Section {
            LabeledContent("Status") {
                Text(statusText)
            }
            .pasaRowBackground()

            if !isOff {
                LabeledContent("Last synced") {
                    Text(SyncStatusFormatter.lastSyncedText(lastSyncedAt, now: .now))
                }
                .pasaRowBackground()
            }

            if case .failed = phase, let lastError {
                Text(lastError)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .pasaRowBackground()
            }

            if !isOff {
                LabeledContent("Entries from Health today") {
                    Text(healthEntriesToday.formatted()).monospacedDigit()
                }
                .pasaRowBackground()
            }

            if !isOff, let healthWaterToday {
                LabeledContent("Health water today") {
                    Text(healthWaterToday.formatted()).monospacedDigit()
                }
                .pasaRowBackground()
            }

            if !isOff, includeActiveCaloriesInMax {
                LabeledContent("Active calories") {
                    Text(activeCaloriesText)
                        .fontDesign(.rounded)
                        .monospacedDigit()
                }
                .pasaRowBackground()
            }

            actionRow
        } header: {
            Text("Apple Health")
        } footer: {
            if isOff {
                Text("Turn on Health sync in Settings under Privacy & Sync.")
            } else {
                Text("Pasa reads and writes dietary energy\(healthWaterToday == nil ? "" : " and water"). Active calories are read only when Adjust max with active calories burned is on.")
            }
        }
    }

    @ViewBuilder
    private var actionRow: some View {
        switch phase {
        case .off:
            EmptyView()
        case .needsAccess:
            Button("Allow Health Access") {
                Task { await onAllowHealthAccess() }
            }
            .pasaRowBackground()
        case .syncing, .neverSynced, .synced, .failed:
            Button("Sync Now") {
                Task { await onSyncNow() }
            }
            .disabled(phase == .syncing)
            .pasaRowBackground()
        }
    }

    private var iCloudSection: some View {
        Section {
            LabeledContent("Sync with iCloud") {
                Text(useCloudKitPersistence ? "On" : "Off")
            }
            .pasaRowBackground()

            LabeledContent("Storage") {
                Text(persistenceStatus.mode == .cloudKitBacked ? "This device and iCloud" : "This device only")
            }
            .pasaRowBackground()
        } header: {
            Text("iCloud")
        } footer: {
            Text("iCloud syncs dishes, Your Foods, targets and settings. Meals, water and body details are never sent. Turning it on or off applies after you relaunch Pasa.")
        }
    }
}
