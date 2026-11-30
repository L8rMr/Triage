using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;

namespace Triage.App;

/// Free Up Space: the suggestions, safe ones ticked, open one to pick its items. Same layout as the Mac's CleanView.
public sealed class CleanPage : PageBase
{
    List<CleanTarget> targets = Cleaner.Targets();
    readonly HashSet<string> measured = new();
    HashSet<string>? checkedIds;
    readonly HashSet<string> expanded = new();
    readonly Dictionary<string, HashSet<string>> partPicks = new();
    string? working;
    string sortKey = "size"; bool asc;
    bool started;

    public CleanPage(Shell s) : base(s) { Loaded += (_, _) => { if (!started) { started = true; Refresh(); } }; }

    HashSet<string> Picked => checkedIds ?? targets.Where(t => t.Safe).Select(t => t.Id).ToHashSet();
    long Bytes(CleanTarget t) => partPicks.TryGetValue(t.Id, out var p) ? t.Parts.Where(x => p.Contains(x.Path)).Sum(x => x.Size) : t.Size;
    List<CleanTarget> PickedTargets => targets.Where(t => Picked.Contains(t.Id) && t.Id != "trash" && t.Size > 0).ToList();
    long PickedBytes => PickedTargets.Sum(Bytes);

    void Refresh()
    {
        targets = Cleaner.Targets();
        measured.Clear();
        Render();
        foreach (var t in targets)
        {
            var target = t;
            Task.Run(() => Cleaner.Measure(target)).ContinueWith(_ => Dispatcher.BeginInvoke(() => { measured.Add(target.Id); Render(); }));
        }
    }

    void Toggle(CleanTarget t)
    {
        var s = Picked;
        if (s.Contains(t.Id) && !partPicks.ContainsKey(t.Id)) s.Remove(t.Id); else s.Add(t.Id);
        partPicks.Remove(t.Id);
        checkedIds = s;
        Render();
    }

    void SetParts(CleanTarget t, HashSet<string> set)
    {
        var s = Picked;
        if (set.Count == 0) { s.Remove(t.Id); partPicks.Remove(t.Id); }
        else if (set.Count == t.Parts.Count) { s.Add(t.Id); partPicks.Remove(t.Id); }
        else { s.Add(t.Id); partPicks[t.Id] = set; }
        checkedIds = s;
        Render();
    }

    bool PartPicked(CleanTarget t, CleanPart p) => Picked.Contains(t.Id) && (!partPicks.TryGetValue(t.Id, out var s) || s.Contains(p.Path));

    void ClearPicked()
    {
        var list = PickedTargets;
        if (list.Any(t => !t.Safe) &&
            MessageBox.Show($"Clear {Fmt.Bytes(PickedBytes)}?\n\nIncludes items marked Your call: {string.Join(", ", list.Where(t => !t.Safe).Select(t => t.Title))}. Those go to the Recycle Bin, so you can Undo right after.",
                "Free Up Space", MessageBoxButton.OKCancel, MessageBoxImage.Question) != MessageBoxResult.OK) return;
        ClearMany(list);
    }

    void ClearMany(List<CleanTarget> list)
    {
        var paths = list.SelectMany(t => partPicks.TryGetValue(t.Id, out var p) ? t.Parts.Where(x => p.Contains(x.Path)) : t.Parts).Select(x => x.Path).ToList();
        var recycled = list.Where(t => !t.Safe).SelectMany(t => t.Parts.Select(x => x.Path)).Intersect(paths).ToList();
        var bytes = PickedBytes;
        var before = Vitals.Snap.DiskFree;
        working = "Clearing…";
        Render();
        Work(() => { foreach (var p in paths) try { Cleaner.Remove(p); } catch { } }, () =>
        {
            working = null; checkedIds = null; partPicks.Clear();
            Shell.Toast($"Cleared {Fmt.Bytes(bytes)}", recycled.Count > 0 ? () => RecycleBin.Restore(recycled) : null);
            Refresh();
        });
    }

    void Clear(CleanTarget t)
    {
        if (t.Id == "trash")
        {
            if (MessageBox.Show("Empty the Recycle Bin? This can't be undone.", "Free Up Space", MessageBoxButton.OKCancel, MessageBoxImage.Warning) != MessageBoxResult.OK) return;
            Work(Platform.EmptyRecycleBin, () => { Shell.Toast("Recycle Bin emptied"); Refresh(); });
            return;
        }
        if (!t.Safe && MessageBox.Show($"Clear {t.Title}? It goes to the Recycle Bin; you can Undo right after.", "Free Up Space", MessageBoxButton.OKCancel) != MessageBoxResult.OK) return;
        ClearMany(new() { t });
    }

    protected override UIElement Build()
    {
        var s = Vitals.Snap;
        var col = new StackPanel();
        col.Children.Add(Ui.PageTitle("Free Up Space", "Your own files go to the Recycle Bin first, and every clear has an Undo. Caches are rebuilt by the apps that made them."));
        var allMeasured = measured.Count >= targets.Count;
        var reclaim = targets.Where(t => t.Safe).Sum(t => t.Size);
        var ring = new Grid { Width = 120, Height = 120 };
        ring.Children.Add(new Ring(s.DiskUsedFraction, Look.C(s.DiskUsedFraction > 0.9 ? Look.Theme.Warn : s.DiskUsedFraction > 0.8 ? Look.Theme.Heat : Look.Theme.Good), 12));
        ring.Children.Add(Ui.V(0, Ui.T(Fmt.Bytes(s.DiskFree), 16, FontWeights.SemiBold).Also(t => t.HorizontalAlignment = HorizontalAlignment.Center),
            Ui.T("free", 11, color: Look.Secondary).Also(t => t.HorizontalAlignment = HorizontalAlignment.Center)).Also(v => v.VerticalAlignment = VerticalAlignment.Center));
        var go = Ui.Btn(working ?? (PickedBytes > 0 ? $"Clear {Fmt.Bytes(PickedBytes)}" : "Nothing ticked"), ClearPicked, primary: true);
        go.IsEnabled = PickedBytes > 0 && working == null;
        go.HorizontalAlignment = HorizontalAlignment.Left;
        var summary = Ui.Card(Ui.H(22, ring, Ui.V(6,
            Ui.T(allMeasured ? $"{Fmt.Bytes(reclaim)} comes back on its own" : "Measuring…", 22, FontWeights.SemiBold),
            Ui.T("Ticked items are safe: caches and leftovers your apps quietly recreate. Tick anything marked Your call to add it.", 13, color: Look.Secondary, wrap: true).Also(t => t.MaxWidth = 560),
            go)), 18);
        summary.Margin = new Thickness(0, 18, 0, 18);
        col.Children.Add(summary);

        var cols = new[] { new Col("", 30), new Col("Item", 0, "name"), new Col("", 170), new Col("Size", 90, "size", true), new Col("Items", 64, "count", true), new Col("", 80) };
        col.Children.Add(Table.Header(cols, sortKey, asc, k => { Table.Toggle(ref sortKey, ref asc, k, k != "name"); Render(); }));
        IEnumerable<CleanTarget> l = sortKey switch
        {
            "name" => targets.OrderBy(t => t.Title),
            "count" => targets.OrderBy(t => t.Count),
            _ => targets.OrderBy(t => measured.Contains(t.Id) ? t.Size : -1),
        };
        if (!asc) l = l.Reverse();
        col.Children.Add(Ui.Caps($"{targets.Count} suggestions").Also(t => t.Margin = new Thickness(0, 12, 0, 8)));
        foreach (var t in l) col.Children.Add(Row(t, cols));
        return Ui.Scroll(col);
    }

    UIElement Row(CleanTarget t, Col[] cols)
    {
        var on = Picked.Contains(t.Id);
        var partial = partPicks.ContainsKey(t.Id);
        UIElement box = t.Id == "trash" ? Ui.Icon(t.Symbol, 16, Look.Net) :
            Ui.T(!on ? "☐" : partial ? "▣" : "☑", 18, color: on ? Look.Accent : Look.Secondary).Also(x => { x.Cursor = System.Windows.Input.Cursors.Hand; x.MouseLeftButtonUp += (_, e) => { e.Handled = true; Toggle(t); }; x.ToolTip = on ? "Untick to keep" : "Tick to clear"; });
        var title = Ui.H(6, Ui.T(t.Title, 13, FontWeights.SemiBold));
        if (t.Parts.Count > 0) title.Children.Add(Ui.T(expanded.Contains(t.Id) ? "▾" : "▸", 11, color: Look.Secondary));
        var sub = partPicks.TryGetValue(t.Id, out var pp) ? $"{pp.Count} of {t.Parts.Count} picked · {Fmt.Bytes(Bytes(t))}" : t.Detail;
        var name = Ui.V(2, title, Ui.T(sub, 11, color: partial ? Look.Accent : Look.Secondary, wrap: true));
        var badge = Ui.Pill(t.Safe ? "Comes back on its own" : "Your call", Look.B(Look.C(t.Safe ? Look.Theme.Good : Look.Theme.Heat), 38), t.Safe ? Look.Good : Look.Heat);
        var m = measured.Contains(t.Id);
        UIElement action = t.Id == "trash"
            ? Ui.Btn("Empty", () => Clear(t), small: true).Also(b => b.IsEnabled = working == null && t.Size > 0)
            : Ui.IconBtn("arrow.up.forward.square", () => { var f = t.Parts.FirstOrDefault(); if (f != null) Platform.Reveal(f.Path); }, "Show in Explorer");
        var row = Table.Row(cols, new UIElement?[]
        {
            box, name, badge,
            Ui.T(!m ? "…" : t.Id == "trash" && t.Size == 0 ? "—" : Fmt.Bytes(t.Size), 13, FontWeights.Medium, mono: true),
            Ui.T(!m ? "" : $"{t.Count} item{(t.Count == 1 ? "" : "s")}", 11, color: Look.Secondary),
            action,
        }, click: () => { if (t.Parts.Count == 0) return; if (!expanded.Add(t.Id)) expanded.Remove(t.Id); Render(); });
        row.Padding = new Thickness(8, 10, 8, 10);
        var menu = new ContextMenu();
        menu.Items.Add(Shell.Menu(t.Id == "trash" ? "Empty Recycle Bin…" : "Clear", () => Clear(t)));
        menu.Items.Add(Shell.Menu("Measure Again", Refresh));
        row.ContextMenu = menu;
        var card = Ui.Card(row, 0);
        card.Margin = new Thickness(0, 0, 0, 8);
        card.CornerRadius = new CornerRadius(Math.Min(12, Look.Radius));
        if (!expanded.Contains(t.Id) || t.Parts.Count == 0) return card;
        var v = new StackPanel();
        card.Child = null;                 // the row moves into the expanded stack (it can only have one parent)
        v.Children.Add(row);
        v.Children.Add(new Border { Height = 1, Background = Look.Stroke, Opacity = 0.5 });
        var selectable = t.Id != "trash";
        var head = Ui.Row(Ui.T($"{t.Parts.Count} item{(t.Parts.Count == 1 ? "" : "s")} make up {Fmt.Bytes(t.Size)}", 11, FontWeights.SemiBold, Look.Secondary),
            selectable ? Ui.H(6, Ui.Btn("Select all", () => SetParts(t, t.Parts.Select(p => p.Path).ToHashSet()), small: true), Ui.Btn("None", () => SetParts(t, new()), small: true)) : null);
        head.Margin = new Thickness(14, 8, 14, 8);
        v.Children.Add(head);
        foreach (var p in t.Parts.Take(300))
        {
            var part = p;
            var pk = PartPicked(t, p);
            var r = Ui.Row(Ui.H(10,
                selectable ? (UIElement)Ui.T(pk ? "☑" : "☐", 14, color: pk ? Look.Accent : Look.Secondary) : new Border(),
                new System.Windows.Controls.Image { Source = Thumbs.Icon(p.Path, 32), Width = 16, Height = 16 },
                Ui.T(p.Name, 12).Also(x => x.ToolTip = p.Path)),
                Ui.H(8, Ui.T(Fmt.Bytes(p.Size), 11, color: Look.Secondary, mono: true), Ui.IconBtn("arrow.up.forward.square", () => Platform.Reveal(part.Path), "Show in Explorer", 11)));
            var rb = new Border { Child = r, Padding = new Thickness(14, 3, 14, 3), Background = Brushes.Transparent, Cursor = System.Windows.Input.Cursors.Hand };
            rb.MouseLeftButtonUp += (_, _) =>
            {
                if (!selectable) return;
                var set = partPicks.TryGetValue(t.Id, out var cur) ? new HashSet<string>(cur) : Picked.Contains(t.Id) ? t.Parts.Select(x => x.Path).ToHashSet() : new HashSet<string>();
                if (!set.Remove(part.Path)) set.Add(part.Path);
                SetParts(t, set);
            };
            v.Children.Add(rb);
        }
        if (t.Parts.Count > 300)
            v.Children.Add(Ui.T($"…and {t.Parts.Count - 300} smaller items ({Fmt.Bytes(t.Parts.Skip(300).Sum(x => x.Size))})", 11, color: Look.Tertiary).Also(x => x.Margin = new Thickness(14, 4, 14, 8)));
        card.Child = v;
        return card;
    }
}
