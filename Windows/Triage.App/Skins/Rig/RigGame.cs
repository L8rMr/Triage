using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Threading.Tasks;

namespace Triage.App;

/// The game that's on, for Home's plate: how many frames a second, the last minute of them, and how big it is on disk (which is what
/// "room for 2 more games" is measured in). Looked at only while Home is showing in Rig, on another thread.
static class RigGame
{
    public sealed record Reading(string Name, double Fps, double Low, List<double> Minute);
    public static Reading? Now { get; private set; }
    /// What the graphics card says about itself. Anything it doesn't share is null, and its gauge isn't drawn.
    public static (double? load, int? temp, int? fan) Card { get; private set; }
    static readonly List<(DateTime at, double fps)> minute = new(); static string name = ""; static bool busy; static DateTime seen;

    /// The last game played: its name and its size on disk, once it's been measured.
    public static (string name, double bytes)? Last => Demo.On ? ("Night Harbor", 96e9) : Store.Str("rig.game") is { Length: > 0 } n ? (n, Store.Dbl("rig.gameBytes", 0)) : null;

    public static void Look()
    {
        if (Demo.On)
        {
            var r = new Random(4); var v = Enumerable.Range(0, 60).Select(i => 142 + (r.NextDouble() - 0.5) * 8).ToList(); foreach (var (i, d) in new[] { (17, 9), (18, 15), (19, 6), (41, 15), (42, 24), (43, 11), (59, 0) }) v[i] = 142 - d;
            Now = new("Night Harbor", 142, 118, v); Card = (71, 64, 38); return;
        }
        if (busy) return; busy = true;
        Task.Run(() =>
        {
            GameStats.Shared.Want(); var n = GameStats.Shared.Read(); var path = "";
            if (n.Frames != null && n.Game != null) try { using var p = Process.GetProcessById(n.Pid); path = p.MainModule?.FileName ?? ""; } catch { }
            return (n, path);
        }).ContinueWith(t =>
        {
            busy = false; if (t.IsFaulted) return; var (n, path) = t.Result; Card = (n.Gpu.Load, n.Gpu.Temp, n.Gpu.Fan); var now = DateTime.UtcNow;
            if (n.Frames is not { } f || n.Game == null) { if ((now - seen).TotalSeconds > 8) { Now = null; minute.Clear(); } return; }      // a loading screen isn't the end of the game
            var title = Title(path, n.Game); if (title != name) { name = title; minute.Clear(); Measure(title, path); }
            seen = now; minute.Add((now, f.Fps)); minute.RemoveAll(m => (now - m.at).TotalSeconds > 60);
            Now = new(title, f.Fps, minute.Min(m => m.fps), minute.Select(m => m.fps).ToList());
        }, TaskScheduler.FromCurrentSynchronizationContext());
    }

    /// The folder a store put the game in ("…\steamapps\common\Night Harbor"), else the program's own.
    static string? Folder(string path)
    {
        if (path.Length == 0) return null;
        foreach (var root in new[] { @"\steamapps\common\", @"\Epic Games\", @"\XboxGames\", @"\GOG Galaxy\Games\", @"\EA Games\", @"\Ubisoft Game Launcher\games\" })
            if (path.IndexOf(root, StringComparison.OrdinalIgnoreCase) is >= 0 and var i) { var from = i + root.Length; var to = path.IndexOf('\\', from); return to > 0 ? path[..to] : null; }
        return Path.GetDirectoryName(path);
    }
    static string Title(string path, string process) { var f = Folder(path); return f != null && !string.Equals(f, Path.GetDirectoryName(path), StringComparison.OrdinalIgnoreCase) || path.Contains(@"\steamapps\common\", StringComparison.OrdinalIgnoreCase) ? Path.GetFileName(f!) : process; }
    static void Measure(string title, string path)
    {
        if (Store.Str("rig.game") == title && Store.Dbl("rig.gameBytes", 0) > 0) return;
        Store.Set("rig.game", title); Store.Set("rig.gameBytes", 0.0); if (Folder(path) is not { } dir) return;
        Task.Run(() => FS.Size(dir, 200_000)).ContinueWith(t => { if (!t.IsFaulted && t.Result > 1e9) Store.Set("rig.gameBytes", (double)t.Result); });
    }
}
