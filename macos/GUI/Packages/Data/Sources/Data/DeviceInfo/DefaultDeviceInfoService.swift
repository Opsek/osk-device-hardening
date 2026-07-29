import Foundation
import IOKit
import Domain

/// Reads device facts from the IORegistry, sysctl and ProcessInfo. All
/// values are static for the lifetime of the process, so the service
/// resolves them once.
public struct DefaultDeviceInfoService: DeviceInfoProviding {
    public init() {}

    public func deviceInfo() -> DeviceInfo {
        DeviceInfo(
            modelName: Self.deviceTreeProductName()
                ?? Self.friendlyModelName(from: Self.sysctlString("hw.model")),
            chipName: Self.chipName(),
            osVersion: Self.osVersionString()
        )
    }

    /// Apple silicon exposes the marketing name ("MacBook Pro") in the
    /// device tree; identifiers like "Mac15,6" no longer encode the family.
    /// Returns nil on Intel Macs and in sandboxed contexts without access,
    /// where the sysctl fallback still applies.
    static func deviceTreeProductName() -> String? {
        let entry = IORegistryEntryFromPath(kIOMainPortDefault, "IODeviceTree:/product")
        guard entry != IO_OBJECT_NULL else { return nil }
        defer { IOObjectRelease(entry) }
        guard let property = IORegistryEntryCreateCFProperty(
            entry, "product-name" as CFString, kCFAllocatorDefault, 0
        )?.takeRetainedValue() as? Data else { return nil }
        var name = String(decoding: property, as: UTF8.self)
            .trimmingCharacters(in: CharacterSet(charactersIn: "\0").union(.whitespacesAndNewlines))
        // "MacBook Pro (14-inch, Nov 2023)" overflows a header pill; the
        // parenthetical adds nothing for identification purposes.
        if let parenthesis = name.firstIndex(of: "(") {
            name = String(name[..<parenthesis]).trimmingCharacters(in: .whitespaces)
        }
        return name.isEmpty ? nil : name
    }

    // MARK: - Readers

    /// Returns a sysctl string value, or nil when the key is missing.
    static func sysctlString(_ key: String) -> String? {
        var size = 0
        guard sysctlbyname(key, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(key, &buffer, &size, nil, 0) == 0 else { return nil }
        return String(cString: buffer)
    }

    /// "Mac14,10" reads as noise to most users; map the identifier family to
    /// the marketing line. Unknown families fall back to the raw identifier,
    /// which is still accurate, just less friendly.
    static func friendlyModelName(from identifier: String?) -> String {
        guard let identifier, !identifier.isEmpty else { return "Mac" }
        let families: [(prefix: String, name: String)] = [
            ("MacBookPro", "MacBook Pro"),
            ("MacBookAir", "MacBook Air"),
            ("MacBook",    "MacBook"),
            ("Macmini",    "Mac mini"),
            ("MacStudio",  "Mac Studio"),
            ("MacPro",     "Mac Pro"),
            ("iMac",       "iMac")
        ]
        for family in families where identifier.hasPrefix(family.prefix) {
            return family.name
        }
        // Apple-silicon-era identifiers ("Mac14,10") no longer encode the
        // line, so the raw identifier is the best truthful fallback.
        return identifier
    }

    /// "Apple M2 Pro" on Apple silicon, "Intel" summary on Intel Macs.
    static func chipName() -> String? {
        guard let brand = sysctlString("machdep.cpu.brand_string"), !brand.isEmpty else {
            return nil
        }
        if brand.hasPrefix("Apple ") {
            return brand
        }
        // Intel brand strings are long ("Intel(R) Core(TM) i7-9750H CPU @
        // 2.60GHz"); compress to the family token users recognize.
        if brand.contains("Intel") {
            if let coreRange = brand.range(of: #"i\d-?\w*"#, options: .regularExpression) {
                return "Intel Core \(brand[coreRange])"
            }
            return "Intel"
        }
        return brand
    }

    static func osVersionString() -> String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        if version.patchVersion > 0 {
            return "macOS \(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
        }
        return "macOS \(version.majorVersion).\(version.minorVersion)"
    }
}
