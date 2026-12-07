using CommunityToolkit.Mvvm.ComponentModel;
using Microsoft.UI.Xaml;
using OpsekHardening.Domain.Entities;
using OpsekHardening.Features.Shared;
using OpsekHardening.Localization;

namespace OpsekHardening.Features.Modules;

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

    public bool ShowCheckOnlyTag => Module.IsCheckOnly || !IsAvailable;

    public Visibility CheckOnlyVisibility =>
        ShowCheckOnlyTag ? Visibility.Visible : Visibility.Collapsed;

    /// <summary>CHECK ONLY, or NOT AVAILABLE when this edition cannot run the control.</summary>
    public string CheckOnlyTag => IsAvailable
        ? Loc.T("modules.tagCheckOnly")
        : Loc.T("modules.tagNotAvailable");

    public bool HasSettingsAction
    {
        get
        {
            if (Module.SettingsUri is null)
            {
                return false;
            }

            // On Home, the Device Encryption page is often missing from Settings
            // on hardware that does not qualify. Show only the Microsoft
            // instructions there.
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

    /// <summary>True once the app applied the module in this session. The row is then locked.</summary>
    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(IsInteractive))]
    [NotifyPropertyChangedFor(nameof(AppliedVisibility))]
    private bool _isApplied;

    /// <summary>False for Enterprise only controls on Home and Pro.</summary>
    public bool IsAvailable => ModuleAvailability.IsAvailable(Module);

    public bool IsInteractive => !IsApplied && IsAvailable;

    public Visibility AppliedVisibility =>
        IsApplied ? Visibility.Visible : Visibility.Collapsed;

    public string AppliedTag => Loc.T("modules.tagApplied");
}
