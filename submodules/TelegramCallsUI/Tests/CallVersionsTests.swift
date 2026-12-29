import TelegramVoip
import XCTest

// The 1:1 call versions the app offers to the server, which picks one of them for each end of a call.
final class CallVersionsTests: XCTestCase {
    private let versions = OngoingCallContext.versions(includeExperimental: true, includeReference: true).map { $0.version }

    // The 14.0.0 engine in the pinned tgcalls cannot exchange signaling with an 8.0.0 peer.
    func testVersionWithIncompatibleSignalingIsNotOffered() {
        XCTAssertFalse(self.versions.contains("14.0.0"))
    }

    func testOtherVersionsAreStillOffered() {
        for version in ["7.0.0", "8.0.0", "9.0.0", "10.0.0", "11.0.0", "12.0.0", "13.0.0"] {
            XCTAssertTrue(self.versions.contains(version), version)
        }
    }
}
