using System;
using System.Windows;
using System.Windows.Media;
using Microsoft.Win32;

namespace Triage.App;

/// The current theme as WPF brushes and fonts (the same ten looks as the Mac app).
public static class Look
{
    public static event Action? Changed;
    static AppTheme? cached;

    public static AppTheme Theme
    {
        get
        {
            if (cached != null) return cached;
            var t = Triage.Theme.Current;
            var mode = Store.Str("theme.mode") ?? "auto";
            if (t.Dark == null && !SystemDark) t = AppTheme.LightApple;
            else if (t.Id == "vitalos" && mode == "light") t = AppTheme.LightTriage;
            else if (t.Id == "win11" && SystemDark) t = AppTheme.DarkWin11;
            return cached = t;
        }
    }

    public static void Reload()
    {
        cached = null;
        accent = null; button = null; choice = null;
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

    public static bool Dark => Theme.Dark ?? SystemDark;

    /// Follows Windows' animation setting (Settings › Accessibility › Visual effects) until the person flips
    /// Reduce motion in Triage; then their choice sticks.
    public static bool ReduceMotion => Store.Bool("theme.reduceMotion", !System.Windows.SystemParameters.ClientAreaAnimation);

    /// A color of Home's own (the purple of screen time, say), except in themes with a strict palette: a one-bit
    /// Macintosh or a green phosphor tube never showed purple.
    public static Color Own(uint rgb, uint themed) => C(Theme.Id is "mac1bit" or "phosphor" or "win95" or "braun" ? themed : rgb);
    public static Color C(uint rgb, byte a = 255) => Color.FromArgb(a, (byte)(rgb >> 16), (byte)(rgb >> 8), (byte)rgb);
    public static SolidColorBrush B(uint rgb, byte a = 255) { var b = new SolidColorBrush(C(rgb, a)); b.Freeze(); return b; }
    public static SolidColorBrush B(Color c) { var b = new SolidColorBrush(c); b.Freeze(); return b; }
    public static SolidColorBrush B(Color c, byte a) => B(Color.FromArgb(a, c.R, c.G, c.B));

    static uint? accent;
    /// A custom accent from Settings › Appearance wins over the theme's.
    public static uint AccentRGB
    {
        get
        {
            if (accent != null) return accent.Value;
            var hex = Store.Str("theme.accent");
            if (hex != null && hex.Length == 6 && uint.TryParse(hex, System.Globalization.NumberStyles.HexNumber, null, out var v)) return (accent = v).Value;
            return (accent = Theme.Accent).Value;
        }
    }

    public static Brush Bg => B(Theme.Bg);
    public static Brush Sidebar => B(Theme.Sidebar);
    public static Brush Card => B(Theme.Card);
    public static Brush Stroke => B(Theme.Stroke);
    /// Highlights: icons, selection, and chart lines (their own color, else All buttons, else the theme's).
    public static Brush Accent => B(HighlightRGB);
    public static uint HighlightRGB => Hex("theme.highlightColor") ?? AccentRGB;
    static uint? button, choice;
    /// Buttons, switches, and checkboxes (Settings › Appearance › Buttons and switches).
    public static uint ButtonRGB => button ??= Hex("theme.buttonColor") ?? AccentRGB;
    /// The selected segment in a choice (Day | Week).
    public static uint ChoiceRGB => choice ??= Hex("theme.choiceColor") ?? AccentRGB;
    public static Brush ButtonBrush => B(ButtonRGB);
    public static Brush ChoiceBrush => B(ChoiceRGB);
    static uint? Hex(string key)
    {
        var hex = Store.Str(key);
        return hex != null && hex.Length == 6 && uint.TryParse(hex, System.Globalization.NumberStyles.HexNumber, null, out var v) ? v : null;
    }
    public static Brush Good => B(Theme.Good);
    public static Brush HeartC => B(Theme.Heart);
    public static Brush Cpu => B(Theme.Cpu);
    public static Brush Mem => B(Theme.Mem);
    public static Brush Net => B(Theme.Net);
    public static Brush Heat => B(Theme.Heat);
    public static Brush Warn => B(Theme.Warn);
    public static Brush Selection => B(Theme.Selection);
    public static Brush SelectionText => B(Theme.SelectionText);
    public static Brush Text => Dark ? B(0xF2F4F5) : B(0x1D1D1F);
    public static Brush Secondary => Dark ? B(0x9AA3AB) : B(0x6E6E73);
    public static Brush Tertiary => Dark ? B(0x5E666E) : B(0xA1A1A6);
    public static Brush Faint => Dark ? B(0xFFFFFF, 18) : B(0x000000, 14);

    public static Brush Of(string key) => key switch
    {
        "good" => Good, "warn" => Warn, "net" => Net, "heat" => Heat, "cpu" => Cpu, "mem" => Mem, "heart" => HeartC, _ => Accent,
    };

    public static uint RGBOf(string key) => key switch
    {
        "good" => Theme.Good, "warn" => Theme.Warn, "net" => Theme.Net, "heat" => Theme.Heat, "cpu" => Theme.Cpu, "mem" => Theme.Mem, "heart" => Theme.Heart, _ => AccentRGB,
    };

    static readonly Uri Pack = new("pack://application:,,,/");

    public static FontFamily Font
    {
        get
        {
            var f = Theme.Font;
            return f switch
            {
                "VT323" => new FontFamily(Pack, "./Assets/Fonts/#VT323"),
                "Space Grotesk" => new FontFamily(Pack, "./Assets/Fonts/#Space Grotesk"),
                "Ubuntu" => new FontFamily(Pack, "./Assets/Fonts/#Ubuntu"),
                "Geneva" => new FontFamily("Verdana, Segoe UI"),          // Geneva's Windows cousin; Silkscreen stays for the title bar
                "Lucida Grande" => new FontFamily("Lucida Sans Unicode, Segoe UI"),
                null => new FontFamily("Segoe UI Variable Text, Segoe UI"),
                _ => new FontFamily(f + ", Segoe UI"),
            };
        }
    }

    public static FontFamily Mono => Theme.Mono switch
    {
        "VT323" => new FontFamily(Pack, "./Assets/Fonts/#VT323"),
        "Space Grotesk" => new FontFamily(Pack, "./Assets/Fonts/#Space Grotesk"),
        _ => new FontFamily("Cascadia Mono, Consolas"),
    };

    public static FontFamily Icons => new("Segoe Fluent Icons, Segoe MDL2 Assets");

    public static double Scale => Theme.FontScale * Store.Dbl("theme.textScale", 1);
    public static double Radius => Theme.Radius;
    public static double Density => Store.Str("theme.density") == "compact" ? 0.85 : Store.Str("theme.density") == "roomy" ? 1.15 : 1;
}

/// SF Symbol names (what the core and the Mac use) → Segoe Fluent Icons glyphs.
public static class Glyph
{
    public static string Of(string sf) => sf switch
    {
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
        "gamecontroller" => "\uE7FC",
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
