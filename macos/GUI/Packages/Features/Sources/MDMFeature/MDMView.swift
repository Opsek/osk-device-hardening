import SwiftUI
import AppKit
import Domain
import DesignSystem

/// MDM screen, prototype layout: preset selector card with the payload
/// counter and Generate, the "ready to install" result card, the payload
/// manifest grid where rows toggle in and out of the selection, and the
/// editorial three-step explainer.
public struct MDMView: View {
    @StateObject private var viewModel: MDMViewModel
    @Environment(\.opsekUIScale) private var uiScale

    /// en_US result timestamp, e.g. "Jul 29, 2026 at 10:07 PM".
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
            VStack(alignment: .leading, spacing: OpsekSpacing.lg) {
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
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OpsekColors.background)
    }

    // MARK: - Selector

    private var selectorCard: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                presetRow(
                    title: "Recommended",
                    meta: "\(MDMPayloadCatalog.recommendedIDs.count) payloads",
                    isActive: viewModel.mode == .recommended
                ) {
                    viewModel.selectRecommended()
                }
                rowDivider
                presetRow(
                    title: "Strict",
                    meta: "\(MDMPayloadCatalog.all.count) payloads",
                    isActive: viewModel.mode == .strict
                ) {
                    viewModel.selectStrict()
                }
                rowDivider
                customRow
            }
            .padding(.vertical, OpsekSpacing.sm)
            .frame(maxWidth: .infinity)

            Rectangle().fill(OpsekColors.border).frame(width: 1)

            selectionPanel
        }
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                .fill(OpsekColors.surfaceElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                        .stroke(OpsekColors.border, lineWidth: 1)
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous))
    }

    private var rowDivider: some View {
        Rectangle().fill(OpsekColors.divider).frame(height: 1)
            .padding(.horizontal, OpsekSpacing.xl)
    }

    private func presetRow(
        title: String,
        meta: String,
        isActive: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: OpsekSpacing.md) {
                ZStack {
                    Circle().strokeBorder(
                        isActive ? OpsekColors.accent : OpsekColors.border,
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
                Spacer()
                Text(meta)
                    .opsekFont(.monoSmall)
                    .foregroundStyle(OpsekColors.textMuted)
            }
            .padding(.horizontal, OpsekSpacing.xl)
            .padding(.vertical, OpsekSpacing.md)
            .background(isActive ? OpsekColors.accentWash : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isActive ? [.isSelected] : [])
    }

    /// Not clickable: the row lights up on its own once payload toggles
    /// below push the selection off both presets.
    private var customRow: some View {
        let isActive = viewModel.mode == .custom
        return HStack(spacing: OpsekSpacing.md) {
            Image(systemName: "slider.horizontal.3")
                .opsekFont(.iconSmall)
                .foregroundStyle(isActive ? OpsekColors.accent : OpsekColors.textMuted)
                .frame(width: 16)
                .accessibilityHidden(true)
            Text("Custom")
                .opsekFont(.labelMedium)
                .foregroundStyle(isActive ? OpsekColors.textPrimary : OpsekColors.textSecondary)
            Spacer()
            Text(isActive ? "\(viewModel.selectedPayloadIDs.count) payloads" : "-")
                .opsekFont(.monoSmall)
                .foregroundStyle(OpsekColors.textMuted)
        }
        .padding(.horizontal, OpsekSpacing.xl)
        .padding(.vertical, OpsekSpacing.md)
        .background(isActive ? OpsekColors.accentWash : Color.clear)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("Custom\(isActive ? ", \(viewModel.selectedPayloadIDs.count) payloads" : ""). Toggle payloads below to build a custom set."))
    }

    private var selectionPanel: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
            VStack(alignment: .leading, spacing: OpsekSpacing.xs) {
                HStack(alignment: .firstTextBaseline, spacing: OpsekSpacing.xs) {
                    Text("\(viewModel.selectedPayloadIDs.count)")
                        .opsekNumeral(30)
                        .monospacedDigit()
                        .foregroundStyle(OpsekColors.accent)
                        .contentTransition(.numericText())
                        .animation(.easeOut(duration: 0.2), value: viewModel.selectedPayloadIDs.count)
                    Text("/ \(MDMPayloadCatalog.all.count)")
                        .opsekFont(.monoSmall)
                        .foregroundStyle(OpsekColors.textMuted)
                }
                Text("Payloads selected")
                    .kicker()
                    .foregroundStyle(OpsekColors.textMuted)
            }
            PrimaryButton(viewModel.isGenerating ? "Generating…" : "Generate") {
                Task { await viewModel.generate() }
            }
            .disabled(!viewModel.canGenerate)
            .padding(.top, OpsekSpacing.xxs)

            if viewModel.mode == .custom {
                Text("Pick Recommended or Strict to generate. Custom export comes later.")
                    .opsekFont(.monoSmall)
                    .foregroundStyle(OpsekColors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, OpsekSpacing.xl)
        .padding(.vertical, OpsekSpacing.lg)
        .frame(width: 230 * uiScale, alignment: .leading)
        .frame(maxHeight: .infinity)
        .background(OpsekColors.surface)
    }

    // MARK: - Result

    private func resultCard(result: MDMGenerationResult) -> some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.md) {
            HStack(spacing: OpsekSpacing.sm) {
                Image(systemName: "checkmark.shield")
                    .opsekFont(.iconMedium)
                    .foregroundStyle(OpsekColors.success)
                    .accessibilityHidden(true)
                Text("Profile ready to install")
                    .opsekFont(.labelMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
                Spacer()
                Text(Self.generatedAtFormatter.string(from: result.generatedAt))
                    .opsekFont(.monoSmall)
                    .foregroundStyle(OpsekColors.textMuted)
            }

            Text(result.mobileconfigURL.path)
                .opsekFont(.monoSmall)
                .foregroundStyle(OpsekColors.textPrimary)
                .textSelection(.enabled)
                .padding(OpsekSpacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                        .fill(OpsekColors.surface)
                )

            HStack(spacing: OpsekSpacing.sm) {
                SmallPrimaryButton("Open in System Settings") {
                    NSWorkspace.shared.open(result.mobileconfigURL)
                }
                SmallSecondaryButton("Show in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([result.mobileconfigURL])
                }
                Spacer()
                HStack(spacing: OpsekSpacing.xs) {
                    Image(systemName: "gearshape")
                        .opsekFont(.iconCaption)
                        .accessibilityHidden(true)
                    Text("Install in System Settings › General › Device Management")
                        .opsekFont(.monoSmall)
                }
                .foregroundStyle(OpsekColors.textMuted)
            }
        }
        .padding(OpsekSpacing.lg)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                .fill(OpsekColors.surfaceElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                        .stroke(OpsekColors.border, lineWidth: 1)
                )
        )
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
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                .fill(OpsekColors.danger.opacity(0.08))
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("Error: \(message)"))
    }

    // MARK: - Payloads

    private var payloadsCard: some View {
        VStack(spacing: 0) {
            HStack {
                Text("What this profile enforces")
                    .kicker()
                    .foregroundStyle(OpsekColors.textMuted)
                Spacer()
                Text("\(viewModel.bundleID).mobileconfig")
                    .opsekFont(.monoSmall)
                    .foregroundStyle(OpsekColors.textMuted)
            }
            .padding(.horizontal, OpsekSpacing.lg)
            .padding(.vertical, OpsekSpacing.md)
            .background(OpsekColors.surface)

            Divider().overlay(OpsekColors.divider)

            let columns = [
                GridItem(.flexible(), spacing: OpsekSpacing.xl),
                GridItem(.flexible(), spacing: OpsekSpacing.xl)
            ]
            LazyVGrid(columns: columns, alignment: .leading, spacing: OpsekSpacing.xs) {
                ForEach(MDMPayloadCatalog.all) { payload in
                    PayloadRow(
                        payload: payload,
                        isSelected: viewModel.selectedPayloadIDs.contains(payload.id)
                    ) {
                        viewModel.togglePayload(payload.id)
                    }
                }
            }
            .padding(OpsekSpacing.lg)
        }
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                .fill(OpsekColors.surfaceElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                        .stroke(OpsekColors.border, lineWidth: 1)
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous))
    }

    // MARK: - Explainer

    private var explainerCard: some View {
        HStack(alignment: .top, spacing: 0) {
            explainerColumn(
                number: "01",
                title: "Your Mac does the work",
                copy: "MDM is Apple's built-in way to manage security settings. Your Mac keeps them on, even after updates."
            )
            explainerDivider
            explainerColumn(
                number: "02",
                title: "One file turns it on",
                copy: "Opsek makes one file with the settings listed above. It stays on your Mac. Install it to turn them on. Remove it to turn them all off."
            )
            explainerDivider
            explainerColumn(
                number: "03",
                title: "Modules covers the rest",
                copy: "This file cannot reach every setting. Install it first. Then use the Modules tab to protect the rest."
            )
        }
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                .fill(OpsekColors.surfaceElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                        .stroke(OpsekColors.border, lineWidth: 1)
                )
        )
    }

    private var explainerDivider: some View {
        Rectangle()
            .fill(OpsekColors.border)
            .frame(width: 1)
            .padding(.vertical, OpsekSpacing.lg)
    }

    private func explainerColumn(number: String, title: String, copy: String) -> some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
            Text(number)
                .opsekNumeral(22)
                .foregroundStyle(OpsekColors.accent)
            Text(title)
                .opsekFont(.labelSmall)
                .foregroundStyle(OpsekColors.textPrimary)
            Text(copy)
                .opsekFont(.caption)
                .foregroundStyle(OpsekColors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(OpsekSpacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Payload row

/// One manifest line: round check, name, Strict chip, payload type. Clicking
/// toggles the payload in and out of the selection, mirroring Modules rows.
private struct PayloadRow: View {
    let payload: MDMPayloadCatalog.Payload
    let isSelected: Bool
    let onToggle: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: OpsekSpacing.md) {
                ZStack {
                    Circle().fill(isSelected ? OpsekColors.accent : Color.clear)
                    Circle().strokeBorder(isSelected ? OpsekColors.accent : OpsekColors.border, lineWidth: 1.5)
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
                        Text(payload.name)
                            .opsekFont(.labelSmall)
                            .foregroundStyle(isSelected ? OpsekColors.textPrimary : OpsekColors.textSecondary)
                        if payload.strictOnly {
                            StatusBadge("Strict", level: .warning, compact: true)
                        }
                    }
                    Text(payload.payloadType)
                        .opsekFont(.monoSmall)
                        .foregroundStyle(OpsekColors.textMuted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, OpsekSpacing.sm)
            .padding(.vertical, OpsekSpacing.xs)
            .background(
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                    .fill(rowBackground)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.14), value: isHovering)
        .help(isSelected ? "Remove from selection" : "Add to selection")
        .accessibilityLabel(Text("\(payload.name)\(payload.strictOnly ? ", strict profile only" : "")"))
        .accessibilityValue(Text(isSelected ? "selected" : "not selected"))
    }

    private var rowBackground: Color {
        if isSelected { return OpsekColors.accentWash }
        if isHovering { return OpsekColors.surface }
        return .clear
    }
}

// MARK: - Small buttons

/// Compact primary CTA for card footers. Mirrors the DesignSystem
/// PrimaryButton palette at label-small scale; the shared component has no
/// small size yet.
private struct SmallPrimaryButton: View {
    private let title: String
    private let action: () -> Void

    @State private var isHovering = false

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .opsekFont(.labelSmall)
                .foregroundStyle(OpsekColors.textOnAccent)
                .padding(.horizontal, OpsekSpacing.md)
                .padding(.vertical, OpsekSpacing.sm)
                .background(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                        .fill(isHovering ? OpsekColors.actionPrimaryHover : OpsekColors.actionPrimary)
                )
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovering)
    }
}

/// Compact neutral companion to `SmallPrimaryButton`.
private struct SmallSecondaryButton: View {
    private let title: String
    private let action: () -> Void

    @State private var isHovering = false

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .opsekFont(.labelSmall)
                .foregroundStyle(OpsekColors.textPrimary)
                .padding(.horizontal, OpsekSpacing.md)
                .padding(.vertical, OpsekSpacing.sm)
                .background(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                        .fill(isHovering ? OpsekColors.surfaceOverlay : OpsekColors.surfaceElevated)
                        .overlay(
                            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                                .stroke(OpsekColors.border, lineWidth: 1)
                        )
                )
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovering)
    }
}
