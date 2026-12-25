using System;
using System.Collections.Generic;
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
