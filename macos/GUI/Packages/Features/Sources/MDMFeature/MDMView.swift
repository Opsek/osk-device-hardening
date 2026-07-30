import SwiftUI
import AppKit
import Domain
import DesignSystem

/// MDM screen, prototype layout: profile selector card with the payload
/// counter and Generate, the "ready to install" result card, the payload
/// grid documenting what the selected profile enforces, and the editorial
/// three-step explainer.
public struct MDMView: View {
    @StateObject private var viewModel: MDMViewModel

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
                profileRow(.recommended, meta: "\(MDMPayloadCatalog.count(for: .recommended)) payloads")
                Rectangle().fill(OpsekColors.divider).frame(height: 1)
                    .padding(.horizontal, OpsekSpacing.xl)
                profileRow(.paranoid, meta: "\(MDMPayloadCatalog.count(for: .paranoid)) payloads")
            }
            .padding(.vertical, OpsekSpacing.sm)
            .frame(maxWidth: .infinity)

            Rectangle().fill(OpsekColors.border).frame(width: 1)

            VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
                VStack(alignment: .leading, spacing: OpsekSpacing.xs) {
                    HStack(alignment: .firstTextBaseline, spacing: OpsekSpacing.xs) {
                        Text("\(MDMPayloadCatalog.count(for: viewModel.selectedProfile))")
                            .font(.system(size: 30, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(OpsekColors.accent)
                            .contentTransition(.numericText())
                            .animation(.easeOut(duration: 0.2), value: viewModel.selectedProfile)
                        Text("/ \(MDMPayloadCatalog.all.count)")
                            .opsekFont(.monoSmall)
                            .foregroundStyle(OpsekColors.textMuted)
                    }
                    Text("Payloads selected")
                        .kicker()
                        .foregroundStyle(OpsekColors.textMuted)
                }
                PrimaryButton(viewModel.isGenerating ? "Generating" : "Generate") {
                    Task { await viewModel.generate() }
                }
                .disabled(viewModel.isGenerating)
                .padding(.top, OpsekSpacing.xxs)
            }
            .padding(.horizontal, OpsekSpacing.xl)
            .padding(.vertical, OpsekSpacing.lg)
            .frame(width: 230, alignment: .leading)
            .frame(maxHeight: .infinity)
            .background(OpsekColors.surface)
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

    private func profileRow(_ profile: MDMProfile, meta: String) -> some View {
        let isActive = viewModel.selectedProfile == profile
        return Button {
            viewModel.selectedProfile = profile
        } label: {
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
                Text(profile == .paranoid ? "Strict" : profile.displayName)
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
                Text(result.generatedAt.formatted(date: .abbreviated, time: .shortened))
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
                PrimaryButton("Open in System Settings") {
                    NSWorkspace.shared.open(result.mobileconfigURL)
                }
                SecondaryButton("Show in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([result.mobileconfigURL])
                }
                Spacer()
                Text("Install in System Settings, General, Device Management")
                    .opsekFont(.monoSmall)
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
                Text("com.opsek.\(viewModel.selectedProfile == .paranoid ? "strict" : "recommended").mobileconfig")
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
                    payloadRow(payload)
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

    private func payloadRow(_ payload: MDMPayloadCatalog.Payload) -> some View {
        let included = payload.isIncluded(in: viewModel.selectedProfile)
        return HStack(spacing: OpsekSpacing.md) {
            ZStack {
                Circle().fill(included ? OpsekColors.accent : Color.clear)
                Circle().strokeBorder(included ? OpsekColors.accent : OpsekColors.border, lineWidth: 1.5)
                if included {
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
                        .foregroundStyle(included ? OpsekColors.textPrimary : OpsekColors.textSecondary)
                    if payload.strictOnly {
                        Text("Strict")
                            .opsekFont(.monoSmall)
                            .textCase(.uppercase)
                            .tracking(0.8)
                            .foregroundStyle(OpsekColors.warning)
                            .padding(.horizontal, OpsekSpacing.sm)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(OpsekColors.warning.opacity(0.12)))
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
                .fill(included ? OpsekColors.accentWash : Color.clear)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(payload.name), \(included ? "included" : "not included")\(payload.strictOnly ? ", strict profile only" : "")"))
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
                copy: "OPSEK makes one file with the settings listed above. It stays on your Mac. Install it to turn them on. Remove it to turn them all off."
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
                .font(.system(size: 22, weight: .bold))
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

/// Display catalog of the payloads the generated profiles carry, with the
/// Apple payload type each one rides on. Mirrors modules/mdm/policies.sh;
/// purely informational so the screen can document the profile contents
/// without parsing the plist.
enum MDMPayloadCatalog {
    struct Payload: Identifiable {
        let name: String
        let payloadType: String
        let strictOnly: Bool
        var id: String { name }

        func isIncluded(in profile: MDMProfile) -> Bool {
            profile == .paranoid || !strictOnly
        }
    }

    static let all: [Payload] = [
        .init(name: "Password policy", payloadType: "com.apple.mobiledevice.passwordpolicy", strictOnly: false),
        .init(name: "Screen lock", payloadType: "com.apple.screensaver", strictOnly: false),
        .init(name: "FileVault lock-in", payloadType: "com.apple.MCX", strictOnly: false),
        .init(name: "Firewall + stealth mode", payloadType: "com.apple.security.firewall", strictOnly: false),
        .init(name: "Gatekeeper, strict", payloadType: "com.apple.systempolicy.control", strictOnly: false),
        .init(name: "Automatic security updates", payloadType: "com.apple.SoftwareUpdate", strictOnly: false),
        .init(name: "Guest + auto-login off", payloadType: "com.apple.loginwindow", strictOnly: false),
        .init(name: "Remote Login (SSH) off", payloadType: "com.apple.sshd", strictOnly: false),
        .init(name: "DNS over HTTPS", payloadType: "com.apple.dnsSettings.managed", strictOnly: true),
        .init(name: "AirDrop, Siri + Handoff off", payloadType: "com.apple.applicationaccess", strictOnly: true),
        .init(name: "Diagnostics + Spotlight telemetry off", payloadType: "com.apple.applicationaccess", strictOnly: true),
        .init(name: "Bluetooth modification lock", payloadType: "com.apple.applicationaccess", strictOnly: true),
        .init(name: "Screen sharing + remote events off", payloadType: "com.apple.applicationaccess", strictOnly: true),
        .init(name: "Safari hardening", payloadType: "com.apple.Safari", strictOnly: true)
    ]

    static func count(for profile: MDMProfile) -> Int {
        all.filter { $0.isIncluded(in: profile) }.count
    }
}
