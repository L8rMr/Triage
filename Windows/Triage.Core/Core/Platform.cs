using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;
using Microsoft.Win32;

namespace Triage;

/// The bits of Windows Triage needs that .NET doesn't wrap: power, clipboard, Recycle Bin, Explorer, machine facts.
public static partial class Platform
{
    public static bool Win => OperatingSystem.IsWindows();

    public static string ComputerName
    {
        get
        {
            var custom = Store.Str("computer.name");
            if (!string.IsNullOrWhiteSpace(custom)) return custom;
            // the DNS host name keeps the case the person typed; NetBIOS's MachineName is all capitals
            try { var h = System.Net.Dns.GetHostName(); if (!string.IsNullOrWhiteSpace(h)) return h; } catch { }
            return Environment.MachineName.Length > 0 ? Environment.MachineName : "PC";
        }
    }

    public static string Home => Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
    public static string UserName => Environment.UserName;

    public static string FullUserName
    {
        get
        {
            if (!Win) return UserName;
            try
            {
                var sb = new StringBuilder(256);
                uint n = 256;
                if (GetUserNameEx(3, sb, ref n) && sb.Length > 0) return sb.ToString();       // NameDisplay
            }
            catch { }
            return UserName;
        }
    }

    // MARK: Machine facts

    public static string OSName
    {
        get
        {
            if (!Win) return RuntimeInformation.OSDescription;
            try
            {
                using var k = Registry.LocalMachine.OpenSubKey(@"SOFTWARE\Microsoft\Windows NT\CurrentVersion");
                var product = k?.GetValue("ProductName") as string ?? "Windows";
                var build = Environment.OSVersion.Version.Build;
                if (build >= 22000) product = product.Replace("Windows 10", "Windows 11");
                var disp = k?.GetValue("DisplayVersion") as string;
                return disp == null ? product : $"{product} {disp}";
            }
            catch { return "Windows"; }
        }
    }

    static string? cpuName, model;

    public static string Chip
    {
        get
        {
            if (cpuName != null) return cpuName;
            try
            {
                if (Win)
                {
                    using var k = Registry.LocalMachine.OpenSubKey(@"HARDWARE\DESCRIPTION\System\CentralProcessor\0");
                    cpuName = (k?.GetValue("ProcessorNameString") as string)?.Trim();
                }
                else if (File.Exists("/proc/cpuinfo"))
                    cpuName = File.ReadLines("/proc/cpuinfo").FirstOrDefault(l => l.StartsWith("model name"))?.Split(':', 2)[1].Trim();
            }
            catch { }
            return cpuName ??= "Processor";
        }
    }

    public static string Model
    {
        get
        {
            if (model != null) return model;
            try
            {
                if (Win)
                {
                    using var k = Registry.LocalMachine.OpenSubKey(@"HARDWARE\DESCRIPTION\System\BIOS");
                    var maker = (k?.GetValue("SystemManufacturer") as string)?.Trim();
                    var prod = (k?.GetValue("SystemProductName") as string)?.Trim();
                    var junk = new[] { "To be filled by O.E.M.", "System Product Name", "Default string", "" };
                    if (prod != null && !junk.Contains(prod)) model = maker != null && !junk.Contains(maker) && !prod.StartsWith(maker) ? $"{maker} {prod}" : prod;
                    else
                    {
                        var board = (k?.GetValue("BaseBoardProduct") as string)?.Trim();
                        var bmaker = (k?.GetValue("BaseBoardManufacturer") as string)?.Trim();
                        if (board != null && !junk.Contains(board)) model = $"{bmaker} {board}".Trim();
                    }
                }
            }
            catch { }
            return model ??= "PC";
        }
    }

    public static double Uptime => Environment.TickCount64 / 1000.0;
    public static double BootTime => Time.Now - Uptime;

    /// When Windows was installed on this PC.
    public static double? SetupDate
    {
        get
        {
            if (!Win) return null;
            try
            {
                using var k = Registry.LocalMachine.OpenSubKey(@"SOFTWARE\Microsoft\Windows NT\CurrentVersion");
                if (k?.GetValue("InstallDate") is int secs && secs > 0) return (uint)secs;
            }
            catch { }
            return null;
        }
    }

    public static ulong PhysicalMemory
    {
        get
        {
            if (Win)
            {
                var m = new MEMORYSTATUSEX { dwLength = (uint)Marshal.SizeOf<MEMORYSTATUSEX>() };
                if (GlobalMemoryStatusEx(ref m)) return m.ullTotalPhys;
            }
            return (ulong)GC.GetGCMemoryInfo().TotalAvailableMemoryBytes;
        }
    }

    // MARK: Power

    static Thread? awakeThread;
    static volatile uint awakeFlags;
    const uint ES_CONTINUOUS = 0x80000000, ES_SYSTEM_REQUIRED = 0x1, ES_DISPLAY_REQUIRED = 0x2;
    static bool systemHeld, displayHeld;

    /// SetThreadExecutionState belongs to a thread: one long-lived thread holds whatever we need.
    static void Hold()
    {
        if (!Win) return;
        awakeFlags = ES_CONTINUOUS | (systemHeld ? ES_SYSTEM_REQUIRED : 0) | (displayHeld ? ES_DISPLAY_REQUIRED : 0);
        if (awakeThread != null) return;
        awakeThread = new Thread(() =>
        {
            uint last = 0;
            while (true)
            {
                var f = awakeFlags;
                if (f != last) { SetThreadExecutionState(f); last = f; }
                // the display flag needs a nudge now and then to keep a sleeping screen awake
                if ((f & ES_DISPLAY_REQUIRED) != 0) SetThreadExecutionState(f);
                Thread.Sleep(10_000);
            }
        }) { IsBackground = true, Name = "Triage keep awake" };
        awakeThread.Start();
    }

    public static bool KeepSystemAwake(bool on) { systemHeld = on; Hold(); return on; }

    /// Wake a sleeping display and keep it on while a phone watches it.
    public static void HoldDisplay(bool on)
    {
        displayHeld = on;
        Hold();
        if (on && Win)
        {
            // a tiny mouse nudge wakes a monitor that's already off
            var inp = new INPUT[] { new() { type = 0, mi = new MOUSEINPUT { dx = 0, dy = 0, dwFlags = 0x0001 } } };
            SendInput(1, inp, Marshal.SizeOf<INPUT>());
        }
    }

    public static void SleepPC()
    {
        if (Win) SetSuspendState(false, false, false);
    }

    public static void DisplayOff()
    {
        if (Win) SendMessage((IntPtr)0xFFFF, 0x0112, (IntPtr)0xF170, (IntPtr)2);   // WM_SYSCOMMAND, SC_MONITORPOWER, off
    }

    // MARK: Shell

    public static void Open(string path)
    {
        try { Process.Start(new ProcessStartInfo(path) { UseShellExecute = true }); } catch (Exception e) { throw new RemoteError(e.Message); }
    }

    public static void Reveal(string path)
    {
        if (Win) Process.Start(new ProcessStartInfo("explorer.exe", $"/select,\"{path}\"") { UseShellExecute = true });
    }

    /// To the Recycle Bin (undoable), never a hard delete.
    public static void Recycle(string path) => Tally.Deleted(Bin(path));
    /// Undoing something Triage made (a copy, a zip): the same, but it isn't you deleting anything.
    public static void Unmake(string path) => Bin(path);

    static long Bin(string path)
    {
        long size;
        try { size = File.Exists(path) ? new FileInfo(path).Length : FS.Size(path, 200_000); } catch { size = 0; }
        if (!Win)
        {
            var bin = Path.Combine(Store.Dir, "RecycleBin");
            Directory.CreateDirectory(bin);
            var dest = Path.Combine(bin, Path.GetFileName(path) + "-" + Guid.NewGuid().ToString("N")[..6]);
            if (Directory.Exists(path)) Directory.Move(path, dest); else File.Move(path, dest);
            return size;
        }
        // The Shell's quiet delete destroys outright what the Recycle Bin can't take (a USB stick, a network share,
        // something bigger than the bin), with no warning. Triage never hard-deletes, so it says no instead.
        var full = Path.GetFullPath(path);
        var root = Path.GetPathRoot(full) ?? "";
        DriveInfo? drive = null;
        try { if (root.Length > 0 && !root.StartsWith(@"\\")) drive = new DriveInfo(root); } catch { }
        if (drive == null || drive.DriveType != DriveType.Fixed)
            throw new IOException("That drive has no Recycle Bin (a USB, network, or removable drive), so Triage left it alone. Delete it on the PC if you mean to.");
        // Windows' default Recycle Bin holds about 5% of the drive: anything bigger would be destroyed, not recycled
        if (drive.TotalSize > 0 && size > drive.TotalSize / 20)
            throw new IOException($"It's too big for the Recycle Bin ({size / 1_073_741_824.0:0.#} GB), so Windows would delete it for good. Triage left it alone: delete it on the PC if you mean to.");
        var op = new SHFILEOPSTRUCT
        {
            wFunc = 3,                                     // FO_DELETE
            pFrom = full + "\0\0",
            fFlags = 0x0040 | 0x0010 | 0x0004 | 0x0400,    // ALLOWUNDO | NOCONFIRMATION | SILENT | NOERRORUI
        };
        var r = SHFileOperation(ref op);
        if (r != 0 || op.fAnyOperationsAborted) throw new IOException($"Couldn't move it to the Recycle Bin (error {r})");
        return size;
    }

    public static void EmptyRecycleBin()
    {
        if (!Win) return;
        var before = RecycleBinSize(); SHEmptyRecycleBin(IntPtr.Zero, null, 0x1 | 0x2 | 0x4);
        Tally.Count("space.emptied", Math.Max(0, before - RecycleBinSize()));
    }

    public static long RecycleBinSize()
    {
        if (!Win) return 0;
        var info = new SHQUERYRBINFO { cbSize = Marshal.SizeOf<SHQUERYRBINFO>() };
        return SHQueryRecycleBin(null, ref info) == 0 ? info.i64Size : 0;
    }

    // MARK: Clipboard (Win32: works from any thread)

    public static string? ClipboardText()
    {
        if (!Win) return fakeClip;
        for (var i = 0; i < 5; i++)
        {
            if (OpenClipboard(IntPtr.Zero))
            {
                try
                {
                    var h = GetClipboardData(13);                // CF_UNICODETEXT
                    if (h == IntPtr.Zero) return null;
                    var p = GlobalLock(h);
                    try { return p == IntPtr.Zero ? null : Marshal.PtrToStringUni(p); }
                    finally { GlobalUnlock(h); }
                }
                finally { CloseClipboard(); }
            }
            Thread.Sleep(15);
        }
        return null;
    }

    static string? fakeClip;

    /// The app that copied asked for it to stay out of clipboard managers, history and cloud sync (password managers do):
    /// ExcludeClipboardContentFromMonitorProcessing present, or CanIncludeInClipboardHistory / CanUploadToCloudClipboard = 0.
    public static bool ClipboardIsPrivate()
    {
        if (!Win) return false;
        if (IsClipboardFormatAvailable(RegisterClipboardFormat("ExcludeClipboardContentFromMonitorProcessing"))) return true;
        foreach (var name in new[] { "CanIncludeInClipboardHistory", "CanUploadToCloudClipboard" })
        {
            var f = RegisterClipboardFormat(name);
            if (f == 0 || !IsClipboardFormatAvailable(f)) continue;
            for (var i = 0; i < 5; i++)
            {
                if (!OpenClipboard(IntPtr.Zero)) { Thread.Sleep(15); continue; }
                try
                {
                    var h = GetClipboardData(f);
                    if (h == IntPtr.Zero) return true;              // there but unreadable: play safe
                    var p = GlobalLock(h);
                    try { if (p == IntPtr.Zero || Marshal.ReadInt32(p) == 0) return true; }
                    finally { GlobalUnlock(h); }
                }
                finally { CloseClipboard(); }
                break;
            }
        }
        return false;
    }

    public static void SetClipboardText(string text)
    {
        if (!Win) { fakeClip = text; return; }
        for (var i = 0; i < 10; i++)
        {
            if (OpenClipboard(IntPtr.Zero))
            {
                try
                {
                    EmptyClipboard();
                    var bytes = (text.Length + 1) * 2;
                    var h = GlobalAlloc(0x0002, (UIntPtr)bytes);        // GMEM_MOVEABLE
                    var p = GlobalLock(h);
                    Marshal.Copy(text.ToCharArray(), 0, p, text.Length);
                    Marshal.WriteInt16(p, text.Length * 2, 0);
                    GlobalUnlock(h);
                    SetClipboardData(13, h);
                }
                finally { CloseClipboard(); }
                return;
            }
            Thread.Sleep(20);
        }
    }

    public static uint ClipboardSequence => Win ? GetClipboardSequenceNumber() : 0;

    public static string Tilde(string p) => p.StartsWith(Home, StringComparison.OrdinalIgnoreCase) ? "~" + p[Home.Length..] : p;

    /// Runs a command line tool and returns its standard output (empty on failure).
    public static string Run(string exe, string args, int timeoutMs = 15_000)
    {
        try
        {
            using var p = Process.Start(new ProcessStartInfo(exe, args)
            {
                RedirectStandardOutput = true, RedirectStandardError = true, UseShellExecute = false, CreateNoWindow = true,
                StandardOutputEncoding = Encoding.UTF8,
            });
            if (p == null) return "";
            var t = p.StandardOutput.ReadToEndAsync();
            if (!p.WaitForExit(timeoutMs)) { try { p.Kill(true); } catch { } return ""; }
            return t.Result;
        }
        catch { return ""; }
    }

    public static string PowerShell(string script, int timeoutMs = 20_000) =>
        Run("powershell.exe", "-NoProfile -NonInteractive -ExecutionPolicy Bypass -Command \"" + script.Replace("\"", "\\\"") + "\"", timeoutMs);

    // MARK: P/Invoke

    [StructLayout(LayoutKind.Sequential)]
    public struct MEMORYSTATUSEX
    {
        public uint dwLength, dwMemoryLoad;
        public ulong ullTotalPhys, ullAvailPhys, ullTotalPageFile, ullAvailPageFile, ullTotalVirtual, ullAvailVirtual, ullAvailExtendedVirtual;
    }

    [DllImport("kernel32.dll")] public static extern bool GlobalMemoryStatusEx(ref MEMORYSTATUSEX m);
    [DllImport("kernel32.dll")] static extern uint SetThreadExecutionState(uint f);
    [DllImport("powrprof.dll")] static extern bool SetSuspendState(bool hibernate, bool force, bool wakeup);
    [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, uint msg, IntPtr w, IntPtr l);
    [DllImport("secur32.dll", CharSet = CharSet.Unicode)] static extern bool GetUserNameEx(int format, StringBuilder name, ref uint size);

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct SHFILEOPSTRUCT
    {
        public IntPtr hwnd;
        public uint wFunc;
        public string pFrom;
        public string? pTo;
        public ushort fFlags;
        public bool fAnyOperationsAborted;
        public IntPtr hNameMappings;
        public string? lpszProgressTitle;
    }

    [DllImport("shell32.dll", CharSet = CharSet.Unicode)] static extern int SHFileOperation(ref SHFILEOPSTRUCT op);
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)] static extern int SHEmptyRecycleBin(IntPtr h, string? root, uint flags);

    [StructLayout(LayoutKind.Sequential, Pack = 4)]
    struct SHQUERYRBINFO { public int cbSize; public long i64Size; public long i64NumItems; }
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)] static extern int SHQueryRecycleBin(string? root, ref SHQUERYRBINFO info);

    [DllImport("user32.dll", SetLastError = true)] static extern bool OpenClipboard(IntPtr h);
    [DllImport("user32.dll")] static extern bool CloseClipboard();
    [DllImport("user32.dll")] static extern bool EmptyClipboard();
    [DllImport("user32.dll")] static extern IntPtr GetClipboardData(uint fmt);
    [DllImport("user32.dll")] static extern IntPtr SetClipboardData(uint fmt, IntPtr h);
    [DllImport("user32.dll")] static extern uint GetClipboardSequenceNumber();
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern uint RegisterClipboardFormat(string name);
    [DllImport("user32.dll")] static extern bool IsClipboardFormatAvailable(uint fmt);
    [DllImport("kernel32.dll")] static extern IntPtr GlobalLock(IntPtr h);
    [DllImport("kernel32.dll")] static extern bool GlobalUnlock(IntPtr h);
    [DllImport("kernel32.dll")] static extern IntPtr GlobalAlloc(uint flags, UIntPtr bytes);

    [StructLayout(LayoutKind.Sequential)]
    public struct MOUSEINPUT { public int dx, dy; public uint mouseData, dwFlags, time; public IntPtr dwExtraInfo; }
    [StructLayout(LayoutKind.Sequential)]
    public struct KEYBDINPUT { public ushort wVk, wScan; public uint dwFlags, time; public IntPtr dwExtraInfo; }
    [StructLayout(LayoutKind.Explicit)]
    public struct INPUT
    {
        [FieldOffset(0)] public uint type;
        [FieldOffset(8)] public MOUSEINPUT mi;
        [FieldOffset(8)] public KEYBDINPUT ki;
    }
    [DllImport("user32.dll", SetLastError = true)] public static extern uint SendInput(uint n, INPUT[] inputs, int size);
}
