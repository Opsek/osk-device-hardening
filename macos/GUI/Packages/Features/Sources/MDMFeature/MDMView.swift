import SwiftUI
import AppKit
import Domain
import DesignSystem

public struct MDMView: View {
    @StateObject private var viewModel: MDMViewModel

    public init(viewModel: MDMViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: OpsekSpacing.xl) {
                header
                profileCard
                if let result = viewModel.lastResult {
                    resultCard(result: result)
                }
                if let error = viewModel.error {
                    HStack(alignment: .top, spacing: OpsekSpacing.sm) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(OpsekColors.danger)
                            .accessibilityHidden(true)
                        Text(error)
                            .font(OpsekTypography.caption)
                            .foregroundStyle(OpsekColors.textPrimary)
                    }
                    .padding(OpsekSpacing.md)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                            .fill(OpsekColors.danger.opacity(0.08))
                    )
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(Text("Error: \(error)"))
                }
                whyMDMCard
            }
            .padding(OpsekSpacing.xl)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OpsekColors.background)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
            Text("MDM profile generator")
                .font(OpsekTypography.titleLarge)
                .foregroundStyle(OpsekColors.textPrimary)
            Text("Build a .mobileconfig you can install through System Settings > Device Management. Apple keeps these policies in sync across macOS upgrades.")
                .font(OpsekTypography.bodyMedium)
                .foregroundStyle(OpsekColors.textSecondary)
        }
    }

    private var profileCard: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.md) {
            Text("Pick a profile flavor")
                .font(OpsekTypography.titleSmall)
                .foregroundStyle(OpsekColors.textPrimary)
            VStack(spacing: OpsekSpacing.sm) {
                ForEach(MDMProfile.allCases, id: \.self) { profile in
                    profileRow(profile)
                }
            }
            HStack {
                Spacer()
                PrimaryButton("Generate .mobileconfig", systemImage: "doc.badge.plus") {
                    Task { await viewModel.generate() }
                }
                .disabled(viewModel.isGenerating)
            }
            if viewModel.isGenerating {
                HStack(spacing: OpsekSpacing.sm) {
                    ProgressView().controlSize(.small)
                    Text("Generating…")
                        .font(OpsekTypography.caption)
                        .foregroundStyle(OpsekColors.textSecondary)
                }
            }
        }
        .padding(OpsekSpacing.xl)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                .fill(OpsekColors.surface)
        )
    }

    private func profileRow(_ profile: MDMProfile) -> some View {
        let isSelected = viewModel.selectedProfile == profile
        return Button {
            viewModel.selectedProfile = profile
        } label: {
            HStack(alignment: .top, spacing: OpsekSpacing.md) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(isSelected ? OpsekColors.accent : OpsekColors.textMuted)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                    Text(profile.displayName)
                        .font(OpsekTypography.labelMedium)
                        .foregroundStyle(OpsekColors.textPrimary)
                    Text(profile.summary)
                        .font(OpsekTypography.caption)
                        .foregroundStyle(OpsekColors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
            }
            .padding(OpsekSpacing.md)
            .background(
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                    .fill(isSelected ? OpsekColors.accent.opacity(0.06) : OpsekColors.surfaceElevated)
            )
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(profile.displayName))
        .accessibilityValue(Text(isSelected ? "Selected" : "Not selected"))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private func resultCard(result: MDMGenerationResult) -> some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.md) {
            HStack(spacing: OpsekSpacing.sm) {
                Image(systemName: "checkmark.seal.fill")
                    .foregroundStyle(OpsekColors.success)
                Text("Profile ready")
                    .font(OpsekTypography.titleSmall)
                    .foregroundStyle(OpsekColors.textPrimary)
                Spacer()
                Text(formattedDate(result.generatedAt))
                    .font(OpsekTypography.caption)
                    .foregroundStyle(OpsekColors.textMuted)
            }
            Text(result.mobileconfigURL.path)
                .font(OpsekTypography.mono)
                .foregroundStyle(OpsekColors.textPrimary)
                .padding(OpsekSpacing.sm)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                        .fill(OpsekColors.background)
                )
                .textSelection(.enabled)

            HStack(spacing: OpsekSpacing.md) {
                PrimaryButton("Open in System Settings", systemImage: "arrow.up.right.square") {
                    NSWorkspace.shared.open(result.mobileconfigURL)
                }
                PrimaryButton("Show in Finder", systemImage: "folder") {
                    NSWorkspace.shared.activateFileViewerSelecting([result.mobileconfigURL])
                }
            }

            Text("Opening the file launches System Settings > General > Device Management where you can review and install the profile. Apple will prompt for your account password.")
                .font(OpsekTypography.caption)
                .foregroundStyle(OpsekColors.textSecondary)
        }
        .padding(OpsekSpacing.xl)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                .fill(OpsekColors.surface)
        )
    }

    private var whyMDMCard: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
            Text("Why MDM?")
                .font(OpsekTypography.titleSmall)
                .foregroundStyle(OpsekColors.textPrimary)
            bullet("Apple maintains these policies across OS upgrades; the shell hardening path can drift.")
            bullet("Removing the profile reverses all enforced settings in one click.")
            bullet("Installation never asks for sudo. Only the standard System Settings password.")
            bullet("Not every control fits an MDM payload. Use the Modules tab for what MDM can't express.")
        }
        .padding(OpsekSpacing.xl)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                .fill(OpsekColors.surface)
        )
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: OpsekSpacing.sm) {
            Text("•")
                .foregroundStyle(OpsekColors.accent)
            Text(text)
                .font(OpsekTypography.bodyMedium)
                .foregroundStyle(OpsekColors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func formattedDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}
