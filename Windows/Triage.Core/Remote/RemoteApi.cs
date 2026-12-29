using System.Text.Json.Nodes;

namespace Triage.Remote;

/// Things the Windows app layer supplies (they need WPF/WIC): thumbnails, JPEG encoding, a toast on the PC.
public static class Hooks
{
    /// path, max pixels → JPEG bytes
    public static Func<string, int, byte[]?>? Thumbnail;
    /// BGRA pixels, width, height, stride, quality 0–100 → JPEG bytes
    public static Func<byte[], int, int, int, int, byte[]?>? EncodeJpeg;
    /// BGRA pixels, width, height, stride → PNG bytes
    public static Func<byte[], int, int, int, byte[]?>? EncodePng;
    /// Show an "undo" toast on the PC: message, undo action
    public static Action<string, Action?>? Toast;
    /// Brings Your Stats up to date.
    public static Action? Stats;
}

/// What the phone can ask for. Same op names, arguments and replies as the Mac.
public static partial class RemoteApi
{
    // properties, not fields: partial files initialize in no particular order
    static HashSet<string>? writeOps;
    static string[]? allOps;
    /// (keepAwake holds the PC awake and clips can hold copied secrets, so they need Full control too.)
    public static HashSet<string> WriteOps => writeOps ??= new(new[]
    {
        "quitApp", "trash", "emptyTrash", "clean", "open", "reveal", "sleepDisplay", "sleepMac", "rename", "mkdir", "move", "copy",
        "upload", "setClipboard", "keepAwake", "clips", "endProcess",
        "undoList", "undoRun",     // the last day's changes from a phone, and putting one back
        "aiAsks", "aiAnswer",      // what an AI agent wants to do, and saying yes to it: Full control only
    }.Concat(ToolWriteOps));

    /// `renameDevice` is the phone naming itself; `rename` (with a path) renames a file and needs Full control.
    public static string[] AllOps => allOps ??= new[]
    {
        "vitals", "info", "apps", "appProcesses", "list", "search", "renameDevice", "glance", "space", "thumb", "fetch", "favorites", "setTheme", "aiAlerts", "alertSeen", "pushRegister",
        "license",   // a key from the phone only ever unlocks Pro: allowed with View only too
        "phoneFiles", "phoneAnswer",      // the phone offering its own files: nothing here changes
        "wake",      // asks this PC to send a wake packet for another computer: nothing here changes
    }.Concat(ToolReadOps).ToArray();

    public static D Hello(RemoteMode mode)
    {
        var d = Info();
        d["mode"] = RemoteServer.Raw(mode);
        d["ops"] = AllOps.Concat(mode == RemoteMode.Full ? WriteOps : Enumerable.Empty<string>()).ToList();
        d["reach"] = Cloud.Reach.Card();
        d["away"] = AwayCheck.Now().Wire();      // "Ready for away?": the phone shows the same verdict
        License.Stamp(d);
        return d;
    }

    /// Ops that name places on disk or answer with file paths: View only keeps them inside the user folder.
    static readonly HashSet<string> Scoped = new() { "list", "fetch", "thumb", "search", "toolDiskMap", "toolScan", "renamePreview", "convertTargets" };

    public static async Task<D> Perform(string op, JsonObject a, Session s, RemoteMode mode)
    {
        if (mode == RemoteMode.Full || !Scoped.Contains(op)) return await PerformCore(op, a, s, mode);
        var named = new[] { "path", "root", "scope", "dir" }.Select(a.Str).Concat(a.Strs("paths")).Where(x => x != null).ToList();
        if ((op is "fetch" or "thumb" && named.Count == 0) || named.Any(x => !Viewable(Expand(x)!)))
            throw new RemoteError("With View only, the iPhone sees your user folder (not AppData or hidden files). Turn on Full control to see more.");
        return (D)Scrub(await PerformCore(op, a, s, mode))!;
    }

    /// Drops every listed item whose path a View-only phone may not see (search hits, disk map, scan results).
    static object? Scrub(object? v)
    {
        switch (v)
        {
            case D d:
            {
                var o = new D();
                foreach (var kv in d) o[kv.Key] = Scrub(kv.Value);
                return o;
            }
            case string: return v;
            case System.Collections.IEnumerable e:
                return e.Cast<object?>()
                    .Where(x => !(x is D item && item.TryGetValue("path", out var p) && p is string ps && !Viewable(ps)))
                    .Select(Scrub).ToList();
            default: return v;
        }
    }

    static async Task<D> PerformCore(string op, JsonObject a, Session s, RemoteMode mode)
    {
        // `rename` without a path is an older phone renaming itself (now `renameDevice`)
        var deviceRename = op == "renameDevice" || (op == "rename" && a.Str("path") == null);
        // the free tier is vitals and looking around; control, file actions, tools and AI alerts need Pro (or the
        // trial) on this PC. One list (License.FreeOps), and a line the phone turns into its locked card.
        if (License.Refusal(op, deviceRename) is { } no) throw new RemoteError(no);
        // View only is an allow-list: only the looking-around ops (AllOps) run; anything else, including an op added
        // later and forgotten on a list, needs Full control
        if (mode != RemoteMode.Full && !deviceRename && !AllOps.Contains(op))
            throw new RemoteError("This PC only allows viewing. Turn on Full control in Triage › Settings › Phone.");
        if (deviceRename)
        {
            // the phone's own name for itself (iOS won't tell apps the real one)
            var n = (a.Str("name") ?? "").Trim();
            if (n.Length > 40) n = n[..40];
            if (n.Length > 0) { s.DeviceName = n; RemoteServer.Shared.Authenticated(s); }
            return new D { ["name"] = s.DeviceName };
        }
        switch (op)
        {
            case "vitals": return Vitals();
            // a phone asking this computer to wake another one on the same network (an iPhone can't broadcast itself)
            case "wake":
                RemoteServer.Shared.Record(s.DeviceName, $"Asked to wake {a.Str("name") ?? "a computer"}");
                return new D { ["sent"] = Triage.Cloud.Wake.Send(a.Str("mac") ?? "", a.Str("bcast")) };
            case "license": return License.Remote(a.Str("key"), s.DeviceName, RemoteServer.Shared.Record, a.Bool("auto") ?? false, (a.Bool("share") ?? false) && mode == RemoteMode.Full);
            case "info": return Info();
            case "appProcesses": return AppProcesses(a.Str("id") ?? "");
            case "endProcess": return EndProcess(a, s);
            case "apps":
            {
                // the 60 busiest by processor AND the 60 biggest by memory: the phone's Memory view used to lose and
                // regain apps as they slipped in and out of the processor top 60, so its rows jumped around
                var all = Monitor.Shared.TopByCPU;
                var pick = all.Take(60).Concat(all.OrderByDescending(x => x.Memory).Take(60)).DistinctBy(x => x.Id);
                return new D { ["apps"] = pick.Select(AppDict).ToList() };
            }
            case "list": return List(a, mode == RemoteMode.Full);
            case "search": return await Search(a);
            case "keepAwake":
                RemoteServer.Shared.SetKeepAwake(a.Bool("on") ?? true, s.DeviceName);
                return new D { ["keepAwake"] = RemoteServer.Shared.KeepAwake };
            case "quitApp": return QuitApp(a, s);
            case "trash": return Trash(a, s);
            case "emptyTrash":
                if (a.Str("confirm") != "EMPTY") throw new RemoteError("Confirm on the phone first");
                Platform.EmptyRecycleBin();
                RemoteServer.Shared.Record(s.DeviceName, "Emptied the Recycle Bin");
                return new D();
        }
        var r = await Desktop.Ops.Handle(op, a, s) ?? await More(op, a, s) ?? RemoteUndo.Ops(op, a, s) ?? await Tools(op, a, s);
        return r ?? throw new RemoteError($"Unknown request {op}");
    }

    // MARK: Readings

    public static D Vitals()
    {
        var m = Monitor.Shared;
        return m.Read(mm =>
        {
            var s = mm.Snap;
            var d = new D
            {
                ["t"] = Time.Now, ["bpm"] = mm.Bpm, ["bpmHistory"] = mm.BpmHistory.ToList(),
                ["cpu"] = s.Cpu, ["cpuHistory"] = mm.CpuHistory.ToList(),
                ["memUsed"] = s.MemUsed, ["memTotal"] = s.MemTotal, ["memApp"] = s.MemApp, ["memWired"] = s.MemWired,
                ["memCompressed"] = s.MemCompressed, ["swap"] = s.SwapUsed, ["pressure"] = s.PressureLevel,
                ["netIn"] = s.NetIn, ["netOut"] = s.NetOut, ["diskFree"] = s.DiskFree, ["diskTotal"] = s.DiskTotal,
                ["thermal"] = s.Thermal, ["uptime"] = Platform.Uptime,
                ["keepAwake"] = RemoteServer.Shared.KeepAwake,
                ["top"] = mm.Apps.OrderByDescending(x => x.Cpu).ThenByDescending(x => x.Memory).Take(6).Select(AppDict).ToList(),
            };
            if (mm.Heart is { } h)
            {
                d["health"] = h.Health;
                d["status"] = BpmWord.Of(mm.Bpm);       // the word for the number sent beside it
                d["factors"] = h.Factors.Select(f => new D
                {
                    ["id"] = f.Id, ["channel"] = f.Channel, ["label"] = f.Label, ["stress"] = f.Stress, ["reading"] = f.Reading, ["cause"] = f.Cause ?? "",
                }).ToList();
            }
            if (s.Battery is { } b)
                d["battery"] = new D
                {
                    ["percent"] = b.Percent, ["charging"] = b.Charging, ["onAC"] = b.OnAC, ["minutesLeft"] = b.MinutesLeft ?? -1,
                    ["cycles"] = b.Cycles ?? -1, ["health"] = b.Health ?? -1,
                };
            License.Stamp(d);
            return d;
        });
    }

    public static D Info()
    {
        var d = new D
        {
            ["name"] = RemoteServer.ComputerName, ["model"] = Platform.Model, ["chip"] = Platform.Chip, ["os"] = Platform.OSName,
            ["boot"] = Platform.BootTime, ["memTotal"] = Platform.PhysicalMemory, ["home"] = Platform.Home,
            ["user"] = Platform.FullUserName, ["theme"] = Theme.ID, ["platform"] = "windows", ["sep"] = "\\",
        };
        if (Platform.SetupDate is double setup) d["setup"] = setup;
        return d;
    }

    /// What one row of Apps is made of: every process under it (Windows' own group holds dozens), biggest first,
    /// with Windows' description for each ("Desktop Window Manager" for dwm.exe).
    static D AppProcesses(string id)
    {
        var app = Monitor.Shared.TopByCPU.FirstOrDefault(x => x.Id == id) ?? throw new RemoteError("That app isn't running any more");
        var list = app.Processes.OrderByDescending(p => p.Memory).Take(200).Select(p => new D
        {
            ["pid"] = p.Pid, ["name"] = p.Name, ["title"] = Describe(p.Path, p.Name), ["cpu"] = p.Cpu, ["memory"] = (double)p.Memory,
            ["critical"] = Critical(p.Name),
        }).ToList();
        return new D { ["id"] = app.Id, ["name"] = app.Name, ["processes"] = list };
    }

    static readonly System.Collections.Concurrent.ConcurrentDictionary<string, string> descriptions = new(StringComparer.OrdinalIgnoreCase);
    static string Describe(string path, string name)
    {
        if (string.IsNullOrEmpty(path)) return name;
        return descriptions.GetOrAdd(path, p =>
        {
            try { var d = System.Diagnostics.FileVersionInfo.GetVersionInfo(p).FileDescription?.Trim(); return string.IsNullOrEmpty(d) ? name : d; }
            catch { return name; }
        });
    }

    /// Windows itself: ending one of these crashes or locks the PC, so the phone never offers it.
    static bool Critical(string name) => System.IO.Path.GetFileNameWithoutExtension(name).ToLowerInvariant() is
        "system" or "idle" or "registry" or "smss" or "csrss" or "wininit" or "winlogon" or "services" or "lsass" or "lsaiso"
        or "memcompression" or "memory compression" or "secure system" or "fontdrvhost" or "dwm" or "svchost" or "triage";

    static D EndProcess(JsonObject a, Session s)
    {
        var pid = a.Int("pid") ?? throw new RemoteError("Which process?");
        using var p = System.Diagnostics.Process.GetProcessById(pid);
        if (Critical(p.ProcessName) || pid == Environment.ProcessId) throw new RemoteError($"{p.ProcessName} is part of Windows, so Triage won't end it");
        var name = p.ProcessName;
        if (a.Bool("force") == true || !p.CloseMainWindow()) p.Kill();
        RemoteServer.Shared.Record(s.DeviceName, $"Ended {name} (process {pid})");
        return new D();
    }

    public static D AppDict(AppUsage a) => new()
    {
        ["id"] = a.Id, ["name"] = a.Name, ["cpu"] = a.Cpu, ["memory"] = a.Memory, ["processes"] = a.Processes.Count,
        ["system"] = !a.CanQuit, ["bundle"] = a.ExePath ?? "",
    };

    // MARK: Files

    public static D Entry(string path)
    {
        var d = new D { ["name"] = Path.GetFileName(path.TrimEnd('\\', '/')) is { Length: > 0 } n ? n : path, ["path"] = path };
        try
        {
            var attr = File.GetAttributes(path);
            var dir = (attr & FileAttributes.Directory) != 0;
            d["dir"] = dir;
            if (!dir)
            {
                var fi = new FileInfo(path);
                d["size"] = fi.Length;
                d["modified"] = Time.Of(fi.LastWriteTime);
                d["type"] = TypeOf(path);
            }
            else d["modified"] = Time.Of(Directory.GetLastWriteTime(path));
        }
        catch { d["dir"] = false; }
        d["trashable"] = Trashable(path);
        return d;
    }

    /// Something like a UTType identifier, so the phone picks the right icon and viewer.
    public static string TypeOf(string path) => Path.GetExtension(path).TrimStart('.').ToLowerInvariant() switch
    {
        "pdf" => "com.adobe.pdf",
        "jpg" or "jpeg" => "public.jpeg", "png" => "public.png", "heic" => "public.heic", "gif" => "com.compuserve.gif",
        "webp" => "org.webmproject.webp", "bmp" => "com.microsoft.bmp", "tif" or "tiff" => "public.tiff", "svg" => "public.svg-image",
        "mp4" => "public.mpeg-4", "mov" => "com.apple.quicktime-movie", "m4v" => "com.apple.m4v-video", "mkv" => "org.matroska.mkv",
        "avi" => "public.avi", "wmv" => "com.microsoft.windows-media-wmv",
        "mp3" => "public.mp3", "m4a" => "com.apple.m4a-audio", "wav" => "com.microsoft.waveform-audio", "flac" => "org.xiph.flac", "aac" => "public.aac-audio",
        "txt" or "log" or "ini" or "cfg" => "public.plain-text", "md" => "net.daringfireball.markdown", "rtf" => "public.rtf",
        "csv" => "public.comma-separated-values-text", "json" => "public.json", "xml" => "public.xml", "html" or "htm" => "public.html",
        "doc" => "com.microsoft.word.doc", "docx" => "org.openxmlformats.wordprocessingml.document",
        "xls" => "com.microsoft.excel.xls", "xlsx" => "org.openxmlformats.spreadsheetml.sheet",
        "ppt" => "com.microsoft.powerpoint.ppt", "pptx" => "org.openxmlformats.presentationml.presentation",
        "zip" => "public.zip-archive", "7z" => "org.7-zip.7-zip-archive", "rar" => "com.rarlab.rar-archive", "gz" or "tgz" => "org.gnu.gnu-zip-archive",
        "exe" => "com.microsoft.windows-executable", "msi" => "com.microsoft.msi-installer", "iso" => "public.iso-image",
        "cs" or "py" or "js" or "ts" or "swift" or "java" or "c" or "cpp" or "h" or "go" or "rs" or "sh" or "ps1" or "bat" => "public.source-code",
        "ttf" or "otf" => "public.font", "epub" => "org.idpf.epub-container",
        "" => "public.data",
        var e => "dyn.ext." + e,
    };

    static readonly HashSet<string> TopFolders = new(StringComparer.OrdinalIgnoreCase)
    {
        "Desktop", "Documents", "Downloads", "AppData", "Videos", "Music", "Pictures", "Public", "Projects", "OneDrive", "Favorites",
        "Links", "Saved Games", "Searches", "Contacts", "3D Objects",
    };

    [System.Runtime.InteropServices.DllImport("kernel32.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode, SetLastError = true)]
    static extern uint GetLongPathName(string shortPath, System.Text.StringBuilder longPath, uint size);

    /// The path with every 8.3 short name spelled out (unchanged when it doesn't exist or isn't Windows).
    static string LongPath(string p)
    {
        if (!Platform.Win) return p;
        try
        {
            var b = new System.Text.StringBuilder(1024);
            var n = GetLongPathName(p, b, (uint)b.Capacity);
            return n > 0 && n < b.Capacity ? b.ToString().TrimEnd('\\', '/') : p;
        }
        catch { return p; }
    }

    /// What a View-only phone may look at: your user folder, never AppData or hidden/dot folders.
    public static bool Viewable(string raw)
    {
        string p;
        try { p = Path.GetFullPath(raw).TrimEnd('\\', '/'); } catch { return false; }
        // a short 8.3 name (SSH~1 for .ssh) would slip past the checks below: read the real, long name first, and
        // refuse any part that still looks short
        p = LongPath(p);
        var home = Platform.Home.TrimEnd('\\', '/');
        if (p.Equals(home, StringComparison.OrdinalIgnoreCase)) return true;
        if (!p.StartsWith(home + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase)) return false;
        var parts = p[(home.Length + 1)..].Split('\\', '/');
        if (parts.Any(x => x.StartsWith('.') || x.Contains('~'))) return false;
        if (parts[0].Equals("AppData", StringComparison.OrdinalIgnoreCase)) return false;
        // hidden or system things on the way (NTUSER files, junctions like "Application Data")
        var cur = home;
        foreach (var part in parts)
        {
            cur = Path.Combine(cur, part);
            try
            {
                if (!File.Exists(cur) && !Directory.Exists(cur)) break;
                if ((File.GetAttributes(cur) & (FileAttributes.Hidden | FileAttributes.System)) != 0) return false;
            }
            catch { return false; }
        }
        return true;
    }

    /// Only things inside your user folder, never a top-level folder itself, never AppData (except temp and caches) or dotfiles.
    public static bool Trashable(string raw)
    {
        string p;
        try { p = Path.GetFullPath(raw).TrimEnd('\\', '/'); } catch { return false; }
        p = LongPath(p);
        if (p.Contains('~')) return false;
        var home = Platform.Home.TrimEnd('\\', '/');
        if (!p.StartsWith(home + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase)) return false;
        var parts = p[(home.Length + 1)..].Split('\\', '/');
        if (parts.Length == 0) return false;
        if (parts.Any(x => x.StartsWith('.'))) return false;
        if (parts.Length == 1 && TopFolders.Contains(parts[0])) return false;
        if (parts[0].Equals("AppData", StringComparison.OrdinalIgnoreCase))
        {
            var rest = string.Join('\\', parts.Skip(1));
            var ok = rest.StartsWith(@"Local\Temp\", StringComparison.OrdinalIgnoreCase) || rest.Contains(@"\Cache\", StringComparison.OrdinalIgnoreCase)
                     || rest.Contains(@"\Caches\", StringComparison.OrdinalIgnoreCase) || rest.Contains(@"\Code Cache\", StringComparison.OrdinalIgnoreCase);
            if (!ok) return false;
        }
        return true;
    }

    static D List(JsonObject a, bool full = true)
    {
        var path = Expand(a.Str("path")) ?? Platform.Home;
        var hidden = (a.Bool("hidden") ?? false) && full;
        if (path == "::drives" || path == "\\" || path == "/")
        {
            var drives = DriveInfo.GetDrives().Where(d => d.IsReady).Select(d => new D
            {
                ["name"] = string.IsNullOrEmpty(d.VolumeLabel) ? d.Name.TrimEnd('\\') : $"{d.VolumeLabel} ({d.Name.TrimEnd('\\')})",
                ["path"] = d.RootDirectory.FullName, ["dir"] = true, ["size"] = d.TotalSize - d.AvailableFreeSpace, ["trashable"] = false,
            }).ToList();
            return new D { ["path"] = "::drives", ["parent"] = "::drives", ["entries"] = drives };
        }
        var di = new DirectoryInfo(path);
        if (!di.Exists) throw new RemoteError($"Can't open {di.Name}: it isn't there");
        try
        {
            var entries = di.EnumerateFileSystemInfos()
                .Where(i => hidden || ((i.Attributes & (FileAttributes.Hidden | FileAttributes.System)) == 0 && !i.Name.StartsWith('.')))
                .Take(3000)
                .Select(i => Entry(i.FullName))
                .OrderByDescending(e => e["dir"] is true)
                .ThenBy(e => (string)e["name"]!, NaturalComparer.Instance)
                .ToList();
            return new D { ["path"] = di.FullName, ["parent"] = di.Parent?.FullName ?? "::drives", ["entries"] = entries };
        }
        catch (UnauthorizedAccessException) { throw new RemoteError($"Can't open {di.Name}: Windows doesn't allow it"); }
    }

    public static string? Expand(string? p)
    {
        if (string.IsNullOrEmpty(p)) return null;
        if (p == "~") return Platform.Home;
        if (p.StartsWith("~/") || p.StartsWith("~\\")) return Path.Combine(Platform.Home, p[2..]);
        return p;
    }

    static async Task<D> Search(JsonObject a)
    {
        var q = SmartParser.Parse(a.Str("q") ?? "");
        if (Expand(a.Str("scope")) is string scope && q.Scope == null) { q.Scope = scope; }
        var limit = Math.Min(a.Int("limit") ?? 80, 300);
        if (!q.HasCriteria) return new D { ["hits"] = new List<D>() };
        var hits = await Task.Run(() => FileSearch.Run(q, limit));
        return new D
        {
            ["hits"] = hits.Select(h =>
            {
                var d = new D { ["name"] = h.Name, ["path"] = h.Path, ["size"] = h.Size, ["modified"] = h.Modified, ["trashable"] = Trashable(h.Path), ["type"] = h.Dir ? "public.folder" : TypeOf(h.Path) };
                if (h.Used is double u) d["used"] = u;
                return d;
            }).ToList(),
        };
    }

    static D Trash(JsonObject a, Session s)
    {
        var paths = a.Strs("paths");
        if (paths.Count == 0 || paths.Count > 500) throw new RemoteError("Pick between 1 and 500 items");
        var trashed = new List<string>();
        var failed = new List<D>();
        // Duplicate Finder: whatever the phone ticked, one copy of every file stays
        foreach (var g in (a["groups"] as JsonArray)?.OfType<JsonArray>().Select(x => x.Select(v => v?.ToString() ?? "").ToList()) ?? Enumerable.Empty<List<string>>())
        {
            // (only copies that are really there count: one deleted a minute ago can't be the one that stays)
            var real = g.Where(File.Exists).ToList();
            if (real.Count == 0 || !real.All(paths.Contains)) continue;
            var last = real[0];
            paths.Remove(last);
            failed.Add(new D { ["path"] = last, ["error"] = "It's the last copy, so it stays" });
        }
        var copies = a["groups"] is JsonArray { Count: > 0 };
        foreach (var p in paths)
        {
            if (!Trashable(p)) { failed.Add(new D { ["path"] = p, ["error"] = "Protected location" }); continue; }
            try { Platform.Recycle(p); trashed.Add(p); if (copies) Tally.Count("space.copies"); }
            catch (Exception e) { failed.Add(new D { ["path"] = p, ["error"] = e.Message }); }
        }
        foreach (var p in trashed) RemoteServer.Shared.Record(s.DeviceName, "Moved to the Recycle Bin: " + Platform.Tilde(p));
        return new D { ["trashed"] = trashed, ["failed"] = failed };
    }

    static D QuitApp(JsonObject a, Session s)
    {
        var id = a.Str("id");
        var app = Monitor.Shared.Read(m => m.Apps.FirstOrDefault(x => x.Id == id));
        if (app == null) throw new RemoteError("That app isn't running any more");
        if (!app.CanQuit || app.Processes.Any(p => p.Pid == Environment.ProcessId)) throw new RemoteError($"{app.Name} can't be quit from the phone");
        var force = a.Bool("force") ?? false;
        Monitor.Shared.Quit(app, force);
        RemoteServer.Shared.Record(s.DeviceName, (force ? "Force quit " : "Quit ") + app.Name);
        return new D { ["quit"] = app.Name };
    }
}

/// "file2" before "file10", like Explorer.
public sealed class NaturalComparer : IComparer<string>
{
    public static readonly NaturalComparer Instance = new();
    public int Compare(string? x, string? y)
    {
        if (x == null || y == null) return string.Compare(x, y, StringComparison.OrdinalIgnoreCase);
        int i = 0, j = 0;
        while (i < x.Length && j < y.Length)
        {
            if (char.IsDigit(x[i]) && char.IsDigit(y[j]))
            {
                var si = i; while (i < x.Length && char.IsDigit(x[i])) i++;
                var sj = j; while (j < y.Length && char.IsDigit(y[j])) j++;
                var a = x[si..i].TrimStart('0'); var b = y[sj..j].TrimStart('0');
                if (a.Length != b.Length) return a.Length.CompareTo(b.Length);
                var c = string.CompareOrdinal(a, b);
                if (c != 0) return c;
            }
            else
            {
                var c = char.ToLowerInvariant(x[i]).CompareTo(char.ToLowerInvariant(y[j]));
                if (c != 0) return c;
                i++; j++;
            }
        }
        return (x.Length - i).CompareTo(y.Length - j);
    }
}
