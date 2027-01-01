using System.Text.RegularExpressions;
using Triage;

/// Every place in the guide is a real page here. The Mac has the same cases (Guide.swift, --guide-check).
static class GuideTests
{
    public static int Run()
    {
        var bad = 0; void Ok(bool ok, string what) { Console.WriteLine($"{(ok ? "ok  " : "BAD ")} guide: {what}"); if (!ok) bad++; }
        var root = new DirectoryInfo(Environment.CurrentDirectory); while (root != null && !File.Exists(Path.Combine(root.FullName, "Themes", "guide.json"))) root = root.Parent;
        if (root == null) { Ok(false, "Themes/guide.json is there"); return 1; }
        Guide g; using (var s = File.OpenRead(Path.Combine(root.FullName, "Themes", "guide.json"))) g = new(s);
        Ok(g.All.Count() > 50 && g.Keys.Count > 8, $"{g.All.Count()} things and {g.Keys.Count} keys");
        var app = Path.Combine(root.FullName, "Windows", "Triage.App"); string Text(string f) => File.ReadAllText(Path.Combine(app, f));
        var tools = Regex.Matches(Text("Shell.cs"), "^        new\\(\"([a-z]+)\", \"[^\"]+\", \"[a-z]+\", \"", RegexOptions.Multiline).Select(m => m.Groups[1].Value).ToHashSet();
        var tabs = Regex.Matches(Text("Pages/Settings.cs"), "\"settings:([a-z]+)\"\\)").Select(m => m.Groups[1].Value).Append("log").ToHashSet();
        var parts = Text("Pages/Settings.cs") + Text("Kit/ApiUi.cs") + Text("Kit/ConnectorUi.cs");
        Ok(tools.Count > 25 && tabs.Count > 8, $"{tools.Count} tools and {tabs.Count} settings pages to check against");
        foreach (var e in g.All.Where(e => e.Opens))
        {
            var p = e.Place!; var s = p.StartsWith("settings:") ? p[9..].Split('/', 2) : null;
            Ok(p.StartsWith("tool:") ? tools.Contains(p[5..]) : s != null ? tabs.Contains(s[0]) && (s.Length < 2 || parts.Contains($"\"{s[1]}\"")) : p is "home" or "heart" or "apps" or "hardware" or "files" or "clean" or "search" or "utilities", $"{e.Id}: {p} is a page");
        }
        var told = g.All.Select(e => e.Place!).Select(p => p == "clean" ? "tool:clean" : p).ToHashSet();
        foreach (var t in tools) Ok(told.Contains("tool:" + t), $"{t} is in the guide");
        Ok(!g.All.Any(e => Guide.Words(e.Title + e.What + string.Concat(e.How ?? Array.Empty<string>())).Contains('{')), "no blanks left in the words");
        Ok(Guide.Asked("triage://go/exposure") == "exposure" && Guide.Asked("TRIAGE://GO/Rewind/") == "rewind" && Guide.Asked("triage://go") == "", "links");
        Ok(Guide.Asked("triage://license?key=x") == null && Guide.Asked("https://triage.fyi/go/x") == null && Guide.Asked(@"C:\go\x.txt") == null && Guide.Asked("--background") == null, "and nothing else");
        var n = g.NewSince("1.1.13", "1.1.26");
        Ok(n[0].New == "1.1.26" && n.All(e => e.New != "1.1.27") && g.NewSince("1.1.24", "1.1.25").Select(e => e.Id).SequenceEqual(new[] { "exposure" }), "what's new, newest first, and never ahead of this version");
        Ok(Guide.After("1.1.10", "1.1.9") && !Guide.After("1.1.9", "1.1.10"), "1.1.10 comes after 1.1.9");
        Ok(new Guide(null).Sections.Count == 0 && new Guide(new MemoryStream(new byte[] { 1, 2 })).Sections.Count == 0, "no guide is an empty one");
        return bad;
    }
}
