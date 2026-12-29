import XCTest
@testable import WarpLink

/// The cache is a convenience, never a source of failure. An entry that cannot
/// be decoded reads as empty and the SDK carries on. The bad entry stays until
/// the next write replaces it.
final class StorageCacheDecodeTests: XCTestCase {

    private var storage: Storage!
    private var defaults: UserDefaults!
    private let keys = StorageKeys()
    private let suiteName = "StorageCacheDecodeTests"

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        storage = Storage(
            defaults: defaults,
            markerStore: InMemoryMarkerStore(),
            installMarkerStore: InMemoryMarkerStore()
        )
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testCorruptAttributionReadsAsNilAndTheNextWriteReplacesIt() {
        defaults.set(Data("{not json".utf8), forKey: keys.cachedAttribution)

        XCTAssertNil(storage.cachedAttribution)

        storage.cachedAttribution = WarpLinkDeepLink(
            linkId: "link-new", destination: "https://example.com", isDeferred: true
        )
        XCTAssertEqual(storage.cachedAttribution?.linkId, "link-new")
    }

    func testAttributionOfTheWrongShapeReadsAsNil() {
        defaults.set(Data(#"{"destination":"https://example.com"}"#.utf8), forKey: keys.cachedAttribution)

        XCTAssertNil(storage.cachedAttribution)
    }

    func testAttributionWrittenByAnOlderSdkStillDecodes() {
        // Shape of the last encoder before the 1.2.0 evidence fields (ee174f4fc):
        // the synthesized Encodable output of WarpLinkDeepLink, which omits nil optionals.
        let older = """
            {"linkId":"link-old","destination":"https://example.com","customParams":{"promo":"summer"},\
            "isDeferred":true,"matchType":"probabilistic","matchConfidence":0.85,"matchGuaranteed":false}
            """
        defaults.set(Data(older.utf8), forKey: keys.cachedAttribution)

        let cached = storage.cachedAttribution
        XCTAssertEqual(cached?.linkId, "link-old")
        XCTAssertEqual(cached?.matchType, .probabilistic)
        XCTAssertEqual(cached?.matchConfidence, 0.85)
        XCTAssertEqual(cached?.customParams["promo"]?.stringValue, "summer")
        XCTAssertNil(cached?.attributionId)
        XCTAssertTrue(cached?.capturedParams.isEmpty ?? false)
    }

    func testDomainsOfTheWrongTypeReadAsEmpty() {
        defaults.set("go.acme.com", forKey: keys.domains)

        XCTAssertTrue(storage.cachedDomains.isEmpty)
    }

    func testDomainsWithNonStringEntriesReadAsEmpty() {
        defaults.set([1, 2], forKey: keys.domains)

        XCTAssertTrue(storage.cachedDomains.isEmpty)
    }
}
