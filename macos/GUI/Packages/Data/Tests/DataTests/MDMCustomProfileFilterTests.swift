import XCTest
import Domain
@testable import Data

/// Covers the pure payload-subsetting step behind custom MDM generation.
/// The fixture mirrors the structure profile_generator.sh emits: a
/// Configuration header whose PayloadContent carries one dictionary per
/// policy, each stamped with a stable `io.opsek.hardening.*.<uuid>` identifier.
final class MDMCustomProfileFilterTests: XCTestCase {
    private static let fixture = """
    <?xml version="1.0" encoding="UTF-8"?>
    <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
    <plist version="1.0">
    <dict>
        <key>PayloadContent</key>
        <array>
            <dict>
                <key>PayloadType</key>
                <string>com.apple.mobiledevice.passwordpolicy</string>
                <key>PayloadIdentifier</key>
                <string>io.opsek.hardening.password.aaaa-1111</string>
                <key>PayloadUUID</key>
                <string>aaaa-1111</string>
                <key>PayloadDisplayName</key>
                <string>Password Policy</string>
                <key>minLength</key>
                <integer>16</integer>
            </dict>
            <dict>
                <key>PayloadType</key>
                <string>com.apple.applicationaccess</string>
                <key>PayloadIdentifier</key>
                <string>io.opsek.hardening.restrictions.bbbb-2222</string>
                <key>PayloadUUID</key>
                <string>bbbb-2222</string>
                <key>PayloadDisplayName</key>
                <string>System Restrictions</string>
                <key>allowAirDrop</key>
                <false/>
            </dict>
            <dict>
                <key>PayloadType</key>
                <string>com.apple.applicationaccess</string>
                <key>PayloadIdentifier</key>
                <string>io.opsek.hardening.sharing.cccc-3333</string>
                <key>PayloadUUID</key>
                <string>cccc-3333</string>
                <key>PayloadDisplayName</key>
                <string>Sharing Restrictions</string>
                <key>allowMediaSharing</key>
                <false/>
            </dict>
        </array>
        <key>PayloadDescription</key>
        <string>macOS security settings from Opsek Hardening, paranoid profile.</string>
        <key>PayloadDisplayName</key>
        <string>Opsek Hardening (paranoid)</string>
        <key>PayloadIdentifier</key>
        <string>io.opsek.hardening.paranoid.dddd-4444</string>
        <key>PayloadRemovalDisallowed</key>
        <true/>
        <key>PayloadScope</key>
        <string>System</string>
        <key>PayloadType</key>
        <string>Configuration</string>
        <key>PayloadUUID</key>
        <string>dddd-4444</string>
        <key>PayloadVersion</key>
        <integer>1</integer>
    </dict>
    </plist>
    """.data(using: .utf8)!

    private func parse(_ data: Data) throws -> [String: Any] {
        let parsed = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
        return try XCTUnwrap(parsed as? [String: Any])
    }

    private func payloads(of root: [String: Any]) throws -> [[String: Any]] {
        try XCTUnwrap(root["PayloadContent"] as? [[String: Any]])
    }

    func testKeepsOnlyThePayloadsMatchingThePrefixes() throws {
        let output = try DefaultMDMGenerationService.subsetMobileconfig(
            Self.fixture,
            keepingPrefixes: ["io.opsek.hardening.password."]
        )

        let kept = try payloads(of: parse(output))
        XCTAssertEqual(kept.count, 1)
        XCTAssertEqual(kept.first?["PayloadIdentifier"] as? String, "io.opsek.hardening.password.aaaa-1111")
        // The payload dictionary must pass through the subset untouched.
        XCTAssertEqual(kept.first?["minLength"] as? Int, 16)
    }

    func testMultiPrefixSelectionKeepsBothApplicationAccessPayloads() throws {
        let output = try DefaultMDMGenerationService.subsetMobileconfig(
            Self.fixture,
            keepingPrefixes: ["io.opsek.hardening.restrictions.", "io.opsek.hardening.sharing."]
        )

        let identifiers = try payloads(of: parse(output)).compactMap { $0["PayloadIdentifier"] as? String }
        XCTAssertEqual(
            Set(identifiers),
            ["io.opsek.hardening.restrictions.bbbb-2222", "io.opsek.hardening.sharing.cccc-3333"]
        )
    }

    func testRestampsTheProfileHeaderAsCustom() throws {
        let output = try DefaultMDMGenerationService.subsetMobileconfig(
            Self.fixture,
            keepingPrefixes: ["io.opsek.hardening.password."]
        )

        let root = try parse(output)
        let identifier = try XCTUnwrap(root["PayloadIdentifier"] as? String)
        let uuid = try XCTUnwrap(root["PayloadUUID"] as? String)
        XCTAssertTrue(identifier.hasPrefix("io.opsek.hardening.custom."))
        XCTAssertEqual(identifier, "io.opsek.hardening.custom.\(uuid)")
        XCTAssertEqual(uuid, uuid.lowercased())
        XCTAssertNotEqual(uuid, "dddd-4444", "The custom profile must not reuse the source UUID")
        XCTAssertEqual(root["PayloadDisplayName"] as? String, "Opsek Hardening (custom)")
        XCTAssertEqual(root["PayloadDescription"] as? String, "macOS security settings from Opsek Hardening, custom profile.")
        // Installation-relevant header keys survive the restamp.
        XCTAssertEqual(root["PayloadType"] as? String, "Configuration")
        XCTAssertEqual(root["PayloadScope"] as? String, "System")
        XCTAssertEqual(root["PayloadRemovalDisallowed"] as? Bool, true)
    }

    func testThrowsWhenAPrefixMatchesNothing() {
        XCTAssertThrowsError(
            try DefaultMDMGenerationService.subsetMobileconfig(
                Self.fixture,
                keepingPrefixes: ["io.opsek.hardening.password.", "io.opsek.hardening.dns."]
            )
        ) { error in
            guard case MDMGenerationError.generationFailed(let message) = error else {
                return XCTFail("Unexpected error: \(error)")
            }
            XCTAssertTrue(message.contains("io.opsek.hardening.dns."), "The missing prefix must be named: \(message)")
        }
    }

    func testThrowsOnUnparseableInput() {
        XCTAssertThrowsError(
            try DefaultMDMGenerationService.subsetMobileconfig(
                Data("not a plist".utf8),
                keepingPrefixes: ["io.opsek.hardening.password."]
            )
        )
    }
}
