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
    /// The last clear that sent your own files to the Recycle Bin, shown as a card until you decide.
    Result? result;

    sealed class Result
    {
        public string? Batch; public List<string> Paths = new(); public long Bytes; public long Deleted;
        public DateTime? Due; public bool Emptying; public int? Emptied;
    }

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
        if (!t.Safe && t.Id != "trash" && !Picked.Contains(t.Id) && !Pro.Allow("Your call cleanup")) return;
        var s = Picked;
        if (s.Contains(t.Id) && !partPicks.ContainsKey(t.Id)) s.Remove(t.Id); else s.Add(t.Id);
        partPicks.Remove(t.Id);
        checkedIds = s;
        Render();
    }

    void SetParts(CleanTarget t, HashSet<string> set)
    {
        if (!t.Safe && set.Count > 0 && !Pro.Allow("Your call cleanup")) return;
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
        if (list.Any(t => !t.Safe) && !Confirm(list)) return;
        ClearMany(list);
    }

    /// Exactly what will happen, by name: your own files listed one by one, caches by group.
    IEnumerable<CleanPart> Chosen(CleanTarget t) => partPicks.TryGetValue(t.Id, out var p) ? t.Parts.Where(x => p.Contains(x.Path)) : t.Parts;

    bool Confirm(List<CleanTarget> list)
    {
        var sb = new System.Text.StringBuilder();
        foreach (var t in list.Where(t => !t.Safe))
        {
            var chosen = Chosen(t).ToList();
            sb.AppendLine($"{t.Title}: {chosen.Count} of {t.Parts.Count} {(chosen.Count == t.Parts.Count ? "(all of them)" : "(only the ones you ticked)")}, to the Recycle Bin:");
            foreach (var p in chosen.Take(12)) sb.AppendLine($"   • {p.Name}   {Fmt.Bytes(p.Size)}");
            if (chosen.Count > 12) sb.AppendLine($"   …and {chosen.Count - 12} more");
            sb.AppendLine();
        }
        var safe = list.Where(t => t.Safe).ToList();
        if (safe.Count > 0) sb.AppendLine($"Also deleted (apps rebuild these): {string.Join(", ", safe.Select(t => t.Title))}.\n");
        sb.Append("Nothing else is touched. You can Undo right after.");
        return MessageBox.Show(sb.ToString(), $"Clear {Fmt.Bytes(list.Sum(Bytes))}?", MessageBoxButton.OKCancel, MessageBoxImage.Question) == MessageBoxResult.OK;
    }

    void ClearMany(List<CleanTarget> list)
    {
        var chosen = list.SelectMany(t => Chosen(t).Select(x => (x.Path, t.Safe))).ToList();
        var paths = chosen.Select(c => c.Path).ToList();
        var recycled = chosen.Where(c => !c.Safe).Select(c => c.Path).ToList();
        var bytes = list.Sum(Bytes);
        var before = Vitals.Snap.DiskFree;
        working = "Clearing…";
        Render();
        Work(() => { foreach (var (p, safe) in chosen) try { Cleaner.Remove(p, safe); } catch { } }, () =>
        {
            working = null; checkedIds = null; partPicks.Clear();
            if (recycled.Count > 0)
            {
                // caches are gone for good; your own files wait in the Recycle Bin, so the disk doesn't get them back yet
                var binBytes = list.Where(t => !t.Safe).Sum(Bytes);
                var batch = RecycleKeeper.Remember(recycled, binBytes);
                result = new Result { Batch = batch.Id, Paths = recycled, Bytes = binBytes, Deleted = bytes - binBytes, Due = batch.Due };
            }
            else Shell.Toast($"Cleared {Fmt.Bytes(bytes)}. It's back on your disk.");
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
        if (!t.Safe && !Pro.Allow("Your call cleanup")) return;
        if (!t.Safe && !Confirm(new() { t })) return;
        ClearMany(new() { t });
    }

    protected override UIElement Build()
    {
        var s = Vitals.Snap;
        var col = new StackPanel();
        col.Children.Add(Ui.PageTitle("Free Up Space", "Caches are deleted (the apps that made them rebuild them). Your own files go to the Recycle Bin first, with Undo; your disk gets that space back when the Recycle Bin is emptied."));
        var allMeasured = measured.Count >= targets.Count;
        var reclaim = targets.Where(t => t.Safe).Sum(t => t.Size);
        var ring = new Grid { Width = 120, Height = 120 };
        // the faded part of the ring is what the Recycle Bin is holding: free once it's emptied
        var binNow = targets.FirstOrDefault(t => t.Id == "trash" && measured.Contains("trash"))?.Size ?? 0;
        var ghost = s.DiskTotal > 0 ? Math.Min(s.DiskUsedFraction, (double)binNow / s.DiskTotal) : 0;
        var ringColor = Look.C(s.DiskUsedFraction > 0.9 ? Look.Theme.Warn : s.DiskUsedFraction > 0.8 ? Look.Theme.Heat : Look.Theme.Good);
        if (ghost > 0.002) ring.Children.Add(new Ring(s.DiskUsedFraction, Color.FromArgb(90, ringColor.R, ringColor.G, ringColor.B), 12));
        ring.Children.Add(new Ring(s.DiskUsedFraction - ghost, ringColor, 12));
        ring.Children.Add(Ui.V(0, Ui.T(Fmt.Bytes(s.DiskFree), 16, FontWeights.SemiBold).Also(t => t.HorizontalAlignment = HorizontalAlignment.Center),
            Ui.T(binNow > 0 ? "free now" : "free", 11, color: Look.Secondary).Also(t => t.HorizontalAlignment = HorizontalAlignment.Center)).Also(v => v.VerticalAlignment = VerticalAlignment.Center));
        if (binNow > 0) ring.ToolTip = $"{Fmt.Bytes(s.DiskFree)} free now · {Fmt.Bytes(s.DiskFree + binNow)} free after emptying the Recycle Bin";
        var yours = PickedTargets.Where(t => !t.Safe).Sum(t => Chosen(t).Count());
        var go = Ui.Btn(working ?? (PickedBytes > 0 ? $"Clear {Fmt.Bytes(PickedBytes)}" + (yours > 0 ? $" · {yours} of your file{(yours == 1 ? "" : "s")}" : "") : "Nothing ticked"), ClearPicked, primary: true);
        go.IsEnabled = PickedBytes > 0 && working == null;
        go.HorizontalAlignment = HorizontalAlignment.Left;
        var summary = Ui.Card(Ui.H(22, ring, Ui.V(6,
            Ui.T(allMeasured ? $"{Fmt.Bytes(reclaim)} comes back on its own" : "Measuring…", 22, FontWeights.SemiBold),
            Ui.T("Ticked items are safe: caches and leftovers your apps quietly recreate. Tick anything marked Your call to add it.", 13, color: Look.Secondary, wrap: true).Also(t => t.MaxWidth = 560),
            go)), 18);
        summary.Margin = new Thickness(0, 18, 0, 18);
        col.Children.Add(summary);
        if (result != null) col.Children.Add(ResultCard(result));
        else if (binNow > 0) col.Children.Add(Ui.T($"{Fmt.Bytes(binNow)} is waiting in the Recycle Bin. The faded part of the ring comes back when it's emptied.", 12, color: Look.Secondary, wrap: true).Also(t => t.Margin = new Thickness(0, 0, 0, 14)));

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

    /// After a clear: "12 GB is in the Recycle Bin", with Empty now, Keep for 7 days, and Undo.
    UIElement ResultCard(Result r)
    {
        var size = Fmt.Bytes(r.Bytes);
        var (head, detail) = r.Emptied is int n ? ($"{Fmt.Bytes(r.Bytes)} is back on your disk.", $"Emptied {n} item{(n == 1 ? "" : "s")} this clear moved. Anything else in your Recycle Bin was left alone.")
            : r.Emptying ? ($"Emptying {size} from the Recycle Bin…", "Only what this clear moved.")
            : r.Due is DateTime due ? ($"{size} is in the Recycle Bin until {due:MMM d}.", "Triage empties just these then, and Undo works until it does. Change this in Settings › Files.")
            : ($"{size} is in the Recycle Bin.", "Your disk gets it back when the Recycle Bin is emptied." + (r.Deleted > 0 ? $" The {Fmt.Bytes(r.Deleted)} of caches is already free." : ""));
        var buttons = Ui.H(8);
        if (r.Emptied == null && !r.Emptying && r.Due == null)
        {
            buttons.Children.Add(Ui.Btn("Empty Recycle Bin now", () =>
            {
                r.Emptying = true; Render();
                var id = r.Batch;
                Work(() => id != null ? RecycleKeeper.EmptyNow(id) : RecycleBin.Purge(r.Paths), gone => { r.Emptying = false; r.Emptied = gone; Refresh(); });
            }, primary: true, small: true));
            if (r.Batch != null) buttons.Children.Add(Ui.Btn("Keep for 7 days, then empty", () => { r.Due = RecycleKeeper.Schedule(r.Batch); Render(); }, small: true));
        }
        if (r.Emptied == null && !r.Emptying)
        {
            buttons.Children.Add(Ui.T("—", 13, color: Look.Secondary).Also(t => t.VerticalAlignment = VerticalAlignment.Center));
            buttons.Children.Add(Ui.Btn("Undo", () =>
            {
                if (r.Batch != null) RecycleKeeper.Forget(r.Batch);
                var paths = r.Paths; result = null;
                Work(() => RecycleBin.Restore(paths), () => { Shell.Toast($"Put {size} back where it was"); Refresh(); });
            }, small: true));
        }
        var body = Ui.V(8, Ui.T(head, 15, FontWeights.SemiBold), Ui.T(detail, 12, color: Look.Secondary, wrap: true).Also(t => t.MaxWidth = 640), buttons);
        var row = Ui.Row(Ui.H(12, Ui.Icon(r.Emptied != null ? "checkmark.circle" : "trash", 20, Look.Accent), body), Ui.IconBtn("xmark", () => { result = null; Render(); }, "Dismiss", 11));
        return Ui.Card(row, 16).Also(c => c.Margin = new Thickness(0, 0, 0, 18));
    }

    // The tick box swallows its own mouse-down: the row opens and closes its item list on mouse-down, and without this a
    // click on the box also opened the row (and rebuilt it mid-click, so the tick sometimes didn't stick).
    UIElement Row(CleanTarget t, Col[] cols)
    {
        var on = Picked.Contains(t.Id);
        var partial = partPicks.ContainsKey(t.Id);
        UIElement box = t.Id == "trash" ? Ui.Icon(t.Symbol, 16, Look.Net) :
            Ui.T(!on ? "☐" : partial ? "▣" : "☑", 18, color: on ? Look.Accent : Look.Secondary).Also(x => { x.Cursor = System.Windows.Input.Cursors.Hand; x.Padding = new Thickness(6, 2, 6, 2); x.Background = Brushes.Transparent; x.MouseLeftButtonDown += (_, e) => e.Handled = true; x.MouseLeftButtonUp += (_, e) => { e.Handled = true; Toggle(t); }; x.ToolTip = on ? "Untick to keep" : "Tick to clear"; });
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
            selectable ? Ui.H(6, Ui.Btn("Select all", () => SetParts(t, t.Parts.Select(p => p.Path).ToHashSet()), small: true), Ui.Btn("None", () => SetParts(t, new()), small: true),
                Picked.Contains(t.Id) ? Ui.Btn($"Clear {Chosen(t).Count()} ticked · {Fmt.Bytes(Bytes(t))}", () => Clear(t), small: true, primary: true) : null) : null);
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

/// What Free Up Space sent to the Recycle Bin, so the space can come back: empty just those now, or 7 days later,
/// while Undo still works in between. The rest of the Recycle Bin is never touched.
public static class RecycleKeeper
{
    public sealed class Batch
    {
        public string Id { get; set; } = Guid.NewGuid().ToString("N");
        public List<string> Originals { get; set; } = new();
        public long Bytes { get; set; }
        public DateTime At { get; set; }
        public DateTime? Due { get; set; }
    }

    const string BatchFile = "recycle-batches.json";
    public const int KeepDays = 7;
    static readonly object gate = new();
    static System.Threading.Timer? timer;

    /// Settings › Files: every clear empties itself 7 days later.
    public static bool AutoEmpty { get => Store.Bool("clean.autoEmpty"); set => Store.Set("clean.autoEmpty", value); }

    static List<Batch> All { get { lock (gate) return Store.Load<List<Batch>>(BatchFile) ?? new(); } }
    static void Save(List<Batch> l) { lock (gate) Store.Save(BatchFile, l.TakeLast(200).ToList()); }

    public static Batch Remember(List<string> originals, long bytes)
    {
        var b = new Batch { Originals = originals, Bytes = bytes, At = DateTime.Now, Due = AutoEmpty ? DateTime.Now.AddDays(KeepDays) : null };
        var l = All; l.Add(b); Save(l);
        return b;
    }

    public static DateTime Schedule(string id)
    {
        var due = DateTime.Now.AddDays(KeepDays);
        var l = All;
        foreach (var b in l.Where(b => b.Id == id)) b.Due = due;
        Save(l);
        return due;
    }

    public static void Forget(string id) => Save(All.Where(b => b.Id != id).ToList());

    /// Deletes this batch from the Recycle Bin for good; returns how many items went.
    public static int EmptyNow(string id)
    {
        var b = All.FirstOrDefault(x => x.Id == id);
        Forget(id);
        return b == null ? 0 : RecycleBin.Purge(b.Originals);
    }

    /// Empties batches that are due. Runs at start and every hour.
    public static void Sweep()
    {
        var now = DateTime.Now;
        var l = All;
        var due = l.Where(b => b.Due is DateTime d && d <= now).ToList();
        if (due.Count == 0) return;
        foreach (var b in due) RecycleBin.Purge(b.Originals);
        Save(l.Where(b => !due.Contains(b)).ToList());
    }

    public static void Start() => timer = new System.Threading.Timer(_ => { try { Sweep(); } catch { } }, null, TimeSpan.FromSeconds(30), TimeSpan.FromHours(1));
}
