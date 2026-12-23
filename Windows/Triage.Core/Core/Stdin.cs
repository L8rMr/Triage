using System.Runtime.InteropServices;
using System.Text;

namespace Triage;

/// What another program hands Triage.exe to read. Git Bash (what Claude Code runs its hooks in) leaves the pipe in a mode
/// where "nothing yet" looks just like "that was all", so an ordinary read can come back empty. This waits for the real end.
public static class Stdin
{
    public static string? Read(int seconds = 10)
    {
        if (!Console.IsInputRedirected) return null;
        if (!OperatingSystem.IsWindows()) return Console.In.ReadToEnd();
        var h = GetStdHandle(-10); if (h == IntPtr.Zero || h == -1) return null;
        uint wait = 0; SetNamedPipeHandleState(h, ref wait, IntPtr.Zero, IntPtr.Zero);      // no harm when it isn't a pipe
        var ms = new MemoryStream(); var b = new byte[16384]; var until = DateTime.UtcNow.AddSeconds(seconds);
        while (ms.Length < 8_000_000)
        {
            if (ReadFile(h, b, b.Length, out var n, IntPtr.Zero)) { if (n == 0) break; ms.Write(b, 0, n); continue; }
            if (Marshal.GetLastWin32Error() != 232 || DateTime.UtcNow > until) break;       // ERROR_NO_DATA: nothing yet
            Thread.Sleep(10);
        }
        return new UTF8Encoding(false).GetString(ms.ToArray()).TrimStart('\uFEFF');
    }

    [DllImport("kernel32.dll")] static extern IntPtr GetStdHandle(int which);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool ReadFile(IntPtr h, byte[] b, int n, out int read, IntPtr o);
    [DllImport("kernel32.dll")] static extern bool SetNamedPipeHandleState(IntPtr h, ref uint mode, IntPtr a, IntPtr c);
}
