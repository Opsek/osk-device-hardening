import SwiftUI
import Domain
import DesignSystem

/// The prototype's two-step apply flow, in one sheet that switches in place:
///
///   Step 1, "Create a restore point?": mono location box, "Don't ask
///   again", footer Cancel | Skip / Create restore point.
///   Step 2, the apply confirmation: APPLIES / RESTORE POINT fact rows,
///   footer Cancel | Preview (dry-run) / Apply.
///
/// When the settings say not to ask, callers start the sheet directly at
/// step 2 with the stored behavior. The restore point itself is written by
/// the hardening run right before it changes anything, so choosing Create
/// here simply locks that behavior in for this run.
public struct ApplyConfirmationSheet: View {
    public struct Context: Equatable {
        /// Step 2 title, e.g. "Apply 56 selected modules".
        public let applyTitle: String
        /// APPLIES fact value, e.g. "Custom selection · 56 modules".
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
        VStack(alignment: .leading, spacing: OpsekSpacing.lg) {
            HStack(spacing: OpsekSpacing.md) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.title2)
                    .foregroundStyle(OpsekColors.accent)
                    .accessibilityHidden(true)
                Text(stepTwo ? context.applyTitle : "Create a restore point?")
                    .opsekFont(.titleMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
            }

            Text(stepTwo
                ? "Review the change, then apply it. Preview makes no changes and shows what would happen."
                : "A restore point lets you undo the changes. The app saves it before it applies anything.")
                .opsekFont(.bodyMedium)
                .foregroundStyle(OpsekColors.textSecondary)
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
                    SecondaryButton("Preview (dry-run)") {
                        onConfirm(behavior, dontAskAgain, true)
                    }
                    PrimaryButton("Apply") {
                        onConfirm(behavior, dontAskAgain, false)
                    }
                    .keyboardShortcut(.defaultAction)
                }
            } else {
                HStack(spacing: OpsekSpacing.sm) {
                    ghostCancel
                    Spacer()
                    SecondaryButton("Skip") {
                        choose(.skipSnapshot)
                    }
                    PrimaryButton("Create restore point") {
                        choose(.createSnapshot)
                    }
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(OpsekSpacing.xl)
        .frame(width: 560 * uiScale)
        .animation(.easeOut(duration: 0.18), value: stepTwo)
    }

    private func choose(_ chosen: BackupBehavior) {
        behavior = chosen
        stepTwo = true
    }

    /// Borderless text Cancel, like the prototype's modal footers.
    private var ghostCancel: some View {
        Button("Cancel", action: onCancel)
            .buttonStyle(.plain)
            .opsekFont(.labelMedium)
            .foregroundStyle(OpsekColors.textPrimary)
            .keyboardShortcut(.cancelAction)
    }

    // MARK: - Pieces

    private var locationBox: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.xs) {
            Text("Restore point location")
                .kicker()
                .foregroundStyle(OpsekColors.textMuted)
            Text(context.plannedSnapshotPath.path)
                .opsekFont(.mono)
                .foregroundStyle(OpsekColors.textPrimary)
                .padding(OpsekSpacing.sm)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                        .fill(OpsekColors.surfaceElevated)
                )
                .accessibilityLabel(Text("Restore point location"))
        }
    }

    private var dontAskRow: some View {
        Button(action: { dontAskAgain.toggle() }) {
            HStack(spacing: OpsekSpacing.sm) {
                Image(systemName: dontAskAgain ? "checkmark.square.fill" : "square")
                    .font(.title3)
                    .foregroundStyle(dontAskAgain ? OpsekColors.accent : OpsekColors.textMuted)
                Text("Don't ask again")
                    .opsekFont(.bodyMedium)
                    .foregroundStyle(OpsekColors.textSecondary)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Don't ask again"))
        .accessibilityValue(Text(dontAskAgain ? "Checked" : "Unchecked"))
    }

    /// APPLIES / RESTORE POINT rows, mono value right-aligned.
    private var factRows: some View {
        VStack(alignment: .leading, spacing: 0) {
            factRow(label: "Applies", value: context.appliesSummary)
            Divider().overlay(OpsekColors.divider)
            factRow(
                label: "Restore point",
                value: behavior == .createSnapshot ? "Saved before the changes" : "Skipped"
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                .fill(OpsekColors.surfaceElevated)
        )
    }

    private func factRow(label: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: OpsekSpacing.md) {
            Text(label)
                .kicker()
                .foregroundStyle(OpsekColors.textMuted)
                .fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: OpsekSpacing.md)
            Text(value)
                .opsekFont(.mono)
                .foregroundStyle(OpsekColors.textPrimary)
                .multilineTextAlignment(.trailing)
        }
        .padding(.horizontal, OpsekSpacing.md)
        .padding(.vertical, OpsekSpacing.sm)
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
