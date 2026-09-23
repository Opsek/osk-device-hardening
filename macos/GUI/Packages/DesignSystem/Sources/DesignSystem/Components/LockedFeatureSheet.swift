import SwiftUI
import Domain
import Localization

/// Sheet presented when the user taps a feature they don't currently have
/// permissions for. Explains the missing requirement(s) and links straight
/// to the relevant System Settings pane.
public struct LockedFeatureSheet: View {
    public let title: String
    public let denials: [(requirement: PermissionRequirement, remediation: PermissionRemediation)]
    public let onDismiss: () -> Void
    public let onOpenSettings: (URL) -> Void

    public init(
        title: String,
        denials: [(requirement: PermissionRequirement, remediation: PermissionRemediation)],
        onDismiss: @escaping () -> Void,
        onOpenSettings: @escaping (URL) -> Void
    ) {
        self.title = title
        self.denials = denials
        self.onDismiss = onDismiss
        self.onOpenSettings = onOpenSettings
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.lg) {
            header
            ForEach(Array(denials.enumerated()), id: \.offset) { _, entry in
                remediationBlock(entry.remediation)
            }
            Spacer(minLength: 0)
            footer
        }
        .padding(OpsekSpacing.xl)
        .frame(minWidth: 460, minHeight: 360)
        .background(OpsekColors.surface)
    }

    private var header: some View {
        HStack(spacing: OpsekSpacing.md) {
            ZStack {
                Circle()
                    .fill(OpsekColors.accent.opacity(0.15))
                    .frame(width: 44, height: 44)
                Image(systemName: "lock.fill")
                    .font(.title3)
                    .foregroundStyle(OpsekColors.accent)
            }
            VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                Text(title)
                    .opsekFont(.titleMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
                Text("This action is unavailable until the requirements below are met.")
                    .opsekFont(.bodyMedium)
                    .foregroundStyle(OpsekColors.textSecondary)
            }
        }
    }

    private func remediationBlock(_ remediation: PermissionRemediation) -> some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
            Text(remediation.title)
                .opsekFont(.titleSmall)
                .foregroundStyle(OpsekColors.textPrimary)
            Text(remediation.explanation)
                .opsekFont(.bodyMedium)
                .foregroundStyle(OpsekColors.textSecondary)
            VStack(alignment: .leading, spacing: OpsekSpacing.xs) {
                ForEach(Array(remediation.steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .firstTextBaseline, spacing: OpsekSpacing.sm) {
                        Text("\(index + 1).")
                            .opsekFont(.labelMedium)
                            .foregroundStyle(OpsekColors.accent)
                        Text(step)
                            .opsekFont(.bodyMedium)
                            .foregroundStyle(OpsekColors.textPrimary)
                    }
                }
            }
            if let url = remediation.openSettingsURL {
                PrimaryButton(String(localized: L.Common.openSystemSettings), systemImage: "arrow.up.right.square") {
                    onOpenSettings(url)
                }
                .padding(.top, OpsekSpacing.xs)
            }
        }
        .padding(OpsekSpacing.lg)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                .fill(OpsekColors.surfaceElevated)
        )
    }

    private var footer: some View {
        HStack {
            Spacer()
            Button(String(localized: L.Common.close), action: onDismiss)
                .buttonStyle(.plain)
                .focusable(false)
                .keyboardShortcut(.cancelAction)
                .foregroundStyle(OpsekColors.textSecondary)
        }
    }
}

#if canImport(PreviewsMacros)
#Preview("LockedFeatureSheet") {
    LockedFeatureSheet(
        title: "Administrator privileges required",
        denials: [
            (
                .adminUser,
                PermissionRemediation(
                    title: "Administrator account required",
                    explanation: "Hardening modifies system settings that only admin users can change.",
                    steps: [
                        "Open System Settings > Users & Groups.",
                        "Toggle 'Allow this user to administer this computer'.",
                        "Log out and back in."
                    ],
                    openSettingsURL: URL(string: "x-apple.systempreferences:com.apple.preferences.users")
                )
            )
        ],
        onDismiss: {},
        onOpenSettings: { _ in }
    )
}
#endif
