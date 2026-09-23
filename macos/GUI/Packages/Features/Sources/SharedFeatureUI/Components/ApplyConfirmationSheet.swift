import SwiftUI
import Domain
import DesignSystem
import Localization

/// The prototype's two-step apply flow, in one sheet that switches in place:
///
///   Step 1, "Create a restore point?": mono location box, "Don't ask
///   again", footer Cancel | Skip / Create restore point. Tapping Create
///   holds the footer on a right-aligned "Creating the restore point…"
///   spinner (same 38pt row, no layout shift) before step 2 fades in.
///   Step 2, the apply confirmation: APPLIES / RESTORE POINT fact rows,
///   footer Cancel | Preview (dry-run) / Apply.
///
/// When the settings say not to ask, callers start the sheet directly at
/// step 2 with the stored behavior. The restore point itself is written by
/// the hardening run right before it changes anything, so choosing Create
/// here simply locks that behavior in for this run. The spinner replays
/// the handoff's creation beat (1.4s) while nothing is written yet.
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
    @State private var isCreating = false
    @State private var creationTask: Task<Void, Never>?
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
                Text(stepTwo ? context.applyTitle : "Create a restore point?")
                    .opsekFont(.titleMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
            }

            Text(stepTwo
                ? "Review the change, then apply it. Preview makes no changes and shows what would happen."
                : "A restore point lets you undo the changes. The app saves it before it applies anything.")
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
                    SecondaryButton("Preview (dry-run)") {
                        onConfirm(behavior, dontAskAgain, true)
                    }
                    PrimaryButton("Apply") {
                        onConfirm(behavior, dontAskAgain, false)
                    }
                    .keyboardShortcut(.defaultAction)
                }
            } else {
                // The handoff keeps this row at a fixed 38px: while the
                // restore point is "created", Skip / Create restore point
                // swap for a right-aligned spinner + label with no height
                // change.
                HStack(spacing: OpsekSpacing.sm) {
                    ghostCancel
                    Spacer()
                    if isCreating {
                        creatingIndicator
                    } else {
                        SecondaryButton("Skip") {
                            choose(.skipSnapshot)
                        }
                        PrimaryButton("Create restore point") {
                            createRestorePoint()
                        }
                        .keyboardShortcut(.defaultAction)
                    }
                }
                .frame(minHeight: 38)
            }
        }
        .padding(OpsekSpacing.xl)
        .frame(width: 560 * uiScale)
        .animation(.easeOut(duration: 0.18), value: stepTwo)
        .animation(.easeOut(duration: 0.18), value: isCreating)
        .onDisappear { creationTask?.cancel() }
    }

    private func choose(_ chosen: BackupBehavior) {
        behavior = chosen
        stepTwo = true
    }

    /// The handoff holds step 1 on a footer spinner while the restore point
    /// is written. In this app the hardening run writes it right before
    /// applying, so the sheet reproduces the creation beat (1.4s, like the
    /// handoff) and then switches to step 2 in place.
    private func createRestorePoint() {
        guard !isCreating else { return }
        isCreating = true
        creationTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_400_000_000)
            guard !Task.isCancelled else { return }
            choose(.createSnapshot)
        }
    }

    /// Borderless text Cancel, like the prototype's modal footers.
    private var ghostCancel: some View {
        Button(String(localized: L.Common.cancel), action: onCancel)
            .buttonStyle(.plain)
            .focusable(false)
            .opsekFont(.labelMedium)
            .foregroundStyle(OpsekColors.textPrimary)
            .keyboardShortcut(.cancelAction)
    }

    /// Right-aligned creation state replacing the step-1 buttons: 14px arc
    /// spinner + 12.5/600 label (handoff opkSpin).
    private var creatingIndicator: some View {
        HStack(spacing: 10) {
            CreateSpinner()
            Text("Creating the restore point…")
                .opsekFont(.labelSmall)
                .foregroundStyle(OpsekColors.textPrimary)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Pieces

    private var locationBox: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Restore point location")
                .kicker()
                .foregroundStyle(OpsekColors.t45)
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
                .accessibilityLabel(Text("Restore point location"))
        }
    }

    private var dontAskRow: some View {
        Button(action: { dontAskAgain.toggle() }) {
            HStack(spacing: OpsekSpacing.sm) {
                SquareCheckbox(isOn: dontAskAgain)
                Text(String(localized: L.Common.dontAskAgain))
                    .opsekFont(.bodyMedium)
                    .foregroundStyle(OpsekColors.t65)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .accessibilityLabel(Text(String(localized: L.Common.dontAskAgain)))
        .accessibilityValue(Text(dontAskAgain ? "Checked" : "Unchecked"))
    }

    /// APPLIES / RESTORE POINT rows: card2 rows on a line07 container, the
    /// 1px gaps between rows reading as hairlines (handoff fact table).
    private var factRows: some View {
        VStack(alignment: .leading, spacing: 1) {
            factRow(label: "Applies", value: context.appliesSummary)
            factRow(
                label: "Restore point",
                value: behavior == .createSnapshot ? "Saved before the changes" : "Skipped"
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
                .kicker()
                .foregroundStyle(OpsekColors.t45)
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

/// The handoff's square checkbox: 18px, 4px radius. On: accent fill and
/// border with a white check; off: card surface with a line18 border.
private struct SquareCheckbox: View {
    let isOn: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(isOn ? OpsekColors.accent : OpsekColors.surfaceElevated)
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .stroke(isOn ? OpsekColors.accent : OpsekColors.line18, lineWidth: 1)
            if isOn {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(OpsekColors.textOnAccent)
                    .accessibilityHidden(true)
            }
        }
        .frame(width: 18, height: 18)
        .animation(.easeOut(duration: 0.15), value: isOn)
    }
}

/// The handoff's opkSpin loader: 14px circle, 2px track at accent 25%,
/// accent arc on top, one .8s linear revolution. Static arc under Reduce
/// Motion.
private struct CreateSpinner: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var spinning = false

    var body: some View {
        ZStack {
            Circle()
                .stroke(OpsekColors.accent.opacity(0.25), lineWidth: 2)
            Circle()
                .trim(from: 0, to: 0.25)
                .stroke(OpsekColors.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: 14, height: 14)
        .rotationEffect(.degrees(spinning ? 360 : 0))
        .animation(
            reduceMotion ? nil : .linear(duration: 0.8).repeatForever(autoreverses: false),
            value: spinning
        )
        .onAppear { spinning = true }
        .accessibilityHidden(true)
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
