import XCTest
@testable import WarpLink

/// A claim and a trial for one user against a transport that can hold the
/// attribution match and a tap's resolve.
class AttributionCallTestCase: ReferralTestCase {

    let installId = "6f1c1f0e-5a0e-4f3e-9d5b-0a1f1d3c9b11"
    let sent = SentRequestLog()
    var claims: [Result<ReferralClaimResult, WarpLinkError>] = []
    var trials: [Result<TrialStartedResult, WarpLinkError>] = []

    /// Holds every attribution match and tap resolve until the test answers it.
    lazy var gate = GatedTransport(
        holding: { request in
            let path = request.url?.path ?? ""
            return path.contains("/attribution/match") || path.contains("/links/resolve/")
        },
        otherwise: { [sent] request in
            sent.record(request)
            let path = request.url?.path ?? ""
            if path.hasSuffix("/referrals/claims") {
                return ReferralWire.answer(200, ["status": "claimed"], for: request)
            }
            if path.hasSuffix("/conversions") {
                return ReferralWire.answer(200, ["status": "counted"], for: request)
            }
            return ReferralWire.answer(200, ["valid": true, "domains": ["aplnk.to"]], for: request)
        }
    )

    var calls: Int {
        sent.count(forPathContaining: "/referrals/claims") + sent.count(forPathContaining: "/conversions")
    }

    func sentBody(_ path: String) throws -> [String: Any] {
        let data = try XCTUnwrap(sent.matching(pathContaining: path).last?.resolvedHTTPBody)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    /// Configures over this test's storage. The automatic check is on by
    /// default, as at an app launch.
    func launch(autoCheck: Bool = true, finished: Bool = false) {
        let name = "AttributionCallWait"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        storage = Storage(
            defaults: defaults, markerStore: InMemoryMarkerStore(), installMarkerStore: InMemoryMarkerStore()
        )
        if finished { storage.markAttributionComplete() }
        SDKEnvironment.makeStorage = { [storage] _ in storage! }
        WarpLink.configure(apiKey: apiKey, options: WarpLinkOptions(autoDeferredCheck: autoCheck))
    }

    func claimAndStartTrial() {
        WarpLink.claimReferral(installerId: "user-42") { self.claims.append($0) }
        WarpLink.trialStarted(userId: "user-42") { self.trials.append($0) }
    }
}
