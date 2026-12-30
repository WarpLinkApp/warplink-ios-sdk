import XCTest
@testable import WarpLink

/// `trialStarted(userId:)`: what it sends, what it answers and how it fails.
final class TrialStartedTests: ReferralTestCase {

    private let path = "/conversions"
    private let installId = "6f1c1f0e-5a0e-4f3e-9d5b-0a1f1d3c9b11"

    private func trial(_ userId: String = "user-42") -> Result<TrialStartedResult, WarpLinkError>? {
        var captured: Result<TrialStartedResult, WarpLinkError>?
        WarpLink.trialStarted(userId: userId) { captured = $0 }
        return captured
    }

    private func answering(_ body: [String: Any], status: Int = 200) -> InlineTransport {
        transport { ReferralWire.answer(status, body, for: $0) }
    }

    // conformance: WL-S78
    func testTheRequestNamesTheTrialTheUserAndTheInstall() throws {
        let t = answering(["status": "counted", "reason": NSNull()])
        configure(t)
        ReferralServices.evidenceStore.remember(installId: installId)
        ReferralServices.evidenceStore.remember(token: liveToken, expiresAt: nil)

        _ = trial(" user-42 ")

        let request = try XCTUnwrap(t.requests.first { $0.url?.path.hasSuffix(path) == true })
        XCTAssertEqual(request.url?.absoluteString, "https://api.warplink.app/v1/conversions")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer \(apiKey)")
        let body = try XCTUnwrap(t.lastBody(forPathContaining: path))
        var expected = [
            "event": "trial", "user_id": " user-42 ", "platform": "ios",
            "install_id": installId, "installation_id": storage.installationId,
        ]
        expected["app_bundle_id"] = WarpLink.apiClient?.bundleIdentifier
        XCTAssertEqual(body as? [String: String], expected)
    }

    // conformance: WL-S78
    func testAnInstallWithNoStoredMatchSendsNoInstallId() throws {
        let t = answering(["status": "counted"])
        configure(t)
        ReferralServices.evidenceStore.remember(installId: "not-a-uuid")

        _ = trial()

        let body = try XCTUnwrap(t.lastBody(forPathContaining: path))
        XCTAssertNil(body["install_id"])
        XCTAssertEqual(body["installation_id"] as? String, storage.installationId)
    }

    // conformance: WL-S78
    func testEachAnswer() {
        let cases: [(String, TrialStartedResult)] = [
            ("counted", .counted), ("already_counted", .alreadyCounted), ("not_counted", .notCounted),
        ]
        for (wire, expected) in cases {
            configure(answering(["status": wire, "reason": "not_set_up"]))

            guard case let .success(result)? = trial() else { return XCTFail("expected an answer for \(wire)") }
            XCTAssertEqual(result, expected, wire)
            WarpLink.reset()
        }
    }

    // conformance: WL-S78
    func testAnAnswerThisVersionCannotReadIsNotCounted() {
        for body: [String: Any] in [["status": "queued"], ["status": 1], [:]] {
            configure(answering(body))

            guard case .success(.notCounted)? = trial() else { return XCTFail("expected notCounted for \(body)") }
            WarpLink.reset()
        }
    }

    // conformance: WL-S78
    func testAUserIdTheServerWouldRefuseFailsWithoutARequest() {
        let t = answering(["status": "counted"])
        configure(t)

        // The server counts UTF-16 units, so 65 two-unit characters are too long.
        for userId in ["", String(repeating: "a", count: 129), String(repeating: "\u{1F600}", count: 65)] {
            guard case let .failure(.serverError(400, message))? = trial(userId) else {
                return XCTFail("expected a local 400 for \(userId.utf16.count) units")
            }
            XCTAssertEqual(message, "userId must be 1 to 128 characters")
        }
        XCTAssertEqual(t.requestCount(forPathContaining: path), 0)

        guard case .success? = trial(String(repeating: "a", count: 128)) else {
            return XCTFail("128 characters are allowed")
        }
    }

    // conformance: WL-S78
    func testTheDebugLogSaysWhyATrialWasNotCounted() {
        let cases = [
            ("not_set_up", "counting is off for this app in the dashboard"),
            ("no_install", "no WarpLink link led to this install"),
        ]
        for (reason, cause) in cases {
            let lines = logLines(answering(["status": "not_counted", "reason": reason]))

            XCTAssertEqual(
                lines.filter { $0.contains("Trial not counted") },
                ["[WarpLink] Trial not counted (\(reason)): \(cause)"]
            )
            XCTAssertFalse(lines.contains { $0.contains("person-42") })
        }
    }

    func testACountedTrialAndAReasonThisVersionDoesNotKnowLogNoReason() {
        for body: [String: Any] in [
            ["status": "counted", "reason": NSNull()], ["status": "not_counted", "reason": "person-42"],
        ] {
            let lines = logLines(answering(body))

            XCTAssertFalse(lines.contains { $0.contains("Trial not counted") || $0.contains("person-42") })
        }
    }

    /// The debug lines of one trial report for `person-42`.
    private func logLines(_ transport: InlineTransport) -> [String] {
        WarpLink.reset()
        configure(transport)
        var lines: [String] = []
        WarpLink.logger = Logger(debugEnabled: true, sink: { lines.append($0) })
        _ = trial("person-42")
        return lines
    }

    func testCallingBeforeConfigureFailsAsNotConfigured() {
        guard case .failure(.notConfigured)? = trial() else { return XCTFail("expected notConfigured") }
    }

    // conformance: WL-S78
    func testATransientFailureIsRetriedAndThenSucceeds() {
        var answers = [(500, ["error": ["code": "INTERNAL", "message": "no"]]), (200, ["status": "counted"])]
        let t = transport { request in
            let (status, body) = answers.removeFirst()
            return ReferralWire.answer(status, body, for: request)
        }
        configure(t)

        guard case .success(.counted)? = trial() else { return XCTFail("expected counted") }
        XCTAssertEqual(t.requestCount(forPathContaining: path), 2)
    }

    func testNoNetworkFailsAfterTheBoundedAttempts() {
        let t = transport { _ in (nil, nil, URLError(.notConnectedToInternet)) }
        configure(t)

        guard case .failure(.networkError)? = trial() else { return XCTFail("expected networkError") }
        XCTAssertEqual(t.requestCount(forPathContaining: path), RetryPolicy.maxAttempts)
    }

    func testARefusedKeyIsAnInvalidKeyAndIsNotAskedAgain() {
        let t = answering(["error": ["code": "UNAUTHORIZED", "message": "no"]], status: 401)
        configure(t)

        guard case .failure(.invalidApiKey)? = trial() else { return XCTFail("expected invalidApiKey") }
        XCTAssertEqual(t.requestCount(forPathContaining: path), 1)
    }

    // conformance: WL-S76
    func testAKeyTiedToAnotherAppIsItsOwnError() {
        let t = answering(["error": ["code": "KEY_APP_MISMATCH", "message": "no"]], status: 403)
        configure(t)

        guard case .failure(.keyAppMismatch)? = trial() else { return XCTFail("expected keyAppMismatch") }
        XCTAssertEqual(t.requestCount(forPathContaining: path), 1)
    }

    func testTheCompletionIsOptional() {
        let t = answering(["status": "counted"])
        configure(t)

        WarpLink.trialStarted(userId: "user-42")

        XCTAssertEqual(t.requestCount(forPathContaining: path), 1)
    }

    // conformance: WL-S78
    func testTheAnswerArrivesOnTheMainThread() {
        configure(answering(["status": "counted"]))
        SDKEnvironment.deliver = { work in DispatchQueue.main.async(execute: work) }
        let done = expectation(description: "completion")
        var onMain = false

        DispatchQueue.global().async {
            WarpLink.trialStarted(userId: "user-42") { _ in
                onMain = Thread.isMainThread
                done.fulfill()
            }
        }

        wait(for: [done], timeout: 5)
        XCTAssertTrue(onMain)
    }
}
