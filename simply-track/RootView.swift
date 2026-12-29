import SwiftUI
import SwiftData

struct RootView: View {
    private enum Stage {
        case setup, restoring, finishingRestore, app
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(AppPersistence.self) private var persistence

    @State private var stage: Stage
    @State private var setup: OnboardingFlowModel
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
                    onFinish: { try finish(skipped: false) },
                    onSkip: { try finish(skipped: true) }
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

    private func restored(hasArrived: Bool) throws {
        guard stage == .restoring else { return }
        guard hasArrived else {
            try OnboardingCompletion.finishRestore(nil, context: modelContext)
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

    private func finishRestore() throws {
        guard stage == .finishingRestore else { return }
        try OnboardingCompletion.finishRestore(setup, context: modelContext)
        stage = .app
    }

    private func finish(skipped: Bool) throws {
        guard stage == .setup else { return }
        try OnboardingCompletion.finishFirstRun(setup, skipped: skipped, context: modelContext)
        stage = .app
        if setup.iCloudSync, !persistence.enableCloudSync() {
            UserDefaults.standard.set(true, forKey: "useCloudKitPersistence")
        }
    }
}
