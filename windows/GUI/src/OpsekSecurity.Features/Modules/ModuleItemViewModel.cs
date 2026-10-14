using CommunityToolkit.Mvvm.ComponentModel;
using Microsoft.UI.Xaml;
using OpsekSecurity.Domain.Entities;
using OpsekSecurity.Features.Shared;
using OpsekSecurity.Localization;

namespace OpsekSecurity.Features.Modules;

/// <summary>One selectable module row.</summary>
public sealed partial class ModuleItemViewModel(HardeningModule module) : ObservableObject
{
    public HardeningModule Module { get; } = module;

    public string Title => ModuleText.Title(Module);

    public string Summary => ModuleText.Summary(Module);

    public string TierTag => Module.Tier == ModuleTier.Recommended
        ? Loc.T("modules.tagRecommended")
        : Loc.T("modules.tagStrictOnly");

    /// <summary>Chip tone: green for Recommended, warm orange for Strict only.</summary>
    public string TierTone => Module.Tier == ModuleTier.Recommended ? "Success" : "Warning";

    public bool ShowCheckOnlyTag => Module.IsCheckOnly;

    public Visibility CheckOnlyVisibility =>
        Module.IsCheckOnly ? Visibility.Visible : Visibility.Collapsed;

    public string CheckOnlyTag => Loc.T("modules.tagCheckOnly");

    public bool HasSettingsAction
    {
        get
        {
            if (Module.SettingsUri is null)
            {
                return false;
            }

            // Disk encryption on Home: Device Encryption is often absent from
            // Settings on ineligible hardware. Prefer Microsoft instructions only.
            if (DiskEncryptionSettingsLauncher.Handles(Module.SettingsUri) &&
                !DiskEncryptionSettingsLauncher.CanOpenNativeSettings())
            {
                return false;
            }

            return true;
        }
    }

    public Visibility SettingsActionVisibility =>
        HasSettingsAction ? Visibility.Visible : Visibility.Collapsed;

    public string SettingsUri => Module.SettingsUri ?? "";

    public string OpenSettingsLabel => Loc.T("modules.openSettings");

    public bool HasDocsAction => Module.OffersMicrosoftDocs;

    public Visibility DocsActionVisibility =>
        HasDocsAction ? Visibility.Visible : Visibility.Collapsed;

    public string DocsUri => HasDocsAction
        ? MicrosoftSupportLinks.BitLockerOverview()
        : "";

    public string OpenDocsLabel => Loc.T("modules.openDocs");

    public string EditionNote
    {
        get
        {
            if (Module.EditionNote is null)
            {
                return "";
            }

            if (DiskEncryptionSettingsLauncher.Handles(Module.SettingsUri) &&
                WindowsEdition.IsHome(DiskEncryptionSettingsLauncher.ReadEditionId()))
            {
                return Loc.T("modules.diskEncryption.homeNote");
            }

            return ModuleText.EditionNote(Module) ?? "";
        }
    }

    public bool HasEditionNote => !string.IsNullOrWhiteSpace(EditionNote);

    [ObservableProperty]
    private bool _isSelected;

    /// <summary>True once this run applied the module; locks the row.</summary>
    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(IsInteractive))]
    [NotifyPropertyChangedFor(nameof(AppliedVisibility))]
    private bool _isApplied;

    public bool IsInteractive => !IsApplied;

    public Visibility AppliedVisibility =>
        IsApplied ? Visibility.Visible : Visibility.Collapsed;

    public string AppliedTag => Loc.T("modules.tagApplied");
}
