using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;

namespace Triage.App;

/// The menus of a theme whose every command is in a menu bar. A shell picks the ones it has, in its own order.
public sealed class EraMenu
{
    readonly Shell shell; readonly Func<string, object> group;
    /// `group`: how the name of a group inside a menu is drawn.
    public EraMenu(Shell shell, Func<string, object> group) { this.shell = shell; this.group = group; }
    string Route => shell.Route;
    public static MenuItem Do(string t, Action a, string keys = "", bool on = true) => Shell.Menu(t, a, keys).Also(i => i.IsEnabled = on);
    public static MenuItem Check(string t, bool on, Action a, string keys = "") => Do(t, a, keys).Also(i => { i.IsCheckable = true; i.IsChecked = on; });
    public MenuItem Page(string t, string r, string keys = "") => Do(t, () => shell.Go(r), keys);
    FilesPage? Files => shell.Page is FilesPage { OnPhone: false } f && Nav.IsFiles(Route) ? f : null;

    /// A title in the bar. It's filled when it's opened, so what's checked and what can be undone is always right.
    public static MenuItem Top(ItemsControl bar, string style, object head, string name, Action<ItemCollection> fill)
    {
        var i = new MenuItem { Header = head }; i.SetResourceReference(FrameworkElement.StyleProperty, style); System.Windows.Automation.AutomationProperties.SetName(i, name);
        i.Items.Add(new Separator()); i.SubmenuOpened += (_, e) => { if (e.OriginalSource != i) return; i.Items.Clear(); fill(i.Items); }; bar.Items.Add(i); return i;
    }

    public void Triage(ItemCollection o) { o.Add(Page("About Triage…", "settings:advanced")); o.Add(Page("Plan…", "settings:plan")); o.Add(Page("Check for a New Version…", "settings:updates")); }
    public void File(ItemCollection o)
    {
        var f = Files; var picked = f?.PickedItems ?? new();
        if (f != null)
        {
            o.Add(Do("New Folder", () => f.NewFolder(f.Active), "Ctrl+Shift+N", f.Active.Dir != "::drives")); o.Add(Do("Open", () => f.Open(f.Active, picked[0]), "Enter", picked.Count == 1));
            o.Add(Do("Can I Delete This?", () => Advisor.Show(shell, picked[0].Path), "", picked.Count == 1)); o.Add(Do("Move to Recycle Bin", () => f.Trash(picked.Select(i => i.Path).ToList()), "Delete", picked.Count > 0)); o.Add(new Separator());
        }
        o.Add(Folders("Open Folder")); o.Add(Do("Find…", () => shell.HeaderSearch?.FocusBox(), "Ctrl+K"));
    }
    public MenuItem Folders(string title) { var go = Do(title, () => { }); foreach (var p in Nav.Places()) go.Items.Add(Page(p.Name, p.Route)); return go; }
    public void Edit(ItemCollection o)
    {
        o.Add(Do(shell.CanUndo ? "Undo" : "Can't Undo", shell.Undo, "Ctrl+Z", shell.CanUndo)); o.Add(new Separator());
        foreach (var (c, t, k) in new[] { (ApplicationCommands.Cut, "Cut", "X"), (ApplicationCommands.Copy, "Copy", "C"), (ApplicationCommands.Paste, "Paste", "V"), (ApplicationCommands.SelectAll, "Select All", "A") }) o.Add(new MenuItem { Command = c, Header = t, InputGestureText = "Ctrl+" + k });
        o.Add(new Separator()); o.Add(Page("Show Clipboard", "tool:clipboard"));
    }
    public void View(ItemCollection o)
    {
        if (Files is { } f)
        {
            var p = f.Active; o.Add(Check("as List", p.View == "list", () => f.Show(p, "list"))); o.Add(Check("as Icons", p.View == "icons", () => f.Show(p, "icons"))); o.Add(Check("as Columns", p.View == "columns", () => f.Show(p, "columns"))); o.Add(Check("Two Folders", f.Panes.Count > 1, f.ToggleSplit)); o.Add(Check("Show Preview", f.PreviewOn, f.TogglePreview)); o.Add(new Separator());
            foreach (var (k, t) in new[] { ("name", "by Name"), ("size", "by Size"), ("kind", "by Kind"), ("date", "by Date") }) o.Add(Check(t, p.Sort == k, () => f.SortBy(p, k)));
            o.Add(new Separator()); o.Add(Check("Show Hidden Files", Store.Bool("files.hidden"), () => { Store.Set("files.hidden", !Store.Bool("files.hidden")); foreach (var x in f.Panes) x.Load(); })); o.Add(new Separator());
        }
        void Text(double by) { Store.Set("theme.textScale", Math.Round(Math.Clamp(Look.TextScale + by, 0.85, 1.3), 2)); Look.Reload(); }
        o.Add(Do("Larger Text", () => Text(0.15), "", Look.TextScale < 1.3)); o.Add(Do("Smaller Text", () => Text(-0.15), "", Look.TextScale > 0.85));
    }
    public void Acts(ItemCollection o) { o.Add(Do("Speed Up", () => { Store.Set("apps.sort", "cpu"); shell.Go("apps"); })); o.Add(Page("Volume…", "tool:sound")); o.Add(Do("Sleep", Platform.SleepPC)); }
    public void Phone(ItemCollection o)
    {
        o.Add(Check("Keep Awake for Your Phone", Store.Bool("remote.keepAwake"), () => global::Triage.Remote.RemoteServer.Shared.SetKeepAwake(!Store.Bool("remote.keepAwake"), "This PC"))); o.Add(Page("Phone Access…", "settings:phone")); o.Add(new Separator());
        o.Add(Do("Grab Text from the Screen", TextGrab.Start, "Ctrl+Shift+2")); o.Add(Page("Open the Recycle Bin", "place:::trash"));
    }
    public void Tools(ItemCollection o)
    {
        foreach (var c in App.Tools.Categories)
        {
            o.Add(new MenuItem { Header = group(c), IsEnabled = false });
            foreach (var t in App.Tools.In(c)) o.Add(Page(t.Title + (t.Id is "clean" or "uninstaller" or "browsers" or "tidy" or "converter" or "rename" ? "…" : ""), App.Tools.Route(t), t.Id switch { "clean" => "Ctrl+4", "apps" => "Ctrl+5", "hardware" => "Ctrl+6", _ => "" }));
            o.Add(new Separator());
        }
        o.Add(Page("All Tools", "utilities", "Ctrl+7"));
    }
    public void Pages(ItemCollection o) { foreach (var (i, n) in Nav.All.Select((i, n) => (i, n))) o.Add(Check(i.Title, Nav.IsOn(i.Route, Route), () => shell.Go(i.Route), $"Ctrl+{n + 1}")); }
    public void Ways(ItemCollection o) { o.Add(Do("Back", shell.GoBack, "Alt+Left", shell.CanGoBack)); o.Add(Do("Forward", shell.GoForward, "Alt+Right", shell.CanGoForward)); }
    public void Computers(ItemCollection o) { var c = Nav.Computers(shell); foreach (var x in c.Items.Cast<object>().ToList()) { c.Items.Remove(x); o.Add(x); } }
    public void Window(ItemCollection o)
    {
        o.Add(Do("Hide Triage", () => Caption.Run(shell, Caption.Do.Minimize))); o.Add(Do(shell.WindowState == WindowState.Maximized ? "Put It Back to Size" : "Fill the Screen", () => Caption.Run(shell, Caption.Do.Maximize))); o.Add(new Separator()); o.Add(Do("Close Triage", () => Caption.Run(shell, Caption.Do.Close), "Alt+F4"));
    }
}
