import XCTest

/// What the privacy manifest declares. App Store review reads it, so a lost
/// declaration has to fail here first.
final class PrivacyManifestTests: XCTestCase {

    private func manifest() throws -> [String: Any] {
        let file = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/WarpLink/PrivacyInfo.xcprivacy")
        let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: file), format: nil)
        return try XCTUnwrap(plist as? [String: Any])
    }

    /// The entry of `list` whose `key` is `value`.
    private func entry(_ value: String, keyed key: String, in list: String) throws -> [String: Any] {
        let entries = try XCTUnwrap(manifest()[list] as? [[String: Any]])
        return try XCTUnwrap(entries.first { $0[key] as? String == value }, "\(value) is not declared")
    }

    func testTheFileTimestampReasonIsDeclared() throws {
        let timestamp = try entry(
            "NSPrivacyAccessedAPICategoryFileTimestamp",
            keyed: "NSPrivacyAccessedAPIType", in: "NSPrivacyAccessedAPITypes"
        )
        XCTAssertEqual(timestamp["NSPrivacyAccessedAPITypeReasons"] as? [String], ["C617.1"])
    }

    /// The server keeps both on the install that a user id is stored with.
    func testTheDeviceIdAndTheReinstallFlagAreDeclaredLinkedAndNotUsedForTracking() throws {
        for type in ["NSPrivacyCollectedDataTypeDeviceID", "NSPrivacyCollectedDataTypeOtherDataTypes"] {
            let declared = try entry(type, keyed: "NSPrivacyCollectedDataType", in: "NSPrivacyCollectedDataTypes")
            XCTAssertEqual(declared["NSPrivacyCollectedDataTypeLinked"] as? Bool, true, type)
            XCTAssertEqual(declared["NSPrivacyCollectedDataTypeTracking"] as? Bool, false, type)
        }
    }

    func testTheUserIdIsDeclaredLinkedAndNotUsedForTracking() throws {
        let userId = try entry(
            "NSPrivacyCollectedDataTypeUserID",
            keyed: "NSPrivacyCollectedDataType", in: "NSPrivacyCollectedDataTypes"
        )
        XCTAssertEqual(userId["NSPrivacyCollectedDataTypeLinked"] as? Bool, true)
        XCTAssertEqual(userId["NSPrivacyCollectedDataTypeTracking"] as? Bool, false)
        XCTAssertEqual(userId["NSPrivacyCollectedDataTypePurposes"] as? [String], [
            "NSPrivacyCollectedDataTypePurposeAppFunctionality",
            "NSPrivacyCollectedDataTypePurposeAnalytics",
        ])
    }
}
