import SwiftUI
import AppKit
import Domain
import DesignSystem
import Localization

public struct AboutSettingsTab: View {
    @StateObject private var viewModel: AboutSettingsViewModel

    public init(viewModel: AboutSettingsViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: OpsekSpacing.lg) {
                versionCard
                updateCard
                auditCard
                privacyCard
                learnMoreCard
            }
            .padding(OpsekSpacing.lg)
        }
        .background(OpsekColors.background)
    }

    // MARK: - Sections

    private var versionCard: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
            HStack(spacing: OpsekSpacing.md) {
                Image(systemName: "shield.lefthalf.filled")
                    .font(.title2)
                    .foregroundStyle(OpsekColors.accent)
                VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                    Text("OPSEK Security")
                        .font(OpsekTypography.titleSmall)
                        .foregroundStyle(OpsekColors.textPrimary)
                    Text("Version \(viewModel.installedVersion) (build \(viewModel.buildNumber))")
                        .font(OpsekTypography.bodyMedium)
                        .foregroundStyle(OpsekColors.textSecondary)
                        .monospacedDigit()
                }
                Spacer()
            }
        }
        .padding(OpsekSpacing.lg)
        .background(cardBackground)
    }

    private var updateCard: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
            HStack {
                Text("Updates")
                    .font(OpsekTypography.titleSmall)
                    .foregroundStyle(OpsekColors.textPrimary)
                Spacer()
                Button("Check now") {
                    Task { await viewModel.checkForUpdates() }
                }
                .buttonStyle(.plain)
                .foregroundStyle(OpsekColors.accent)
                .disabled(viewModel.isChecking)
            }
            if viewModel.isChecking {
                HStack(spacing: OpsekSpacing.sm) {
                    ProgressView().controlSize(.small)
                    Text("Checking…")
                        .font(OpsekTypography.caption)
                        .foregroundStyle(OpsekColors.textSecondary)
                }
            }
            if let result = viewModel.lastResult {
                if result.isUpdateAvailable {
                    HStack(spacing: OpsekSpacing.sm) {
                        Image(systemName: "arrow.down.circle.fill")
                            .foregroundStyle(OpsekColors.success)
                        Text("New version \(result.latest.version) available.")
                            .font(OpsekTypography.bodyMedium)
                            .foregroundStyle(OpsekColors.textPrimary)
                    }
                    if let notes = result.latest.notes, !notes.isEmpty {
                        Text(notes)
                            .font(OpsekTypography.caption)
                            .foregroundStyle(OpsekColors.textSecondary)
                            .lineLimit(6)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack {
                        if let asset = result.latest.assetURL {
                            Button("Download .dmg") {
                                NSWorkspace.shared.open(asset)
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.white)
                            .padding(.horizontal, OpsekSpacing.md)
                            .padding(.vertical, OpsekSpacing.sm)
                            .background(
                                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                                    .fill(OpsekColors.accent)
                            )
                        }
                        Button("Open release page") {
                            NSWorkspace.shared.open(result.latest.pageURL)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(OpsekColors.textPrimary)
                        .padding(.horizontal, OpsekSpacing.md)
                        .padding(.vertical, OpsekSpacing.sm)
                        .background(
                            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                                .fill(OpsekColors.surfaceElevated)
                        )
                    }
                } else {
                    HStack(spacing: OpsekSpacing.sm) {
                        Image(systemName: "checkmark.seal.fill")
                            .foregroundStyle(OpsekColors.success)
                        Text("You're up to date (\(result.latest.version)).")
                            .font(OpsekTypography.bodyMedium)
                            .foregroundStyle(OpsekColors.textSecondary)
                    }
                }
            } else if !viewModel.isChecking {
                Text("Click \"Check now\" to fetch the latest published release from GitHub.")
                    .font(OpsekTypography.caption)
                    .foregroundStyle(OpsekColors.textMuted)
            }
            if let error = viewModel.lastError {
                Text(error)
                    .font(OpsekTypography.caption)
                    .foregroundStyle(OpsekColors.danger)
            }
        }
        .padding(OpsekSpacing.lg)
        .background(cardBackground)
    }

    private var auditCard: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
            Text("Audited by")
                .font(OpsekTypography.titleSmall)
                .foregroundStyle(OpsekColors.textPrimary)
            Text("The hardening scripts that OPSEK Security drives have been independently reviewed by Sigma Prime and Coinspect. The audit PDFs ship in the repository root.")
                .font(OpsekTypography.bodyMedium)
                .foregroundStyle(OpsekColors.textSecondary)
        }
        .padding(OpsekSpacing.lg)
        .background(cardBackground)
    }

    private var privacyCard: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
            Text("Privacy")
                .font(OpsekTypography.titleSmall)
                .foregroundStyle(OpsekColors.textPrimary)
            Text("OPSEK Security only contacts the network when you press Check now in this panel. It never sends telemetry. Hardening, audits and snapshot restore happen entirely on this machine.")
                .font(OpsekTypography.bodyMedium)
                .foregroundStyle(OpsekColors.textSecondary)
        }
        .padding(OpsekSpacing.lg)
        .background(cardBackground)
    }

    private var learnMoreCard: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.md) {
            HStack(spacing: OpsekSpacing.md) {
                OpsekMark(size: 32)
                VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                    Text("Learn more about OPSEK")
                        .font(OpsekTypography.titleSmall)
                        .foregroundStyle(OpsekColors.textPrimary)
                    Text("Visit opsek.io for the team behind OPSEK, the rationale for each hardening profile, and the latest research notes.")
                        .font(OpsekTypography.bodyMedium)
                        .foregroundStyle(OpsekColors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
            }
            Button {
                NSWorkspace.shared.open(URL(string: "https://www.opsek.io/")!)
            } label: {
                HStack(spacing: OpsekSpacing.xs) {
                    Image(systemName: "arrow.up.right.square")
                    Text("Open opsek.io")
                        .font(OpsekTypography.labelMedium)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, OpsekSpacing.md)
                .padding(.vertical, OpsekSpacing.sm)
                .background(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                        .fill(OpsekColors.accent)
                )
            }
            .buttonStyle(.plain)
        }
        .padding(OpsekSpacing.lg)
        .background(cardBackground)
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
            .fill(OpsekColors.surface)
    }
}

@MainActor
public final class AboutSettingsViewModel: ObservableObject {
    public let installedVersion: String
    public let buildNumber: String

    @Published public private(set) var isChecking: Bool = false
    @Published public private(set) var lastResult: UpdateCheckResult?
    @Published public private(set) var lastError: String?

    private let checkForUpdates: CheckForUpdatesUseCase

    public init(
        checkForUpdates: CheckForUpdatesUseCase,
        installedVersion: String,
        buildNumber: String
    ) {
        self.checkForUpdates = checkForUpdates
        self.installedVersion = installedVersion
        self.buildNumber = buildNumber
    }

    public func checkForUpdates() async {
        isChecking = true
        lastError = nil
        defer { isChecking = false }
        do {
            lastResult = try await checkForUpdates()
        } catch {
            lastError = error.localizedDescription
        }
    }
}
