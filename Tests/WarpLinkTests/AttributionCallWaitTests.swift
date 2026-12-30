import XCTest
@testable import WarpLink

/// A claim and a trial made while the first-launch check is still open wait for
/// it, so they carry the install it names.
final class AttributionCallWaitTests: AttributionCallTestCase {

    // conformance: WL-S79
    func testCallsDuringTheFirstCheckSendOnceAfterItsAnswerWithTheInstall() throws {
        makeSDKSynchronous(gate)
        launch()
        XCTAssertEqual(gate.held.count, 1)

        claimAndStartTrial()

        XCTAssertEqual(calls, 0, "nothing may be sent while the check is open")
        gate.release(status: 200, body: ReferralWire.matched)

        XCTAssertEqual(sent.count(forPathContaining: "/referrals/claims"), 1)
        XCTAssertEqual(sent.count(forPathContaining: "/conversions"), 1)
        for path in ["/referrals/claims", "/conversions"] {
            let body = try sentBody(path)
            XCTAssertEqual(body["install_id"] as? String, installId, path)
            XCTAssertEqual(body["installation_id"] as? String, storage.installationId, path)
        }
        XCTAssertEqual(claims.count, 1)
        XCTAssertEqual(trials.count, 1)
    }

    // conformance: WL-S79
    func testACheckThatFailsStillLetsTheCallsSend() throws {
        makeSDKSynchronous(gate)
        launch()
        claimAndStartTrial()

        gate.release(status: 400, body: ["error": ["code": "BAD_REQUEST", "message": "no"]])

        XCTAssertEqual(calls, 2)
        XCTAssertNil(try sentBody("/conversions")["install_id"])
    }

    // conformance: WL-S79
    func testACheckThatFindsNothingStillLetsTheCallsSend() throws {
        makeSDKSynchronous(gate)
        launch()
        claimAndStartTrial()

        gate.release(status: 200, body: ["matched": false])

        XCTAssertEqual(calls, 2)
        XCTAssertNil(try sentBody("/referrals/claims")["install_id"])
    }

    // conformance: WL-S79
    func testACheckStillWaitingForTheForegroundHoldsTheCalls() {
        var activate: [() -> Void] = []
        makeSDKSynchronous(gate)
        SDKEnvironment.whenActive = { activate.append($0) }
        launch(autoCheck: false)
        WarpLink.checkDeferredDeepLink { _ in }

        claimAndStartTrial()

        XCTAssertEqual(calls, 0)
        activate.forEach { $0() }
        gate.release(status: 200, body: ReferralWire.matched)
        XCTAssertEqual(calls, 2)
    }

    // conformance: WL-S79
    func testAnAbandonedCheckStillLetsTheCallsSend() {
        makeSDKSynchronous(gate)
        launch()
        claimAndStartTrial()

        WarpLink.configure(apiKey: apiKey, options: WarpLinkOptions(autoDeferredCheck: false))

        XCTAssertEqual(calls, 2)
    }

    // conformance: WL-S79
    func testWithNoCheckInFlightTheCallsSendAtOnce() {
        makeSDKSynchronous(gate)
        launch(autoCheck: false)

        claimAndStartTrial()

        XCTAssertEqual(calls, 2)
    }

    func testAnIdThatCannotBeSentFailsWithoutWaiting() {
        makeSDKSynchronous(gate)
        launch()

        WarpLink.claimReferral(installerId: "") { self.claims.append($0) }
        WarpLink.trialStarted(userId: "") { self.trials.append($0) }

        XCTAssertEqual(claims.count, 1)
        XCTAssertEqual(trials.count, 1)
        XCTAssertEqual(calls, 0)
    }
}
