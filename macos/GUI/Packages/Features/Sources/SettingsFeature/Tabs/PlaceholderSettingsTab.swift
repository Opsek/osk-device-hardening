import SwiftUI
import DesignSystem
import Localization

/// Shared empty-state used by tabs whose UI ships in a later iteration.
/// Their underlying preferences are already persisted by SettingsStoring, so
/// this view is purely informational.
public struct PlaceholderSettingsTab: View {
    public init() {}

    public var body: some View {
        VStack(spacing: OpsekSpacing.md) {
            Image(systemName: "wrench.and.screwdriver")
                .font(.system(size: 36))
                .foregroundStyle(OpsekColors.textMuted)
            Text(String(localized: L.Settings.Placeholder.title))
                .font(OpsekTypography.titleSmall)
                .foregroundStyle(OpsekColors.textPrimary)
            Text(String(localized: L.Settings.Placeholder.body))
                .font(OpsekTypography.bodyMedium)
                .foregroundStyle(OpsekColors.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
        }
        .padding(OpsekSpacing.xxl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OpsekColors.background)
    }
}
