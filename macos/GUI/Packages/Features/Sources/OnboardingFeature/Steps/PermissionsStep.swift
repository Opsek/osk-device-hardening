import SwiftUI
import Domain
import DesignSystem

struct PermissionsStep: View {
    let statuses: [PermissionRequirement: PermissionStatus]
    let requirements: [PermissionRequirement]
    let onOpenURL: (URL) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.lg) {
            stepHeader(
                title: "A quick setup before we start",
                subtitle: "Everything OSsSecurity does runs locally on your Mac, with nothing sent or shared. To harden your device, we just need your permission to read system logs and apply changes to your security settings. It only takes a moment."
            )

            VStack(spacing: OpsekSpacing.md) {
                ForEach(requirements, id: \.self) { req in
                    permissionRow(req: req, status: statuses[req])
                }
            }
            Spacer()
        }
        .padding(OpsekSpacing.xl)
    }

    @ViewBuilder
    private func permissionRow(req: PermissionRequirement, status: PermissionStatus?) -> some View {
        // A denied row whose remediation has a deep link is a clickable container:
        // tapping anywhere opens the relevant System Settings pane so the user can
        // grant the permission, then the gate re-checks on return.
        let remediationURL: URL? = {
            if case .denied(let remediation) = status { return remediation.openSettingsURL }
            return nil
        }()
        let isActionable = (remediationURL != nil)

        if isActionable, let url = remediationURL {
            Button { onOpenURL(url) } label: {
                rowContent(req: req, status: status, showChevron: true)
            }
            .buttonStyle(.plain)
            .focusable(false)
            .accessibilityHint(Text("Opens System Settings to grant this permission"))
        } else {
            rowContent(req: req, status: status, showChevron: false)
        }
    }

    private func rowContent(req: PermissionRequirement, status: PermissionStatus?, showChevron: Bool) -> some View {
        // Icon states: granted = green check; denied = red cross; still checking
        // = neutral dotted circle. Red here is a deliberate, scoped exception to
        // the "one red element per screen" rule: this gate is the one blocking
        // screen where a red cross is the whole point (the user asked for it).
        let icon: String
        let tint: Color
        let a11y: String
        switch status {
        case .granted:
            icon = "checkmark.circle.fill"; tint = OpsekColors.success; a11y = "Granted"
        case .denied:
            icon = "xmark.circle.fill"; tint = OpsekColors.danger; a11y = "Not granted"
        case nil:
            icon = "circle.dotted"; tint = OpsekColors.textMuted; a11y = "Checking"
        }

        return HStack(spacing: OpsekSpacing.md) {
            Image(systemName: icon)
                .foregroundStyle(tint)
                .font(.title3)
                .accessibilityLabel(Text(a11y))
            VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                Text(req.label)
                    .opsekFont(.labelMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
                Text(req.description)
                    .opsekFont(.caption)
                    .foregroundStyle(OpsekColors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            if showChevron {
                Image(systemName: "chevron.right")
                    .opsekFont(.labelMedium)
                    .foregroundStyle(OpsekColors.textMuted)
                    .accessibilityHidden(true)
            }
        }
        .padding(OpsekSpacing.md)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                .fill(OpsekColors.surface)
        )
        .contentShape(Rectangle())
    }
}

private extension PermissionRequirement {
    var label: String {
        switch self {
        case .adminUser: return "Administrator account"
        case .fullDiskAccess: return "Full Disk Access"
        case .scriptTreeIntegrity: return "Hardening scripts present"
        }
    }
    var description: String {
        switch self {
        case .adminUser: return "Required to apply system changes that macOS protects."
        case .fullDiskAccess: return "Required to read system logs and existing backups on disk."
        case .scriptTreeIntegrity: return "The macOS hardening script drives the existing audit-reviewed routines."
        }
    }
}

@ViewBuilder
func stepHeader(title: String, subtitle: String) -> some View {
    VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
        Text(title)
            .opsekFont(.titleMedium)
            .foregroundStyle(OpsekColors.textPrimary)
        Text(subtitle)
            .opsekFont(.bodyMedium)
            .foregroundStyle(OpsekColors.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
