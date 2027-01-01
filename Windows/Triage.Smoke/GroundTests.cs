using System.Text.Json;
using Triage;

/// Your own background, in every theme: the same cases on all four apps (Themes/ground.json).
static class GroundTests
{
    public static int Run()
    {
        var root = new DirectoryInfo(Environment.CurrentDirectory); while (root != null && !File.Exists(Path.Combine(root.FullName, "Themes", "ground.json"))) root = root.Parent;
        if (root == null) { Console.WriteLine("BAD  ground: Themes/ground.json is there"); return 1; }
        using var d = JsonDocument.Parse(File.ReadAllText(Path.Combine(root.FullName, "Themes", "ground.json")));
        var (ran, wrong) = GroundMath.Check(d.RootElement);
        foreach (var w in wrong.Take(20)) Console.WriteLine("BAD  ground: " + w);
        var bad = wrong.Count; if (ran < 100) bad++;
        foreach (var p in new[] { "longline", "waiting", "platter", "night", "hot" }) foreach (var s in new[] { "wide", "tall" })
            if (!File.Exists(Path.Combine(root.FullName, "Themes", "wallpapers", $"{p}-{s}.png"))) { Console.WriteLine($"BAD  ground: {p}-{s} is there"); bad++; }
        Console.WriteLine($"{(bad == 0 ? "ok  " : "BAD ")} ground: {ran} cases"); return bad;
    }
}
