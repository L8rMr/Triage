using System.Runtime.InteropServices;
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

    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IEnum { [PreserveSig] int All(int f, int m, out IntPtr c); [PreserveSig] int Default(int f, int r, out IDevice d); }
    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IDevice { [PreserveSig] int Activate(ref Guid iid, int ctx, IntPtr p, [MarshalAs(UnmanagedType.IUnknown)] out object o); }
    [ComImport, Guid("1CB9AD4C-DBFA-4c32-B178-C2F568A703B2"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IClient
    {
        [PreserveSig] int Initialize(int share, uint flags, long buffer, long period, [MarshalAs(UnmanagedType.LPArray)] short[] format, IntPtr session); [PreserveSig] int Size(out uint n); [PreserveSig] int Latency(out long t); [PreserveSig] int Waiting(out uint n);
        [PreserveSig] int Supported(int s, IntPtr f, out IntPtr c); [PreserveSig] int Mix(out IntPtr f); [PreserveSig] int Period(out long a, out long b); [PreserveSig] int Start(); [PreserveSig] int Stop(); [PreserveSig] int Reset(); [PreserveSig] int Event(IntPtr h);
        [PreserveSig] int GetService(ref Guid iid, [MarshalAs(UnmanagedType.IUnknown)] out object o);
    }
    [ComImport, Guid("F294ACFC-3146-4483-A7BF-ADDCA7C260E2"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IRender { [PreserveSig] int GetBuffer(uint n, out IntPtr p); [PreserveSig] int ReleaseBuffer(uint n, uint flags); }

    static volatile bool playing; public static long Played;
    /// Plays until Hush, to whatever Windows calls the default output. 44,100 mono on purpose: nothing about it matches what's sent.
    public static void Play(double hz)
    {
        playing = true;
        new Thread(() =>
        {
            try
            {
                void Ok(int hr) { if (hr < 0) throw new COMException($"0x{hr:X8}", hr); }
                const int rate = 44_100;
                Ok(((IEnum)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("BCDE0395-E52F-467C-8E3D-C4579291692E"))!)!).Default(0, 1, out var d));
                var g = typeof(IClient).GUID; Ok(d.Activate(ref g, 23, IntPtr.Zero, out var o)); var c = (IClient)o;
                Ok(c.Initialize(0, 0x88000000, 2_000_000, 0, new short[] { 1, 1, unchecked((short)rate), 0, unchecked((short)(rate * 2)), (rate * 2) >> 16, 2, 16, 0 }, IntPtr.Zero));
                g = typeof(IRender).GUID; Ok(c.GetService(ref g, out o)); var r = (IRender)o; Ok(c.Size(out var size)); long at = 0; var started = false;
                while (playing)
                {
                    Ok(c.Waiting(out var w)); var n = size - w;
                    if (n > 0) { Ok(r.GetBuffer(n, out var p)); for (var i = 0; i < n; i++) Marshal.WriteInt16(p, i * 2, (short)(12_000 * Math.Sin(at++ * 2 * Math.PI * hz / rate))); Ok(r.ReleaseBuffer(n, 0)); Played += n; }
                    if (!started) { started = true; Ok(c.Start()); }
                    Thread.Sleep(20);
                }
                c.Stop();
            }
            catch (Exception e) { Console.WriteLine("FAIL sound: Windows wouldn't play the note: " + e.Message); }
        }) { IsBackground = true }.Start();
    }
    public static void Hush() => playing = false;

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
