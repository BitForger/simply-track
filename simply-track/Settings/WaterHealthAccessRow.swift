import SwiftUI

/// Water's own Health permission, as Settings › Water shows and asks for it.
@Observable
final class WaterHealthAccessModel {
    // See "Main-actor classes" in AGENTS.md.
    nonisolated deinit {}

    private(set) var access: WaterHealthAccess
    @ObservationIgnored private let store: any WaterHealthStore

    init(store: any WaterHealthStore = HealthKitWaterStore()) {
        self.store = store
        access = store.access()
    }

    func refresh() {
        access = store.access()
    }

    /// Call only from a toggle or a button.
    func requestIfNeeded(useHealthSync: Bool, tracksWater: Bool) async {
        refresh()
        guard useHealthSync, tracksWater, access == .notAsked else { return }
        do {
            try await store.requestAccess()
        } catch {
            print("Warning: Could not ask for water access: \(error)")
        }
        refresh()
        NotificationCenter.default.post(name: .waterHealthAccessRequested, object: nil)
    }
}

/// Shown only while water should sync and can't be saved.
struct WaterHealthAccessRow: View {
    @Environment(\.scenePhase) private var scenePhase

    let model: WaterHealthAccessModel
    let profile: UserProfile

    var body: some View {
        if HealthKitService.isHealthDataAvailable, profile.useHealthSync, profile.tracksWater, model.access != .granted {
            VStack(alignment: .leading, spacing: 4) {
                Text("Pasa can't save water to Apple Health.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if model.access == .denied {
                    Text("Turn it on in the Health app")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Button("Allow Health Access") {
                        Task { await model.requestIfNeeded(useHealthSync: true, tracksWater: true) }
                    }
                    .buttonStyle(.borderless)
                }
            }
            .onAppear { model.refresh() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { model.refresh() }
            }
        }
    }
}
