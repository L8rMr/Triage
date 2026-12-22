namespace Triage;

public sealed record Factor(string Id, string Channel, string Label, double Stress, string Reading, string? Cause, string Color);

/// Every vital sign turned into one stress level, then a heart rate and a health score (same formula as the Mac).
public sealed class HeartReading
{
    public List<Factor> Factors = new();
    public double Stress;

    public double Bpm => 54 + 126 * Stress;
    public int Health => (int)Math.Round((1 - Stress) * 100);

    public string Status => Stress switch
    {
        < 0.2 => "Resting",
        < 0.45 => "Active",
        < 0.65 => "Working hard",
        < 0.85 => "Strained",
        _ => "Critical",
    };

    /// "good" / "net" / "warn": which theme color the trace uses.
    public string ColorKey => Stress < 0.45 ? "good" : Stress < 0.85 ? "net" : "warn";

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
            if (d == null) return "Normal sinus rhythm. Nothing is straining your PC.";
            return d.Id switch
            {
                "cpu" => $"Tachycardia: {d.Cause ?? "something"} is working the processor hard.",
                "mem" => "High pressure: memory is tight" + (d.Cause != null ? $", and {d.Cause} is the biggest user." : "."),
                "thermal" => $"Running a fever: the processor is {d.Reading.ToLowerInvariant()}. Expect it to slow itself down.",
                "disk" => "Low oxygen: the system drive is nearly full, which slows Windows and blocks updates.",
                "battery" => $"Low energy: {d.Reading}. Plug in soon.",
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
