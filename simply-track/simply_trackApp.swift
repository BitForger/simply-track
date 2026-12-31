//
//  simply_trackApp.swift
//  simply-track
//
//  Created by Noah on 8/27/26.
//

import SwiftUI
import SwiftData
import SQLite3

// MARK: - Persistence Status Tracking
/// Tracks the current data persistence mode and any associated errors.
@Observable final class PersistenceStatus {
    // See "Main-actor classes" in AGENTS.md.
    nonisolated deinit {}

    enum Mode: Equatable {
        case cloudKitBacked
        case localOnly
    }

    var mode: Mode = .localOnly
    var error: PersistenceError?
    var isCloudKitQuotaError: Bool = false

    enum PersistenceError: LocalizedError {
        case cloudKitQuotaExceeded
        case cloudKitUnavailable(String)
        case localStorageFailed(String)

        var errorDescription: String? {
            switch self {
            case .cloudKitQuotaExceeded:
                return "iCloud Storage Full"
            case .cloudKitUnavailable(let details):
                return "CloudKit Unavailable: \(details)"
            case .localStorageFailed(let details):
                return "Local Storage Error: \(details)"
            }
        }

        var failureReason: String? {
            switch self {
            case .cloudKitQuotaExceeded:
                return "You don't have enough iCloud storage space. Free up space in iCloud Settings, then relaunch the app."
            case .cloudKitUnavailable:
                return "CloudKit sync is unavailable. Data is stored locally on this device."
            case .localStorageFailed(let details):
                return details
            }
        }

        var recoverySuggestion: String? {
            switch self {
            case .cloudKitQuotaExceeded:
                return "Delete files or photos from iCloud, or upgrade your iCloud storage plan."
            case .cloudKitUnavailable:
                return "You can keep using the app locally, or turn CloudKit sync back on in Settings after checking your iCloud account settings."
            case .localStorageFailed:
                return "Try restarting the app. If the problem persists, contact support."
            }
        }
    }
}

/// The app's model container. It can be rebuilt with iCloud sync on while the app runs; views that
/// read the store are keyed on `generation` so they remount against the new container.
@MainActor
@Observable
final class AppPersistence {
    // See "Main-actor classes" in AGENTS.md.
    nonisolated deinit {}

    let status = PersistenceStatus()
    private(set) var container: ModelContainer
    private(set) var generation = 0

    init() {
        container = simply_trackApp.createModelContainer(persistenceStatus: status)
    }

    /// Reopens the stores with iCloud sync for the synced one. If that fails, the current container stays as it is.
    /// This never runs the launch recovery, which removes SQLite sidecar files and so must not run
    /// while a container has the store open.
    @discardableResult
    func enableCloudSync() -> Bool {
        if status.mode != .cloudKitBacked {
            // Before the split, the one store holds meals and body details too, which iCloud never gets.
            guard !StoreLayout.needsSplit(in: simply_trackApp.appSupportURL) else { return false }
            do {
                try container.mainContext.save()
                container = try simply_trackApp.makeCloudKitContainer()
            } catch {
                print("WARNING: Could not turn on iCloud sync: \(error)")
                return false
            }
            status.mode = .cloudKitBacked
            status.error = nil
            status.isCloudKitQuotaError = false
            generation += 1
        }
        UserDefaults.standard.set(true, forKey: simply_trackApp.cloudKitPersistenceEnabledKey)
        return true
    }
}

@main
struct simply_trackApp: App {
    @State private var persistence: AppPersistence

    fileprivate static let cloudKitPersistenceEnabledKey = "useCloudKitPersistence"

    /// Decided here, before any view can write to the store or to UserDefaults.
    private let needsSetup: Bool

    init() {
        let persistence = AppPersistence()
        _persistence = State(initialValue: persistence)
        WaterNotificationDelegate.shared.install(persistence: persistence)
        needsSetup = OnboardingGate.evaluate(context: persistence.container.mainContext) == .show
    }

    fileprivate static let appSupportURL = URL.applicationSupportDirectory
    private static let storeNames = [StoreLayout.localStoreName, StoreLayout.syncedStoreName]
    private static let backupDirectoryName = "StoreBackups"
    /// Enough for three backups of both stores.
    private static let maxRetainedBackups = 6
    private static let maxBackupAgeDays = 30

    private static func ensureAppSupportDirectoryExists() {
        do {
            try FileManager.default.createDirectory(
                at: appSupportURL,
                withIntermediateDirectories: true
            )
        } catch {
            // Keep startup resilient; persistent store setup handles failure explicitly.
            print("Warning: Could not ensure Application Support directory: \(error)")
        }
    }

    /// Creates a transactionally consistent SQLite snapshot and prunes old backups.
    /// This should only be invoked for major events (e.g. store recovery paths), not every launch.
    private static func backUpStores(reason: String) {
        storeNames.forEach { backUpStore(named: $0, reason: reason) }
    }

    private static func backUpStore(named storeName: String, reason: String) {
        let fileManager = FileManager.default
        let primaryStoreURL = appSupportURL.appendingPathComponent(storeName)
        guard fileManager.fileExists(atPath: primaryStoreURL.path) else { return }

        let backupDirectory = appSupportURL.appendingPathComponent(backupDirectoryName, isDirectory: true)

        do {
            try fileManager.createDirectory(at: backupDirectory, withIntermediateDirectories: true)
            try pruneBackups(in: backupDirectory, fileManager: fileManager)

            let timestamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
            let backupName = "\(storeName).\(reason).\(timestamp).sqlite"
            let backupURL = backupDirectory.appendingPathComponent(backupName)

            if fileManager.fileExists(atPath: backupURL.path) {
                try fileManager.removeItem(at: backupURL)
            }

            try createSQLiteSnapshot(from: primaryStoreURL, to: backupURL)
            try pruneBackups(in: backupDirectory, fileManager: fileManager)
            print("INFO: Created persistent store backup: \(backupName)")
        } catch {
            print("Warning: Could not create persistent store backup (\(reason)): \(error)")
        }
    }

    static func createSQLiteSnapshot(from sourceURL: URL, to destinationURL: URL) throws {
        var sourceDB: OpaquePointer?
        var destinationDB: OpaquePointer?

        let sourceOpenResult = sqlite3_open_v2(sourceURL.path, &sourceDB, SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, nil)
        guard sourceOpenResult == SQLITE_OK, let sourceDB else {
            throw sqliteError(resultCode: sourceOpenResult, database: sourceDB, context: "opening source store")
        }
        defer { sqlite3_close(sourceDB) }
        sqlite3_busy_timeout(sourceDB, StoreLayout.lockWaitMilliseconds)

        let destinationOpenResult = sqlite3_open_v2(destinationURL.path, &destinationDB, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil)
        guard destinationOpenResult == SQLITE_OK, let destinationDB else {
            throw sqliteError(resultCode: destinationOpenResult, database: destinationDB, context: "opening backup destination")
        }
        defer { sqlite3_close(destinationDB) }
        sqlite3_busy_timeout(destinationDB, StoreLayout.lockWaitMilliseconds)

        guard let backupHandle = sqlite3_backup_init(destinationDB, "main", sourceDB, "main") else {
            throw sqliteError(resultCode: sqlite3_errcode(destinationDB), database: destinationDB, context: "initializing sqlite backup")
        }
        defer { sqlite3_backup_finish(backupHandle) }

        let stepResult = sqlite3_backup_step(backupHandle, -1)
        guard stepResult == SQLITE_DONE else {
            throw sqliteError(resultCode: stepResult, database: destinationDB, context: "copying sqlite backup")
        }
    }

    private static func pruneBackups(in backupDirectory: URL, fileManager: FileManager) throws {
        let backupURLs = try fileManager.contentsOfDirectory(
            at: backupDirectory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        )

        let now = Date()
        let maxAgeInterval = TimeInterval(maxBackupAgeDays * 24 * 60 * 60)

        // Remove backups older than the age cap first.
        for backupURL in backupURLs {
            let values = try backupURL.resourceValues(forKeys: [.contentModificationDateKey])
            let modifiedDate = values.contentModificationDate ?? .distantPast
            if now.timeIntervalSince(modifiedDate) > maxAgeInterval {
                try fileManager.removeItem(at: backupURL)
            }
        }

        // Re-list after age pruning, then enforce max count by deleting oldest first.
        var retained = try fileManager.contentsOfDirectory(
            at: backupDirectory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        )

        retained.sort {
            let lhsDate = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let rhsDate = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return lhsDate < rhsDate
        }

        if retained.count > maxRetainedBackups {
            let overflowCount = retained.count - maxRetainedBackups
            for url in retained.prefix(overflowCount) {
                try fileManager.removeItem(at: url)
            }
        }
    }

    private static func sqliteError(resultCode: Int32, database: OpaquePointer?, context: String) -> NSError {
        let message = database.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "Unknown SQLite error"
        return NSError(
            domain: "SimplyTrack.SQLiteBackup",
            code: Int(resultCode),
            userInfo: [NSLocalizedDescriptionKey: "\(context): \(message)"]
        )
    }

    /// Removes SQLite sidecar files that can prevent a healthy local store from opening after a failed launch.
    /// They can hold the newest writes, so a store that opens on its own keeps its files.
    private static func removePersistentStoreSidecars(isSplit: Bool) {
        let fileManager = FileManager.default
        let broken = isSplit
            ? storeNames.filter { !StoreLayout.opensAlone($0, in: appSupportURL) }
            : [StoreLayout.localStoreName]
        let sidecars = broken.flatMap { ["\($0)-shm", "\($0)-wal"] }
        for storeURL in sidecars.map({ appSupportURL.appendingPathComponent($0) }) {
            if fileManager.fileExists(atPath: storeURL.path) {
                do {
                    try fileManager.removeItem(at: storeURL)
                    print("INFO: Removed stale persistent store sidecar: \(storeURL.lastPathComponent)")
                } catch {
                    print("Warning: Could not remove sidecar \(storeURL.lastPathComponent): \(error)")
                }
            }
        }
    }

    /// Detects if an error is due to CloudKit storage quota being exceeded.
    private static func isCloudKitQuotaError(_ error: Error) -> Bool {
        let nsError = error as NSError
        // CloudKit error codes: https://developer.apple.com/documentation/cloudkit/ckerrorcode
        // 5 = quotaExceeded (within a specific operation)
        // 10 = limitExceeded (general quota exceeded)
        let isQuotaCode = nsError.code == 5 || nsError.code == 10
        let isCloudKitDomain = nsError.domain == "CKErrorDomain" || nsError.domain == "com.apple.cloudkit.error"
        return isQuotaCode && isCloudKitDomain
    }

    private static var isCloudKitPersistenceEnabled: Bool {
        UserDefaults.standard.bool(forKey: cloudKitPersistenceEnabledKey)
    }

    fileprivate static func makeCloudKitContainer() throws -> ModelContainer {
        try StoreLayout.container(in: appSupportURL, cloudKitDatabase: .automatic)
    }

    /// Moves dishes and foods out of the single store of earlier builds. False when it couldn't, and then
    /// that store must be opened whole.
    private static func splitStoreIfNeeded() -> Bool {
        guard StoreLayout.needsSplit(in: appSupportURL) else { return true }
        backUpStore(named: StoreLayout.localStoreName, reason: "pre-split")
        do {
            try StoreLayout.split(in: appSupportURL)
            return true
        } catch {
            print("ERROR: Could not split the store. Using it whole, on this device only: \(error)")
            return false
        }
    }

    /// Creates and returns a ModelContainer, updating persistenceStatus for the active storage mode.
    fileprivate static func createModelContainer(persistenceStatus: PersistenceStatus) -> ModelContainer {
        print("DEBUG: Initializing SimplyTrack app with SwiftData")
        Self.ensureAppSupportDirectoryExists()

        let useCloudKit = isCloudKitPersistenceEnabled
        let isSplit = splitStoreIfNeeded()

        /// iCloud off, which is the default. The stores are the same files either way.
        func makeLocalContainer() throws -> ModelContainer {
            isSplit
                ? try StoreLayout.container(in: appSupportURL, cloudKitDatabase: .none)
                : try StoreLayout.unsplitContainer(in: appSupportURL)
        }

        if useCloudKit, isSplit {
            do {
                print("INFO: Attempting to initialize CloudKit-backed SwiftData store")
                let container = try makeCloudKitContainer()
                persistenceStatus.mode = .cloudKitBacked
                persistenceStatus.error = nil
                persistenceStatus.isCloudKitQuotaError = false
                print("INFO: Successfully initialized CloudKit-backed store")
                return container
            } catch {
                let isQuotaError = Self.isCloudKitQuotaError(error)
                persistenceStatus.isCloudKitQuotaError = isQuotaError

                if isQuotaError {
                    print("ERROR: CloudKit storage quota exceeded: \(error)")
                    persistenceStatus.error = .cloudKitQuotaExceeded
                } else {
                    print("WARNING: Failed to open CloudKit-backed SwiftData store: \(error)")
                    persistenceStatus.error = .cloudKitUnavailable(error.localizedDescription)
                }
            }
        }

        // Local on-disk store is the default and the fallback when CloudKit is off or unavailable.
        do {
            print("INFO: Attempting to initialize local-only persistent SwiftData store")
            let container = try makeLocalContainer()
            persistenceStatus.mode = .localOnly
            if !useCloudKit {
                persistenceStatus.error = nil
            }
            print("INFO: Successfully initialized local-only persistent store")
            return container
        } catch {
            print("ERROR: Failed to open local persistent SwiftData store: \(error)")

            print("INFO: Capturing store backup before local recovery cleanup")
            Self.backUpStores(reason: "pre-recovery")

            print("INFO: Attempting to recover local store by clearing stale SQLite sidecar files")
            Self.removePersistentStoreSidecars(isSplit: isSplit)

            do {
                let recoveredContainer = try makeLocalContainer()
                persistenceStatus.mode = .localOnly
                if !useCloudKit {
                    persistenceStatus.error = nil
                }
                persistenceStatus.isCloudKitQuotaError = false
                print("INFO: Successfully recovered local-only persistent store after cleanup")
                return recoveredContainer
            } catch {
                print("ERROR: Local persistent store recovery failed: \(error)")
                persistenceStatus.mode = .localOnly
                persistenceStatus.error = .localStorageFailed(error.localizedDescription)
                preconditionFailure("Could not create a persistent ModelContainer after local storage recovery failure: \(error)")
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView(needsSetup: needsSetup)
                .environment(persistence.status)
                .environment(persistence)
                .modelContainer(persistence.container)
        }
    }
}
