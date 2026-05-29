import SwiftUI
import Domain
import DesignSystem

struct PermissionsStep: View {
    let statuses: [PermissionRequirement: PermissionStatus]
    let onRefresh: () -> Void
    let onOpenURL: (URL) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.lg) {
            VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
                stepHeader(
                    title: "The macOS hardening script by OPSEK needs a few permissions",
                    subtitle: "No data is being sent online or shared. Permissions are required to read your system logs and apply the hardening commands locally."
                )
                Text("Should take about a minute.")
                    .font(OpsekTypography.caption)
                    .foregroundStyle(OpsekColors.textMuted)
            }

            HStack(alignment: .center) {
                Spacer()
                Button(action: onRefresh) {
                    Label("Re-check permissions", systemImage: "arrow.clockwise")
                        .font(OpsekTypography.labelMedium)
                }
                .buttonStyle(.plain)
                .foregroundStyle(OpsekColors.accent)
                .padding(.horizontal, OpsekSpacing.md)
                .padding(.vertical, OpsekSpacing.sm)
                .background(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                        .fill(OpsekColors.accent.opacity(0.10))
                )
                .help("Click after granting a permission in System Settings.")
            }

            VStack(spacing: OpsekSpacing.md) {
                ForEach(PermissionRequirement.allCases, id: \.self) { req in
                    permissionRow(req: req, status: statuses[req] ?? .granted)
                }
            }
            Spacer()
        }
        .padding(OpsekSpacing.xl)
    }

    private func permissionRow(req: PermissionRequirement, status: PermissionStatus) -> some View {
        HStack(spacing: OpsekSpacing.md) {
            Image(systemName: status.isGranted ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(status.isGranted ? OpsekColors.success : OpsekColors.warning)
                .font(.title3)
                .accessibilityLabel(Text(status.isGranted ? "Granted" : "Not granted"))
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
            .font(OpsekTypography.titleMedium)
            .foregroundStyle(OpsekColors.textPrimary)
        Text(subtitle)
            .font(OpsekTypography.bodyMedium)
            .foregroundStyle(OpsekColors.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
