using System.Runtime.InteropServices;
using System.Text;

namespace Triage;

public sealed class Clip
{
    public string Id { get; set; } = Guid.NewGuid().ToString().ToUpperInvariant();
    public string Kind { get; set; } = "text";       // text, link, color, code, files
    public string Text { get; set; } = "";
    public double Date { get; set; } = Time.Now;
    public string? Source { get; set; }
    public bool Pinned { get; set; }
}

/// Clipboard history: everything copied on this PC (text, links, file lists), newest first, pins kept.
public sealed class ClipboardStore
{
    public static readonly ClipboardStore Shared = new();
    readonly object gate = new();
    List<Clip> clips;
    Timer? timer;
    uint lastSeq;
    public event Action? Changed;

    ClipboardStore() { clips = Load(); }

    // History is encrypted for this Windows user (DPAPI). Older builds kept clipboard.json in plain text: read it once,
    // then it's replaced.
    const string File_ = "clipboard.dat";

    static List<Clip> Load()
    {
        try
        {
            var p = Store.PathOf(File_);
            if (File.Exists(p))
                return System.Text.Json.JsonSerializer.Deserialize<List<Clip>>(Secrets.Unprotect(File.ReadAllBytes(p)), Json.Options) ?? new();
        }
        catch { }
        var old = Store.Load<List<Clip>>("clipboard.json");
        if (old != null)
        {
            Save(old);
            try { File.Delete(Store.PathOf("clipboard.json")); } catch { }
        }
        return old ?? new();
    }

    static void Save(List<Clip> list)
    {
        try
        {
            var p = Store.PathOf(File_);
            var tmp = p + ".tmp";
            File.WriteAllBytes(tmp, Secrets.Protect(System.Text.Json.JsonSerializer.SerializeToUtf8Bytes(list, Json.Options)));
            File.Move(tmp, p, true);
        }
        catch { }
    }

    public List<Clip> Clips { get { lock (gate) return clips.OrderByDescending(c => c.Pinned).ThenByDescending(c => c.Date).ToList(); } }

    public bool Paused
    {
        get => Store.Bool("clipboard.paused");
        set => Store.Set("clipboard.paused", value);
    }

    public void Start()
    {
        if (timer != null || !Platform.Win) return;
        lastSeq = Platform.ClipboardSequence;
        timer = new Timer(_ => Poll(), null, 500, 500);
    }

    void Poll()
    {
        var seq = Platform.ClipboardSequence;
        if (seq == lastSeq) return;
        lastSeq = seq;
        if (Paused) return;
        if (Platform.ClipboardIsPrivate()) return;          // password managers and apps that mark copies as private
        var text = Platform.ClipboardText();
        if (string.IsNullOrEmpty(text) || text.Length > 200_000) return;
        Add(text, Foreground());
        Tally.Count("clips");
    }

    public void Add(string text, string? source)
    {
        lock (gate)
        {
            var existing = clips.FirstOrDefault(c => c.Text == text);
            if (existing != null) { existing.Date = Time.Now; }
            else
            {
                clips.Add(new Clip { Text = text, Kind = KindOf(text), Source = source });
                var unpinned = clips.Where(c => !c.Pinned).OrderByDescending(c => c.Date).Skip(Store.Dbl("clipboard.limit", 200) is var l ? (int)l : 200).ToList();
                foreach (var c in unpinned) clips.Remove(c);
            }
            Save(clips);
        }
        Changed?.Invoke();
    }

    public void CopyText(string text)
    {
        Platform.SetClipboardText(text);
        lastSeq = Platform.ClipboardSequence;
        Add(text, "iPhone");
        Remote.RemoteServer.Shared.NoteOwnClipboardChange(text);
    }

    public void Pin(string id, bool on) { lock (gate) { var c = clips.FirstOrDefault(x => x.Id == id); if (c != null) c.Pinned = on; Save(clips); } Changed?.Invoke(); }
    public void Remove(string id) { lock (gate) { clips.RemoveAll(x => x.Id == id); Save(clips); } Changed?.Invoke(); }
    public void Clear() { lock (gate) { clips.RemoveAll(x => !x.Pinned); Save(clips); } Changed?.Invoke(); }

    static string KindOf(string t)
    {
        var s = t.Trim();
        if (Uri.TryCreate(s, UriKind.Absolute, out var u) && (u.Scheme == "http" || u.Scheme == "https")) return "link";
        if (System.Text.RegularExpressions.Regex.IsMatch(s, "^#?[0-9a-fA-F]{6}$")) return "color";
        if (s.Contains('\n') && (s.Contains('{') || s.Contains(';') || s.Contains("=>") || s.Contains("def ") || s.Contains("func "))) return "code";
        if (s.Split('\n').All(l => l.Length > 2 && l[1] == ':' && l[2] == '\\')) return "files";
        return "text";
    }

    static string? Foreground()
    {
        try
        {
            var h = GetForegroundWindow();
            GetWindowThreadProcessId(h, out var pid);
            using var p = System.Diagnostics.Process.GetProcessById((int)pid);
            var v = p.MainModule?.FileVersionInfo;
            return !string.IsNullOrWhiteSpace(v?.FileDescription) ? v!.FileDescription : p.ProcessName;
        }
        catch { return null; }
    }

    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
}
