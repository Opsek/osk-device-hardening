import SwiftUI
import Domain
import DesignSystem
import Localization

struct ProfileSelectorCard: View {
    @ObservedObject var viewModel: ModulesViewModel

    var body: some View {
        ProfileToolbar(
            content: .modules, mode: viewModel.presetKind,
            recommendedCount: ModuleCatalog.recommendedSelection.count,
            strictCount: ModuleCatalog.paranoidSelection.count,
            selectedCount: viewModel.selectionCount,
            chooseRecommended: viewModel.selectRecommendedPreset,
            chooseStrict: viewModel.selectParanoidPreset
        ) {
            OpsekButton(.secondary, String(localized: L.Modules.clear), systemImage: "xmark.circle",
                            size: .sm, action: viewModel.resetSelection)
                .disabled(!viewModel.hasSelection)
            OpsekButton(.tinted, viewModel.applyButtonTitle, systemImage: "checkmark.shield", size: .sm) {
                Task { await viewModel.requestApply() }
            }
            .disabled(!viewModel.hasSelection)
        }
        .disabled(viewModel.isApplying)
    }
}
