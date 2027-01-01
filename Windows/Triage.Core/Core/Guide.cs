using System.Text.Json;
using System.Text.Json.Serialization;

namespace Triage;

// The guide: everything Triage can do, and the way to each thing.
//
// Themes/guide.json, the same file in all four apps, the README, and the website (Tools/guide/guide.py writes it). Each
// entry has a link, triage://go/<id>, which only ever opens a page: it never does anything. The Mac: Guide.swift.

public sealed record GuideEntry(
    [property: JsonPropertyName("id")] string Id, [property: JsonPropertyName("title")] string Title, [property: JsonPropertyName("what")] string What,
    [property: JsonPropertyName("on")] Dictionary<string, string> On, [property: JsonPropertyName("how")] string[]? How = null,
    [property: JsonPropertyName("new")] string? New = null, [property: JsonPropertyName("keys")] Dictionary<string, string>? Keys = null)
{
    /// Where it is on a PC. "": here, with no page of its own. null: not on a PC.
    [JsonIgnore] public string? Place => On.GetValueOrDefault("win");
    [JsonIgnore] public bool Opens => !string.IsNullOrEmpty(Place);
    [JsonIgnore] public string Link => "triage://go/" + Id;
}

public sealed class Guide
{
    sealed record Part([property: JsonPropertyName("title")] string Title, [property: JsonPropertyName("items")] GuideEntry[] Items);
    sealed record File([property: JsonPropertyName("sections")] Part[] Sections, [property: JsonPropertyName("keys")] Dictionary<string, string[][]> Keys);

    /// Everything that's on a PC.
    public IReadOnlyList<(string Title, GuideEntry[] Items)> Sections { get; }
    public IReadOnlyList<(string Keys, string What)> Keys { get; }
    public IEnumerable<GuideEntry> All => Sections.SelectMany(s => s.Items);

    public Guide(Stream? json)
    {
        File? f = null; try { if (json != null) f = JsonSerializer.Deserialize<File>(json); } catch (JsonException) { }
        Sections = f?.Sections.Select(s => (Words(s.Title), s.Items.Where(e => e.Place != null).ToArray())).Where(s => s.Item2.Length > 0).ToArray() ?? Array.Empty<(string, GuideEntry[])>();
        Keys = f?.Keys.GetValueOrDefault("win")?.Where(k => k.Length == 2).Select(k => (k[0], k[1])).ToArray() ?? Array.Empty<(string, string)>();
    }

    public static string Words(string s) => s.Replace("{c}", "PC").Replace("{trash}", "Recycle Bin").Replace("{bar}", "tray").Replace("{phone}", "phone").Replace("`", "");
    public static string? Steps(GuideEntry e) => e.How is not { Length: > 0 } h ? null : h.Length == 1 ? Words(h[0]) : string.Join("\n", h.Select((x, i) => $"{i + 1}. {Words(x)}"));
    public GuideEntry? Named(string id) => All.FirstOrDefault(e => e.Id == id);

    // MARK: What's new

    /// Someone who had Triage before there was a guide has seen none of it.
    public const string Before = "1.1.13";
    public static bool After(string a, string b) => Version.TryParse(a, out var x) && Version.TryParse(b, out var y) && x > y;
    /// Newest first.
    public List<GuideEntry> NewSince(string seen, string now) => All.Where(e => e.New is { } v && After(v, seen) && !After(v, now)).OrderByDescending(e => Version.Parse(e.New!)).ToList();
    /// "Exposure Map, Rewind, Live Connections, and 4 more"
    public static string Names(IReadOnlyList<GuideEntry> l)
    {
        var t = l.Select(e => Words(e.Title)).ToList();
        return t.Count switch { 0 => "", 1 => t[0], 2 => $"{t[0]} and {t[1]}", 3 => $"{t[0]}, {t[1]}, and {t[2]}", _ => $"{t[0]}, {t[1]}, {t[2]}, and {t.Count - 3} more" };
    }

    // MARK: Links

    /// What a triage://go link asks for: an entry's id. null: it isn't one of those links.
    public static string? Asked(string? arg)
    {
        if (string.IsNullOrWhiteSpace(arg) || !Uri.TryCreate(arg.Trim(), UriKind.Absolute, out var u) || u.Scheme != "triage" || !u.Host.Equals("go", StringComparison.OrdinalIgnoreCase)) return null;
        return u.AbsolutePath.Trim('/').Split('/')[0].ToLowerInvariant();
    }
    public static string? AskedFromArgs(IEnumerable<string> args) => args.Select(Asked).FirstOrDefault(x => x != null);
}
