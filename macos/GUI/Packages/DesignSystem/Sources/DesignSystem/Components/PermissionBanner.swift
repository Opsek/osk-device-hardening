import SwiftUI
import Localization

public struct PermissionBanner: View {
    @Environment(\.opsekUIScale) private var uiScale
    private let review: PermissionReview
    private let onReview: () -> Void
    private let onOpenSettings: (URL) -> Void

    public init(review: PermissionReview, onReview: @escaping () -> Void, onOpenSettings: @escaping (URL) -> Void) {
        self.review = review
        self.onReview = onReview
        self.onOpenSettings = onOpenSettings
    }

    public var body: some View {
        HStack(alignment: .center, spacing: OpsekSpacing.md * uiScale) {
            symbol
            VStack(alignment: .leading, spacing: OpsekSpacing.xs) {
                Text(review.title)
                    .opsekFont(.labelMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
                if review.denials.count > 1 {
                    Text(review.denials.map {
                        String(localized: LockedFeatureSheet.heading(for: [$0.requirement]))
                    }.joined(separator: " · "))
                        .opsekFont(.caption)
                }
                if review.diskAccess != nil {
                    Text(L.Permissions.diskReason)
                        .opsekFont(.bodyMedium)
                }
            }
            .foregroundStyle(OpsekColors.t65)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)

            actions
                .layoutPriority(1)
        }
        .padding(.horizontal, OpsekSpacing.xl)
        .padding(.vertical, OpsekSpacing.md * uiScale)
        .background(OpsekColors.surface)
        .overlay(alignment: .bottom) {
            Rectangle().fill(OpsekColors.border).frame(height: 1)
        }
    }

    var symbol: some View {
        Image(systemName: "lock.shield.fill")
            .opsekFont(.iconMedium)
            .foregroundStyle(OpsekColors.accent)
            .accessibilityHidden(true)
    }

    var actions: some View {
        PermissionActions(settingsURL: review.diskAccess?.settingsURL,
                          onReview: onReview, onOpenSettings: onOpenSettings)
    }
}

private struct PermissionActions: View {
    @Environment(\.opsekUIScale) private var uiScale
    let settingsURL: URL?
    let onReview: () -> Void
    let onOpenSettings: (URL) -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: OpsekSpacing.sm * uiScale) { buttons }
                .fixedSize()
            VStack(alignment: .trailing, spacing: OpsekSpacing.sm * uiScale) { buttons }
        }
    }

    @ViewBuilder
    private var buttons: some View {
        OpsekButton(.subtle, String(localized: L.Root.review), systemImage: "info.circle", size: .sm, action: onReview)
        if let url = settingsURL {
            OpsekButton(.subtle, String(localized: L.Common.openSystemSettings), size: .sm) { onOpenSettings(url) }
        }
    }
}
