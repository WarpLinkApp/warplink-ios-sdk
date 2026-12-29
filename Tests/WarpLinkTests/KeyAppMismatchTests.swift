import XCTest
@testable import WarpLink

/// A key tied to another app is told apart from a rejected key, on every
/// route that can answer it.
final class KeyAppMismatchTests: ReferralTestCase {

    private func mismatch(_ request: URLRequest) -> (Data?, URLResponse?, Error?) {
        ReferralWire.answer(403, ["error": ["code": "KEY_APP_MISMATCH", "message": "wrong app"]], for: request)
    }

    private func forbidden(_ request: URLRequest) -> (Data?, URLResponse?, Error?) {
        ReferralWire.answer(403, ["error": ["code": "FORBIDDEN", "message": "wrong key kind"]], for: request)
    }

    private func check() -> Result<WarpLinkDeepLink?, WarpLinkError>? {
        let results = Results()
        WarpLink.checkDeferredDeepLink { results.append($0) }
        return results.all.first
    }

    private func claim() -> Result<ReferralClaimResult, WarpLinkError>? {
        var captured: Result<ReferralClaimResult, WarpLinkError>?
        WarpLink.claimReferral(installerId: "user-42") { captured = $0 }
        return captured
    }

    // conformance: WL-S76
    func testADeferredCheckRefusedForAnotherAppIsKeyAppMismatch() {
        let t = transport(route: mismatch)
        configure(t)

        guard case .failure(.keyAppMismatch)? = check() else {
            return XCTFail("expected keyAppMismatch")
        }
        XCTAssertEqual(t.requestCount(forPathContaining: "/attribution/match"), 1, "a refusal is not retried")
    }

    // conformance: WL-S76
    func testAForbiddenDeferredCheckWithAnotherCodeStaysInvalidApiKey() {
        configure(transport(route: forbidden))

        guard case .failure(.invalidApiKey)? = check() else {
            return XCTFail("expected invalidApiKey")
        }
    }

    // conformance: WL-S76
    func testAForbiddenDeferredCheckWithNoBodyStaysInvalidApiKey() {
        configure(transport {
            let response = HTTPURLResponse(url: $0.url!, statusCode: 403, httpVersion: nil, headerFields: nil)!
            return (nil, response, nil)
        })

        guard case .failure(.invalidApiKey)? = check() else {
            return XCTFail("expected invalidApiKey")
        }
    }

    // conformance: WL-S76
    func testAUnauthorizedDeferredCheckStaysInvalidApiKey() {
        configure(transport { ReferralWire.answer(401, ["error": ["code": "KEY_APP_MISMATCH"]], for: $0) })

        guard case .failure(.invalidApiKey)? = check() else {
            return XCTFail("only a 403 carries the mismatch")
        }
    }

    // conformance: WL-S76
    func testAClaimRefusedForAnotherAppIsKeyAppMismatch() {
        configure(transport(route: mismatch))

        guard case .failure(.keyAppMismatch)? = claim() else {
            return XCTFail("expected keyAppMismatch")
        }
    }

    // conformance: WL-S76
    func testARedeemRefusedForAnotherAppIsKeyAppMismatch() {
        configure(transport(route: mismatch))

        guard case .failure(.keyAppMismatch)? = redeem(liveToken) else {
            return XCTFail("expected keyAppMismatch")
        }
        XCTAssertNotNil(pending.record, "the invitation is fine, so a corrected key can still redeem it")
    }

    func testTheMismatchTellsTheDeveloperWhichKeyToUse() {
        let text = WarpLinkError.keyAppMismatch.errorDescription ?? ""

        XCTAssertTrue(text.contains("different app"), text)
        XCTAssertTrue(text.contains("SDK keys"), text)
        XCTAssertFalse(text.contains("invalid"), "this key is valid, only for another app")
    }

    func testTheMismatchIsNotRetried() {
        XCTAssertFalse(RetryPolicy.isRetryable(.keyAppMismatch))
    }
}
