import CloudKit
import Foundation

/// Asks the user's own private iCloud database whether Pasa has synced there before.
enum ICloudRestoreDetector {
    private static let containerIdentifier = "iCloud.dev.bitforger.simplytrack"
    /// The zone SwiftData's CloudKit sync keeps its records in.
    private static let zoneName = "com.apple.coredata.cloudkit.zone"

    /// False when there's no account, no synced data, an error, or no answer within `timeout`.
    static func hasData(timeout: Duration = .seconds(3)) async -> Bool {
        await firstAnswer(within: timeout) {
            let container = CKContainer(identifier: containerIdentifier)
            guard (try? await container.accountStatus()) == .available else { return false }
            let zoneID = CKRecordZone.ID(zoneName: zoneName, ownerName: CKCurrentUserDefaultName)
            return (try? await container.privateCloudDatabase.recordZone(for: zoneID)) != nil
        }
    }

    /// Returns `false` if `check` is still running after `timeout`. CloudKit calls don't always stop when
    /// cancelled, so this doesn't wait for them.
    static func firstAnswer(within timeout: Duration, _ check: @escaping @Sendable () async -> Bool) async -> Bool {
        let (stream, continuation) = AsyncStream.makeStream(of: Bool.self)
        let work = Task.detached { continuation.yield(await check()) }
        let timer = Task.detached {
            try? await Task.sleep(for: timeout)
            continuation.yield(false)
        }
        var iterator = stream.makeAsyncIterator()
        let answer = await iterator.next() ?? false
        work.cancel()
        timer.cancel()
        return answer
    }
}
