namespace Triage;

public sealed record Factor(string Id, string Channel, string Label, double Stress, string Reading, string? Cause, string Color);

/// The words for a heart rate, the only ones anywhere in the app: under 100 Calm, 100 to 139 Busy, 140 and up Working hard.
public static class BpmWord
{
    /// 0 calm, 1 busy, 2 working hard. Rounded first, so the word always fits the number beside it.
    public static int Level(double bpm) => Math.Round(bpm) switch { < 100 => 0, < 140 => 1, _ => 2 };
    public static string Of(double bpm) => Level(bpm) switch { 0 => "Calm", 1 => "Busy", _ => "Working hard" };
}

/// Every vital sign turned into one stress level, then a heart rate and a health score (same formula as the Mac).
public sealed class HeartReading
{
    public List<Factor> Factors = new();
    public double Stress;

    public double Bpm => 54 + 126 * Stress;
    public int Health => (int)Math.Round((1 - Stress) * 100);

    public string Status => BpmWord.Of(Bpm);

    /// "good" / "net" / "warn": which theme color the trace uses.
    public string ColorKey => BpmWord.Level(Bpm) switch { 0 => "good", 1 => "net", _ => "warn" };

    public Factor? Driver
    {
        get
        {
            var top = Factors.OrderByDescending(f => f.Stress).FirstOrDefault();
            return top != null && top.Stress > 0.3 ? top : null;
        }
    }

    public string Diagnosis
    {
        get
        {
            var d = Driver;
            if (d == null) return "Nothing is working hard.";
            return d.Id switch
            {
                "cpu" => $"{d.Cause ?? "Something"} is working the processor hard.",
                "mem" => "Memory is tight" + (d.Cause != null ? $", and {d.Cause} is the biggest user." : "."),
                "thermal" => $"The processor is {d.Reading.ToLowerInvariant()}. Expect it to slow itself down.",
                "disk" => "The main drive is nearly full, which slows Windows and blocks updates.",
                "battery" => $"The battery is low, {d.Reading}. Plug in soon.",
                _ => d.Label,
            };
        }
    }
}

public static class Cardiologist
{
    static double Clamp(double v) => Math.Min(Math.Max(v, 0), 1);

    public static HeartReading Read(SystemSnapshot s, List<AppUsage> apps)
    {
        apps = apps.Where(a => !a.Processes.Any(p => p.Pid == Environment.ProcessId)).ToList();     // never blame Triage itself
        var topCPU = apps.Where(a => !a.IsSystem).OrderByDescending(a => a.Cpu).FirstOrDefault();
        var topMem = apps.Where(a => !a.IsSystem).OrderByDescending(a => a.Memory).FirstOrDefault();

        var cpu = Clamp(s.Cpu / 100);

        var pressure = s.PressureLevel >= 4 ? 1 : s.PressureLevel >= 2 ? 0.7 : 0;
        var fullness = Clamp((s.MemFraction - 0.6) / 0.4) * 0.6;
        var swap = Clamp(s.SwapUsed / 8_589_934_592.0) * 0.5;
        var mem = Math.Max(pressure, Math.Min(fullness + swap, 1));
        var pressureWord = s.PressureLevel >= 4 ? "critical" : s.PressureLevel >= 2 ? "warning" : "normal";

        var (thermal, thermalWord) = s.Thermal switch { 1 => (0.4, "Warm"), 2 => (0.8, "Hot"), 3 => (1.0, "Critical"), _ => (0.0, "Cool") };

        var disk = Clamp((s.DiskUsedFraction - 0.80) / 0.17);
        var freePct = (1 - s.DiskUsedFraction) * 100;

        var batt = 0.0;
        var battReading = "On power";
        if (s.Battery is { } b)
        {
            if (!b.OnAC && b.Percent < 25) batt = Clamp((25 - b.Percent) / 20);
            if (b.Health is double h && h < 80) batt = Math.Max(batt, Clamp((80 - h) / 30) * 0.6);
            battReading = $"{(int)b.Percent}% {(b.Charging ? "charging" : b.OnAC ? "plugged in" : "on battery")}" + (b.Health is double hh ? $" · health {(int)hh}%" : "");
        }

        var factors = new List<Factor>
        {
            new("cpu", "HR", "Processor", cpu, Fmt.Pct(s.Cpu), topCPU?.Name, "good"),
            new("mem", "BP", "Memory", mem, $"{Fmt.Pct(s.MemFraction * 100)} used · pressure {pressureWord}", topMem?.Name, "warn"),
            new("thermal", "TEMP", "Heat", thermal, thermalWord, null, "heat"),
            new("disk", "SpO₂", "Disk space", disk, $"{(int)freePct}% free · {Fmt.Bytes(s.DiskFree)}", null, "cpu"),
            new("battery", "PWR", "Battery", batt, battReading, null, "mem"),
        };
        var peak = factors.Max(f => f.Stress);
        var weighted = cpu * 0.35 + mem * 0.25 + thermal * 0.2 + disk * 0.1 + batt * 0.1;
        return new HeartReading { Factors = factors, Stress = Clamp(peak * 0.65 + weighted * 0.35) };
    }
}

public static class Fmt
{
    public static string Pct(double v) => v < 10 ? $"{v:0.0}%" : $"{v:0}%";

    /// Same style as macOS's ByteCountFormatter (.file): 1 KB = 1000 bytes.
    public static string Bytes(double b)
    {
        var a = Math.Abs(b);
        if (a < 1000) return $"{b:0} bytes";
        string[] u = { "KB", "MB", "GB", "TB", "PB" };
        var i = -1;
        while (a >= 1000 && i < u.Length - 1) { a /= 1000; b /= 1000; i++; }
        return a >= 100 ? $"{b:0} {u[i]}" : a >= 10 ? $"{b:0.#} {u[i]}" : $"{b:0.##} {u[i]}";
    }

    /// A round amount of space for a headline: "268 GB", "11.8 GB", "640 MB".
    public static string Gb(double b) => b >= 1e12 ? $"{b / 1e12:0.##} TB" : b >= 99.95e9 ? $"{b / 1e9:0} GB" : b >= 0.95e9 ? $"{b / 1e9:0.0} GB" : b >= 1e6 ? $"{b / 1e6:0} MB" : Bytes(b);

    /// A round amount of memory (1 GB = 1024 MB): "23 GB", "4.2 GB", "890 MB".
    public static string Ram(double b) { var g = b / 1073741824; return g >= 10 ? $"{g:0} GB" : g >= 0.95 ? $"{g:0.#} GB" : $"{b / 1048576:0} MB"; }

    /// Memory, counted like Task Manager does (1 GB = 1024 MB): a 16 GB PC says about 16 GB, not 17.
    public static string Mem(double b)
    {
        string[] u = { "KB", "MB", "GB", "TB" };
        var x = b / 1024; var i = 0;
        while (Math.Abs(x) >= 1024 && i < u.Length - 1) { x /= 1024; i++; }
        return Math.Abs(x) >= 100 || i == 0 ? $"{x:0} {u[i]}" : Math.Abs(x) >= 10 ? $"{x:0.#} {u[i]}" : $"{x:0.##} {u[i]}";
    }

    public static string Span(double seconds)
    {
        var d = (int)(seconds / 86_400); var h = (int)(seconds % 86_400 / 3600); var m = (int)(seconds % 3600 / 60);
        if (d > 0) return $"{d}d {h}h";
        if (h > 0) return $"{h}h {m}m";
        return $"{m}m";
    }

    public static string Rate(double bytesPerSec) => Bytes(bytesPerSec) + "/s";
}
