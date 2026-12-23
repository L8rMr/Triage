using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;

namespace Triage.Remote;

/// The command lines of whatever started this program, nearest first: how `triage ask` tells `codex exec` (a script,
/// nobody there) from Codex in a terminal.
public static class Ancestry
{
    public static string Above(int most = 5)
    {
        var o = new StringBuilder();
        try
        {
            var pid = Environment.ProcessId;
            for (var i = 0; i < most; i++)
            {
                var (parent, _) = Look(pid);
                if (parent <= 4) break;
                var line = Look(parent).line;
                // only an agent's own line counts: the shell it was started from may say anything
                if (line.Contains("codex", StringComparison.OrdinalIgnoreCase) && !line.Contains(" ask --from") && !line.Contains("triage-ask", StringComparison.OrdinalIgnoreCase)) o.AppendLine(line);
                if (Shared(line)) break;
                pid = parent;
            }
        }
        catch { }
        return o.ToString();
    }

    /// Ends when one of the programs waiting on this one does: Escape in the agent ends its shell, not what the shell ran.
    public static Task HungUp(int most = 3)
    {
        var up = new List<Process>();
        try
        {
            var pid = Environment.ProcessId;
            for (var i = 0; i < most; i++) { pid = Look(pid).parent; if (pid <= 4) break; up.Add(Process.GetProcessById(pid)); if (Shared(Look(pid).line)) break; }
        }
        catch { }
        return up.Count == 0 ? new TaskCompletionSource().Task : Task.WhenAny(up.Select(p => p.WaitForExitAsync()));
    }

    /// Codex works in a server of its own that every window shares. Whichever window or script happened to start it says
    /// nothing about this one, so looking stops there.
    public static bool Shared(string line) => System.Text.RegularExpressions.Regex.IsMatch(line, @"codex(\.exe)?""?\s+app-server\b", System.Text.RegularExpressions.RegexOptions.IgnoreCase);

    static (int parent, string line) Look(int pid)
    {
        var h = OpenProcess(0x1000, false, pid);          // PROCESS_QUERY_LIMITED_INFORMATION
        if (h == IntPtr.Zero) return (0, "");
        try
        {
            var b = new byte[48];
            var parent = NtQueryInformationProcess(h, 0, b, b.Length, out _) == 0 ? (int)BitConverter.ToInt64(b, 40) : 0;
            var c = new byte[65536];
            var line = "";
            if (NtQueryInformationProcess(h, 60, c, c.Length, out _) == 0)      // the command line: a UNICODE_STRING, then its text
                line = Encoding.Unicode.GetString(c, 16, Math.Min(BitConverter.ToUInt16(c, 0), c.Length - 16));
            return (parent, line);
        }
        finally { CloseHandle(h); }
    }

    [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint access, bool inherit, int pid);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
    [DllImport("ntdll.dll")] static extern int NtQueryInformationProcess(IntPtr h, int what, byte[] into, int size, out int got);
}
