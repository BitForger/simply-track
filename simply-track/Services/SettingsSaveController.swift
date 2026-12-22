import Foundation
import Observation
import SwiftData

/// Saves profile edits for every Settings page. Edits to pickers and toggles are debounced so a burst of
/// changes writes once; leaving a page or an explicit action writes right away.
@MainActor
@Observable
final class SettingsSaveController {
    // See "Main-actor classes" in AGENTS.md.
    nonisolated deinit {}

    var showingSaveError = false
    private(set) var saveErrorMessage: String?

    private var pendingSaveTask: Task<Void, Never>?
    private let debounce: Duration

    init(debounce: Duration = .milliseconds(350)) {
        self.debounce = debounce
    }

    var hasPendingSave: Bool { pendingSaveTask != nil }

    /// Saves after a short pause. Calling it again restarts the wait.
    func scheduleSave(_ context: ModelContext) {
        pendingSaveTask?.cancel()
        pendingSaveTask = Task { [debounce] in
            try? await Task.sleep(for: debounce)
            guard !Task.isCancelled else { return }
            commitNow(context)
        }
    }

    /// Saves immediately and drops any waiting save.
    func commitNow(_ context: ModelContext) {
        pendingSaveTask?.cancel()
        pendingSaveTask = nil
        do {
            try context.save()
        } catch {
            saveErrorMessage = error.localizedDescription
            showingSaveError = true
            print("Warning: Failed to save profile changes: \(error)")
        }
    }

    /// Saves what is waiting when a page goes away. The yield lets edits made in the same update land first.
    func flush(_ context: ModelContext) {
        pendingSaveTask?.cancel()
        pendingSaveTask = nil
        Task { @MainActor in
            await Task.yield()
            commitNow(context)
        }
    }
}
