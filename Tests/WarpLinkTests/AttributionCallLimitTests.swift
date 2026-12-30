import XCTest
@testable import WarpLink

/// A claim and a trial never wait for the deferred check without a limit: 15
/// seconds at most, and not at all for an install whose check is done.
final class AttributionCallLimitTests: AttributionCallTestCase {

    private let clock = ManualClock()
    private var activations: [() -> Void] = []

    /// An app started with no screen: the check waits for a foreground that has not come.
    private func launchInTheBackground() {
        makeSDKSynchronous(gate)
        SDKEnvironment.armWatchdog = clock.arm
        SDKEnvironment.whenActive = { [unowned self] in self.activations.append($0) }
        launch()
    }

    // conformance: WL-S79
    func testACheckThatNeverRunsReleasesTheCallsAtFifteenSecondsWithWhatIsHeldThen() throws {
        launchInTheBackground()
        claimAndStartTrial()

        clock.advance(by: 14)
        XCTAssertEqual(calls, 0)
        ReferralServices.evidenceStore.remember(installId: installId)
        clock.advance(by: 1)

        XCTAssertEqual(sent.count(forPathContaining: "/referrals/claims"), 1)
        XCTAssertEqual(sent.count(forPathContaining: "/conversions"), 1)
        XCTAssertEqual(try sentBody("/conversions")["install_id"] as? String, installId)
        XCTAssertEqual(claims.count, 1)
        XCTAssertEqual(trials.count, 1)
    }

    // conformance: WL-S79
    func testAnAnswerAfterTheLimitSendsNothingMore() {
        launchInTheBackground()
        claimAndStartTrial()
        clock.advance(by: 15)

        activations.forEach { $0() }
        gate.release(status: 200, body: ReferralWire.matched)

        XCTAssertEqual(calls, 2)
        XCTAssertEqual(claims.count, 1)
        XCTAssertEqual(trials.count, 1)
    }

    // conformance: WL-S79
    func testTheLimitAfterAnAnswerSendsNothingMore() {
        launchInTheBackground()
        claimAndStartTrial()
        activations.forEach { $0() }
        gate.release(status: 200, body: ReferralWire.matched)

        clock.advance(by: 15)

        XCTAssertEqual(calls, 2)
    }

    // conformance: WL-S79
    func testAFinishedInstallSendsAtOnceWhileATapIsUnanswered() throws {
        makeSDKSynchronous(gate)
        SDKEnvironment.armWatchdog = clock.arm
        launch(finished: true)
        WarpLink.handleDeepLink(try XCTUnwrap(URL(string: "https://aplnk.to/abc"))) { _ in }
        XCTAssertEqual(gate.held.count, 1)

        claimAndStartTrial()

        XCTAssertEqual(calls, 2)
    }
}

/// Stands in for the clock behind every timer the SDK arms, so the test moves
/// time itself. A cancelled timer still fires: the SDK has to ignore it.
private final class ManualClock {

    private var elapsed: TimeInterval = 0
    private var timers: [(due: TimeInterval, work: () -> Void)] = []

    func arm(after delay: TimeInterval, _ work: @escaping () -> Void) -> ScheduledWork {
        timers.append((elapsed + delay, work))
        return DispatchWorkItem {}
    }

    func advance(by seconds: TimeInterval) {
        elapsed += seconds
        let due = timers.filter { $0.due <= elapsed }
        timers.removeAll { $0.due <= elapsed }
        due.forEach { $0.work() }
    }
}
