namespace Triage;

public enum Chrome { Triage, Aqua, Win95, XP, Win11, Mac1Bit, Gnome, Apple, Ulm, Terminal }
public enum CardStyle { Glass, Flat, Bevel, OneBit, Aqua, XP, Dashed }
public enum Backdrop { Plain, Pinstripe, Scanlines }

/// The same looks as the Mac app (same ids, so a phone that follows the computer's theme just works).
public sealed record AppTheme(
    string Id, string Name, string Era, string About, Chrome Chrome, bool? Dark,
    uint Bg, uint Sidebar, uint Card, uint Stroke,
    uint Accent, uint Good, uint Heart, uint Cpu, uint Mem, uint Net, uint Heat, uint Warn,
    uint Selection, uint SelectionText,
    string? Font, string? Mono, double FontScale, double Radius, CardStyle CardStyle, Backdrop Backdrop = Backdrop.Plain, uint? Glow = null)
{
    // "Apple Pro" follows the system's light/dark: dark values here, light ones in LightApple.
    public static readonly AppTheme[] All =
    {
        new("vitalos", "Triage", "Clinical, today",
            "The default. One sentence, one pulse, then readings, in deep indigo and sea green.",
            // Matches the icon: Wada No. 155's Deep Indigo and No. 67's Dark Tyrian Blue, with No. 340's Sea Green and Peach Red
            Chrome.Triage, true, 0x051230, 0x040E28, 0x0C1D3E, 0x1A2D52,
            0x00B49B, 0x00B49B, 0xF15A30, 0x5A82B3, 0xB5B1D8, 0xF3A257, 0xFFDD00, 0xF15A30, 0x12354E, 0x78CDD0,
            null, null, 1, 16, CardStyle.Flat),
        // Triage as it was before the redesign (1.1.14): the colors here, and the drawing in Triage.App/Skins/TriageClassic.
        new("classic", "Triage Classic", "Triage, December 2026",
            "Triage as it first was: cards, a rail of icons, and a heart pill at the top, in night blue and sea green.",
            Chrome.Triage, true, 0x051230, 0x040E28, 0x0C1D3E, 0x1A2D52,
            0x00B49B, 0x00B49B, 0xF15A30, 0x5A82B3, 0xB5B1D8, 0xF3A257, 0xFFDD00, 0xF15A30, 0x12354E, 0x78CDD0,
            null, null, 1, 16, CardStyle.Flat),
        new("apple", "Apple Pro", "First-party, today",
            "As if Apple made it: system colors, translucent sidebar, and pill buttons. Follows Light and Dark mode.",
            Chrome.Apple, null, 0x1E1E1E, 0x262626, 0x2A2A2A, 0x3A3A3A,
            0x0A84FF, 0x30D158, 0xFF375F, 0x0A84FF, 0xBF5AF2, 0xFF9F0A, 0xFFD60A, 0xFF453A, 0x1F3B5E, 0xFFFFFF,
            null, null, 1, 14, CardStyle.Glass),
        new("aqua", "Aqua", "Mac OS X · 2001–2007",
            "Pinstripes, gel buttons, and glossy traffic lights. Pure Panther.",
            Chrome.Aqua, false, 0xECECEC, 0xD8DEE6, 0xFFFFFF, 0xA5A5A5,
            0x2F7FE0, 0x2E9E3A, 0x1F6FD1, 0x1F6FD1, 0x7A4FC9, 0xE07B1F, 0xD9A400, 0xD8382E, 0x3A84E3, 0xFFFFFF,
            "Lucida Grande", "Consolas", 1, 8, CardStyle.Aqua, Backdrop.Pinstripe),
        new("win95", "Windows 95", "1995 · beveled gray",
            "Gray 3D bevels, a navy title bar, and buttons that look pressable.",
            Chrome.Win95, false, 0xC0C0C0, 0xC0C0C0, 0xC0C0C0, 0x808080,
            0x000080, 0x008000, 0x008000, 0x000080, 0x800080, 0x808000, 0x808000, 0x800000, 0x000080, 0xFFFFFF,
            "Tahoma", "Courier New", 0.95, 0, CardStyle.Bevel),
        new("xp", "Windows XP", "2001 · Luna",
            "The chunky blue title bar, beige dialogs, and the green Start button.",
            Chrome.XP, false, 0xECE9D8, 0x6F8CDB, 0xFFFFFF, 0xACA899,
            0x316AC5, 0x3C9A3C, 0x2A9A3A, 0x316AC5, 0x8A4FB0, 0xE07B1F, 0xD9A400, 0xC83C14, 0x316AC5, 0xFFFFFF,
            "Tahoma", "Courier New", 1, 3, CardStyle.XP),
        new("win11", "Windows 11", "2021 · Fluent",
            "Soft Mica, rounded corners, and window buttons on the right.",
            Chrome.Win11, false, 0xF3F3F3, 0xEDEDED, 0xFBFBFB, 0xE0E0E0,
            0x0067C0, 0x0F7B0F, 0x0067C0, 0x0067C0, 0x8764B8, 0xCA5010, 0xC19C00, 0xC42B1C, 0xE5E5E5, 0x1A1A1A,
            "Segoe UI Variable Text", "Cascadia Mono", 1, 8, CardStyle.Flat),
        new("mac1bit", "Macintosh", "1984–1991 · System 7",
            "One bit, black on white. Striped title bars and hard drop shadows.",
            Chrome.Mac1Bit, false, 0xFFFFFF, 0xFFFFFF, 0xFFFFFF, 0x000000,
            0x000000, 0x000000, 0x000000, 0x000000, 0x000000, 0x000000, 0x000000, 0x000000, 0x000000, 0xFFFFFF,
            "Geneva", "Consolas", 1, 0, CardStyle.OneBit),
        new("gnome", "Linux", "Ubuntu · GNOME",
            "GNOME header bars, the round close button, Ubuntu orange, and the Ubuntu typeface.",
            Chrome.Gnome, false, 0xFAFAFA, 0xF0F0F0, 0xFFFFFF, 0xD5D5D5,
            0xE95420, 0x26A269, 0xE95420, 0x3584E4, 0x9141AC, 0xE66100, 0xE5A50A, 0xC01C28, 0xDEDDDA, 0x2E3436,
            "Ubuntu", "Consolas", 1, 12, CardStyle.Flat),
        new("braun", "Ulm", "After the Ulm school · about 1970",
            "Warm off-white, charcoal, one orange control, and a strict grid. Less, but better.",
            Chrome.Ulm, false, 0xEDEAE3, 0xE3DFD5, 0xF6F4EF, 0xCFC9BC,
            0xF25C05, 0x3B7D3A, 0x3B7D3A, 0x2B2B2B, 0x5A5A5A, 0xF25C05, 0xC98A1A, 0xC8401A, 0x2B2B2B, 0xEDEAE3,
            "Space Grotesk", "Space Grotesk", 1, 6, CardStyle.Flat),
        new("phosphor", "Phosphor", "Surprise · CRT terminal",
            "A green CRT terminal with scanlines and a soft phosphor glow.",
            Chrome.Terminal, true, 0x030703, 0x041004, 0x041004, 0x1E9A3E,
            0x33FF66, 0x33FF66, 0x33FF66, 0x33FF66, 0x9CFF6B, 0xFFD166, 0xFFD166, 0xFF6B4A, 0x33FF66, 0x021402,
            "VT323", "VT323", 1.3, 0, CardStyle.Dashed, Backdrop.Scanlines, 0x33FF66),
        // the five newest: their own looks live in Themes/ and Triage.App/Skins; these colors are what they fall back to
        new("rpg", "Save Point", "16-bit role-playing games",
            "Your PC as a party menu: gold frames, pixel type, and a save point before every clear.",
            Chrome.Triage, true, 0x10163A, 0x1C2470, 0x232C8C, 0x5A68C8,
            0xF2C14E, 0x7CE38B, 0x9BE8E0, 0x6FA8FF, 0xC79BFF, 0xF2C14E, 0xFFB057, 0xFF6B5E, 0x3240B0, 0xFFE9A8,
            null, null, 1, 4, CardStyle.Flat),
        new("rig", "Rig", "Gaming PC, today",
            "A tuned-up gaming PC: big numbers, frames a second, and one light that follows the pulse.",
            Chrome.Triage, true, 0x16181C, 0x1C1F24, 0x2A2D33, 0x3A3E46,
            0xF5B82E, 0xF5B82E, 0xF5B82E, 0xE8E6E0, 0xB9B6AE, 0xFF9B3D, 0xFF9B3D, 0xFF5B45, 0x3A3320, 0xF4F1EA,
            null, null, 1, 4, CardStyle.Flat),
        new("daybook", "Daybook", "Paper planner",
            "A paper planner: tabs down the side, washi tape, pressed flowers, and a line for today.",
            Chrome.Triage, false, 0xFBF7EC, 0xEFE6D6, 0xFFFDF6, 0xDCD2BE,
            0xB0431B, 0x5E7A4A, 0x7A3B52, 0x3E6A94, 0x7A3B52, 0xB0431B, 0xC07A1E, 0xB3261E, 0xF3E3A8, 0x33272B,
            null, null, 1, 8, CardStyle.Flat),
        new("flip", "Flip", "Translucent gadgets · about 2000",
            "A see-through handheld: snap-on faceplates, chunky keys, and a charm on a strap.",
            Chrome.Triage, false, 0xF6F1FF, 0xC9B3F2, 0xFFFFFF, 0xCFC3E6,
            0x6A3FD0, 0x1F9E8F, 0x6A3FD0, 0x3E6AD6, 0x9A5CD6, 0xE07B1F, 0xD18A00, 0xD6336C, 0xE5D9FF, 0x2A1B4E,
            null, null, 1, 12, CardStyle.Flat),
        new("slumber", "Slumber Party", "Vanity case · 1998",
            "A glittery pink vanity case: a mirror with bulbs for the pulse, lip gloss for every reading, and your computer's name in beads.",
            Chrome.Triage, false, 0xFFF7FB, 0xFFE1EF, 0xFFFFFF, 0xF3BCD8,
            0xC80F72, 0xC80F72, 0xC80F72, 0x8453D1, 0xEE6C1B, 0x1497A6, 0xE0A400, 0x6B2FC4, 0xFFD3E8, 0x3D0A2B,
            null, null, 1, 20, CardStyle.Flat),
    };

    static AppTheme Of(string id) => All.First(t => t.Id == id);

    public static readonly AppTheme LightApple = Of("apple") with
    {
        Dark = false, Bg = 0xECECEC, Sidebar = 0xE3E3E6, Card = 0xF6F6F7, Stroke = 0xD4D4D8,
        Accent = 0x0071E3, Good = 0x28A745, Heart = 0xFF2D55, Cpu = 0x007AFF, Mem = 0xAF52DE, Net = 0xFF9500, Heat = 0xFFCC00, Warn = 0xFF3B30,
        Selection = 0xCFE3FB, SelectionText = 0x1D1D1F,
    };

    // Light and Dark in Settings › Appearance: Triage (and Triage Classic) gets a light version when you pick Light (Auto keeps its dark,
    // which is its look); Windows 11 gets Fluent's dark when you pick Dark, or when Windows is dark and Mode is Auto.
    public static readonly AppTheme LightTriage = All[0] with
    {
        Dark = false, Bg = 0xF4F6F8, Sidebar = 0xEBEEF2, Card = 0xFFFFFF, Stroke = 0xD9DEE5,
        Accent = 0x0E9F6E, Good = 0x0E9F6E, Heart = 0xE5484D, Cpu = 0x2F6FDB, Mem = 0x7C4DDB, Net = 0xD9822B, Heat = 0xB98200, Warn = 0xE5484D,
        Selection = 0xD3F1E4, SelectionText = 0x0B3D2A,
    };

    public static readonly AppTheme DarkWin11 = Of("win11") with
    {
        Dark = true, Bg = 0x202020, Sidebar = 0x1C1C1C, Card = 0x2B2B2B, Stroke = 0x3A3A3A,
        Accent = 0x4CC2FF, Good = 0x6CCB5F, Heart = 0x4CC2FF, Cpu = 0x4CC2FF, Mem = 0xB4A0E5, Net = 0xFCA35B, Heat = 0xFCE100, Warn = 0xFF99A4,
        Selection = 0x3A3A3A, SelectionText = 0xFFFFFF,
    };

    /// Themes that come in light and dark (the rest have one look of their own, so Mode doesn't apply).
    public static bool HasModes(string id) => id is "vitalos" or "classic" or "apple" or "win11";
}

public static class Theme
{
    public static event Action<string>? Changed;

    public static string ID
    {
        get => Store.Str("theme.id") ?? "vitalos";
        set
        {
            if (AppTheme.All.All(t => t.Id != value) || value == ID) return;
            Store.Set("theme.id", value);
            Changed?.Invoke(value);
        }
    }

    public static AppTheme Current => AppTheme.All.FirstOrDefault(t => t.Id == ID && License.AllowsTheme(t.Id)) ?? AppTheme.All[0];   // Pro themes wait for a key
}
