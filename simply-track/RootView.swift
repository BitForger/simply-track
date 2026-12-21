import SwiftUI
import SwiftData

/// Shows first-launch setup on a new install, and the app otherwise. `ContentView` isn't mounted
/// during setup, so none of its launch work runs until setup is over.
struct RootView: View {
    private enum Stage {
        case setup, restoring, app
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(AppPersistence.self) private var persistence
    @Query private var profiles: [UserProfile]

    @State private var stage: Stage
    @State private var setup: OnboardingFlowModel
    /// A restore must not add a profile or foods that would compete with what is still arriving.
    @State private var restoredThisLaunch = false

    init(needsSetup: Bool) {
        _stage = State(initialValue: needsSetup ? .setup : .app)
        _setup = State(initialValue: OnboardingFlowModel(mode: .firstRun))
    }

    var body: some View {
        Group {
            switch stage {
            case .setup:
                OnboardingFlowView(
                    model: setup,
                    requestHealth: requestHealth,
                    onReminderOn: {},
                    onRestore: restore,
                    onFinish: { finish(skipped: false) },
                    onSkip: { finish(skipped: true) }
                )
                // Only possible after a restore that was cut short: a finished profile ends setup at once.
                .onChange(of: profiles.contains { $0.hasCompletedQuickStart }) { _, arrived in
                    guard arrived, stage == .setup else { return }
                    OnboardingGate.markDone()
                    stage = .app
                }
            case .restoring:
                RestoreWaitingView {
                    OnboardingGate.markDone()
                    stage = .app
                }
                .id(persistence.generation)
            case .app:
                ContentView(createsMissingData: !restoredThisLaunch)
                    .id(persistence.generation)
            }
        }
        .tint(.accentColor)
    }

    /// One Health sheet for meals and active energy. The pull runs when the app appears.
    private func requestHealth() async -> Bool {
        let coordinator = HealthKitSyncCoordinator()
        _ = await coordinator.requestAuthorization(includeActiveCalories: true)
        coordinator.refreshAuthorizationStatus()
        return coordinator.hasHealthKitAccess
    }

    private func restore() -> Bool {
        guard persistence.enableCloudSync() else { return false }
        restoredThisLaunch = true
        stage = .restoring
        return true
    }

    private func finish(skipped: Bool) {
        guard stage == .setup else { return }
        stage = .app
        OnboardingCompletion.finishFirstRun(setup, skipped: skipped, context: modelContext)
        // After the save, so the new profile is in the store that iCloud sync opens.
        if setup.iCloudSync, !persistence.enableCloudSync() {
            UserDefaults.standard.set(true, forKey: "useCloudKitPersistence")
        }
    }
}
