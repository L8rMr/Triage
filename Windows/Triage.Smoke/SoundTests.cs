using Triage.Remote;

namespace Triage;

/// The sound packets. The phones and the Mac run the same cases with the same numbers.
public static class SoundTests
{
    /// A made-up tune every platform can make exactly: whole numbers only.
    public static short[] Tune(int frames)
    {
        var o = new short[frames * 2]; uint x = 12345;
        for (var i = 0; i < frames; i++)
        {
            x = unchecked(x * 1103515245 + 12345);
            int saw = i * 601 % 48_000 - 24_000, sq = i / 55 % 2 == 0 ? 9000 : -9000, noise = (int)(x >> 16 & 1023) - 512;
            o[i * 2] = (short)(saw / 2 + noise); o[i * 2 + 1] = (short)(sq + noise / 2);
        }
        return o;
    }
    public static uint Sum(IEnumerable<byte> b) { uint h = 2166136261; foreach (var x in b) h = unchecked((h ^ x) * 16777619); return h; }
    static double Err(short[] a, short[] b) { double e = 0, s = 0; for (var i = 0; i < a.Length; i++) { e += Math.Pow(a[i] - b[i], 2); s += Math.Pow(a[i], 2); } return 10 * Math.Log10(s / Math.Max(e, 1)); }

    public static int Run()
    {
        var bad = 0;
        void Check(bool ok, string what) { Console.WriteLine($"{(ok ? "ok  " : "FAIL")} sound: {what}"); if (!ok) bad++; }
        var tune = Tune(9600); var sent = new List<byte[]>(); var s = new SoundSender(sent.Add);
        for (var i = 0; i < tune.Length; i += 700) s.Feed(tune.AsSpan(i, Math.Min(700, tune.Length - i)));      // uneven pieces, as a computer hands them over
        Check(sent.Count == 10 && sent.All(p => p.Length == 970), "200 ms is ten packets of 970 bytes (about 400 kbps)");
        var sum = Sum(sent.SelectMany(p => p)); Check(sum == Vector, $"packets are the same as on every other platform: {sum}");
        var back = sent.SelectMany(p => SoundCodec.Open(p)!.Value.pcm).ToArray();
        Check(Sum(back.SelectMany(v => new[] { (byte)(v >> 8), (byte)v })) == Decoded, $"and open the same: {Sum(back.SelectMany(v => new[] { (byte)(v >> 8), (byte)v }))}");
        // a steady note, the way it'd be heard
        var note = new short[96_000]; for (var i = 0; i < 48_000; i++) note[i * 2] = note[i * 2 + 1] = (short)(12_000 * Math.Sin(i * 2 * Math.PI * 440 / 48_000));
        sent.Clear(); s = new SoundSender(sent.Add); s.Feed(note); back = sent.SelectMany(p => SoundCodec.Open(p)!.Value.pcm).ToArray();
        Check(Err(note, back) > 30, $"a clean note stays clean: {Err(note, back):0} dB");
        // one packet lost: everything after is exactly right
        Check(SoundCodec.Open(sent[20])!.Value.pcm.SequenceEqual(back.Skip(20 * 1920).Take(1920)) && SoundCodec.Open(sent[20])!.Value.seq == 20, "any packet opens by itself");
        // quiet costs nothing, and the last of a sound gets out
        sent.Clear(); s = new SoundSender(sent.Add); s.Feed(new short[96_000]); for (var i = 0; i < 50; i++) s.Quiet();
        Check(sent.Count == 0, "an idle computer sends nothing");
        s.Feed(note.AsSpan(0, 960)); for (var i = 0; i < 100; i++) s.Quiet();
        Check(sent.Count == 1 + SoundSender.Tail, $"a 10 ms click: itself, then 300 ms of quiet ({sent.Count} packets)");
        var q = new SoundQueue(); var ear = new short[1920]; var heard = false;
        for (var i = 0; i < 40; i++) { if (i < sent.Count) q.Add(SoundCodec.Open(sent[i])!.Value.pcm); q.Take(ear); heard |= ear.Any(v => Math.Abs((int)v) > 3000); }
        Check(heard && !q.Playing, "the click is heard, then it's quiet");
        q = new(); var part = new short[1920]; Array.Fill(part, (short)1000);
        for (var i = 0; i < 4; i++) q.Add(part); q.Take(ear); Check(ear.All(v => v == 0), "80 ms isn't enough to start");
        q.Add(part); q.Take(ear); Check(ear.All(v => v == 1000) && q.Playing, "100 ms is");
        for (var i = 0; i < 40; i++) q.Add(part); Check(q.Have <= SoundQueue.Most, $"after a stall it skips ahead instead of falling behind ({q.Have / 48} ms in hand)");
        for (var i = 0; i < 40; i++) q.Take(ear); Check(!q.Playing && ear.All(v => v == 0), "runs dry quietly");
        var r = new Random(7); var junk = new byte[2000]; var threw = false;
        for (var i = 0; i < 20_000; i++) { r.NextBytes(junk); if (i % 2 == 0) { junk[0] = 0x41; junk[1] = 1; } try { SoundCodec.Open(junk.AsSpan(0, r.Next(2000))); } catch { threw = true; } }
        Check(!threw && SoundCodec.Open(new byte[0]) == null && SoundCodec.Open(new byte[] { 0x46, 1, 2 }) == null, "junk doesn't break it");
        return bad;
    }
    // MARK: a real note through a real (or pretend) sound card

    [System.Runtime.InteropServices.DllImport("winmm.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode)] static extern bool PlaySound(string? file, IntPtr mod, uint flags);
    /// Loops until Hush. 44,100 mono on purpose: nothing about it matches what's sent.
    public static void Play(double hz)
    {
        var f = Path.Combine(Path.GetTempPath(), "triage-note.wav"); const int rate = 44_100;
        using (var w = new BinaryWriter(File.Create(f)))
        {
            w.Write("RIFF"u8); w.Write(36 + rate * 2); w.Write("WAVEfmt "u8); w.Write(16); w.Write((short)1); w.Write((short)1); w.Write(rate); w.Write(rate * 2); w.Write((short)2); w.Write((short)16); w.Write("data"u8); w.Write(rate * 2);
            for (var i = 0; i < rate; i++) w.Write((short)(12_000 * Math.Sin(i * 2 * Math.PI * hz / rate)));
        }
        if (!PlaySound(f, IntPtr.Zero, 0x20000 | 1 | 8)) Console.WriteLine("FAIL sound: Windows wouldn't play the note");
    }
    public static void Hush() => PlaySound(null, IntPtr.Zero, 0);

    /// How high (from how often it crosses the middle) and how loud the left side is.
    public static (double hz, double level) Pitch(short[] pcm)
    {
        var n = pcm.Length / 2; if (n < 100) return (0, 0);
        int first = -1, last = 0, turns = 0; double sum = 0; var low = false;
        for (var i = 0; i < n; i++)
        {
            int v = pcm[i * 2]; sum += (double)v * v;
            if (v < -500) low = true; else if (v > 500 && low) { low = false; if (first < 0) first = i; else turns++; last = i; }
        }
        return (turns == 0 ? 0 : turns * 48_000.0 / (last - first), Math.Sqrt(sum / n));
    }

    public const uint Vector = 2572533139, Decoded = 1033201173;
}
