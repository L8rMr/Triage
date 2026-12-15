using System;
using System.Diagnostics;
using System.Net.NetworkInformation;
using System.Threading;
using System.Threading.Tasks;

namespace Triage.App;

/// Keeps the iPhone able to reach this PC without anyone clicking "Open the ports".
///
/// What kept breaking it: when Windows' "allow this app?" prompt for Triage is dismissed (it often appears behind other
/// windows, and again after updates), Windows adds a Block rule for Triage, and a Block rule beats Triage's Allow rules.
/// Triage checks its own firewall rules (reading them needs no admin) at start, when the network changes and every
/// 10 minutes. If something's off it starts the "Triage Network Repair" task the installer set up once, which runs as
/// SYSTEM and fixes only Triage's own rules. No prompt, ever. It never touches the network's Public/Private setting.
public static class NetworkRepair
{
    public const string TaskName = "Triage Network Repair";
    /// What the last check found, for Settings (null until the first check).
    public static string? Last { get; private set; }
    public static event Action? Changed;

    static int running;
    static Timer? timer;
    static DateTime lastRepair = DateTime.MinValue;

    public static void Start()
    {
        timer = new Timer(_ => _ = CheckAsync(), null, TimeSpan.FromSeconds(6), TimeSpan.FromMinutes(10));
        var debounce = new Timer(_ => _ = CheckAsync());
        NetworkChange.NetworkAddressChanged += (_, _) => debounce.Change(TimeSpan.FromSeconds(4), Timeout.InfiniteTimeSpan);
    }

    /// Counts Windows' inbound Block rules for Triage.exe and Triage's own Allow rules.
    const string Probe =
        "$b = @(Get-NetFirewallApplicationFilter | Where-Object { $_.Program -like '*\\Triage.exe' } | Get-NetFirewallRule | " +
        "Where-Object { $_.Action -eq 'Block' -and $_.Direction -eq 'Inbound' -and $_.Enabled -eq 'True' }).Count; " +
        "$b += @(Get-NetFirewallRule -DisplayName 'Triage*' -ErrorAction SilentlyContinue | Where-Object { $_.Action -eq 'Block' -and $_.Enabled -eq 'True' }).Count; " +
        "$a = @(Get-NetFirewallRule -DisplayName 'Triage' -ErrorAction SilentlyContinue | Where-Object { $_.Action -eq 'Allow' -and $_.Enabled -eq 'True' }).Count; " +
        "Write-Output \"$b,$a\"";

    public static Task CheckAsync() => Task.Run(() =>
    {
        if (Interlocked.Exchange(ref running, 1) == 1) return;
        try
        {
            var r = Platform.PowerShell(Probe, 30_000).Trim().Split(',');
            if (r.Length != 2 || !int.TryParse(r[0], out var blocks) || !int.TryParse(r[1], out var allows)) return;   // couldn't read: leave it
            Triage.Remote.AwayCheck.FirewallOk = blocks == 0 && allows >= 4;
            if (blocks == 0 && allows >= 4) { Note("Firewall: Triage is allowed in."); return; }
            if (DateTime.UtcNow - lastRepair < TimeSpan.FromMinutes(2)) return;   // don't loop if the repair can't help
            lastRepair = DateTime.UtcNow;
            var why = blocks > 0 ? "Windows had blocked Triage" : "Triage's firewall rules were missing";
            Note(RunTask() ? $"Firewall: {why}. Fixed it automatically." : $"Firewall: {why}. Use Open the ports below (Windows asks once).");
        }
        catch { }
        finally { running = 0; }
    });

    /// Starts the repair task (no prompt). False when it isn't there (installed before this existed) or won't start.
    public static bool RunTask()
    {
        try
        {
            using var p = Process.Start(new ProcessStartInfo("schtasks.exe", $"/Run /TN \"{TaskName}\"") { CreateNoWindow = true, UseShellExecute = false });
            if (p == null || !p.WaitForExit(15_000) || p.ExitCode != 0) return false;
            Thread.Sleep(6000);          // it takes a few seconds; the next check confirms it
            return true;
        }
        catch { return false; }
    }

    static void Note(string s) { Last = s; Changed?.Invoke(); }
}
