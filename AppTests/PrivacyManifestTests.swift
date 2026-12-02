// Covers: #11 (App Store privacy manifest)
import XCTest
@testable import WhiteoutNavigator

/// The app bundle ships a privacy manifest that says no tracking, no collected data,
/// and declares the file-timestamp API the offline tile cache uses.
final class PrivacyManifestTests: XCTestCase {
    func testManifestIsInTheAppBundle() throws {
        let bundle = Bundle(for: AppEnvironment.self)
        let url = try XCTUnwrap(bundle.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"),
                                "PrivacyInfo.xcprivacy is missing from the app bundle")
        let plist = try XCTUnwrap(
            PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: Any])

        XCTAssertEqual(plist["NSPrivacyTracking"] as? Bool, false)
        XCTAssertEqual((plist["NSPrivacyCollectedDataTypes"] as? [Any])?.count, 0)

        let apis = try XCTUnwrap(plist["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        let timestamp = apis.first { $0["NSPrivacyAccessedAPIType"] as? String == "NSPrivacyAccessedAPICategoryFileTimestamp" }
        XCTAssertEqual(timestamp?["NSPrivacyAccessedAPITypeReasons"] as? [String], ["C617.1"])
    }
}
