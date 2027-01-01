using System;
using System.Windows;
using System.Windows.Media;
using Microsoft.Win32;

namespace Triage.App;

/// The current theme: which one, light or dark, and its everyday brushes. The drawing itself is the skin's (Skins/Skin.cs).
public static class Look
{
    public static event Action? Changed;
    static AppTheme? cached;

    public static AppTheme Theme => cached ??= Triage.Theme.Current;

    public static void Reload()
    {
        cached = null;
        Skin.Renew();
        Changed?.Invoke();
    }

    public static bool SystemDark
    {
        get
        {
            var mode = Store.Str("theme.mode") ?? "auto";
            if (mode == "dark") return true;
            if (mode == "light") return false;
            try
            {
                using var k = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize");
                return k?.GetValue("AppsUseLightTheme") is int v && v == 0;
            }
            catch { return true; }
        }
    }

    /// Dark or light for a theme: its one scheme when it has one, else Mode in Settings. The Auto of Triage and Triage Classic is dark, which is their look.
    public static bool DarkFor(string id) => Tokens.Scheme(id) switch
    {
        "dark" => true, "light" => false,
        _ when Ground.Dark(id) is { } d => d,        // your own background says which
        _ => id is "vitalos" or "classic" && (Store.Str("theme.mode") ?? "auto") == "auto" || SystemDark,
    };
    public static bool HasModes(string id) => Tokens.Scheme(id) == "both";
    public static bool Dark => Skin.Current.T.Dark;

    /// Follows Windows' animation setting (Settings › Accessibility › Visual effects) until the person flips
    /// Reduce motion in Triage; then their choice sticks.
    public static bool ReduceMotion => Store.Bool("theme.reduceMotion", !SystemParameters.ClientAreaAnimation);

    public static Color C(uint rgb, byte a = 255) => Color.FromArgb(a, (byte)(rgb >> 16), (byte)(rgb >> 8), (byte)rgb);
    public static SolidColorBrush B(uint rgb, byte a = 255) => Skin.B(C(rgb, a));
    public static SolidColorBrush B(Color c) => Skin.B(c);
    public static SolidColorBrush B(Color c, byte a) => Skin.B(Color.FromArgb(a, c.R, c.G, c.B));

    /// A color picked in Settings › Appearance, or null.
    public static Color? Custom(string key)
    {
        var hex = Store.Str(key);
        return hex is { Length: 6 } && uint.TryParse(hex, System.Globalization.NumberStyles.HexNumber, null, out var v) ? C(v) : null;
    }

    static Tokens T => Skin.Current.T;
    public static Brush Bg => B(T.Bg);
    public static Brush Sidebar => B(T.Sidebar);
    public static Brush Card => B(T.Surface);
    public static Brush Stroke => B(T.Line);
    public static Brush Accent => B(Skin.Current.Accent);
    public static Color AccentColor => Skin.Current.Accent;
    public static Brush Good => B(T.Good);
    public static Brush Warn => B(T.Warn);
    public static Brush Heat => B(T.Busy);
    public static Brush Selection => B(T.Selection);
    public static Brush SelectionText => B(T.SelectionInk);
    public static Brush Text => B(T.Ink);
    public static Brush Secondary => B(T.Dim);
    public static Brush Tertiary => B(T.Faint);
    /// A barely-there fill behind something.
    public static Brush Faint => B(T.Hover);

    /// The colors the core names: "good", "net" (warm), "warn", and the rest plain.
    public static Color ColorOf(string key) => key switch { "good" => T.Good, "warn" or "heart" => T.Warn, "net" or "heat" => T.Busy, "cpu" or "mem" => Skin.Current.Series(key), _ => Skin.Current.Accent };
    public static Brush Of(string key) => B(ColorOf(key));

    public static FontFamily Font => Skin.Current.Font;
    public static FontFamily Mono => Skin.Current.Mono;
    public static FontFamily Icons => new("Segoe Fluent Icons, Segoe MDL2 Assets");

    /// Settings › Appearance › Text size.
    public static double TextScale => Store.Dbl("theme.textScale", 1);
    public static double Radius => T.Radius;
    public static double Density => Store.Str("theme.density") == "compact" ? 0.85 : Store.Str("theme.density") == "roomy" ? 1.15 : 1;
}

/// SF Symbol names (what the core and the Mac use) → Segoe Fluent Icons glyphs.
public static class Glyph
{
    public static string Of(string sf) => sf switch
    {
        "bluetooth" => "\uE702",
        "house.fill" or "house" => "",
        "heart" or "heart.fill" or "waveform.path.ecg" => "",
        "folder" or "folder.fill" => "",
        "internaldrive" or "internaldrive.fill" or "externaldrive" => "",
        "square.grid.2x2" or "square.grid.2x2.fill" => "",
        "wrench.and.screwdriver" => "",
        "doc.richtext" or "doc.fill" or "doc" => "",
        "doc.on.clipboard" => "",
        "stethoscope" => "",
        "gearshape" => "",
        "magnifyingglass" => "",
        "questionmark" or "questionmark.circle" => "",
        "chevron.left" => "",
        "chevron.right" => "",
        "xmark" => "",
        "trash" or "trash.square" => "",
        "wifi" => "",
        "slider.vertical.3" or "speaker.wave.2" => "",
        "network" or "globe" => "",
        "server.rack" => "",
        "chart.xyaxis.line" => "",
        "power" => "",
        "doc.on.doc" => "",
        "envelope" => "\uE715",
        "clock.badge.questionmark" or "clock" or "clock.arrow.circlepath" => "",
        "square.grid.3x3.square" => "",
        "arrow.triangle.2.circlepath" => "",
        "character.cursor.ibeam" => "",
        "wand.and.stars" => "",
        "tray.and.arrow.down" or "arrow.down.circle" or "arrow.down.circle.fill" => "",
        "externaldrive.badge.minus" => "",
        "battery.100" or "bolt" => "",
        "cpu" => "",
        "memorychip" => "",
        "iphone" or "iphone.radiowaves.left.and.right" => "",
        "checkmark.circle" or "checkmark.seal.fill" => "",
        "exclamationmark.triangle" => "",
        "pin" => "",
        "flame" => "",
        "photo" or "photo.fill" or "photo.on.rectangle" => "",
        "film" or "film.fill" => "",
        "video" => "\uE714",
        "music.note" => "",
        "hammer" or "hammer.fill" => "",
        "shippingbox" => "",
        "square.stack.3d.up" => "",
        "icloud.fill" => "",
        "menubar.dock.rectangle" => "",
        "laptopcomputer" or "desktopcomputer" or "pc" => "",
        "eye" => "",
        "lock" => "",
        "keyboard" => "",
        "paintpalette" => "",
        "bell" => "",
        "plus" => "",
        "arrow.clockwise" => "",
        "square.and.arrow.up" => "",
        "play" => "",
        "stop" => "",
        "pencil" => "",
        "signature" => "",
        "text.cursor" => "",
        "highlighter" => "",
        "eye.slash" => "",
        "rotate.right" => "",
        "list.bullet" => "",
        "arrow.up" => "\uE74A",
        "headphones" => "\uE7F6",
        "computermouse" => "\uE962",
        "gamecontroller" => "\uE7FC",
        "wave.3.right" => "\uE702",
        "mic" => "\uE720",
        "mic.slash" => "\uEC54",
        "speaker.slash" => "\uE74F",
        "arrow.up.right" => "\uE8A7",
        "rectangle.split.2x1" => "\uE8A0",
        "rectangle.split.3x1" => "\uE8A9",
        "folder.badge.plus" => "\uE8F4",
        "arrow.uturn.backward" => "\uE7A7",
        "hourglass" => "\uE916",
        "square.and.arrow.up.on.square" or "arrow.up.forward.square" => "\uE8A7",
        "xmark.circle" => "\uE711",
        "globe.americas" => "\uE909",
        "lock.shield" => "\uE72E",
                "sparkles" => "",
        _ => "",
    };
}
