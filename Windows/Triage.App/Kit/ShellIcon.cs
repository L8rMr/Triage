using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;

namespace Triage.App;

/// Windows remembers a program's picture by where it's kept, and goes on showing the old one after an update. So each new icon is
/// kept under a new name (Triage-2.ico, beside Triage.exe), and the shortcuts already made, the taskbar's too, are pointed at it.
/// Once per icon. The installer does the shortcuts that belong to everyone.
public static class ShellIcon
{
    /// One more with every new icon, here and in installer.iss.
    public const int Number = 2;

    public static void Refresh()
    {
        if (Flavor.IsStore || (int)Store.Dbl("icon.shown", 1) == Number) return;
        var exe = Environment.ProcessPath; if (exe == null) return;
        var ico = Path.Combine(Path.GetDirectoryName(exe)!, $"Triage-{Number}.ico"); if (!File.Exists(ico)) return;
        var t = new Thread(() =>
        {
            Point(exe, ico,
                Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), @"Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar"),
                Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), Environment.GetFolderPath(Environment.SpecialFolder.Programs));
            SHChangeNotify(0x08000000, 0, null, IntPtr.Zero);       // SHCNE_ASSOCCHANGED: draw every icon again
            Store.Set("icon.shown", Number);
        }) { IsBackground = true };
        t.SetApartmentState(ApartmentState.STA); t.Start();
    }

    /// Every shortcut to this program in these folders gets the new picture. Anything else about it, and any other shortcut, stays.
    internal static int Point(string exe, string ico, params string[] folders)
    {
        var n = 0;
        try
        {
            var type = Type.GetTypeFromProgID("WScript.Shell"); if (type == null) return 0;
            dynamic shell = Activator.CreateInstance(type)!;
            foreach (var f in folders)
            {
                if (!Directory.Exists(f)) continue;
                foreach (var lnk in Directory.EnumerateFiles(f, "*.lnk"))
                    try
                    {
                        dynamic s = shell.CreateShortcut(lnk);
                        if (!string.Equals((string)s.TargetPath, exe, StringComparison.OrdinalIgnoreCase)) continue;
                        s.IconLocation = ico + ",0"; s.Save(); n++;
                        SHChangeNotify(0x2000, 0x0005, lnk, IntPtr.Zero);       // SHCNE_UPDATEITEM, by path
                    }
                    catch { }      // one that can't be read or written stays as it is
            }
        }
        catch { }
        return n;
    }

    [DllImport("shell32.dll", CharSet = CharSet.Unicode)] static extern void SHChangeNotify(int what, uint how, string? item, IntPtr other);
}
