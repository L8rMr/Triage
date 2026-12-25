using System.Text.Json.Nodes;

namespace Triage.Remote;

/// Undo, from the phone. The PC's own Undo is a toast that's gone in seconds, on a screen the person holding the phone
/// can't see. So what a phone renames or moves is also written down for a day, and the phone can put it back.
/// (What went to the Recycle Bin is put back from the Recycle Bin: Windows doesn't say where in it a file landed.)
public static class RemoteUndo
{
    public sealed class Move { public string From { get; set; } = ""; public string To { get; set; } = ""; }
    public sealed class Entry { public string Id { get; set; } = ""; public double T { get; set; } public string Title { get; set; } = ""; public List<Move> Moves { get; set; } = new(); }

    public const double Keep = 24 * 3600;
    const string Name = "remote-undo.json";
    static readonly object gate = new();
    static List<Entry>? entries;
    static List<Entry> All => entries ??= Store.Load<List<Entry>>(Name) ?? new();

    /// The reply, with `undo` in it when the phone can put it back.
    public static D Able(D reply, string title, List<(string from, string to)> moved, double? now = null)
    {
        if (moved.Count == 0 || moved.Count > 1000) return reply;
        var e = new Entry { Id = Guid.NewGuid().ToString().ToUpperInvariant(), T = now ?? Time.Now, Title = title, Moves = moved.Select(m => new Move { From = m.from, To = m.to }).ToList() };
        lock (gate) { All.Insert(0, e); Trim(); Store.Save(Name, All); }
        reply["undo"] = e.Id;
        reply["undoTitle"] = title;
        return reply;
    }

    static void Trim()
    {
        All.RemoveAll(e => Time.Now - e.T > Keep);
        if (All.Count > 40) All.RemoveRange(40, All.Count - 40);
    }

    // MARK: What was put back on purpose. Autopilot leaves it alone until it changes, or its rule would only move it again.

    const string RestName = "remote-undo-resting.json";
    static Dictionary<string, long>? resting;
    static Dictionary<string, long> Resting => resting ??= Store.Load<Dictionary<string, long>>(RestName) ?? new();
    static long Changed(string p) { try { return File.GetLastWriteTimeUtc(p).Ticks; } catch { return 0; } }

    public static void Rest(IEnumerable<string> paths)
    {
        lock (gate)
        {
            foreach (var p in paths) Resting[p.ToLowerInvariant()] = Changed(p);
            if (Resting.Count > 2000) foreach (var k in Resting.Where(r => !There(r.Key)).Select(r => r.Key).ToList()) Resting.Remove(k);
            Store.Save(RestName, Resting);
        }
    }
    public static bool IsResting(string p) { lock (gate) return Resting.TryGetValue(p.ToLowerInvariant(), out var t) && t == Changed(p); }

    static bool There(string p) => File.Exists(p) || Directory.Exists(p);

    /// Puts everything back, last move first. Never on top of something that's there now: that one stays put and is counted.
    static (string title, int back, int stuck)? Run(string id)
    {
        Entry? e;
        lock (gate) { Trim(); e = All.FirstOrDefault(x => x.Id == id); if (e == null) return null; }
        var back = 0; var total = e.Moves.Count; var left = new List<Move>(); var home = new List<string>();
        foreach (var m in Enumerable.Reverse(e.Moves))
        {
            var same = m.From.Equals(m.To, StringComparison.OrdinalIgnoreCase);       // only the capitals changed
            if (!There(m.To)) { if (Path.GetPathRoot(m.To) is { Length: > 0 } root && !Directory.Exists(root)) left.Insert(0, m); continue; }      // gone is gone, unless its drive is only unplugged
            if (!same && There(m.From)) { left.Insert(0, m); continue; }
            try
            {
                Directory.CreateDirectory(Path.GetDirectoryName(m.From)!);
                if (Directory.Exists(m.To)) Directory.Move(m.To, m.From); else File.Move(m.To, m.From);
                back++; home.Add(m.From);
            }
            catch { left.Insert(0, m); }
        }
        // what couldn't go back yet (open in another app, its name taken) can be tried again
        lock (gate) { if (left.Count == 0) All.Remove(e); else e.Moves = left; Store.Save(Name, All); }
        Rest(home);
        return (e.Title, back, total - back);
    }

    public static D? Ops(string op, JsonObject a, Session s)
    {
        switch (op)
        {
            case "undoList":
                lock (gate)
                {
                    Trim();
                    return new D { ["changes"] = All.Where(e => e.Moves.Any(m => There(m.To))).Select(e => new D { ["id"] = e.Id, ["t"] = e.T, ["title"] = e.Title, ["count"] = e.Moves.Count }).ToList() };
                }
            case "undoRun":
                var r = Run(a.Str("id") ?? "") ?? throw new RemoteError("That change is more than a day old, or it was already undone.");
                RemoteServer.Shared.Record(s.DeviceName, $"Undid “{r.title}” ({r.back} put back)");
                return new D { ["back"] = r.back, ["stuck"] = r.stuck };
            default: return null;
        }
    }
}
