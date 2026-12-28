import SwiftUI
import Domain
import DesignSystem
import Localization

/// Choose a backup policy, then review the changes. Only the final
/// confirmation passes the choice to the caller. Preview is a dry run.
public struct ApplyConfirmationSheet: View {
    public struct Context: Equatable {
        /// Step 2 title, for example "Apply 56 selected modules".
        public let applyTitle: String
        /// APPLIES fact value, for example "Custom selection · 56 modules".
        public let appliesSummary: String
        public let plannedSnapshotPath: URL
        /// Skip the restore point question (settings say don't ask).
        public let startAtStepTwo: Bool
        /// Behavior preloaded when starting at step 2.
        public let initialBehavior: BackupBehavior

        public init(
            applyTitle: String,
            appliesSummary: String,
            plannedSnapshotPath: URL,
            startAtStepTwo: Bool = false,
            initialBehavior: BackupBehavior = .createSnapshot
        ) {
            self.applyTitle = applyTitle
            self.appliesSummary = appliesSummary
            self.plannedSnapshotPath = plannedSnapshotPath
            self.startAtStepTwo = startAtStepTwo
            self.initialBehavior = initialBehavior
        }
    }

    public let context: Context
    public let onConfirm: (_ behavior: BackupBehavior, _ dontAskAgain: Bool, _ dryRun: Bool) -> Void
    public let onCancel: () -> Void

    @State private var stepTwo: Bool
    @State private var behavior: BackupBehavior
    @State private var dontAskAgain = false
    @State private var awaitingNewClick = false
    private typealias Copy = L.Modules.Confirm
    @Environment(\.opsekUIScale) private var uiScale

    public init(
        context: Context,
        onConfirm: @escaping (_ behavior: BackupBehavior, _ dontAskAgain: Bool, _ dryRun: Bool) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.context = context
        self.onConfirm = onConfirm
        self.onCancel = onCancel
        _stepTwo = State(initialValue: context.startAtStepTwo)
        _behavior = State(initialValue: context.initialBehavior)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 9) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 21 * uiScale, weight: .medium))
                    .foregroundStyle(OpsekColors.accent)
                    .accessibilityHidden(true)
                Text(stepTwo ? context.applyTitle : String(localized: Copy.backupTitle))
                    .fixedSize(horizontal: false, vertical: true)
                    .opsekFont(.titleMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
            }

            Text(stepTwo ? Copy.reviewMessage : Copy.backupMessage)
                .opsekFont(.bodyMedium)
                .foregroundStyle(OpsekColors.t65)
                .fixedSize(horizontal: false, vertical: true)

            if stepTwo {
                factRows
            } else {
                locationBox
                dontAskRow
            }

            if stepTwo {
                HStack(spacing: OpsekSpacing.sm) {
                    ghostCancel
                    Spacer()
                    OpsekButton(.secondary, String(localized: Copy.preview)) {
                        onConfirm(behavior, dontAskAgain, true)
                    }
                    .disabled(awaitingNewClick)
                    OpsekButton(.primary, String(localized: L.Modules.apply)) {
                        if let event = NSApp.currentEvent, event.type == .keyDown, event.isARepeat { return }
                        onConfirm(behavior, dontAskAgain, false)
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(awaitingNewClick)
                    .task {
                        // Show the review immediately, but never let the same double click apply changes.
                        guard awaitingNewClick else { return }
                        try? await Task.sleep(for: .seconds(NSEvent.doubleClickInterval))
                        awaitingNewClick = false
                    }
                }
            } else {
                HStack(spacing: OpsekSpacing.sm) {
                    ghostCancel
                    Spacer()
                    OpsekButton(.secondary, String(localized: Copy.withoutBackup)) {
                        choose(.skipSnapshot)
                    }
                    OpsekButton(.primary, String(localized: Copy.withBackup)) {
                        choose(.createSnapshot)
                    }
                    .keyboardShortcut(.defaultAction)
                }
                .frame(minHeight: OpsekButtonSize.md.height * uiScale)
            }
        }
        .padding(OpsekSpacing.xl)
        .frame(width: 560 * uiScale)
    }

    private func choose(_ chosen: BackupBehavior) {
        awaitingNewClick = true
        behavior = chosen
        stepTwo = true
    }

    private var ghostCancel: some View {
        OpsekButton(.ghost, String(localized: L.Common.cancel), action: onCancel)
            .keyboardShortcut(.cancelAction)
    }

    private var locationBox: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(Copy.backupLocation)
                .opsekFont(.labelSmall)
                .foregroundStyle(OpsekColors.textPrimary)
            Text(context.plannedSnapshotPath.path)
                .opsekFont(.mono)
                .foregroundStyle(OpsekColors.textPrimary)
                .padding(.horizontal, OpsekSpacing.md)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.row, style: .continuous)
                        .fill(OpsekColors.field)
                )
                .accessibilityLabel(Text(Copy.backupLocation))
                .accessibilityValue(Text(context.plannedSnapshotPath.path))
        }
    }

    private var dontAskRow: some View {
        Toggle(isOn: $dontAskAgain) {
            Text(L.Common.dontAskAgain)
                .opsekFont(.bodyMedium)
                .foregroundStyle(OpsekColors.textSecondary)
        }
        .toggleStyle(.checkbox)
        .tint(OpsekColors.accent)
    }

    private var factRows: some View {
        VStack(alignment: .leading, spacing: 1) {
            factRow(label: String(localized: L.Modules.Fact.modules), value: context.appliesSummary)
            factRow(
                label: String(localized: L.Modules.Fact.restorePoint),
                value: String(localized: behavior == .createSnapshot ? Copy.backupPlanned : Copy.backupSkipped)
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.banner, style: .continuous)
                .fill(OpsekColors.line07)
        )
        .clipShape(RoundedRectangle(cornerRadius: OpsekSpacing.Radius.banner, style: .continuous))
    }

    private func factRow(label: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: OpsekSpacing.md) {
            Text(label)
                .opsekFont(.labelSmall)
                .foregroundStyle(OpsekColors.textPrimary)
                .fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: OpsekSpacing.md)
            Text(value)
                .opsekFont(.mono)
                .foregroundStyle(OpsekColors.textPrimary)
                .multilineTextAlignment(.trailing)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(OpsekColors.card2)
    }
}

#if canImport(PreviewsMacros)
#Preview("Step 1") {
    ApplyConfirmationSheet(
        context: .init(
            applyTitle: "Apply 56 selected modules",
            appliesSummary: "Custom selection · 56 modules",
            plannedSnapshotPath: URL(fileURLWithPath: "/var/backups/macos_hardening/backup_20260729_220641")
        ),
        onConfirm: { _, _, _ in },
        onCancel: {}
    )
}
#endif
