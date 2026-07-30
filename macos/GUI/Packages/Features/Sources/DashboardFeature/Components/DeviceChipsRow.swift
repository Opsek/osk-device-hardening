import SwiftUI
import Domain
import DesignSystem

/// Mono pills naming the machine under audit: model, chip, OS version.
/// Static facts, deliberately quiet; they anchor the board to "this Mac".
struct DeviceChipsRow: View {
    let info: DeviceInfo

    var body: some View {
        HStack(spacing: OpsekSpacing.sm) {
            chip(info.modelName)
            if let chipName = info.chipName {
                chip(chipName)
            }
            chip(info.osVersion)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilityText))
    }

    private func chip(_ text: String) -> some View {
        Text(text)
            .opsekFont(.monoMedium)
            .foregroundStyle(OpsekColors.textSecondary)
            .lineLimit(1)
            .padding(.horizontal, OpsekSpacing.lg)
            .padding(.vertical, OpsekSpacing.sm)
            .background(
                Capsule().fill(OpsekColors.surface)
                    .overlay(Capsule().stroke(OpsekColors.border, lineWidth: 1))
            )
    }

    private var accessibilityText: String {
        var parts = [info.modelName]
        if let chipName = info.chipName { parts.append(chipName) }
        parts.append(info.osVersion)
        return parts.joined(separator: ", ")
    }
}

#if canImport(PreviewsMacros)
#Preview("Chips") {
    DeviceChipsRow(info: DeviceInfo(modelName: "MacBook Pro", chipName: "Apple M2 Pro", osVersion: "macOS 15.5"))
        .padding()
        .background(OpsekColors.background)
}
#endif
