using System.Collections.Concurrent;
using System.Text.Json.Nodes;

namespace Triage.Remote;

/// The files on a paired phone, seen from this PC. The phone decides: its own switch (off, look, look and change) is on
/// the phone and only there, and it checks every question itself. It's asked over the connection it already holds, in the
/// same words it uses to ask this PC, and only while Triage is open on it. The Mac: Sources/Triage/PhoneFiles.swift.
public sealed class PhoneFiles
{
    public static readonly PhoneFiles Shared = new();

    /// Sharing: "off", "look", or "full". Home: where its storage starts.
    public sealed record Phone(string Id, string Name, bool Android, string Sharing, string Home) { public bool CanChange => Sharing == "full"; }

    readonly ConcurrentDictionary<Guid, (Session s, string sharing, string home, double at)> open = new();
    readonly ConcurrentDictionary<string, (Guid session, TaskCompletionSource<JsonObject> done)> asked = new();
    /// A phone came, went, or moved its switch.
    public event Action? Changed;

    /// Made-up phones for the pictures (--shots): who's there, and what they answer.
    public static (List<Phone> phones, Func<string, string, JsonObject> answer)? Sample;

    /// Phones with Triage open right now, sharing or not (so Files can say how to turn it on).
    public List<Phone> Phones => Sample?.phones.ToList() ?? open.Values.Where(x => x.s.Ready && x.s.DeviceID != null)
        .Select(x => new Phone(x.s.DeviceID!, x.s.DeviceName, x.s.DeviceOS == "android", x.sharing, x.home)).DistinctBy(p => p.Id).OrderBy(p => p.Name).ToList();

    public void Told(Session s, JsonObject a)
    {
        var sharing = a.Str("sharing") is "look" or "full" ? a.Str("sharing")! : "off";
        open[s.Id] = (s, sharing, a.Str("home") ?? "~", Time.Now);
        Changed?.Invoke();
    }

    public void Gone(Session s)
    {
        if (!open.TryRemove(s.Id, out _)) return;
        foreach (var (id, w) in asked) if (w.session == s.Id && asked.TryRemove(id, out _)) w.done.TrySetException(new RemoteError($"{s.DeviceName} disconnected. Open Triage on it and try again."));
        Changed?.Invoke();
    }

    /// Only the phone that was asked can answer.
    public void Answered(Session s, JsonObject a)
    {
        if (a.Str("id") is not { } id || !asked.TryGetValue(id, out var w) || w.session != s.Id || !asked.TryRemove(id, out _)) return;
        if (a.Bool("ok") == true) w.done.TrySetResult(a.Obj("data") ?? new JsonObject());
        else w.done.TrySetException(new RemoteError(a.Str("error") is { Length: > 0 } e ? AiAlertText.Clip(e, 300) : "The phone couldn't do that"));
    }

    public async Task<JsonObject> Ask(string phone, string op, object? args = null, double seconds = 30)
    {
        if (Sample is { } made) return made.answer(phone, op);
        var at = open.Values.Where(x => x.s.Ready && x.s.DeviceID == phone).OrderByDescending(x => x.at).Select(x => x.s).FirstOrDefault()
            ?? throw new RemoteError("That phone isn't connected. Open Triage on it and try again.");
        var id = Guid.NewGuid().ToString("N");
        var done = new TaskCompletionSource<JsonObject>(TaskCreationOptions.RunContinuationsAsynchronously);
        asked[id] = (at.Id, done);
        try
        {
            at.Push("phoneAsk", new D { ["id"] = id, ["op"] = op, ["args"] = args ?? new D() });
            return await done.Task.WaitAsync(TimeSpan.FromSeconds(seconds));
        }
        catch (TimeoutException) { throw new RemoteError($"{at.DeviceName} took too long to answer. Is Triage open on it?"); }
        finally { asked.TryRemove(id, out _); }
    }

    /// Smaller pieces when the phone is out and about.
    long Piece(string phone) => open.Values.Any(x => x.s.DeviceID == phone && x.s.FromOutside) ? 1 << 20 : 4 << 20;

    /// Phone → this PC. Lands under a name nothing has yet, and only once it's whole.
    public async Task<string> Pull(string phone, string path, string name, string dir, Action<double>? progress = null, CancellationToken stop = default)
    {
        Directory.CreateDirectory(dir);
        var part = Path.Combine(dir, $".{Guid.NewGuid():N}.part");
        try
        {
            await using (var f = File.Create(part))
            {
                long at = 0, size = 1; var piece = Piece(phone);
                while (true)
                {
                    stop.ThrowIfCancellationRequested();
                    var d = await Ask(phone, "fetch", new D { ["path"] = path, ["offset"] = at, ["max"] = piece }, 120);
                    var b = Convert.FromBase64String(d.Str("data") ?? "");
                    await f.WriteAsync(b, stop);
                    at += b.Length; size = Math.Max(d.Long("size") ?? 1, 1);
                    progress?.Invoke(Math.Min(1, at / (double)size));
                    if (d.Bool("done") == true) break;
                    if (b.Length == 0) throw new RemoteError($"“{name}” changed while it was being copied. Try again.");
                }
            }
            var to = Free(dir, Safe(name));
            File.Move(part, to);
            return to;
        }
        finally { try { File.Delete(part); } catch { } }
    }

    /// This PC → phone. The phone names it, so nothing there is ever written over.
    public async Task<string> Send(string phone, string file, string dir, Action<double>? progress = null, CancellationToken stop = default)
    {
        await using var f = File.OpenRead(file);
        var buf = new byte[Piece(phone)]; string? upload = null; long at = 0;
        while (true)
        {
            stop.ThrowIfCancellationRequested();
            var n = await f.ReadAtLeastAsync(buf, buf.Length, false, stop);
            at += n;
            var last = at >= f.Length || n == 0;
            var a = new D { ["data"] = Convert.ToBase64String(buf, 0, n), ["last"] = last };
            if (upload != null) a["upload"] = upload; else { a["dir"] = dir; a["name"] = Path.GetFileName(file); }
            var d = await Ask(phone, "upload", a, 120);
            progress?.Invoke(f.Length == 0 ? 1 : Math.Min(1, at / (double)f.Length));
            if (last) return d.Str("target") ?? dir;
            upload = d.Str("upload") ?? throw new RemoteError("The phone stopped the copy");
        }
    }

    /// A phone's file name as a Windows one: no folders in it, nothing Windows keeps for itself.
    public static string Safe(string name)
    {
        var n = new string((name.Split('/', '\\').LastOrDefault() ?? "").Select(c => c < ' ' || "<>:\"|?*".Contains(c) ? '_' : c).ToArray()).Trim().TrimEnd('.', ' ');
        if (n.Length > 200) { var x = Path.GetExtension(n); if (x.Length > 20) x = ""; n = n[..(200 - x.Length)] + x; }
        var stem = n.Split('.')[0].TrimEnd().ToUpperInvariant();
        if (stem is "CON" or "PRN" or "AUX" or "NUL" || (stem.Length == 4 && (stem.StartsWith("COM") || stem.StartsWith("LPT")) && char.IsDigit(stem[3]))) n = "_" + n;
        return n.Length == 0 || n.All(c => c == '.') ? "file" : n;
    }

    static string Free(string dir, string name)
    {
        var to = Path.Combine(dir, name); var stem = Path.GetFileNameWithoutExtension(name); var ext = Path.GetExtension(name);
        for (var i = 2; File.Exists(to) || Directory.Exists(to); i++) to = Path.Combine(dir, $"{stem} ({i}){ext}");
        return to;
    }
}
