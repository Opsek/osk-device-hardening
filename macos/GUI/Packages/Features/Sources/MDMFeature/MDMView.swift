import SwiftUI
import AppKit
import Domain
import DesignSystem
import Localization

/// MDM screen, handoff layout 1:1: preset selector card with the payload
/// counter and Generate, the "ready to install" result card, the payload
/// manifest grid where rows toggle in and out of the selection, and the
/// editorial three-step explainer. Raw point values below are handoff pixels
/// with no DesignSystem token (the token scale jumps 12→16→24).
public struct MDMView: View {
    @StateObject private var viewModel: MDMViewModel
    @Environment(\.opsekUIScale) private var uiScale

    /// en_US result timestamp, for example "Jul 29, 2026 at 10:07 PM".
    private static let generatedAtFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.dateFormat = "MMM d, yyyy 'at' h:mm a"
        return formatter
    }()

    public init(viewModel: MDMViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                selectorCard

                if let result = viewModel.lastResult {
                    resultCard(result: result)
                }
                if let error = viewModel.error {
                    errorBanner(error)
                }

                payloadsCard
                explainerCard
            }
            .padding(OpsekSpacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
            // Handoff opkRise: the result card fades in from 10px low on the
            // prototype's easing curve. Removal is a plain fade.
            .animation(
                .timingCurve(0.22, 0.9, 0.28, 1, duration: 0.4),
                value: viewModel.lastResult != nil
            )
            .opsekOverlayScrollers()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OpsekColors.background)
    }

    // MARK: - Selector

    private var selectorCard: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                PresetRadioRow(
                    title: String(localized: L.MDM.recommended),
                    meta: String(localized: L.MDM.payloadsCount(MDMPayloadCatalog.recommendedIDs.count)),
                    isActive: viewModel.mode == .recommended
                ) {
                    viewModel.selectRecommended()
                }
                rowDivider
                PresetRadioRow(
                    title: String(localized: L.MDM.strict),
                    meta: String(localized: L.MDM.payloadsCount(MDMPayloadCatalog.all.count)),
                    isActive: viewModel.mode == .strict
                ) {
                    viewModel.selectStrict()
                }
                rowDivider
                customRow
            }
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)

            Rectangle().fill(OpsekColors.line08).frame(width: 1)

            selectionPanel
        }
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.card, style: .continuous)
                .fill(OpsekColors.surfaceElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.card, style: .continuous)
                        .stroke(OpsekColors.border, lineWidth: 1)
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: OpsekSpacing.Radius.card, style: .continuous))
    }

    private var rowDivider: some View {
        Rectangle().fill(OpsekColors.line07).frame(height: 1)
            .padding(.horizontal, 22)
    }

    /// Not clickable: the row lights up on its own once payload toggles
    /// below push the selection off both presets.
    private var customRow: some View {
        let isActive = viewModel.mode == .custom
        return HStack(spacing: 13) {
            Image(systemName: "slider.horizontal.3")
                .opsekFont(.iconMedium)
                .foregroundStyle(isActive ? OpsekColors.accent : OpsekColors.t45)
                .frame(width: 16)
                .accessibilityHidden(true)
            Text(String(localized: L.MDM.custom))
                .opsekFont(.labelMedium)
                .foregroundStyle(isActive ? OpsekColors.textPrimary : OpsekColors.t45)
                .frame(width: 118 * uiScale, alignment: .leading)
            Spacer(minLength: 0)
            Text(isActive ? String(localized: L.MDM.payloadsCount(viewModel.selectedPayloadIDs.count)) : "-")
                .opsekFont(.monoSmall)
                .foregroundStyle(OpsekColors.t45)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 13)
        .background(isActive ? OpsekColors.cream : Color.clear)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(
            isActive
                ? String(localized: L.MDM.customA11yActive(viewModel.selectedPayloadIDs.count))
                : String(localized: L.MDM.customA11yInactive)
        ))
    }

    private var selectionPanel: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
            VStack(alignment: .leading, spacing: OpsekSpacing.xs) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text("\(viewModel.selectedPayloadIDs.count)")
                        .opsekNumeral(30)
                        .monospacedDigit()
                        .foregroundStyle(OpsekColors.accent)
                        .contentTransition(.numericText())
                        .animation(.easeOut(duration: 0.2), value: viewModel.selectedPayloadIDs.count)
                    Text("/ \(MDMPayloadCatalog.all.count)")
                        .opsekFont(.mono)
                        .foregroundStyle(OpsekColors.t45)
                }
                Text(String(localized: L.MDM.payloadsSelected))
                    .mdmEyebrow()
                    .foregroundStyle(OpsekColors.t45)
            }
            PrimaryButton(viewModel.isGenerating ? String(localized: L.MDM.generating) : String(localized: L.MDM.generate)) {
                Task { await viewModel.generate() }
            }
            .disabled(!viewModel.canGenerate)
            .padding(.top, 3)
            // Generate serves all three modes. Custom profiles are
            // assembled app-side from the Strict output, so the audited
            // shell generator stays untouched.
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 18)
        .frame(width: 218 * uiScale, alignment: .leading)
        .frame(maxHeight: .infinity)
        .background(OpsekColors.card2)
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
                Text(Self.generatedAtFormatter.string(from: result.generatedAt))
                    .opsekFont(.monoSmall)
                    .foregroundStyle(OpsekColors.t45)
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
                PrimaryButton(String(localized: L.MDM.openInSystemSettings), size: .sm) {
                    NSWorkspace.shared.open(result.mobileconfigURL)
                }
                SecondaryButton(String(localized: L.MDM.showInFinder), size: .sm) {
                    NSWorkspace.shared.activateFileViewerSelecting([result.mobileconfigURL])
                }
                Spacer()
                HStack(spacing: 7) {
                    Image(systemName: "gearshape")
                        .opsekFont(.iconGear)
                        .accessibilityHidden(true)
                    Text(String(localized: L.MDM.installHint))
                        .opsekFont(.monoSmall)
                        .tracking(0.38) // handoff: .04em at 9.5pt
                }
                .foregroundStyle(OpsekColors.t45)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.card, style: .continuous)
                .fill(OpsekColors.surfaceElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.card, style: .continuous)
                        .stroke(OpsekColors.border, lineWidth: 1)
                )
        )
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
                .opsekFont(.caption)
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
                    .mdmEyebrow()
                    .foregroundStyle(OpsekColors.t45)
                Spacer()
                Text("\(viewModel.bundleID).mobileconfig")
                    .opsekFont(.monoSmall)
                    .foregroundStyle(OpsekColors.t45)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(OpsekColors.card2)

            Rectangle().fill(OpsekColors.line07).frame(height: 1)

            let columns = [
                GridItem(.flexible(), spacing: 26),
                GridItem(.flexible(), spacing: 26)
            ]
            LazyVGrid(columns: columns, alignment: .leading, spacing: 2) {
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
            .padding(.top, 12)
            .padding(.horizontal, 20)
            .padding(.bottom, 14)
        }
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.card, style: .continuous)
                .fill(OpsekColors.surfaceElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.card, style: .continuous)
                        .stroke(OpsekColors.border, lineWidth: 1)
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: OpsekSpacing.Radius.card, style: .continuous))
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
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.card, style: .continuous)
                .fill(OpsekColors.surfaceElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.card, style: .continuous)
                        .stroke(OpsekColors.border, lineWidth: 1)
                )
        )
    }

    private var explainerDivider: some View {
        Rectangle()
            .fill(OpsekColors.line08)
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
                .foregroundStyle(OpsekColors.t55)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Preset radio row

private struct PresetRadioRow: View {
    let title: String
    let meta: String
    let isActive: Bool
    let action: () -> Void

    @Environment(\.opsekUIScale) private var uiScale
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 13) {
                ZStack {
                    Circle().strokeBorder(
                        isActive ? OpsekColors.accent : OpsekColors.line28,
                        lineWidth: 1.5
                    )
                    if isActive {
                        Circle().fill(OpsekColors.accent).frame(width: 8, height: 8)
                    }
                }
                .frame(width: 16, height: 16)
                .accessibilityHidden(true)
                Text(title)
                    .opsekFont(.labelMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
                    .frame(width: 118 * uiScale, alignment: .leading)
                Spacer(minLength: 0)
                Text(meta)
                    .opsekFont(.monoSmall)
                    .foregroundStyle(OpsekColors.t45)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 13)
            .background(background)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovering)
        .animation(.easeOut(duration: 0.15), value: isActive)
        .accessibilityAddTraits(isActive ? [.isSelected] : [])
    }

    private var background: Color {
        if isActive { return OpsekColors.cream }
        if isHovering { return OpsekColors.card2 }
        return .clear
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
            HStack(spacing: 11) {
                ZStack {
                    Circle().fill(isSelected ? OpsekColors.accent : OpsekColors.surfaceElevated)
                    Circle().strokeBorder(isSelected ? OpsekColors.accent : OpsekColors.line22, lineWidth: 1.5)
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(OpsekColors.textOnAccent)
                    }
                }
                .frame(width: 17, height: 17)
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: OpsekSpacing.sm) {
                        Text(String(localized: payload.localizedName(strictBase: strictBase)))
                            .opsekFont(.labelSmall)
                            .foregroundStyle(OpsekColors.textPrimary)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false) // handoff: nowrap
                        if payload.strictOnly {
                            StrictChip()
                        }
                    }
                    Text(payload.payloadType)
                        .opsekFont(.monoSmall)
                        .foregroundStyle(OpsekColors.t45)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.row, style: .continuous)
                    .fill(rowBackground)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.14), value: isHovering)
        .animation(.easeOut(duration: 0.14), value: isSelected)
        .help(isSelected ? String(localized: L.MDM.removeFromSelection) : String(localized: L.MDM.addToSelection))
        .accessibilityLabel(Text("\(String(localized: payload.localizedName(strictBase: strictBase)))\(payload.strictOnly ? String(localized: L.MDM.strictOnlyA11y) : "")"))
        .accessibilityValue(Text(isSelected ? String(localized: L.MDM.selected) : String(localized: L.MDM.notSelected)))
    }

    private var rowBackground: Color {
        if isSelected { return OpsekColors.cream }
        if isHovering { return OpsekColors.card2 }
        return .clear
    }
}

// MARK: - Strict chip

/// Handoff STRICT chip. It stays local because the compact `StatusBadge`
/// variant is 9.5px on a 12% warning wash.
private struct StrictChip: View {
    var body: some View {
        Text(String(localized: L.MDM.strictChip))
            .opsekFont(.strictChip)
            .textCase(.uppercase)
            .tracking(0.9) // handoff: .1em at 9pt
            .foregroundStyle(OpsekColors.amber1)
            .padding(.horizontal, 7)
            .padding(.vertical, 1)
            .background(
                Capsule(style: .continuous)
                    .fill(OpsekColors.accentMuted.opacity(0.28))
            )
            .accessibilityHidden(true)
    }
}

// MARK: - Local handoff styles

private extension View {
    /// MDM eyebrow: 9.5px mono caps tracked at the handoff's .16em (1.52pt).
    /// The shared `.kicker()` tracks tighter (1.4pt), so the handoff value
    /// stays local.
    func mdmEyebrow() -> some View {
        opsekFont(.monoSmall)
            .textCase(.uppercase)
            .tracking(1.52)
    }
}

private extension OpsekFontStyle {
    static let iconResult = OpsekFontStyle(size: 17, weight: .medium, relativeTo: .body, usesSystemFont: true)
    static let iconGear = OpsekFontStyle(size: 13, weight: .medium, relativeTo: .caption, usesSystemFont: true)
    static let strictChip = OpsekFontStyle(size: 9, weight: .semibold, design: .monospaced, relativeTo: .caption2)
    static let explainerTitle = OpsekFontStyle(size: 13, weight: .bold, relativeTo: .callout)
    static let explainerBody = OpsekFontStyle(size: 12, weight: .regular, relativeTo: .body)
}
