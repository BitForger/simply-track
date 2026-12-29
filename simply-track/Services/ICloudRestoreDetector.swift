import CloudKit
import Foundation

enum ICloudRestoreDetector {
    private static let containerIdentifier = "iCloud.dev.bitforger.simplytrack"
    private static let zoneName = "com.apple.coredata.cloudkit.zone"

    static func hasData(timeout: Duration = .seconds(3)) async -> Bool {
        await firstAnswer(within: timeout) {
            let container = CKContainer(identifier: containerIdentifier)
            guard (try? await container.accountStatus()) == .available else { return false }
            let zoneID = CKRecordZone.ID(zoneName: zoneName, ownerName: CKCurrentUserDefaultName)
            return (try? await container.privateCloudDatabase.recordZone(for: zoneID)) != nil
        }
    }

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
