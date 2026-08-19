import Foundation
import SwiftUI
import Core
import Domain

/// Drives the single-screen onboarding permission gate.
///
/// The app cannot apply or audit anything without an administrator account AND
/// Full Disk Access, so onboarding is a hard gate rather than a wizard: there
/// is no Skip, and "Continue" stays disabled until both permissions are granted.
/// Completing the gate persists `hasCompletedOnboarding`. The gate can be shown
/// again from Settings ("Show onboarding again"), which clears that flag.
@MainActor
public final class OnboardingViewModel: ObservableObject {
    /// The permissions the gate enforces. Script-tree integrity is intentionally
    /// not part of the gate (a broken install surfaces via the RootView banner).
    public static let requiredPermissions: [PermissionRequirement] = [.adminUser, .fullDiskAccess]

    @Published public private(set) var permissionStatuses: [PermissionRequirement: PermissionStatus] = [:]
    @Published public private(set) var isDismissed: Bool = false

    private let checkPermissions: CheckPermissionsUseCase
    private let settingsStore: SettingsStoring
    private let logger = AppLogger(category: .settings)

    public init(
        checkPermissions: CheckPermissionsUseCase,
        settingsStore: SettingsStoring
    ) {
        self.checkPermissions = checkPermissions
        self.settingsStore = settingsStore
    }

    /// True only when every required permission is granted. Gates "Continue".
    public var allRequiredPermissionsGranted: Bool {
        if Self.developerGateBypass { return true }
        return Self.requiredPermissions.allSatisfy { permissionStatuses[$0]?.isGranted == true }
    }

    /// Development/testing escape hatch for UNSIGNED local builds, where macOS
    /// frequently refuses to apply Full Disk Access to an ad-hoc-signed binary,
    /// so the gate can never be satisfied no matter how often it is granted.
    /// Enable with either of:
    ///   defaults write io.opsek.ossecurity.gui io.opsek.dev.skipPermissionGate -bool YES
    ///   OPSEK_DEV_SKIP_GATE=1 (launch env)
    /// Both are off and absent on a normal launch, so the gate stays hard for
    /// shipped, signed + notarized builds.
    static var developerGateBypass: Bool {
        // Compiled out of release builds entirely: a shipped, signed app must
        // never honour a defaults key or env var that skips the permission gate.
        #if DEBUG
        return UserDefaults.standard.bool(forKey: "io.opsek.dev.skipPermissionGate")
            || ProcessInfo.processInfo.environment["OPSEK_DEV_SKIP_GATE"] != nil
        #else
        return false
        #endif
    }

    public func refreshPermissions() async {
        permissionStatuses = await checkPermissions(requirements: Self.requiredPermissions)
    }

    public func finish() async {
        await markCompleted()
        isDismissed = true
    }

    // MARK: - Internals

    private func markCompleted() async {
        var settings = await settingsStore.load()
        guard !settings.hasCompletedOnboarding else { return }
        settings.hasCompletedOnboarding = true
        do {
            try await settingsStore.save(settings)
        } catch {
            // Worst case: the gate reappears on the next launch. Log so the
            // failure is at least observable instead of silently lost.
            logger.error("Onboarding completion persistence failed: \(error.localizedDescription)")
        }
    }
}
