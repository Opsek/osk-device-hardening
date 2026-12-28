import SwiftUI
import Domain
import Localization

/// The banner and its sheet share one nonempty snapshot. SwiftUI receives
/// the selected denials with the presentation, including on the first click.
public struct PermissionReview: Identifiable {
    public typealias Denial = (requirement: PermissionRequirement, settingsURL: URL?)
    public let denials: [Denial]
    public var id: [PermissionRequirement] { denials.map(\.requirement) }
    public var title: LocalizedStringResource { LockedFeatureSheet.heading(for: id) }
    public var diskAccess: Denial? { denials.first { $0.requirement == .fullDiskAccess } }

    public init?(statuses: [PermissionRequirement: PermissionStatus]) {
        let entries = PermissionRequirement.allCases.compactMap { key -> Denial? in
            guard case .denied(let settingsURL) = statuses[key] else { return nil }
            return (key, settingsURL)
        }
        guard !entries.isEmpty else { return nil }
        denials = entries
    }
}

/// Sheet presented when the user taps a feature they don't currently have
/// permissions for. Explains each missing requirement and links straight
/// to the relevant System Settings pane.
public struct LockedFeatureSheet: View {
    public let title: String
    public let denials: [PermissionReview.Denial]
    public let onDismiss: () -> Void
    public let onOpenSettings: (URL) -> Void

    public init(
        title: String,
        denials: [PermissionReview.Denial],
        onDismiss: @escaping () -> Void,
        onOpenSettings: @escaping (URL) -> Void
    ) {
        self.title = title
        self.denials = denials
        self.onDismiss = onDismiss
        self.onOpenSettings = onOpenSettings
    }

    public static func heading(for requirements: [PermissionRequirement]) -> LocalizedStringResource {
        guard requirements.count == 1, let requirement = requirements.first else {
            return L.Root.permissionsNeedAttention(requirements.count)
        }
        switch requirement {
        case .adminUser: return L.Permissions.adminRequired
        case .fullDiskAccess: return L.Permissions.fullDiskAccessRequired
        case .scriptTreeIntegrity: return L.Permissions.scriptTreeMissing
        }
    }

    static func guidance(
        for requirement: PermissionRequirement
    ) -> (reason: LocalizedStringResource, steps: [LocalizedStringResource]) {
        switch requirement {
        case .fullDiskAccess:
            return (L.Permissions.diskReason, [L.Permissions.diskOpen, L.Permissions.diskToggle, L.Permissions.diskRestart])
        case .adminUser:
            return (L.Permissions.adminReason, [L.Permissions.adminStep])
        case .scriptTreeIntegrity:
            return (L.Permissions.scriptReason, [L.Permissions.scriptStep])
        }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.lg) {
            header
            ViewThatFits(in: .vertical) {
                instructions.fixedSize(horizontal: false, vertical: true)
                ScrollView { instructions.opsekScrollIndicators() }
            }
            .frame(maxHeight: 360)
            footer
        }
        .padding(OpsekSpacing.xl)
        .frame(width: 540)
        .fixedSize(horizontal: false, vertical: true)
        .background(OpsekColors.surface)
    }

    private var instructions: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.md) {
            ForEach(denials, id: \.requirement, content: guidanceBlock)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
            Text(title)
                .opsekFont(.titleMedium)
                .foregroundStyle(OpsekColors.textPrimary)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private func guidanceBlock(_ denial: PermissionReview.Denial) -> some View {
        let guidance = Self.guidance(for: denial.requirement)
        return VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
            if denials.count > 1 {
                Text(Self.heading(for: [denial.requirement]))
                    .opsekFont(.titleSmall)
                    .foregroundStyle(OpsekColors.textPrimary)
            }
            Text(guidance.reason)
                .opsekFont(.bodyMedium)
                .foregroundStyle(OpsekColors.t65)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, OpsekSpacing.xs)
            ForEach(Array(guidance.steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: OpsekSpacing.sm) {
                    Text("\(index + 1).")
                        .opsekFont(.labelMedium)
                        .foregroundStyle(OpsekColors.textPrimary)
                    Text(step)
                        .opsekFont(.bodyMedium)
                        .foregroundStyle(OpsekColors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if denial.requirement == .fullDiskAccess && index == 1 {
                    switchExample
                }
            }
            if denials.count > 1, let url = denial.settingsURL {
                settingsButton(url)
            }
        }
        .padding(OpsekSpacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(OpsekColors.surfaceElevated, in: RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium))
    }

    private var switchExample: some View {
        HStack(spacing: OpsekSpacing.sm) {
            Text("Opsek Hardening").opsekFont(.labelMedium)
            Spacer()
            Text(L.Permissions.switchOff).opsekFont(.caption)
            Toggle("", isOn: .constant(false)).labelsHidden()
            Image(systemName: "arrow.right")
            Toggle("", isOn: .constant(true)).labelsHidden()
            Text(L.Permissions.switchOn).opsekFont(.caption)
        }
        .foregroundStyle(OpsekColors.textPrimary)
        .toggleStyle(.switch)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .padding(OpsekSpacing.md)
        .background(OpsekColors.surface, in: RoundedRectangle(cornerRadius: OpsekSpacing.Radius.row))
    }

    private func settingsButton(_ url: URL) -> some View {
        OpsekButton(.primary, String(localized: L.Common.openSystemSettings), systemImage: "arrow.up.right.square") {
            onOpenSettings(url)
        }
    }

    private var footer: some View {
        HStack(spacing: OpsekSpacing.md) {
            Spacer()
            OpsekButton(.secondary, String(localized: L.Common.close), action: onDismiss)
                .keyboardShortcut(.cancelAction)
            if denials.count == 1, let url = denials.first?.settingsURL {
                settingsButton(url)
            }
        }
    }
}

#if canImport(PreviewsMacros)
#Preview("LockedFeatureSheet") {
    LockedFeatureSheet(
        title: String(localized: L.Permissions.adminRequired),
        denials: [(.adminUser, URL(string: "x-apple.systempreferences:com.apple.preferences.users"))],
        onDismiss: {},
        onOpenSettings: { _ in }
    )
}
#endif
