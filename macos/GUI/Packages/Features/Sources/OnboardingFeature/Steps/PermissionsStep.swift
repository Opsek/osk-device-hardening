import SwiftUI
import Domain
import DesignSystem

struct PermissionsStep: View {
    let statuses: [PermissionRequirement: PermissionStatus]
    let onRefresh: () -> Void
    let onOpenURL: (URL) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.lg) {
            stepHeader(
                title: "Grant the permissions OPSEK needs",
                subtitle: "OPSEK Security never sends anything online. These permissions only let it read your audit logs and apply hardening locally."
            )
            VStack(spacing: OpsekSpacing.md) {
                ForEach(PermissionRequirement.allCases, id: \.self) { req in
                    permissionRow(req: req, status: statuses[req] ?? .granted)
                }
            }
            Spacer()
            HStack {
                Spacer()
                Button("Re-check permissions", action: onRefresh)
                    .buttonStyle(.plain)
                    .foregroundStyle(OpsekColors.accent)
            }
        }
        .padding(OpsekSpacing.xl)
    }

    private func permissionRow(req: PermissionRequirement, status: PermissionStatus) -> some View {
        HStack(spacing: OpsekSpacing.md) {
            Image(systemName: status.isGranted ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(status.isGranted ? OpsekColors.success : OpsekColors.warning)
                .font(.title3)
            VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                Text(req.label)
                    .font(OpsekTypography.labelMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
                Text(req.description)
                    .font(OpsekTypography.caption)
                    .foregroundStyle(OpsekColors.textSecondary)
            }
            Spacer()
            if case .denied(let remediation) = status, let url = remediation.openSettingsURL {
                Button("Open Settings") { onOpenURL(url) }
                    .buttonStyle(.plain)
                    .foregroundStyle(OpsekColors.accent)
                    .padding(.horizontal, OpsekSpacing.md)
                    .padding(.vertical, OpsekSpacing.sm)
                    .background(
                        RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                            .fill(OpsekColors.surfaceElevated)
                    )
            }
        }
        .padding(OpsekSpacing.md)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                .fill(OpsekColors.surface)
        )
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
        case .adminUser: return "Required to apply changes the OS protects."
        case .fullDiskAccess: return "Required to read /var/log and /var/backups."
        case .scriptTreeIntegrity: return "OPSEK Security drives the existing audit-reviewed scripts."
        }
    }
}

@ViewBuilder
func stepHeader(title: String, subtitle: String) -> some View {
    VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
        Text(title)
            .font(OpsekTypography.titleMedium)
            .foregroundStyle(OpsekColors.textPrimary)
        Text(subtitle)
            .font(OpsekTypography.bodyMedium)
            .foregroundStyle(OpsekColors.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
