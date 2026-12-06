namespace Triage.Remote.Desktop;

/// Adaptive bitrate for the screen stream. Once a second it looks at what the link did: frames dropped because too
/// many were still on the wire, and how long sends took. A backed-up link (the PC downloading, a busy uplink) cuts the
/// bitrate 40% (not under 1 Mbps), and if it's still backed up the next second, the frame rate too (not under 15).
/// After 3 clean seconds it steps back up 15% at a time toward what the phone asked for. Same rules as the Mac's.
/// Pure: the caller hands in the clock, so the Smoke test can drive it.
public sealed class RateControl
{
    public const int FloorBitrate = 1_000_000, FloorFps = 15;
    public const double SlowSendMs = 150;       // a send that takes longer than this means the socket's buffer is full

    public int MaxBitrate { get; }
    public int MaxFps { get; }
    public int Bitrate { get; private set; }
    public int Fps { get; private set; }
    /// 0…1: where the bitrate stands between the floor and what was asked for (JPEG scales its quality by this).
    public double Level => MaxBitrate <= FloorBitrate ? 1 : Math.Clamp((double)(Bitrate - FloorBitrate) / (MaxBitrate - FloorBitrate), 0, 1);

    readonly object gate = new();
    int drops;
    double slowest, windowStart = double.NaN, cleanFor;
    bool lastCongested;

    public RateControl(int bitrate, int fps)
    {
        MaxBitrate = Math.Max(bitrate, 100_000);
        MaxFps = Math.Max(fps, 1);
        Bitrate = MaxBitrate;
        Fps = MaxFps;
    }

    /// A frame left (ms = how long the send took).
    public void Sent(double ms) { lock (gate) if (ms > slowest) slowest = ms; }

    /// A frame was dropped: the link still held too many.
    public void Dropped() { lock (gate) drops++; }

    /// Call every frame with the time in seconds. True when Bitrate or Fps changed.
    public bool Tick(double now)
    {
        lock (gate)
        {
            if (double.IsNaN(windowStart)) { windowStart = now; return false; }
            var span = now - windowStart;
            if (span < 1.0) return false;
            var congested = drops > 0 || slowest > SlowSendMs;
            drops = 0; slowest = 0;
            windowStart = now;
            int b = Bitrate, f = Fps;
            int minBitrate = Math.Min(FloorBitrate, MaxBitrate), minFps = Math.Min(FloorFps, MaxFps);
            if (congested)
            {
                cleanFor = 0;
                Bitrate = Math.Max(minBitrate, (int)((long)Bitrate * 3 / 5));
                // still backed up a second after a cut (or nothing left to cut): fewer frames too
                if (lastCongested || b == minBitrate) Fps = Math.Max(minFps, Fps * 3 / 4);
            }
            else
            {
                cleanFor += span;
                if (cleanFor >= 3.0 && (Bitrate < MaxBitrate || Fps < MaxFps))
                {
                    cleanFor = 0;
                    Bitrate = (int)Math.Min(MaxBitrate, ((long)Bitrate * 115 + 99) / 100);
                    Fps = Math.Min(MaxFps, (Fps * 115 + 99) / 100);
                }
            }
            lastCongested = congested;
            return b != Bitrate || f != Fps;
        }
    }
}
