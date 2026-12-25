using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;

namespace Triage.App;

/// A column: width 0 means "take the rest".
public sealed record Col(string Title, double Width = 0, string? SortKey = null, bool Right = false);

/// Sortable tables. The skin draws the heads and the rows.
public static class Table
{
    public static Grid Frame(Col[] cols)
    {
        var g = new Grid();
        foreach (var c in cols) g.ColumnDefinitions.Add(new ColumnDefinition { Width = c.Width <= 0 ? new GridLength(1, GridUnitType.Star) : new GridLength(c.Width * Math.Max(1, Look.TextScale)) });
        return g;
    }

    /// Names come first: when a list is too narrow for them, the date steps aside (`name`: the least room a name keeps).
    public static Grid NamesFirst(Grid g, Col[] cols, double name)
    {
        var at = Array.FindIndex(cols, c => c.SortKey == "date"); if (at < 0 || cols.All(c => c.Width > 0)) return g; var full = g.ColumnDefinitions[at].Width; var need = (g.ColumnDefinitions.Sum(c => c.Width.IsAbsolute ? c.Width.Value : 0)) + name * Math.Max(1, Look.TextScale);
        g.SizeChanged += (_, e) => { if (!e.WidthChanged) return; var want = e.NewSize.Width < need ? new GridLength(0) : full; if (g.ColumnDefinitions[at].Width != want) { g.ColumnDefinitions[at].Width = want; foreach (UIElement k in g.Children) if (Grid.GetColumn(k) == at) k.Visibility = want.Value == 0 ? Visibility.Collapsed : Visibility.Visible; } }; return g;
    }
    public static FrameworkElement Header(Col[] cols, string sortKey, bool ascending, Action<string> sort) => Skin.Current.TableHead(cols, sortKey, ascending, sort);

    public static RowBox Row(Col[] cols, IList<UIElement?> cells, bool selected = false, Action? click = null, Action? doubleClick = null, bool alt = false) =>
        Skin.Current.TableRow(cols, cells, selected, alt).Does(click, doubleClick);

    /// Flip direction when the same column is clicked again; numbers start biggest-first.
    public static void Toggle(ref string key, ref bool asc, string k, bool numericDefaultDesc = true)
    {
        if (key == k) asc = !asc;
        else { key = k; asc = !numericDefaultDesc; }
    }
}
