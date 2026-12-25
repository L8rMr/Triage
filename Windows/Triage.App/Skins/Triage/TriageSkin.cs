using System;
using System.Collections.Generic;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;

namespace Triage.App;

/// Triage's own look: ruled readings on deep indigo or soft white, one sentence, one pulse, and one green button a page. The shell and
/// Home are the shared ones (Skins/Side.cs), which were drawn for it; what's here is its type, its measures, and That Felt Slow.
[Skin("vitalos")]
public sealed class TriageSkin : Skin
{
    public override bool FolderNav => true;

    /// 13, 14, 15, 16, 17, 20, 28, and 36: nothing in between.
    public override double Size(double asked) => asked switch { <= 12 => 13, < 14 => 14, < 15 => 15, < 16 => 16, < 18 => 17, < 25 => 20, <= 30 => 28, <= 36 => 36, _ => asked };
    public override double Leading(double size) => size switch { <= 13 => 18, <= 15 => 20, <= 16 => 22, <= 17 => 24, <= 20 => 26, <= 28 => 34, <= 36 => 44, _ => double.NaN };
    public override FontWeight Weight(FontWeight asked) => asked >= FontWeights.SemiBold ? FontWeights.SemiBold : asked;
    public override Color Series(string key) => key is "net" or "cpu" or "mem" or "disk" ? T.Ink : T.Dim;

    public override double Corner(Part p) => p switch
    {
        Part.Tick => 5, Part.NavChild or Part.Tip => 7, Part.Nav or Part.Row or Part.Tile => 8, Part.Menu => 12, Part.Card or Part.Need or Part.Well => 14, Part.Dialog or Part.Panel => 16, Part.Code => 10, Part.Act => 22, Part.Line => 0, _ => base.Corner(p),
    };

    // MARK: That Felt Slow

    static readonly Extra Slow = new("slow", "That Felt Slow", "When something drags, press one button (or Ctrl+Alt+S in any app). Triage looks at the 90 seconds before and after, and says who was behind it.");
    public override IReadOnlyList<Extra> Extras { get; } = new[] { Slow };
    protected override void Attach() { if (!IsOn("slow")) return; FeltSlow.Start(); Hotkeys.Extra("Ctrl+Alt+S", () => FeltSlow.Mark(null)); }
    protected override void Detach() { FeltSlow.Stop(); Hotkeys.Extra(null, null); }

    public override UIElement? Slot(string where, PageBase? page) => !IsOn("slow") ? null : where switch
    {
        "heart.foot" => Ui.H(12, Ui.Btn("That Felt Slow", () => FeltSlow.Mark(page!.Shell), primary: true, icon: "history"), Ui.T("Press it when something drags.", 11, color: Look.Secondary).Also(t => t.VerticalAlignment = VerticalAlignment.Center)),
        "tray" => Ui.Row(Ui.T("Did something drag?", 13, color: Look.Secondary).Also(t => t.VerticalAlignment = VerticalAlignment.Center), Ui.Link("That Felt Slow", () => { TrayPanel.Current?.Hide(); FeltSlow.Mark(null); })),
        "history" => FeltSlow.Past(page!.Shell),
        _ => null,
    };
    public override SearchCommand? Command(string typed, Shell shell) => IsOn("slow") && typed.Length > 3 && "that felt slow".Contains(typed, StringComparison.OrdinalIgnoreCase) ? new("slow", "That Felt Slow", "Who was behind it?", "history", Array.Empty<string>(), () => FeltSlow.Mark(shell)) : null;
    public override PageBase? OwnPage(string route, Shell shell) => route.StartsWith("slow") && IsOn("slow") ? new SlowPage(shell) : null;
}
