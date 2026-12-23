import Foundation

/// The files the app and its widgets share. The SwiftData store is not among them.
nonisolated struct WaterWidgetStore {
    static let appGroup = "group.dev.bitforger.simplytrack"

    static var shared: WaterWidgetStore {
        WaterWidgetStore(directory: FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup))
    }

    /// Nil without the App Group, where everything here does nothing.
    let directory: URL?

    var inbox: WaterInbox {
        WaterInbox(directory: directory?.appendingPathComponent("inbox", isDirectory: true))
    }

    private var snapshotURL: URL? {
        directory?.appendingPathComponent("water-widget.json")
    }

    func snapshot() -> WaterWidgetSnapshot? {
        guard let snapshotURL, let data = try? Data(contentsOf: snapshotURL) else { return nil }
        return try? JSONDecoder().decode(WaterWidgetSnapshot.self, from: data)
    }

    @discardableResult
    func write(_ snapshot: WaterWidgetSnapshot) -> Bool {
        guard let snapshotURL else { return false }
        do {
            try JSONEncoder().encode(snapshot).write(to: snapshotURL, options: .atomic)
            return true
        } catch {
            print("Warning: Could not write the water widget snapshot: \(error)")
            return false
        }
    }

    /// Queues a drink logged outside the app. Does nothing unless the app says water is on.
    @discardableResult
    func log(milliliters: Double, now: Date = .now) -> Bool {
        guard milliliters > 0, snapshot()?.isEnabled == true else { return false }
        return inbox.append(WaterInbox.Log(id: UUID(), milliliters: milliliters, date: now))
    }
}
