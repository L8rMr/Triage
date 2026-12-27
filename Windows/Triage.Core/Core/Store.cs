using System.Runtime.InteropServices;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace Triage;

/// Where Triage keeps its things: %APPDATA%\Triage on Windows (~/.config/Triage elsewhere, for tests).
public static class Store
{
    public static string Dir
    {
        get
        {
            var root = Environment.GetEnvironmentVariable("TRIAGE_HOME");
            if (string.IsNullOrEmpty(root))
                root = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Triage");
            Directory.CreateDirectory(root);
            return root;
        }
    }

    public static string PathOf(string name) => System.IO.Path.Combine(Dir, name);

    public static T? Load<T>(string name)
    {
        var p = PathOf(name);
        if (!File.Exists(p)) return default;
        try { return JsonSerializer.Deserialize<T>(File.ReadAllText(p), Json.Options); }
        catch (Exception e) { Damaged(p, e); return default; }
    }

    /// A file that can't be read: keep a copy before the next save writes over it, and write down why.
    static void Damaged(string path, Exception e)
    {
        Trouble($"reading {System.IO.Path.GetFileName(path)}", e);
        if (e is JsonException) try { File.Copy(path, path + ".damaged", true); } catch { }
    }

    static readonly object troubleGate = new();
    static readonly Dictionary<string, DateTime> troubleAt = new();

    /// errors.log: a save or read that failed, once an hour per kind, kept under about 200 KB. Names files, never what's in them.
    public static void Trouble(string doing, Exception e)
    {
        lock (troubleGate)
        {
            if (troubleAt.TryGetValue(doing, out var at) && DateTime.UtcNow - at < TimeSpan.FromHours(1)) return;
            troubleAt[doing] = DateTime.UtcNow;
            try
            {
                var p = PathOf("errors.log");
                if (File.Exists(p) && new FileInfo(p).Length > 200_000) File.Move(p, p + ".old", true);
                File.AppendAllText(p, $"{DateTime.Now:s} {doing}: {e.GetType().Name} {e.Message}\n");
            }
            catch { }       // the disk is full or locked: nowhere left to write it down
        }
    }

    public static void Save<T>(string name, T value)
    {
        try
        {
            var p = PathOf(name);
            var tmp = p + ".tmp";
            File.WriteAllText(tmp, JsonSerializer.Serialize(value, Json.Options));
            File.Move(tmp, p, true);
        }
        catch (Exception e) { Trouble($"saving {name}", e); }
    }

    // MARK: Settings (UserDefaults)

    static readonly object gate = new();
    static JsonObject? settings;

    static JsonObject S
    {
        get
        {
            lock (gate)
            {
                if (settings != null) return settings;
                var p = PathOf("settings.json");
                if (File.Exists(p)) try { settings = JsonNode.Parse(File.ReadAllText(p)) as JsonObject; } catch (Exception e) { Damaged(p, e); }
                return settings ??= new JsonObject();
            }
        }
    }

    /// Written whole to a temporary file, then moved over: a crash mid-write can't leave half a settings file
    /// (which would reset the PC's id and pairing key and turn iPhone access off).
    static void Flush()
    {
        lock (gate)
        {
            try
            {
                var p = PathOf("settings.json");
                var tmp = p + ".tmp";
                File.WriteAllText(tmp, S.ToJsonString(Json.Options));
                // a virus scanner or a backup can have it open for a moment
                for (var n = 0; ; n++)
                    try { File.Move(tmp, p, true); break; }
                    catch (Exception e) when (n < 4 && (e is IOException or UnauthorizedAccessException)) { Thread.Sleep(15); }
            }
            catch (Exception e) { Trouble("saving settings.json", e); }
        }
    }

    /// Forget the loaded settings, so the next read comes from settings.json (after it was replaced on disk).
    public static void Reload() { lock (gate) settings = null; }

    public static bool Has(string key) { lock (gate) return S.ContainsKey(key); }

    public static string? Str(string key) { lock (gate) return S[key]?.GetValue<string>(); }
    public static bool Bool(string key, bool def = false) { lock (gate) { try { return S[key]?.GetValue<bool>() ?? def; } catch { return def; } } }
    public static double Dbl(string key, double def) { lock (gate) { try { return S[key]?.GetValue<double>() ?? def; } catch { return def; } } }
    public static void Set(string key, string? v) { lock (gate) S[key] = v; Flush(); }
    public static void Set(string key, bool v) { lock (gate) S[key] = v; Flush(); }
    public static void Set(string key, double v) { lock (gate) S[key] = v; Flush(); }

    public static event Action<string>? Changed;
    public static void Notify(string key) => Changed?.Invoke(key);
}

/// Secrets (pairing keys): encrypted for this Windows user with DPAPI, one small file each.
public static class Secrets
{
    static string FileFor(string account)
    {
        var dir = Path.Combine(Store.Dir, "keys");
        Directory.CreateDirectory(dir);
        var safe = Convert.ToHexString(System.Security.Cryptography.SHA256.HashData(Encoding.UTF8.GetBytes(account)))[..32];
        return Path.Combine(dir, safe + ".key");
    }

    /// True once it's on disk and reads back the same.
    public static bool Set(string account, byte[] secret)
    {
        try
        {
            var f = FileFor(account);
            var tmp = f + ".tmp";
            File.WriteAllBytes(tmp, Protect(secret));       // whole, then moved: a crash can't leave half a key
            File.Move(tmp, f, true);
            return Get(account) is { } back && back.AsSpan().SequenceEqual(secret);
        }
        catch (Exception e) { Store.Trouble("saving a key", e); return false; }
    }

    public static byte[]? Get(string account)
    {
        try
        {
            var f = FileFor(account);
            return File.Exists(f) ? Unprotect(File.ReadAllBytes(f)) : null;
        }
        catch { return null; }
    }

    public static void Delete(string account)
    {
        try { File.Delete(FileFor(account)); } catch { }
    }

    // DPAPI on Windows; elsewhere (tests) the bytes are stored as is.
    public static byte[] Protect(byte[] d) => OperatingSystem.IsWindows() ? Dpapi.Run(d, true) : d;
    public static byte[] Unprotect(byte[] d) => OperatingSystem.IsWindows() ? Dpapi.Run(d, false) : d;

    static class Dpapi
    {
        [StructLayout(LayoutKind.Sequential)]
        struct Blob { public int cb; public IntPtr pb; }

        [DllImport("crypt32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
        static extern bool CryptProtectData(ref Blob dataIn, string? desc, IntPtr entropy, IntPtr reserved, IntPtr prompt, int flags, ref Blob dataOut);
        [DllImport("crypt32.dll", SetLastError = true)]
        static extern bool CryptUnprotectData(ref Blob dataIn, IntPtr desc, IntPtr entropy, IntPtr reserved, IntPtr prompt, int flags, ref Blob dataOut);
        [DllImport("kernel32.dll")] static extern IntPtr LocalFree(IntPtr p);

        public static byte[] Run(byte[] data, bool protect)
        {
            var h = GCHandle.Alloc(data, GCHandleType.Pinned);
            try
            {
                var input = new Blob { cb = data.Length, pb = h.AddrOfPinnedObject() };
                var output = new Blob();
                var ok = protect ? CryptProtectData(ref input, "Triage", IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, 1, ref output)
                                 : CryptUnprotectData(ref input, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, 1, ref output);
                if (!ok) throw new InvalidOperationException("DPAPI failed");
                var r = new byte[output.cb];
                Marshal.Copy(output.pb, r, 0, output.cb);
                LocalFree(output.pb);
                return r;
            }
            finally { h.Free(); }
        }
    }
}
