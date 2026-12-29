import XCTest
@testable import WarpLink

/// `android_referrer` is an invitation token from the Play referrer. `referrer` is a plain link id
/// from the Play referrer. Each reads as its own method.
final class ReferralMatchMethodTests: XCTestCase {

    private func decode(_ method: String) throws -> WarpLinkDeepLink {
        let json = #"{"linkId":"l","destination":"https://e.com","matchMethod":"\#(method)"}"#
        return try JSONDecoder().decode(WarpLinkDeepLink.self, from: Data(json.utf8))
    }

    // conformance: WL-S46
    func testReferrerAndAndroidReferrerReadAsDifferentMethods() {
        XCTAssertEqual(MatchMethod(rawValue: "referrer"), .referrer)
        XCTAssertEqual(MatchMethod(rawValue: "android_referrer"), .androidReferrer)
        XCTAssertNotEqual(MatchMethod.referrer, MatchMethod.androidReferrer)
    }

    // conformance: WL-S46
    func testAnUnknownMethodStillReadsAsNil() {
        XCTAssertNil(MatchMethod(rawValue: "referrers"))
        XCTAssertNil(MatchMethod(rawValue: ""))
    }

    // conformance: WL-S46
    func testACachedMatchAnsweredWithReferrerKeepsItsMethod() throws {
        XCTAssertEqual(try decode("referrer").matchMethod, .referrer)
        XCTAssertEqual(try decode("android_referrer").matchMethod, .androidReferrer)
    }

    // conformance: WL-S46
    func testEveryKnownMethodStillRoundTripsItsRawValue() {
        let all: [MatchMethod] = [.installToken, .androidReferrer, .referrer, .deviceId, .linkOpen, .probabilistic]

        for method in all {
            XCTAssertEqual(MatchMethod(rawValue: method.rawValue), method)
        }
    }
}
