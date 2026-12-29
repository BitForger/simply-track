import SwiftUI
import SwiftData

/// Shows first-launch setup on a new install, and the app otherwise. `ContentView` isn't mounted
/// during setup, so none of its launch work runs until setup is over.
struct RootView: View {
    private enum Stage {
        case setup, restoring, finishingRestore, app
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(AppPersistence.self) private var persistence

    @State private var stage: Stage
    @State private var setup: OnboardingFlowModel
    /// A restore must not add Suggested foods that are still arriving.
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
            case .restoring:
                RestoreWaitingView(onFinish: restored)
                    .id(persistence.generation)
            case .finishingRestore:
                OnboardingFlowView(
                    model: setup,
                    requestHealth: requestHealth,
                    onReminderOn: {},
                    onRestore: { false },
                    onFinish: finishRestore,
                    onSkip: finishRestore
                )
                .id(persistence.generation)
            case .app:
                ContentView(seedsSuggestedFoods: !restoredThisLaunch)
                    .id(persistence.generation)
            }
        }
        .tint(.accentColor)
    }

    /// One Health sheet for meals and active energy, and water when a restore says it's tracked. The pull runs
    /// when the app appears.
    private func requestHealth() async -> Bool {
        let coordinator = HealthKitSyncCoordinator()
        let profile = ProfileStore.best(in: (try? modelContext.fetch(FetchDescriptor<UserProfile>())) ?? [])
        _ = await coordinator.requestAuthorization(includeActiveCalories: true, includeWater: profile?.tracksWater == true)
        coordinator.refreshAuthorizationStatus()
        return coordinator.hasHealthKitAccess
    }

    private func restore() -> Bool {
        guard persistence.enableCloudSync() else { return false }
        restoredThisLaunch = true
        stage = .restoring
        return true
    }

    private func restored(hasArrived: Bool) {
        guard stage == .restoring else { return }
        guard hasArrived else {
            OnboardingCompletion.finishRestore(nil, context: modelContext)
            stage = .app
            return
        }
        setup = OnboardingFlowModel(
            mode: .restored,
            profile: OnboardingCompletion.adoptRestoredSettings(context: modelContext),
            iCloudSync: true
        )
        stage = .finishingRestore
    }

    private func finishRestore() {
        guard stage == .finishingRestore else { return }
        OnboardingCompletion.finishRestore(setup, context: modelContext)
        stage = .app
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
