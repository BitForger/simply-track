import CloudKit

enum CloudStorageQuota {
    static func isExceeded(_ error: any Error) -> Bool {
        if let cloudError = error as? CKError {
            if cloudError.code == .quotaExceeded { return true }
            let itemErrors = cloudError.partialErrorsByItemID.map { Array($0.values) } ?? []
            if itemErrors.contains(where: { isExceeded($0) }) { return true }
        }
        return (error as NSError).underlyingErrors.contains { isExceeded($0) }
    }
}
