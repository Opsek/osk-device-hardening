import SwiftUI
import Domain

/// Wraps any button content with a permission-aware "locked" state.
/// - When all `requirements` are `.granted` in `statuses`, the label renders
///   unchanged and `action` runs on tap.
/// - When any requirement is not `.granted`, the button is dimmed and
///   overlaid with a lock badge. A requirement missing from `statuses` also
///   counts as not granted. Tapping the button presents a
///   `LockedFeatureSheet` that lists only the `.denied` requirements.
public struct LockedFeatureButton<Label: View>: View {
    private let title: String
    private let systemImage: String?
    private let requirements: [PermissionRequirement]
    private let statuses: [PermissionRequirement: PermissionStatus]
    private let lockedSheetTitle: String
    private let action: () -> Void
    private let onOpenSettings: (URL) -> Void
    private let label: () -> Label

    @State private var showingSheet = false

    public init(
        title: String,
        systemImage: String? = nil,
        requirements: [PermissionRequirement],
        statuses: [PermissionRequirement: PermissionStatus],
        lockedSheetTitle: String = "Permissions required",
        action: @escaping () -> Void,
        onOpenSettings: @escaping (URL) -> Void,
        @ViewBuilder label: @escaping () -> Label
    ) {
        self.title = title
        self.systemImage = systemImage
        self.requirements = requirements
        self.statuses = statuses
        self.lockedSheetTitle = lockedSheetTitle
        self.action = action
        self.onOpenSettings = onOpenSettings
        self.label = label
    }

    public var body: some View {
        Button(action: handleTap) {
            label()
                .overlay(alignment: .topTrailing) {
                    if !missingRequirements.isEmpty {
                        Image(systemName: "lock.fill")
                            .font(.caption)
                            .foregroundStyle(OpsekColors.textPrimary)
                            .padding(OpsekSpacing.xs)
                            .background(
                                Circle().fill(OpsekColors.accent)
                            )
                            .offset(x: 6, y: -6)
                    }
                }
                .opacity(missingRequirements.isEmpty ? 1.0 : 0.55)
        }
        .buttonStyle(.plain)
        .focusable(false)
        .help(missingRequirements.isEmpty ? title : "Permissions required to \(title)")
        .sheet(isPresented: $showingSheet) {
            LockedFeatureSheet(
                title: lockedSheetTitle,
                denials: deniedEntries,
                onDismiss: { showingSheet = false },
                onOpenSettings: { url in
                    showingSheet = false
                    onOpenSettings(url)
                }
            )
        }
    }

    private var missingRequirements: [PermissionRequirement] {
        requirements.filter { statuses[$0]?.isGranted != true }
    }

    private var deniedEntries: [(requirement: PermissionRequirement, remediation: PermissionRemediation)] {
        missingRequirements.compactMap { requirement in
            guard case .denied(let remediation) = statuses[requirement] else { return nil }
            return (requirement, remediation)
        }
    }

    private func handleTap() {
        if missingRequirements.isEmpty {
            action()
        } else {
            showingSheet = true
        }
    }
}

/// Convenience initializer that uses `LockedFeatureDefaultLabel`, so callers
/// do not repeat the label styling.
public extension LockedFeatureButton where Label == LockedFeatureDefaultLabel {
    init(
        title: String,
        systemImage: String? = nil,
        requirements: [PermissionRequirement],
        statuses: [PermissionRequirement: PermissionStatus],
        lockedSheetTitle: String = "Permissions required",
        action: @escaping () -> Void,
        onOpenSettings: @escaping (URL) -> Void
    ) {
        self.init(
            title: title,
            systemImage: systemImage,
            requirements: requirements,
            statuses: statuses,
            lockedSheetTitle: lockedSheetTitle,
            action: action,
            onOpenSettings: onOpenSettings,
            label: { LockedFeatureDefaultLabel(title: title, systemImage: systemImage) }
        )
    }
}

public struct LockedFeatureDefaultLabel: View {
    public let title: String
    public let systemImage: String?

    public init(title: String, systemImage: String?) {
        self.title = title
        self.systemImage = systemImage
    }

    public var body: some View {
        HStack(spacing: OpsekSpacing.sm) {
            if let systemImage {
                Image(systemName: systemImage)
            }
            Text(title)
                .opsekFont(.labelMedium)
        }
        .foregroundStyle(OpsekColors.textPrimary)
        .padding(.horizontal, OpsekSpacing.lg)
        .padding(.vertical, OpsekSpacing.md)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                .fill(OpsekColors.surfaceElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                        .stroke(OpsekColors.border, lineWidth: 1)
                )
        )
    }
}

#if canImport(PreviewsMacros)
#Preview("LockedFeatureButton - granted") {
    LockedFeatureButton(
        title: "Apply hardening",
        systemImage: "shield",
        requirements: [.adminUser, .scriptTreeIntegrity],
        statuses: [
            .adminUser: .granted,
            .scriptTreeIntegrity: .granted
        ],
        action: {},
        onOpenSettings: { _ in }
    )
    .padding(OpsekSpacing.xl)
    .background(OpsekColors.background)
}

#Preview("LockedFeatureButton - locked") {
    LockedFeatureButton(
        title: "Apply hardening",
        systemImage: "shield",
        requirements: [.adminUser],
        statuses: [
            .adminUser: .denied(remediation: PermissionRemediation(
                title: "Administrator account required",
                explanation: "Hardening modifies protected system settings.",
                steps: ["Open Users & Groups", "Toggle admin"],
                openSettingsURL: URL(string: "x-apple.systempreferences:com.apple.preferences.users")
            ))
        ],
        lockedSheetTitle: "Administrator privileges required",
        action: {},
        onOpenSettings: { _ in }
    )
    .padding(OpsekSpacing.xl)
    .background(OpsekColors.background)
}
#endif
