import XCTest
@testable import NGData

final class CallRecordingPolicyTests: XCTestCase {
    private let premium = CallRecordingPolicy(isPremium: true, recordAllCalls: true)
    private let premiumEnded = CallRecordingPolicy(isPremium: false, recordAllCalls: true)

    func testACallRecordsItselfOnlyWithPremiumAndTheSettingOn() {
        XCTAssertTrue(self.premium.startsAutomatically)
        XCTAssertFalse(self.premiumEnded.startsAutomatically)
        XCTAssertFalse(CallRecordingPolicy(isPremium: true, recordAllCalls: false).startsAutomatically)
        XCTAssertFalse(CallRecordingPolicy(isPremium: false, recordAllCalls: false).startsAutomatically)
    }

    func testTheSwitchStaysReachableAfterPremiumEnds() {
        XCTAssertTrue(self.premiumEnded.showsSwitchOutsidePremiumScreen)
        XCTAssertFalse(self.premium.showsSwitchOutsidePremiumScreen)
        XCTAssertFalse(CallRecordingPolicy(isPremium: false, recordAllCalls: false).showsSwitchOutsidePremiumScreen)
    }

    func testARunningRecordingCanAlwaysBeStopped() {
        for policy in [self.premium, self.premiumEnded] {
            for isCallActive in [true, false] {
                XCTAssertTrue(policy.showsControl(isCallActive: isCallActive, isRecording: true))
            }
        }
    }

    func testOnlyPremiumOffersToStartARecording() {
        XCTAssertTrue(self.premium.showsControl(isCallActive: true, isRecording: false))
        XCTAssertFalse(self.premium.showsControl(isCallActive: false, isRecording: false))
        XCTAssertFalse(self.premiumEnded.showsControl(isCallActive: true, isRecording: false))
        XCTAssertFalse(self.premiumEnded.canStart)
    }
}
