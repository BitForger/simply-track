import XCTest
import CloudKit
@testable import simply_track

@MainActor
final class CloudStorageQuotaTests: XCTestCase {
    private func cloudError(_ code: CKError.Code, _ userInfo: [String: Any] = [:]) -> NSError {
        NSError(domain: CKErrorDomain, code: code.rawValue, userInfo: userInfo)
    }

    private func partialFailure(_ nested: NSError) -> NSError {
        cloudError(.partialFailure, [CKPartialErrorsByItemIDKey: [CKRecord.ID(recordName: "rice"): nested]])
    }

    private func syncedStatus() -> PersistenceStatus {
        let status = PersistenceStatus()
        status.mode = .cloudKitBacked
        return status
    }

    func testAFullAccountIsRecognized() {
        XCTAssertTrue(CloudStorageQuota.isExceeded(cloudError(.quotaExceeded)))
        XCTAssertTrue(CloudStorageQuota.isExceeded(partialFailure(cloudError(.quotaExceeded))))
        XCTAssertTrue(CloudStorageQuota.isExceeded(NSError(
            domain: NSCocoaErrorDomain, code: 134_406,
            userInfo: [NSUnderlyingErrorKey: partialFailure(cloudError(.quotaExceeded))]
        )))
    }

    func testOtherErrorsAreNotAFullAccount() {
        let codes: [CKError.Code] = [
            .badContainer, .permissionFailure, .limitExceeded, .networkUnavailable, .notAuthenticated, .partialFailure
        ]
        for code in codes {
            XCTAssertFalse(CloudStorageQuota.isExceeded(cloudError(code)), "code \(code.rawValue)")
        }
        XCTAssertFalse(CloudStorageQuota.isExceeded(partialFailure(cloudError(.limitExceeded))))
        XCTAssertFalse(CloudStorageQuota.isExceeded(NSError(domain: NSCocoaErrorDomain, code: CKError.Code.quotaExceeded.rawValue)))
    }

    func testAFullAccountIsReportedUntilAnUploadSucceeds() {
        let status = syncedStatus()

        status.recordUpload(error: cloudError(.quotaExceeded))
        XCTAssertEqual(status.error, .cloudKitQuotaExceeded)
        XCTAssertEqual(
            status.error?.errorDescription,
            "iCloud is full. New changes stay on this device until there's room."
        )

        status.recordUpload(error: cloudError(.networkUnavailable))
        XCTAssertEqual(status.error, .cloudKitQuotaExceeded)

        status.recordUpload(error: nil)
        XCTAssertNil(status.error)
    }

    func testAnUploadThatFailsForAnotherReasonShowsNothing() {
        let status = syncedStatus()

        status.recordUpload(error: cloudError(.networkUnavailable))
        status.recordUpload(error: cloudError(.partialFailure))

        XCTAssertNil(status.error)
    }

    func testUploadsAreIgnoredWhileTheStoreIsLocal() {
        let status = PersistenceStatus()
        status.error = .cloudKitUnavailable

        status.recordUpload(error: cloudError(.quotaExceeded))
        status.recordUpload(error: nil)

        XCTAssertEqual(status.error, .cloudKitUnavailable)
    }
}
