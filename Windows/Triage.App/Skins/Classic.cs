using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Media;

namespace Triage.App;

/// What a theme wears until it has a skin of its own: the shared shell and Home in the theme's colors and type, with the old card
/// and button shapes (beveled gray, one bit, gel). Nothing here is tied to a theme's id; it follows CardStyle and Chrome.
public sealed class ClassicSkin : Skin
{
    AppTheme Old => AppTheme.All.FirstOrDefault(t => t.Id == Id) ?? AppTheme.All[0];
    CardStyle Style => Old.CardStyle;

    protected override void Prepare()
    {
        // a sidebar meant for a skin that colors its words its own way
        if (Tokens.Contrast(T.Ink, T.Sidebar) < 4.5 || Tokens.Contrast(T.Dim, T.Sidebar) < 2.5) T.Sidebar = Tokens.Blend(T.Bg, T.Ink, 0.05);
        if (Style == CardStyle.OneBit) { T.Dim = T.Faint = T.Edge = T.Line = T.Ink = Colors.Black; T.Track = T.Hover = Colors.White; }
    }

    public override bool FolderNav => true;
    public override bool TakesColors => Style is not (CardStyle.OneBit or CardStyle.Dashed);
    public override WindowShape Shape => new(Round: Old.Chrome is Chrome.Triage or Chrome.Apple or Chrome.Win11 or Chrome.Gnome or Chrome.Aqua);
    public override double Corner(Part p) => p is Part.Radio or Part.Knob ? 99 : T.Radius < 4 ? T.Radius : base.Corner(p);
    public override Color Series(string key) => T.Json != null ? base.Series(key) : key switch { "cpu" or "app" => Look.C(Old.Cpu), "mem" => Look.C(Old.Mem), "net" => Look.C(Old.Net), _ => T.Dim };

    public override IReadOnlyList<Extra> Extras => Old.Glow == null ? base.Extras : new[] { new Extra("glow", "Phosphor glow", "A soft glow around the heart line.", Store.Bool("theme.glow", true)) };
    public override PulseStyle Pulse(PulseSize size) => Old.Glow is { } && IsOn("glow") ? base.Pulse(size) with { Glow = 6 } : base.Pulse(size);

    public override void Paint(DrawingContext dc, Part part, Rect r, State s)
    {
        if (Style == CardStyle.Bevel && Bevel(dc, part, r, s)) { if (s.Focus && part != Part.Field) FocusRing(dc, part, r); return; }
        if (Style == CardStyle.OneBit && part is (Part.Row or Part.Nav or Part.NavChild or Part.MenuItem or Part.Choice)) { Fill(dc, r, s.On || part == Part.MenuItem && s.Hover ? Colors.Black : Colors.Transparent); return; }
        base.Paint(dc, part, r, s);
    }

    /// The nineties: light from the top left, a dark edge at the bottom right, and pressed the other way around.
    bool Bevel(DrawingContext dc, Part part, Rect r, State s)
    {
        void Edge(Color a, Color b, double inset = 0)
        {
            var x = new Rect(r.X + inset, r.Y + inset, Math.Max(0, r.Width - 2 * inset), Math.Max(0, r.Height - 2 * inset));
            dc.DrawRectangle(B(a), null, new Rect(x.X, x.Y, x.Width, 1)); dc.DrawRectangle(B(a), null, new Rect(x.X, x.Y, 1, x.Height));
            dc.DrawRectangle(B(b), null, new Rect(x.X, x.Bottom - 1, x.Width, 1)); dc.DrawRectangle(B(b), null, new Rect(x.Right - 1, x.Y, 1, x.Height));
        }
        Color light = Colors.White, dark = Color.FromRgb(0x80, 0x80, 0x80), black = Colors.Black, face = T.Bg;
        switch (part)
        {
            case Part.Main or Part.Other or Part.Chip or Part.Caption or Part.CaptionClose or Part.Thumb or Part.Knob or Part.Tag:
                Fill(dc, r, face); var i = part == Part.Main ? 1.0 : 0; if (i > 0) Edge(black, black);
                if (s.Down) { Edge(black, light, i); Edge(dark, face, i + 1); } else { Edge(light, black, i); Edge(face, dark, i + 1); }
                return true;
            case Part.Choice: if (s.On) { Fill(dc, r, Colors.White); Edge(dark, light); } else { Fill(dc, r, face); Edge(light, dark); } return true;
            case Part.ChoiceFrame: return true;
            case Part.Card or Part.Need: Fill(dc, r, face); Edge(dark, light); Edge(light, dark, 1); return true;
            case Part.Well or Part.Code or Part.Field: Fill(dc, r, Colors.White); Edge(dark, light); Edge(black, face, 1); return true;
            case Part.Dialog or Part.Menu or Part.Panel or Part.Toast: Fill(dc, r, face); Edge(face, black); Edge(light, dark, 1); return true;
        }
        return false;
    }

    public override Brush InkOf(Part part, State s) => Style == CardStyle.Bevel && !s.Off && part == Part.Main ? B(T.Ink) : Style == CardStyle.OneBit && part is (Part.Nav or Part.NavChild) && !s.On ? B(T.Ink) : base.InkOf(part, s);
    public override Vector Nudge(Part part, State s) => Style == CardStyle.Bevel && s.Down && part is (Part.Main or Part.Other or Part.Chip) ? new Vector(1, 1) : default;
}
