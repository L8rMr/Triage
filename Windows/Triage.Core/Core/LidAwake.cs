using System.Diagnostics;
using System.Text.RegularExpressions;

namespace Triage;

/// Settings › Advanced › Stay reachable with the lid closed (while plugged in): Windows' own "When I close the lid"
/// setting, plugged-in column, set to Do nothing (on battery stays as it was). The value it replaced is kept, so
/// turning the switch off puts it back. Unlike the Mac this is a Windows setting, so it holds even when Triage is closed.
public static class LidAwake
{
    const string Sub = "SUB_BUTTONS", Setting = "LIDACTION";

    /// A laptop: Windows reports a battery.
    public static bool HasLid => GetSystemPowerStatus(out var s) && s.BatteryFlag != 128 && s.BatteryFlag != 255;

    [System.Runtime.InteropServices.StructLayout(System.Runtime.InteropServices.LayoutKind.Sequential)]
    struct PowerStatus { public byte ACLineStatus, BatteryFlag, BatteryLifePercent, SystemStatusFlag; public int BatteryLifeTime, BatteryFullLifeTime; }
    [System.Runtime.InteropServices.DllImport("kernel32.dll")]
    static extern bool GetSystemPowerStatus(out PowerStatus s);

    public static bool On => Store.Bool("lid.awake", false);

    /// The plugged-in lid action Windows has now (0 do nothing, 1 sleep, 2 hibernate, 3 shut down), or null.
    public static int? Current()
    {
        var o = Run($"/q SCHEME_CURRENT {Sub} {Setting}");
        var m = Regex.Match(o ?? "", @"Current AC Power Setting Index:\s*0x([0-9a-fA-F]+)");
        return m.Success ? Convert.ToInt32(m.Groups[1].Value, 16) : null;
    }

    public static string? Set(bool on)
    {
        if (on)
        {
            var was = Current();
            if (was is int w && w != 0) Store.Set("lid.was", (double)w);
            if (!Apply(0)) return "Windows didn't let Triage change the lid setting.";
            Store.Set("lid.awake", true);
            Remote.RemoteServer.Shared.Record("This PC", "Stay reachable with the lid closed: on (while plugged in)");
        }
        else
        {
            var back = (int)Store.Dbl("lid.was", 1);
            if (!Apply(back)) return "Windows didn't let Triage put the lid setting back.";
            Store.Set("lid.awake", false);
            Remote.RemoteServer.Shared.Record("This PC", "Stay reachable with the lid closed: off");
        }
        return null;
    }

    static bool Apply(int value) =>
        Run($"/setacvalueindex SCHEME_CURRENT {Sub} {Setting} {value}") != null && Run("/setactive SCHEME_CURRENT") != null && Current() == value;

    static string? Run(string args)
    {
        try
        {
            var p = Process.Start(new ProcessStartInfo("powercfg.exe", args) { RedirectStandardOutput = true, UseShellExecute = false, CreateNoWindow = true });
            if (p == null) return null;
            var o = p.StandardOutput.ReadToEnd();
            p.WaitForExit(5000);
            return p.ExitCode == 0 ? o : null;
        }
        catch { return null; }
    }
}
