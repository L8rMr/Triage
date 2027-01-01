namespace Triage;

public sealed record CleanPart(string Path, string Name, long Size);

public sealed class CleanTarget
{
    public string Id = "", Title = "", Detail = "", Symbol = "trash";
    public bool Safe;
    /// How to find what this target clears.
    public Func<IEnumerable<string>> Source = () => Array.Empty<string>();
    public long Size;
    public int Count;
    public List<CleanPart> Parts = new();
}

/// Free Up Space on Windows: the same idea as the Mac's ten suggestions, pointed at Windows' usual clutter.
/// "Safe" targets are caches apps rebuild by themselves; "your call" ones are your own files.
public static class Cleaner
{
    static string L(params string[] p) => Path.Combine(new[] { Places.LocalAppData }.Concat(p).ToArray());
    static string R(params string[] p) => Path.Combine(new[] { Places.AppData }.Concat(p).ToArray());
    static string H(params string[] p) => Path.Combine(new[] { Places.Home }.Concat(p).ToArray());

    static IEnumerable<string> Children(string dir)
    {
        if (!Directory.Exists(dir)) yield break;
        IEnumerable<string> items;
        try { items = Directory.EnumerateFileSystemEntries(dir).ToList(); } catch { yield break; }
        foreach (var i in items) yield return i;
    }

    static IEnumerable<string> Existing(params string[] paths) => paths.Where(p => Directory.Exists(p) || File.Exists(p));

    /// Chromium-family browsers keep caches per profile.
    static IEnumerable<string> BrowserCaches()
    {
        var roots = new[]
        {
            L("Google", "Chrome", "User Data"), L("Microsoft", "Edge", "User Data"), L("BraveSoftware", "Brave-Browser", "User Data"),
            L("Vivaldi", "User Data"), R("Opera Software", "Opera Stable"),
        };
        foreach (var r in roots.Where(Directory.Exists))
        {
            IEnumerable<string> profiles;
            try { profiles = Directory.EnumerateDirectories(r).Where(d => Path.GetFileName(d) is "Default" || Path.GetFileName(d).StartsWith("Profile")).ToList(); }
            catch { continue; }
            foreach (var p in profiles.Append(r))
                foreach (var c in new[] { "Cache", "Code Cache", "GPUCache", Path.Combine("Service Worker", "CacheStorage") })
                    if (Directory.Exists(Path.Combine(p, c))) yield return Path.Combine(p, c);
        }
        var ff = L("Mozilla", "Firefox", "Profiles");
        foreach (var p in Children(ff)) if (Directory.Exists(Path.Combine(p, "cache2"))) yield return Path.Combine(p, "cache2");
    }

    public static List<CleanTarget> Targets() => new()
    {
        new() { Id = "temp", Title = "Temporary files", Symbol = "clock.arrow.circlepath", Safe = true,
                Detail = "Leftovers apps and installers dropped in your Temp folder. Anything still in use is skipped.",
                Source = () => Children(Places.Temp) },
        new() { Id = "browser", Title = "Browser caches", Symbol = "globe", Safe = true,
                Detail = "Chrome, Edge, Brave, and Firefox page caches. Pages load a little slower once, then it's rebuilt.",
                Source = BrowserCaches },
        new() { Id = "dev", Title = "Developer caches", Symbol = "hammer", Safe = true,
                Detail = "npm, pip, NuGet, Yarn, and Gradle download caches. They download again when a project needs them.",
                Source = () => Existing(L("npm-cache"), R("npm-cache"), L("pip", "cache"), H(".nuget", "packages"), L("Yarn", "Cache"),
                                        H(".gradle", "caches"), L("NuGet", "v3-cache"), L("pnpm", "store")) },
        new() { Id = "crash", Title = "Crash dumps and error reports", Symbol = "exclamationmark.triangle", Safe = true,
                Detail = "Memory dumps and Windows Error Reporting files from apps that crashed.",
                Source = () => Children(L("CrashDumps")).Concat(Children(L("Microsoft", "Windows", "WER", "ReportArchive")))
                                                       .Concat(Children(L("Microsoft", "Windows", "WER", "ReportQueue"))) },
        new() { Id = "thumbs", Title = "Thumbnail cache", Symbol = "photo.on.rectangle", Safe = true,
                Detail = "Picture previews File Explorer saved. It rebuilds them as you browse.",
                Source = () => Children(L("Microsoft", "Windows", "Explorer")).Where(p => Path.GetFileName(p).StartsWith("thumbcache_") || Path.GetFileName(p).StartsWith("iconcache_")) },
        new() { Id = "appcache", Title = "App caches", Symbol = "square.stack.3d.up", Safe = true,
                Detail = "Caches from Teams, Discord, Slack, Spotify, VS Code, and other apps built on web tech.",
                Source = () => Existing(R("discord", "Cache"), R("discord", "Code Cache"), R("Slack", "Cache"), R("Slack", "Code Cache"),
                                        L("Spotify", "Data"), R("Code", "Cache"), R("Code", "CachedData"), R("Code", "CachedExtensionVSIXs"),
                                        L("Packages", "MSTeams_8wekyb3d8bbwe", "LocalCache", "Microsoft", "MSTeams", "EBWebView", "Default", "Cache"),
                                        R("Microsoft", "Teams", "Cache"), L("Microsoft", "Windows", "INetCache")) },
        new() { Id = "installers", Title = "Old installers in Downloads", Symbol = "shippingbox", Safe = false,
                Detail = "Setup files (.exe, .msi, .zip of apps) in Downloads older than a month. You've probably installed them.",
                Source = () => Children(Places.Downloads).Where(p => File.Exists(p) &&
                    new[] { ".exe", ".msi", ".msix", ".appx", ".iso" }.Contains(Path.GetExtension(p).ToLowerInvariant()) &&
                    File.GetLastWriteTime(p) < DateTime.Now.AddDays(-30)) },
        new() { Id = "downloads", Title = "Old, big downloads", Symbol = "arrow.down.circle", Safe = false,
                Detail = "Files over 100 MB in Downloads you haven't opened in three months.",
                Source = () => Children(Places.Downloads).Where(p => File.Exists(p) && new FileInfo(p).Length > 100_000_000 &&
                    File.GetLastAccessTime(p) < DateTime.Now.AddDays(-90)) },
        new() { Id = "updates", Title = "Windows Update leftovers", Symbol = "arrow.triangle.2.circlepath", Safe = false,
                Detail = "Delivery Optimization's shared update downloads. Windows fetches them again only if it needs them.",
                Source = () => Children(@"C:\Windows\SoftwareDistribution\Download").Concat(Children(@"C:\Windows\ServiceProfiles\NetworkService\AppData\Local\Microsoft\Windows\DeliveryOptimization\Cache")) },
        new() { Id = "trash", Title = "Recycle Bin", Symbol = "trash", Safe = false,
                Detail = "Everything you've deleted. Emptying it can't be undone.",
                Source = () => Array.Empty<string>() },
    };

    public static IEnumerable<CleanPart> Resolve(CleanTarget t)
    {
        foreach (var p in t.Source())
        {
            if (string.Equals(p.TrimEnd('\\'), Platform.Home.TrimEnd('\\'), StringComparison.OrdinalIgnoreCase)) continue;
            yield return new CleanPart(p, Path.GetFileName(p), 0);
        }
    }

    public static CleanTarget Measure(CleanTarget t)
    {
        if (t.Id == "trash")
        {
            t.Size = Platform.RecycleBinSize();
            t.Count = t.Size > 0 ? 1 : 0;
            return t;
        }
        var parts = Resolve(t).Take(2000).Select(p => p with { Size = FS.Size(p.Path, 100_000) }).Where(p => p.Size > 0).OrderByDescending(p => p.Size).ToList();
        t.Parts = parts;
        t.Size = parts.Sum(p => p.Size);
        t.Count = parts.Count;
        return t;
    }

    /// Caches are deleted outright (they're rebuilt); your own files go to the Recycle Bin.
    public static void Remove(string path)
    {
        var target = Targets().FirstOrDefault(t => t.Id != "trash" && Resolve(t).Any(p => string.Equals(p.Path, path, StringComparison.OrdinalIgnoreCase)));
        Remove(path, target is { Safe: true });
    }

    /// Caches (safe) are deleted; anything else goes to the Recycle Bin, so it can be put back.
    public static void Remove(string path, bool safe)
    {
        if (safe)
        {
            long gone = 0;
            if (Directory.Exists(path))
            {
                // delete what we can; a file in use stays
                foreach (var f in Directory.EnumerateFiles(path, "*", new EnumerationOptions { RecurseSubdirectories = true, IgnoreInaccessible = true }))
                    try { var n = new FileInfo(f).Length; File.Delete(f); gone += n; } catch { }
                try { Directory.Delete(path, true); } catch { }
            }
            else { gone = File.Exists(path) ? new FileInfo(path).Length : 0; File.Delete(path); }
            if (gone > 0) Tally.Deleted(gone);
        }
        else Platform.Recycle(path);
    }
}
