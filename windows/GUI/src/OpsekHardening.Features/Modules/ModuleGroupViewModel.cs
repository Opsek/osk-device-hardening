using System.Collections.ObjectModel;
using System.ComponentModel;
using CommunityToolkit.Mvvm.ComponentModel;
using OpsekHardening.Domain.Entities;
using OpsekHardening.Features.Shared;

namespace OpsekHardening.Features.Modules;

/// <summary>One category section of the modules checklist.</summary>
public sealed partial class ModuleGroupViewModel : ObservableObject
{
    public ModuleGroupViewModel(ModuleGroup group, IEnumerable<ModuleItemViewModel> items)
    {
        Group = group;
        Items = new ObservableCollection<ModuleItemViewModel>(items);
        foreach (var item in Items)
        {
            item.PropertyChanged += OnItemChanged;
        }
        RefreshCount();
    }

    public ModuleGroup Group { get; }

    public string Title => Labels.ForGroup(Group).ToUpperInvariant();

    /// <summary>Segoe Fluent glyph for the category, same map as the dashboard.</summary>
    public string Glyph => Group switch
    {
        ModuleGroup.AccessControl => "\uEA18",
        ModuleGroup.SystemHardening => "\uE713",
        ModuleGroup.Network => "\uE774",
        _ => "\uE72E",
    };

    public ObservableCollection<ModuleItemViewModel> Items { get; }

    [ObservableProperty]
    private string _countLabel = "";

    private void OnItemChanged(object? sender, PropertyChangedEventArgs e)
    {
        if (e.PropertyName == nameof(ModuleItemViewModel.IsSelected))
        {
            RefreshCount();
        }
    }

    private void RefreshCount()
    {
        CountLabel = string.Format(
            Localization.Loc.T("modules.groupSelected"),
            Items.Count(i => i.IsSelected), Items.Count);
    }
}
