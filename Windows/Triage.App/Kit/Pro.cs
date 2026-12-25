using System;
using System.Diagnostics;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;

namespace Triage.App;

/// Triage Pro gates: each one a single call at the feature. The rules and the key check live in Triage.Core (License).
public static class Pro
{
    public static bool IsUnlocked => License.IsUnlocked;

    /// The tool's title when it's locked, null when it's free or unlocked.
    public static string? Locks(string toolId) => IsUnlocked || License.FreeTools.Contains(toolId) ? null : Tools.Find(toolId)?.Title ?? toolId;

    /// For buttons and hotkeys: true when unlocked; otherwise opens the calm locked page for that feature and says no.
    public static bool Allow(string feature)
    {
        if (IsUnlocked) return true;
        Application.Current?.Dispatcher.BeginInvoke(() => TriageApplication.Current.Go("pro:" + feature));
        return false;
    }

    public static void Renew() { try { Process.Start(new ProcessStartInfo(License.RenewUrl) { UseShellExecute = true }); } catch { } }

    /// Renew updates, or (after a beta) the 40% off Founder's Lifetime page.
    public static void Ended(LicenseInfo i) { try { Process.Start(new ProcessStartInfo(License.EndedUrl(i)) { UseShellExecute = true }); } catch { } }

    public static void Buy() { try { Process.Start(new ProcessStartInfo(License.BuyUrl) { UseShellExecute = true }); } catch { } }

    static string TrialLine => License.Shared.State == License.Kind.Expired
        ? $"Your 14-day trial ended {License.Shared.TrialEnds.ToLocalTime():MMM d}."
        : "Try it free for 14 days.";

    /// "Part of Triage Pro — $5 once. Try it free for 14 days." with Buy and Enter Key.
    public static Border Card(string feature, bool compact = false)
    {
        var ended = License.Shared.State == License.Kind.UpdatesEnded ? License.Shared.Info : null;
        var v = Ui.V(10,
            Ui.Icon("lock", compact ? 16 : 26, Look.Secondary),
            Ui.T(feature, compact ? 14 : 18, FontWeights.SemiBold),
            Ui.T(ended != null ? License.EndedLine(ended) : $"Part of the full version — {License.Price} once. {TrialLine}", 12, color: Look.Secondary, wrap: true),
            Ui.H(8, ended != null ? Ui.Btn(License.EndedButton(ended), () => Ended(ended), primary: true) : Ui.Btn("Buy", Buy, primary: true),
                Ui.Btn("Enter Key", () => TriageApplication.Current.Go("settings:license"))));
        if (!compact) foreach (UIElement c in v.Children) if (c is FrameworkElement f) f.HorizontalAlignment = HorizontalAlignment.Center;
        var card = Ui.Card(v, compact ? 14 : 28);
        if (!compact) { card.MaxWidth = 440; card.HorizontalAlignment = HorizontalAlignment.Center; card.VerticalAlignment = VerticalAlignment.Center; }
        return card;
    }

    /// The tray panel's quiet countdown. Nothing once licensed.
    public static UIElement? TrialChip(Action open)
    {
        var l = License.Shared;
        if (l.State == License.Kind.Licensed || License.Showcase) return null;
        var text = l.State == License.Kind.Trial ? $"Free trial · {l.DaysLeft} day{(l.DaysLeft == 1 ? "" : "s")}" : l.State == License.Kind.UpdatesEnded ? (l.Info?.Beta == true ? "Beta ended" : "Updates ended") : "Free";
        var t = Ui.T(text, 11, color: Look.Secondary);
        t.Cursor = Cursors.Hand;
        t.VerticalAlignment = VerticalAlignment.Center;
        t.Margin = new Thickness(8, 0, 8, 0);
        t.ToolTip = l.State == License.Kind.Trial ? $"Everything in the full version is on until {l.TrialEnds.ToLocalTime():MMM d}" : $"The full version is {License.Price} once";
        t.MouseLeftButtonUp += (_, _) => open();
        return t;
    }
}

/// A locked tool (or "pro:<feature>" from Pro.Allow): the card, centered, in place of the page.
public sealed class LockedPage : PageBase
{
    readonly string feature;
    public LockedPage(Shell s, string feature) : base(s) { this.feature = feature; }
    protected override UIElement Build() => new Grid { Children = { Pro.Card(feature) } };
}
