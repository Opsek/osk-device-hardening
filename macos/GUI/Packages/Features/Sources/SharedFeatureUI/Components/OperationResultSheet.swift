import SwiftUI
import DesignSystem

/// Outcome of a completed Apply or Restore, surfaced as a friendly modal so the
/// user gets a clear confirmation instead of a raw shell log left on the page.
public struct OperationResult: Identifiable, Sendable {
    public enum Kind: Sendable {
        case success
        case warning
        case failure
    }

    /// One label/value row in the summary card (e.g. "Profile: Recommended").
    public struct Fact: Identifiable, Sendable {
        public let id: Int
        public let label: String
        public let value: String
        public init(id: Int, label: String, value: String) {
            self.id = id
            self.label = label
            self.value = value
        }
    }

    public let id: UUID
    public let kind: Kind
    public let title: String
    public let message: String
    public let facts: [Fact]
    public let failedSteps: [String]
    public let log: [LogLine]?

    public init(
        id: UUID = UUID(),
        kind: Kind,
        title: String,
        message: String,
        facts: [Fact] = [],
        failedSteps: [String] = [],
        log: [LogLine]? = nil
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.message = message
        self.facts = facts
        self.failedSteps = failedSteps
        self.log = log
    }
}

/// Presents an `OperationResult` as a calm, branded confirmation sheet: a
/// status badge, a headline, a short message, the key facts, and the list of
/// steps that could not be completed when the run finished with warnings.
public struct OperationResultSheet: View {
    public let result: OperationResult
    public let onDismiss: () -> Void

    public init(result: OperationResult, onDismiss: @escaping () -> Void) {
        self.result = result
        self.onDismiss = onDismiss
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.lg) {
            badge
            VStack(alignment: .leading, spacing: OpsekSpacing.xs) {
                Text(result.title)
                    .opsekFont(.titleMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(result.message)
                    .opsekFont(.bodyMedium)
                    .foregroundStyle(OpsekColors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !result.failedSteps.isEmpty {
                failedStepsSection
            }

            if !result.facts.isEmpty {
                factsCard
            }

            HStack {
                Spacer()
                PrimaryButton("Done", systemImage: "checkmark") {
                    onDismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(OpsekSpacing.xl)
        .frame(minWidth: 480, maxWidth: 620)
        .background(OpsekColors.surface)
    }

    private var badge: some View {
        ZStack {
            Circle()
                .fill(tint.opacity(0.15))
                .frame(width: 56, height: 56)
            Image(systemName: symbol)
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(tint)
        }
        .accessibilityHidden(true)
    }

    private var failedStepsSection: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.xs) {
            Text("Steps that could not be completed")
                .opsekFont(.labelMedium)
                .foregroundStyle(OpsekColors.textPrimary)
            ScrollView {
                VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                    ForEach(result.failedSteps, id: \.self) { step in
                        HStack(alignment: .firstTextBaseline, spacing: OpsekSpacing.sm) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption)
                                .foregroundStyle(OpsekColors.warning)
                            Text(step)
                                .opsekFont(.caption)
                                .foregroundStyle(OpsekColors.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                    }
                }
            }
            .frame(maxHeight: 160)
        }
        .padding(OpsekSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                .fill(OpsekColors.surfaceElevated)
        )
    }

    private var factsCard: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.xs) {
            ForEach(result.facts) { fact in
                HStack(alignment: .firstTextBaseline) {
                    Text(fact.label)
                        .opsekFont(.caption)
                        .foregroundStyle(OpsekColors.textMuted)
                        .frame(minWidth: 84, alignment: .leading)
                        .fixedSize(horizontal: true, vertical: false)
                    Text(fact.value)
                        .opsekFont(.mono)
                        .foregroundStyle(OpsekColors.textPrimary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(OpsekSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                .fill(OpsekColors.surfaceElevated)
        )
    }

    private var tint: Color {
        switch result.kind {
        case .success: return OpsekColors.success
        case .warning: return OpsekColors.warning
        case .failure: return OpsekColors.danger
        }
    }

    private var symbol: String {
        switch result.kind {
        case .success: return "checkmark.seal.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .failure: return "xmark.octagon.fill"
        }
    }
}
