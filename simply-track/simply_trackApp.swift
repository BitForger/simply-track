import SwiftUI
import SwiftData
import CoreData
import SQLite3

@Observable final class PersistenceStatus {
    nonisolated deinit {}

    enum Mode: Equatable {
        case cloudKitBacked
        case localOnly
    }

    var mode: Mode = .localOnly
    var error: PersistenceError?

    func recordUpload(error uploadError: (any Error)?) {
        guard mode == .cloudKitBacked else { return }
        if let uploadError {
            if CloudStorageQuota.isExceeded(uploadError) { error = .cloudKitQuotaExceeded }
        } else if error == .cloudKitQuotaExceeded {
            error = nil
        }
    }

    enum PersistenceError: LocalizedError, Equatable {
        case cloudKitQuotaExceeded
        case cloudKitUnavailable

        var errorDescription: String? {
            switch self {
            case .cloudKitQuotaExceeded:
                "iCloud is full. New changes stay on this device until there's room."
            case .cloudKitUnavailable:
                "Pasa couldn't open iCloud. New changes stay on this device, and it tries again the next time you open Pasa."
            }
        }
    }
}

@MainActor
@Observable
final class AppPersistence {
    nonisolated deinit {}

    let status = PersistenceStatus()
    private(set) var container: ModelContainer
    private(set) var generation = 0
    @ObservationIgnored private var uploadObserver: (any NSObjectProtocol)?

    init() {
        uploadObserver = Self.observeUploads(status)
        container = simply_trackApp.createModelContainer(persistenceStatus: status)
    }

    private static func observeUploads(_ status: PersistenceStatus) -> any NSObjectProtocol {
        NotificationCenter.default.addObserver(
            forName: NSPersistentCloudKitContainer.eventChangedNotification,
            object: nil,
            queue: .main
        ) { [weak status] notification in
            let event = notification.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey]
            guard let event = event as? NSPersistentCloudKitContainer.Event,
                  event.type == .export, event.endDate != nil else { return }
            let error = event.error
            MainActor.assumeIsolated { status?.recordUpload(error: error) }
        }
    }

    @discardableResult
    func enableCloudSync() -> Bool {
        if status.mode != .cloudKitBacked {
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
    private static let maxRetainedBackups = 6
    private static let maxBackupAgeDays = 30

    private static func ensureAppSupportDirectoryExists() {
        do {
            try FileManager.default.createDirectory(
                at: appSupportURL,
                withIntermediateDirectories: true
            )
        } catch {
            print("Warning: Could not ensure Application Support directory: \(error)")
        }
    }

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

        for backupURL in backupURLs {
            let values = try backupURL.resourceValues(forKeys: [.contentModificationDateKey])
            let modifiedDate = values.contentModificationDate ?? .distantPast
            if now.timeIntervalSince(modifiedDate) > maxAgeInterval {
                try fileManager.removeItem(at: backupURL)
            }
        }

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

    private static var isCloudKitPersistenceEnabled: Bool {
        UserDefaults.standard.bool(forKey: cloudKitPersistenceEnabledKey)
    }

    fileprivate static func makeCloudKitContainer() throws -> ModelContainer {
        try StoreLayout.container(in: appSupportURL, cloudKitDatabase: .automatic)
    }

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

    fileprivate static func createModelContainer(persistenceStatus: PersistenceStatus) -> ModelContainer {
        print("DEBUG: Initializing SimplyTrack app with SwiftData")
        Self.ensureAppSupportDirectoryExists()

        let useCloudKit = isCloudKitPersistenceEnabled
        let isSplit = splitStoreIfNeeded()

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
                print("INFO: Successfully initialized CloudKit-backed store")
                return container
            } catch {
                print("WARNING: Failed to open CloudKit-backed SwiftData store: \(error)")
                persistenceStatus.error = CloudStorageQuota.isExceeded(error)
                    ? .cloudKitQuotaExceeded
                    : .cloudKitUnavailable
            }
        }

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
                print("INFO: Successfully recovered local-only persistent store after cleanup")
                return recoveredContainer
            } catch {
                print("ERROR: Local persistent store recovery failed: \(error)")
                persistenceStatus.mode = .localOnly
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
