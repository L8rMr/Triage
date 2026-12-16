using System;
using System.Collections.Generic;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;

namespace Triage.App;

/// A column: width 0 means "take the rest".
public sealed record Col(string Title, double Width = 0, string? SortKey = null, bool Right = false);

/// Sortable tables built from Grids, styled like the Mac's column lists.
public static class Table
{
    static Grid Frame(Col[] cols)
    {
        var g = new Grid();
        foreach (var c in cols)
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = c.Width <= 0 ? new GridLength(1, GridUnitType.Star) : new GridLength(c.Width) });
        return g;
    }

    public static UIElement Header(Col[] cols, string sortKey, bool ascending, Action<string> sort)
    {
        var g = Frame(cols);
        for (var i = 0; i < cols.Length; i++)
        {
            var c = cols[i];
            var on = c.SortKey != null && c.SortKey == sortKey;
            var t = Ui.T(c.Title + (on ? (ascending ? "  ▲" : "  ▼") : ""), 11, FontWeights.SemiBold, on ? Look.Text : Look.Secondary);
            t.HorizontalAlignment = c.Right ? HorizontalAlignment.Right : HorizontalAlignment.Left;
            t.Margin = new Thickness(6, 0, 6, 0);
            if (c.SortKey != null) { var k = c.SortKey; t.Cursor = Cursors.Hand; t.MouseLeftButtonUp += (_, _) => sort(k); }
            Grid.SetColumn(t, i);
            g.Children.Add(t);
        }
        return new Border { Child = g, Padding = new Thickness(8, 6, 8, 6), BorderBrush = Look.Stroke, BorderThickness = new Thickness(0, 0, 0, 1) };
    }

    public static Border Row(Col[] cols, IList<UIElement?> cells, bool selected = false, Action? click = null, Action? doubleClick = null)
    {
        var g = Frame(cols);
        for (var i = 0; i < cols.Length && i < cells.Count; i++)
        {
            if (cells[i] is not FrameworkElement e) continue;
            e.Margin = new Thickness(6, 0, 6, 0);
            e.VerticalAlignment = VerticalAlignment.Center;
            if (cols[i].Right) e.HorizontalAlignment = HorizontalAlignment.Right;
            Grid.SetColumn(e, i);
            g.Children.Add(e);
        }
        var b = new Border
        {
            Child = g, Padding = new Thickness(8, 5, 8, 5), CornerRadius = new CornerRadius(7),
            Background = selected ? Look.Selection : Brushes.Transparent,
        };
        if (!selected)
        {
            b.MouseEnter += (_, _) => b.Background = Look.Faint;
            b.MouseLeave += (_, _) => b.Background = Brushes.Transparent;
        }
        if (click != null || doubleClick != null)
            b.MouseLeftButtonDown += (_, e) => { if (e.ClickCount == 2) doubleClick?.Invoke(); else click?.Invoke(); };
        return b;
    }

    /// Flip direction when the same column is clicked again; numbers start biggest-first.
    public static void Toggle(ref string key, ref bool asc, string k, bool numericDefaultDesc = true)
    {
        if (key == k) asc = !asc;
        else { key = k; asc = !numericDefaultDesc; }
    }
}
