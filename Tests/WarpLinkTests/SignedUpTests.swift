import XCTest
@testable import WarpLink

/// `signedUp(userId:)`: the clear name for a signup. It sends what
/// `claimReferral` sends.
final class SignedUpTests: ReferralTestCase {

    private let path = "/referrals/claims"
    private let installId = "6f1c1f0e-5a0e-4f3e-9d5b-0a1f1d3c9b11"

    private func answering(_ body: [String: Any]) -> InlineTransport {
        transport { ReferralWire.answer(200, body, for: $0) }
    }

    // conformance: WL-S80
    func testItSendsTheSameRequestAsClaimReferral() throws {
        let t = answering(["status": "none"])
        configure(t)
        ReferralServices.evidenceStore.remember(installId: installId)
        ReferralServices.evidenceStore.remember(token: liveToken, expiresAt: nil)

        WarpLink.claimReferral(installerId: " user-42 ") { _ in }
        let claim = try XCTUnwrap(t.lastBody(forPathContaining: path)) as NSDictionary
        WarpLink.signedUp(userId: " user-42 ")
        let signup = try XCTUnwrap(t.lastBody(forPathContaining: path)) as NSDictionary

        XCTAssertEqual(t.requestCount(forPathContaining: path), 2)
        XCTAssertEqual(signup, claim)
        XCTAssertEqual(signup["installer_id"] as? String, " user-42 ")
        XCTAssertEqual(signup["install_id"] as? String, installId)
    }

    // conformance: WL-S80
    func testItAnswersWithTheReferralWhenThereIsOne() {
        configure(answering(["status": "claimed", "referral_id": "ref-1"]))
        var answer: Result<ReferralClaimResult, WarpLinkError>?

        WarpLink.signedUp(userId: "user-42") { answer = $0 }

        guard case let .success(result)? = answer else { return XCTFail("expected a result") }
        XCTAssertEqual(result.status, .claimed)
        XCTAssertEqual(result.referralId, "ref-1")
    }

    // conformance: WL-S80
    func testAUserIdTheServerWouldRefuseFailsWithoutARequest() {
        let t = answering(["status": "none"])
        configure(t)

        for userId in ["", String(repeating: "a", count: 129)] {
            var answer: Result<ReferralClaimResult, WarpLinkError>?
            WarpLink.signedUp(userId: userId) { answer = $0 }
            guard case let .failure(.serverError(400, message))? = answer else {
                return XCTFail("expected a local 400 for \(userId.count) characters")
            }
            XCTAssertEqual(message, "userId must be 1 to 128 characters")
        }
        XCTAssertEqual(t.requestCount(forPathContaining: path), 0)
    }

    // conformance: WL-S80
    func testItFailsBeforeConfigure() {
        WarpLink.reset()
        var answer: Result<ReferralClaimResult, WarpLinkError>?

        WarpLink.signedUp(userId: "user-42") { answer = $0 }

        guard case .failure(.notConfigured)? = answer else { return XCTFail("expected not configured") }
    }
}
