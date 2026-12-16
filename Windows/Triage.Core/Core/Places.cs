using System.Runtime.InteropServices;

namespace Triage;

public static class Places
{
    public static string Home => Platform.Home;

    public static string Downloads => Known(new Guid("374DE290-123F-4565-9164-39C4925E467B")) ?? Path.Combine(Home, "Downloads");
    public static string Desktop => Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);
    public static string Documents => Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments);
    public static string Pictures => Environment.GetFolderPath(Environment.SpecialFolder.MyPictures);
    public static string Videos => Environment.GetFolderPath(Environment.SpecialFolder.MyVideos);
    public static string Music => Environment.GetFolderPath(Environment.SpecialFolder.MyMusic);
    public static string Temp => Path.GetTempPath();
    public static string LocalAppData => Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
    public static string AppData => Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData);

    static string? Known(Guid id)
    {
        if (!Platform.Win) return null;
        try
        {
            if (SHGetKnownFolderPath(ref id, 0, IntPtr.Zero, out var p) != 0) return null;
            var s = Marshal.PtrToStringUni(p);
            Marshal.FreeCoTaskMem(p);
            return s;
        }
        catch { return null; }
    }

    [DllImport("shell32.dll")] static extern int SHGetKnownFolderPath(ref Guid id, uint flags, IntPtr token, out IntPtr path);
}

public static class FS
{
    /// Bytes on disk for a file or a whole folder (stops early on huge trees: it's an estimate for a UI).
    public static long Size(string p, int maxItems = 400_000)
    {
        try
        {
            if (File.Exists(p)) return new FileInfo(p).Length;
            if (!Directory.Exists(p)) return 0;
            long total = 0; var n = 0;
            var opts = new EnumerationOptions { RecurseSubdirectories = true, IgnoreInaccessible = true, AttributesToSkip = FileAttributes.ReparsePoint };
            foreach (var f in new DirectoryInfo(p).EnumerateFiles("*", opts))
            {
                total += f.Length;
                if (++n > maxItems) break;
            }
            return total;
        }
        catch { return 0; }
    }

    public static int Count(string p)
    {
        try
        {
            if (File.Exists(p)) return 1;
            var opts = new EnumerationOptions { RecurseSubdirectories = true, IgnoreInaccessible = true, AttributesToSkip = FileAttributes.ReparsePoint };
            return Directory.EnumerateFiles(p, "*", opts).Take(1_000_000).Count();
        }
        catch { return 0; }
    }

    public static void CopyDir(string src, string dest)
    {
        Directory.CreateDirectory(dest);
        foreach (var f in Directory.EnumerateFiles(src)) File.Copy(f, Path.Combine(dest, Path.GetFileName(f)));
        foreach (var d in Directory.EnumerateDirectories(src)) CopyDir(d, Path.Combine(dest, Path.GetFileName(d)));
    }
}
