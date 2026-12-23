import Foundation

/// Widget logs waiting for the app. Each is its own file, so two processes never overwrite one another.
nonisolated struct WaterInbox {
    struct Log: Codable, Equatable, Identifiable {
        var id: UUID
        var milliliters: Double
        var date: Date
    }

    /// Nil without the App Group, where everything here does nothing.
    let directory: URL?

    func pending() -> [Log] {
        guard let directory,
              let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        else { return [] }

        return files
            .filter { $0.pathExtension == "json" }
            .compactMap { try? JSONDecoder().decode(Log.self, from: Data(contentsOf: $0)) }
            .sorted { $0.date < $1.date }
    }

    @discardableResult
    func append(_ log: Log) -> Bool {
        guard let directory else { return false }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try JSONEncoder().encode(log).write(to: fileURL(log.id, in: directory), options: .atomic)
            return true
        } catch {
            print("Warning: Could not queue a water log: \(error)")
            return false
        }
    }

    func remove(ids: [UUID]) {
        guard let directory else { return }
        for id in ids {
            try? FileManager.default.removeItem(at: fileURL(id, in: directory))
        }
    }

    private func fileURL(_ id: UUID, in directory: URL) -> URL {
        directory.appendingPathComponent("\(id.uuidString).json")
    }
}
