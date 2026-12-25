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
        ? $"Your 14-day trial ended {License.Shared.TrialEnds.ToLocalTime():MMMM d}."
        : "Try it free for 14 days.";

    /// "It's part of the full version, $5 once. Try it free for 14 days."
    public static string Line => License.Shared.State == License.Kind.UpdatesEnded && License.Shared.Info is { } ended ? License.EndedLine(ended) : $"It's part of the full version, {License.Price} once. {TrialLine}";
    /// Buy (or renew) and Enter Key.
    public static UIElement Buttons()
    {
        var ended = License.Shared.State == License.Kind.UpdatesEnded ? License.Shared.Info : null;
        return Ui.H(8, ended != null ? Ui.Btn(License.EndedButton(ended), () => Ended(ended), primary: true) : Ui.Btn("Buy", Buy, primary: true), Ui.Btn("Enter Key", () => TriageApplication.Current.Go("settings:license")));
    }
    public static FrameworkElement Card(string feature) => Ui.Item(Ui.Icon("lock", 16, Look.Secondary), feature, Line, Buttons());

    /// The tray panel's quiet countdown. Nothing once licensed.
    public static UIElement? TrialChip(Action open)
    {
        var l = License.Shared;
        if (l.State == License.Kind.Licensed || License.Showcase || Demo.On) return null;
        var text = l.State == License.Kind.Trial ? $"Free trial, {ToolPages.Plural(l.DaysLeft, "day")} left" : l.State == License.Kind.UpdatesEnded ? (l.Info?.Beta == true ? "The beta has ended" : "Updates have ended") : "Free version";
        var t = Ui.Link(text, open);
        t.ToolTip = l.State == License.Kind.Trial ? $"Everything in the full version is on until {l.TrialEnds.ToLocalTime():MMMM d}." : $"The full version is {License.Price} once.";
        return t;
    }
}

/// A locked tool (or "pro:<feature>" from Pro.Allow), in place of the page.
public sealed class LockedPage : PageBase
{
    readonly string feature;
    public LockedPage(Shell s, string feature) : base(s) { this.feature = feature; }
    protected override UIElement Build() => Ui.Page(feature, null, null, null, new UIElement?[] { Ui.Empty("lock", $"{feature} {(feature.EndsWith('s') && !feature.EndsWith("ss") ? "are" : "is")} in the full version.", Pro.Line, Pro.Buttons()) });
}
