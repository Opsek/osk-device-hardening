import SwiftUI
import AppKit
import Domain
import DesignSystem
import Localization

/// Use the same profile controls as Modules, counting the generated payloads.
public struct MDMView: View {
    @StateObject private var viewModel: MDMViewModel
    @Environment(\.opsekUIScale) private var uiScale
    @State private var confirmingSharing = false
    public init(viewModel: MDMViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    public var body: some View {
        VStack(spacing: OpsekSpacing.md) {
            selectorCard
                .padding(.horizontal, OpsekSpacing.xl)
            ScrollViewReader { reader in
                OpsekPageScrollView {
                    VStack(alignment: .leading, spacing: OpsekSpacing.lg) {
                        if let result = viewModel.lastResult {
                            resultCard(result: result)
                        }
                        if let error = viewModel.error {
                            errorBanner(error)
                            if let detail = viewModel.technicalDetail {
                                DisclosureGroup(String(localized: L.Common.showTechnicalLog)) {
                                    Text(verbatim: detail)
                                        .textSelection(.enabled)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                        }
                        payloadsCard
                        explainerCard
                    }
                    .id("mdm-top")
                }
                .onChange(of: viewModel.isGenerating) { running in
                    if !running { reader.scrollTo("mdm-top", anchor: .top) }
                }
            }
        }
        .padding(.top, OpsekSpacing.lg)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OpsekColors.background)
    }

    private var selectorCard: some View {
        ProfileToolbar(
            content: .payloads, mode: viewModel.mode,
            recommendedCount: MDMPayloadCatalog.recommendedPrefixes.count,
            strictCount: MDMPayloadCatalog.strictPayloadCount,
            selectedCount: viewModel.selectedPayloadCount,
            chooseRecommended: viewModel.selectRecommended,
            chooseStrict: viewModel.selectStrict
        ) {
            OpsekButton(
                .tinted, String(localized: viewModel.isGenerating ? L.MDM.generating : L.MDM.generate),
                systemImage: "doc.badge.plus", size: .sm
            ) {
                if viewModel.requiresSharingConfirmation {
                    confirmingSharing = true
                } else {
                    Task { await viewModel.generate() }
                }
            }
            .disabled(!viewModel.canGenerate)
        }
        .disabled(viewModel.isGenerating)
        .alert(String(localized: L.MDM.sharingTitle), isPresented: $confirmingSharing) {
            Button(String(localized: L.Common.cancel), role: .cancel) {}
            Button(String(localized: L.MDM.generate)) {
                Task { await viewModel.generate() }
            }
        } message: {
            Text(String(localized: L.MDM.sharingDetail))
        }
    }

    // MARK: - Result

    private func resultCard(result: MDMGenerationResult) -> some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.md) {
            HStack(spacing: 9) {
                Image(systemName: "checkmark.shield")
                    .opsekFont(.iconResult)
                    .foregroundStyle(OpsekColors.success)
                    .accessibilityHidden(true)
                Text(String(localized: L.MDM.profileReady))
                    .opsekFont(.titleSmall)
                    .foregroundStyle(OpsekColors.textPrimary)
                Spacer()
                Text(result.generatedAt.formatted(date: .abbreviated, time: .shortened))
                    .opsekFont(.mono)
                    .foregroundStyle(OpsekColors.textSecondary)
            }

            // The handoff uses `word-break:break-all`. SwiftUI `Text` has no
            // per-character break mode. Multi-line `Text` still wraps an
            // over-long path mid-word to fill the box, so a single long token
            // looks the same.
            Text(result.mobileconfigURL.path)
                .opsekFont(.mono)
                .foregroundStyle(OpsekColors.textPrimary)
                .textSelection(.enabled)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.row, style: .continuous)
                        .fill(OpsekColors.field)
                )

            HStack(spacing: 9) {
                OpsekButton(.tinted, String(localized: L.MDM.openInSystemSettings), systemImage: "gearshape", size: .sm) {
                    NSWorkspace.shared.open(result.mobileconfigURL)
                }
                OpsekButton(.secondary, String(localized: L.MDM.showInFinder), size: .sm) {
                    NSWorkspace.shared.activateFileViewerSelecting([result.mobileconfigURL])
                }
                Spacer()
                HStack(spacing: 7) {
                    Image(systemName: "gearshape")
                        .opsekFont(.iconGear)
                        .accessibilityHidden(true)
                    Text(String(localized: L.MDM.installHint))
                        .opsekFont(.mono)
                        .tracking(0.38) // handoff: .04em at 9.5pt
                }
                .foregroundStyle(OpsekColors.textSecondary)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .opsekPanel()
        .transition(.asymmetric(
            insertion: .opacity.combined(with: .offset(y: 10)),
            removal: .opacity
        ))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: OpsekSpacing.sm) {
            Image(systemName: "exclamationmark.circle")
                .foregroundStyle(OpsekColors.danger)
                .accessibilityHidden(true)
            Text(message)
                .opsekFont(.bodyMedium)
                .foregroundStyle(OpsekColors.danger)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(OpsekSpacing.md)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.banner, style: .continuous)
                .fill(OpsekColors.danger.opacity(0.08))
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(String(localized: L.MDM.errorA11y(message))))
    }

    // MARK: - Payloads

    private var payloadsCard: some View {
        VStack(spacing: 0) {
            HStack {
                Text(String(localized: L.MDM.whatEnforces))
                    .opsekFont(.labelMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if viewModel.mode == .custom {
                    Text(viewModel.strictBase ? L.MDM.basedOnStrict : L.MDM.basedOnRecommended)
                        .opsekFont(.bodyMedium)
                        .foregroundStyle(OpsekColors.textSecondary)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(OpsekColors.card2)

            Rectangle().fill(OpsekColors.divider).frame(height: 1)

            let columns = [GridItem(.adaptive(minimum: 380 * uiScale), spacing: OpsekSpacing.sm, alignment: .topLeading)]
            LazyVGrid(columns: columns, alignment: .leading, spacing: OpsekSpacing.sm) {
                ForEach(MDMPayloadCatalog.all) { payload in
                    PayloadRow(
                        payload: payload,
                        strictBase: viewModel.strictBase,
                        isSelected: viewModel.selectedPayloadIDs.contains(payload.id)
                    ) {
                        viewModel.togglePayload(payload.id)
                    }
                }
            }
            .disabled(viewModel.isGenerating)
            .padding(OpsekSpacing.sm)
        }
        .opsekPanel()
    }

    // MARK: - Explainer

    private var explainerCard: some View {
        HStack(alignment: .top, spacing: 0) {
            explainerColumn(
                number: "01",
                title: String(localized: L.MDM.Explainer.Step1.title),
                copy: String(localized: L.MDM.Explainer.Step1.copy)
            )
            explainerDivider
            explainerColumn(
                number: "02",
                title: String(localized: L.MDM.Explainer.Step2.title),
                copy: String(localized: L.MDM.Explainer.Step2.copy)
            )
            explainerDivider
            explainerColumn(
                number: "03",
                title: String(localized: L.MDM.Explainer.Step3.title),
                copy: String(localized: L.MDM.Explainer.Step3.copy)
            )
        }
        .opsekPanel()
    }

    private var explainerDivider: some View {
        Rectangle()
            .fill(OpsekColors.divider)
            .frame(width: 1)
            .padding(.vertical, OpsekSpacing.lg)
    }

    private func explainerColumn(number: String, title: String, copy: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(number)
                .opsekNumeral(22)
                .foregroundStyle(OpsekColors.accent)
            Text(title)
                .opsekFont(.explainerTitle)
                .foregroundStyle(OpsekColors.textPrimary)
                .padding(.top, 3)
            Text(copy)
                .opsekFont(.explainerBody)
                .lineSpacing(4) // handoff line-height 1.55 (18.6pt) minus Inter's natural ~14.5pt at 12pt
                .foregroundStyle(OpsekColors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Payload row

/// One manifest line. Clicking it toggles the payload in and out of the
/// selection, like a row on the Modules tab.
private struct PayloadRow: View {
    let payload: MDMPayloadCatalog.Payload
    let strictBase: Bool
    let isSelected: Bool
    let onToggle: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: onToggle) {
            HStack(alignment: .top, spacing: OpsekSpacing.md) {
                ProfileCheckmark(selected: isSelected)
                VStack(alignment: .leading, spacing: OpsekSpacing.xs) {
                    HStack(spacing: OpsekSpacing.sm) {
                        Text(String(localized: payload.localizedName(strictBase: strictBase)))
                            .opsekFont(.labelMedium)
                            .foregroundStyle(OpsekColors.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        if payload.strictOnly {
                            ProfileBadge(L.Modules.Tag.strictOnly, kind: .strict)
                        }
                    }
                    Text(String(localized: payload.detail(strictBase: strictBase)))
                        .opsekFont(.bodyMedium)
                        .foregroundStyle(OpsekColors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(payload.payloadType)
                        .opsekFont(.mono)
                        .foregroundStyle(OpsekColors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .multilineTextAlignment(.leading)
            }
            .frame(maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, OpsekSpacing.md)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.row, style: .continuous)
                    .fill(rowBackground)
            )
            .overlay {
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.row, style: .continuous)
                    .strokeBorder(isSelected ? OpsekColors.selectionBorder : OpsekColors.divider)
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.14), value: isHovering)
        .animation(.easeOut(duration: 0.14), value: isSelected)
        .help(isSelected ? String(localized: L.MDM.removeFromSelection) : String(localized: L.MDM.addToSelection))
        .accessibilityLabel(Text("\(String(localized: payload.localizedName(strictBase: strictBase)))\(payload.strictOnly ? String(localized: L.MDM.strictOnlyA11y) : "")"))
        .accessibilityHint(Text(String(localized: payload.detail(strictBase: strictBase))))
        .accessibilityValue(Text(isSelected ? String(localized: L.MDM.selected) : String(localized: L.MDM.notSelected)))
    }

    private var rowBackground: Color {
        if isSelected { return OpsekColors.cream }
        if isHovering { return OpsekColors.card2 }
        return .clear
    }
}

private extension OpsekFontStyle {
    static let iconResult = OpsekFontStyle(size: 17, weight: .medium, relativeTo: .body, usesSystemFont: true)
    static let iconGear = OpsekFontStyle(size: 13, weight: .medium, relativeTo: .caption, usesSystemFont: true)
    static let explainerTitle = OpsekFontStyle(size: 13, weight: .bold, relativeTo: .callout)
    static let explainerBody = OpsekFontStyle(size: 12, weight: .regular, relativeTo: .body)
}
