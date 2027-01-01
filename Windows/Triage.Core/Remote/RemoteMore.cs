using System.Text.Json.Nodes;

namespace Triage.Remote;

/// Dashboard, space, clipboard, file manager, PC controls, theme.
public static partial class RemoteApi
{
    static async Task<D?> More(string op, JsonObject a, Session s)
    {
        switch (op)
        {
            case "glance": return Glance();
            case "space": return await Task.Run(Space);
            case "clean": return await Task.Run(() => Clean(a, s));
            case "clips": return new D { ["clips"] = Clips() };
            case "setClipboard":
            {
                var t = a.Str("text");
                if (string.IsNullOrEmpty(t)) throw new RemoteError("Nothing to copy");
                ClipboardStore.Shared.CopyText(t);
                RemoteServer.Shared.Record(s.DeviceName, "Put text on the PC's clipboard");
                return new D();
            }
            case "thumb": return await Task.Run(() => Thumb(a));
            case "fetch": return await Task.Run(() => Fetch(a, s));
            case "favorites":
            {
                var places = Favorites();
                if (RemoteServer.Shared.Access(s.DeviceID) != RemoteMode.Full) places = places.Where(p => Viewable(p["path"]?.ToString() ?? "")).ToList();
                return new D { ["places"] = places };
            }
            case "open":
            case "reveal":
            {
                var p = a.Str("path");
                if (p == null || (!File.Exists(p) && !Directory.Exists(p))) throw new RemoteError("That file is gone");
                if (op == "open") Platform.Open(p); else Platform.Reveal(p);
                RemoteServer.Shared.Record(s.DeviceName, (op == "open" ? "Opened " : "Showed in File Explorer: ") + Platform.Tilde(p));
                return new D();
            }
            case "sleepDisplay":
            case "sleepMac":
                RemoteServer.Shared.Record(s.DeviceName, op == "sleepMac" ? "Put the PC to sleep" : "Turned the display off");
                _ = Task.Delay(600).ContinueWith(_ => { if (op == "sleepMac") Platform.SleepPC(); else Platform.DisplayOff(); });
                return new D();
            case "setTheme":
            {
                var id = a.Str("id");
                if (id == null || AppTheme.All.All(t => t.Id != id)) throw new RemoteError("Unknown theme");
                Theme.ID = id;
                RemoteServer.Shared.Record(s.DeviceName, $"Changed the PC's theme to {Theme.Current.Name}");
                return new D { ["theme"] = id };
            }
            case "alertSeen":
                if (a.Str("id") is { } seenID) AiAlerts.Seen(seenID);
                return new D();
            // the phone saying whether this PC may see its files, and answering when it's asked (PhoneFiles)
            case "phoneFiles": PhoneFiles.Shared.Told(s, a); return new D();
            case "phoneAnswer": PhoneFiles.Shared.Answered(s, a); return new D();
            case "aiAsks": return new D { ["asks"] = Asks.Shared.Pending.Select(x => (object?)x.Wire()).ToList() };
            case "aiAnswer":
            {
                var done = Asks.Shared.Answer(a.Str("id") ?? "", a);
                RemoteServer.Shared.Record(s.DeviceName, a.Str("answer") switch
                {
                    "allow" => $"Approved for {done.From}: {AiAlertText.Clip(done.Text, 160)}", "deny" => $"Denied for {done.From}: {AiAlertText.Clip(done.Text, 160)}",
                    "reply" => $"Replied to {done.From}", _ => $"Answered {done.From}'s question",
                });
                return new D { ["from"] = done.From };
            }
            case "pushRegister":            // a phone without iCloud (Android): its push token, and keep alerts for it
                Cloud.Relay.Shared.Register(s, a.Str("token"));
                return new D { ["relay"] = true };
            case "rename": return Rename(a, s);
            case "mkdir": return Mkdir(a, s);
            case "move":
            case "copy": return await Task.Run(() => MoveCopy(op, a, s));
            case "upload": return Upload(a, s);
        }
        return null;
    }

    // MARK: Home dashboard

    static D Glance()
    {
        var t = AppTime.Shared;
        var day = t.Today;
        var today = t.Top(day, 6).Select(x => new D { ["id"] = x.Id, ["name"] = x.Name, ["secs"] = x.Secs }).ToList();
        var todayTotal = day?.Seconds.Values.Sum() ?? 0;
        var week = t.Week.Select(w => new D { ["label"] = w.label, ["secs"] = w.secs }).ToList();

        var samples = HealthLog.Shared.Samples;
        var dayAgo = Time.Now - 86_400;
        var recent = samples.Where(x => x.T >= dayAgo).ToList();
        var heart = recent.GroupBy(x => (long)(x.T / 900)).OrderBy(g => g.Key)
            .Select(g => new D { ["t"] = (double)(g.Key * 900), ["bpm"] = g.Average(x => x.Bpm) }).ToList();
        var dayBpm = recent.Select(x => x.Bpm).ToList();

        var wk = samples.Where(x => x.T >= Time.Now - 7 * 86_400).ToList();
        var counts = new Dictionary<string, int>();
        foreach (var x in wk) if (x.Top is string n) counts[n] = counts.GetValueOrDefault(n) + 1;
        var total = (double)Math.Max(wk.Count, 1);
        var hungry = counts.OrderByDescending(k => k.Value).Take(6)
            .Select(k => new D { ["name"] = k.Key, ["share"] = k.Value / total, ["system"] = k.Key == "Windows" || WinFacts.IsSystem(k.Key) }).ToList();

        var avg = dayBpm.Count == 0 ? 0 : dayBpm.Average();
        var d = new D
        {
            ["todayTotal"] = todayTotal, ["today"] = today, ["week"] = week, ["heart"] = heart,
            ["heartAvg"] = avg, ["heartPeak"] = dayBpm.Count == 0 ? 0 : dayBpm.Max(),
            ["beats"] = Platform.Uptime / 60 * (dayBpm.Count == 0 ? 70 : avg),
            ["hungry"] = hungry,
        };
        foreach (var (k, v) in Info()) d.TryAdd(k, v);
        return d;
    }

    // MARK: Free Up Space

    static D Space()
    {
        var targets = Cleaner.Targets().Select(Cleaner.Measure).ToList();
        return new D
        {
            ["targets"] = targets.Select(t => new D
            {
                ["id"] = t.Id, ["title"] = t.Title, ["detail"] = t.Detail, ["symbol"] = t.Symbol, ["safe"] = t.Safe,
                ["size"] = t.Size, ["count"] = t.Count,
                ["parts"] = t.Parts.Take(80).Select(p => new D { ["path"] = p.Path, ["name"] = p.Name, ["size"] = p.Size }).ToList(),
            }).ToList(),
        };
    }

    /// Only items a Free Up Space suggestion lists right now can be cleaned this way.
    static D Clean(JsonObject a, Session s)
    {
        var want = a.Strs("paths").ToHashSet(StringComparer.OrdinalIgnoreCase);
        if (want.Count == 0) throw new RemoteError("Pick something to clear");
        var allowed = Cleaner.Targets().Where(t => t.Id != "trash").SelectMany(Cleaner.Resolve).Select(p => p.Path)
            .ToHashSet(StringComparer.OrdinalIgnoreCase);
        var safe = Cleaner.Targets().Where(t => t.Safe && t.Id != "trash").SelectMany(Cleaner.Resolve).Select(p => p.Path).ToHashSet(StringComparer.OrdinalIgnoreCase);
        long freed = 0, binned = 0; var moved = 0; var failed = new List<string>();
        foreach (var p in want)
        {
            if (!allowed.Contains(p)) { failed.Add(p); continue; }
            var size = FS.Size(p);
            try
            {
                Cleaner.Remove(p, safe.Contains(p));
                // caches are deleted, less any file in use; your own files are only in the Recycle Bin until it's emptied
                if (safe.Contains(p)) size = Math.Max(0, size - (Directory.Exists(p) || File.Exists(p) ? FS.Size(p) : 0)); else binned += size;
                freed += size; moved++;
            }
            catch { failed.Add(p); }
        }
        RemoteServer.Shared.Record(s.DeviceName, $"Cleared {Fmt.Bytes(freed)} ({moved} items)");
        return new D { ["freed"] = freed, ["binned"] = binned, ["moved"] = moved, ["failed"] = failed };
    }

    // MARK: Clipboard

    static List<D> Clips() => ClipboardStore.Shared.Clips.Take(50).Select(c => new D
    {
        ["id"] = c.Id, ["kind"] = c.Kind, ["text"] = c.Text.Length > 4000 ? c.Text[..4000] : c.Text, ["date"] = c.Date,
        ["source"] = c.Source ?? "", ["pinned"] = c.Pinned,
    }).ToList();

    // MARK: File manager

    static List<D> Favorites()
    {
        var h = Platform.Home;
        var o = new List<D> { new() { ["name"] = "Home", ["path"] = h, ["symbol"] = "house.fill" } };
        foreach (var (n, sym, sf) in new[]
                 {
                     ("Desktop", "menubar.dock.rectangle", Environment.SpecialFolder.DesktopDirectory),
                     ("Documents", "doc.fill", Environment.SpecialFolder.MyDocuments),
                     ("Downloads", "arrow.down.circle.fill", (Environment.SpecialFolder)(-1)),
                     ("Projects", "hammer.fill", (Environment.SpecialFolder)(-2)),
                     ("Pictures", "photo.fill", Environment.SpecialFolder.MyPictures),
                     ("Videos", "film.fill", Environment.SpecialFolder.MyVideos),
                     ("Music", "music.note", Environment.SpecialFolder.MyMusic),
                 })
        {
            var p = (int)sf switch { -1 => Places.Downloads, -2 => Path.Combine(h, "Projects"), _ => Environment.GetFolderPath(sf) };
            if (Directory.Exists(p)) o.Add(new D { ["name"] = n, ["path"] = p, ["symbol"] = sym });
        }
        var od = Environment.GetEnvironmentVariable("OneDrive");
        if (!string.IsNullOrEmpty(od) && Directory.Exists(od)) o.Add(new D { ["name"] = "OneDrive", ["path"] = od, ["symbol"] = "icloud.fill" });
        var icloud = Path.Combine(h, "iCloudDrive");
        if (Directory.Exists(icloud)) o.Add(new D { ["name"] = "iCloud Drive", ["path"] = icloud, ["symbol"] = "icloud.fill" });
        o.Add(new D { ["name"] = "This PC", ["path"] = "::drives", ["symbol"] = "internaldrive.fill" });
        o.Add(new D { ["name"] = "Programs", ["path"] = Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), ["symbol"] = "square.grid.2x2.fill" });
        return o;
    }

    /// Where the phone may create, move or copy things: inside your user folder, not in AppData or hidden folders.
    public static bool WritableDir(string raw)
    {
        string p;
        try { p = Path.GetFullPath(raw).TrimEnd('\\', '/'); } catch { return false; }
        var home = Platform.Home.TrimEnd('\\', '/');
        if (!p.Equals(home, StringComparison.OrdinalIgnoreCase) && !p.StartsWith(home + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase))
        {
            // other drives (D:\, a USB stick) are yours too, except system folders
            var root = Path.GetPathRoot(p) ?? "";
            var sysRoot = Path.GetPathRoot(Environment.SystemDirectory) ?? "C:\\";
            if (root.Equals(sysRoot, StringComparison.OrdinalIgnoreCase) || p.Length <= root.Length) return false;
        }
        var parts = p.Length > home.Length ? p[(home.Length + 1)..].Split('\\', '/') : Array.Empty<string>();
        if (parts.Any(x => x.StartsWith('.'))) return false;
        if (parts.Length > 0 && parts[0].Equals("AppData", StringComparison.OrdinalIgnoreCase)) return false;
        return Directory.Exists(p);
    }

    public static string? CleanName(string? n)
    {
        if (n == null) return null;
        var t = n.Trim();
        foreach (var c in Path.GetInvalidFileNameChars().Concat(new[] { '/', '\\', ':', '*', '?', '"', '<', '>', '|' })) t = t.Replace(c, '-');
        return t.Length == 0 || t.StartsWith('.') || t.Length > 255 ? null : t;
    }

    public static string UniquePath(string p)
    {
        if (!File.Exists(p) && !Directory.Exists(p)) return p;
        var dir = Path.GetDirectoryName(p)!;
        var ext = Path.GetExtension(p);
        var bas = Path.GetFileNameWithoutExtension(p);
        for (var i = 2; i < 1000; i++)
        {
            var c = Path.Combine(dir, $"{bas} {i}{ext}");
            if (!File.Exists(c) && !Directory.Exists(c)) return c;
        }
        return p;
    }

    static D Rename(JsonObject a, Session s)
    {
        var p = a.Str("path");
        var n = CleanName(a.Str("name"));
        if (p == null || n == null || !Trashable(p)) throw new RemoteError("That can't be renamed from the phone");
        var dest = Path.Combine(Path.GetDirectoryName(p)!, n);
        if (File.Exists(dest) || Directory.Exists(dest)) throw new RemoteError($"Something called {n} is already there");
        if (Directory.Exists(p)) Directory.Move(p, dest); else File.Move(p, dest);
        RemoteServer.Shared.Record(s.DeviceName, $"Renamed {Path.GetFileName(p)} to {n}"); Tally.Count("files.renamed");
        return new D { ["entry"] = Entry(dest) };
    }

    static D Mkdir(JsonObject a, Session s)
    {
        var dir = a.Str("dir");
        var n = CleanName(a.Str("name"));
        if (dir == null || n == null || !WritableDir(dir)) throw new RemoteError("Can't make a folder there");
        var u = UniquePath(Path.Combine(dir, n));
        Directory.CreateDirectory(u);
        RemoteServer.Shared.Record(s.DeviceName, "Made folder " + Platform.Tilde(u));
        return new D { ["entry"] = Entry(u) };
    }

    static D MoveCopy(string op, JsonObject a, Session s)
    {
        var paths = a.Strs("paths");
        var dir = a.Str("dir");
        if (dir == null || !WritableDir(dir) || paths.Count == 0 || paths.Count > 500) throw new RemoteError("Can't put things there");
        var ok = new List<string>(); var failed = new List<D>();
        foreach (var p in paths)
        {
            if (op == "move" && !Trashable(p)) { failed.Add(new D { ["path"] = p, ["error"] = "Protected location" }); continue; }
            if (dir.StartsWith(p + "\\", StringComparison.OrdinalIgnoreCase) || dir.Equals(p, StringComparison.OrdinalIgnoreCase))
            { failed.Add(new D { ["path"] = p, ["error"] = "Can't put a folder inside itself" }); continue; }
            var dest = UniquePath(Path.Combine(dir, Path.GetFileName(p)));
            try
            {
                if (Directory.Exists(p)) { if (op == "move") MoveDir(p, dest); else FS.CopyDir(p, dest); }
                else if (op == "move") File.Move(p, dest); else File.Copy(p, dest);
                ok.Add(dest);
            }
            catch (Exception e) { failed.Add(new D { ["path"] = p, ["error"] = e.Message }); }
        }
        Tally.Count(op == "move" ? "files.moved" : "files.copied", ok.Count);
        if (ok.Count > 0) RemoteServer.Shared.Record(s.DeviceName, $"{(op == "move" ? "Moved" : "Copied")} {ok.Count} item{(ok.Count == 1 ? "" : "s")} to {Platform.Tilde(dir)}");
        return new D { ["done"] = ok, ["failed"] = failed };
    }

    /// Directory.Move can't cross drives: copy then remove when it has to.
    static void MoveDir(string src, string dest)
    {
        if (string.Equals(Path.GetPathRoot(src), Path.GetPathRoot(dest), StringComparison.OrdinalIgnoreCase)) { Directory.Move(src, dest); return; }
        FS.CopyDir(src, dest);
        Directory.Delete(src, true);
    }

    /// Phone → PC, in chunks: first chunk creates the file (uniquely named) and answers an upload id; later chunks
    /// send that id and append. Only files this connection created can be appended to, and only ones that exist.
    static D Upload(JsonObject a, Session s)
    {
        var b64 = a.Str("data");
        if (b64 == null) throw new RemoteError("No data");
        var data = Convert.FromBase64String(b64);
        var last = a.Bool("last") == true;
        if (a.Str("upload") != null || a.Str("target") != null)
        {
            // by id, or (older phones) by the exact path this connection's first chunk created
            string? id = a.Str("upload") is string u0 && s.Uploads.ContainsKey(u0) ? u0
                : a.Str("target") is string t ? s.Uploads.FirstOrDefault(x => string.Equals(x.Value, t, StringComparison.OrdinalIgnoreCase)).Key : null;
            if (id == null || !s.Uploads.TryGetValue(id, out var target) || !File.Exists(target)) throw new RemoteError("Lost track of that upload");
            using (var f = new FileStream(target, FileMode.Append, FileAccess.Write)) f.Write(data);
            if (last) { s.Uploads.TryRemove(id, out _); RemoteServer.Shared.Record(s.DeviceName, $"Sent {Platform.Tilde(target)} from the iPhone"); }
            return new D { ["target"] = target, ["upload"] = id };
        }
        var dir = a.Str("dir");
        var n = CleanName(a.Str("name"));
        if (dir == null || n == null || !WritableDir(dir)) throw new RemoteError("Can't save there");
        var u = UniquePath(Path.Combine(dir, n));
        File.WriteAllBytes(u, data);
        var newID = Guid.NewGuid().ToString("N");
        if (last) RemoteServer.Shared.Record(s.DeviceName, $"Sent {Platform.Tilde(u)} from the iPhone");
        else s.Uploads[newID] = u;
        return new D { ["target"] = u, ["upload"] = newID };
    }

    /// PC → phone, 4 MB at a time.
    static D Fetch(JsonObject a, Session s)
    {
        var p = a.Str("path") ?? throw new RemoteError("Which file?");
        var offset = a.Long("offset") ?? 0;
        const int chunk = 4 << 20;
        if (!File.Exists(p)) throw new RemoteError("Can't read that file (folders can't be sent)");
        var fi = new FileInfo(p);
        if (fi.Length > 2L << 30) throw new RemoteError("That file is over 2 GB");
        using var f = new FileStream(p, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
        f.Seek(offset, SeekOrigin.Begin);
        var buf = new byte[Math.Min(chunk, Math.Max(0, fi.Length - offset))];
        var read = 0;
        while (read < buf.Length) { var n = f.Read(buf, read, buf.Length - read); if (n <= 0) break; read += n; }
        if (offset == 0) RemoteServer.Shared.Record(s.DeviceName, $"Opened {Platform.Tilde(p)} on the iPhone");
        return new D { ["size"] = fi.Length, ["offset"] = offset, ["data"] = Convert.ToBase64String(buf, 0, read), ["done"] = offset + read >= fi.Length };
    }

    static D Thumb(JsonObject a)
    {
        var p = a.Str("path");
        if (p == null || (!File.Exists(p) && !Directory.Exists(p)) || Hooks.Thumbnail == null) return new D();
        var px = Math.Min(a.Int("size") ?? 160, 600) * 2;
        var jpg = Hooks.Thumbnail(p, px);
        return jpg == null ? new D() : new D { ["jpg"] = Convert.ToBase64String(jpg) };
    }
}
