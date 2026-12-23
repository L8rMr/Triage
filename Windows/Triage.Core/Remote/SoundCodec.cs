namespace Triage.Remote;

// The computer's sound on the phone, the pure half. 48,000 stereo samples a second, squeezed 4 to 1 (IMA ADPCM: simple,
// quick, no license, and the same few lines on all four platforms), in packets of 20 ms. Every packet carries what's
// needed to start from it, so a lost one is a tick, not a broken stream. Mac and iPhone: Sources/Triage/SoundCodec.swift.
// Android: core/sound/SoundCodec.kt. The same test numbers are in all three: change them together.
//
// A packet: 'A', 1, sequence (2 bytes), then for left and right the last value (2 bytes) and step (1), then one byte per
// moment, left in the low half. Big-endian.

public static class SoundCodec
{
    public const int Rate = 48_000, Frames = 960, Header = 10;
    static readonly int[] Steps =
    {
        7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97, 107, 118, 130, 143, 157, 173, 190, 209, 230, 253, 279, 307,
        337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358, 5894,
        6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767,
    };
    static readonly int[] Moves = { -1, -1, -1, -1, 2, 4, 6, 8 };

    public struct Voice { public int Last, Step; }

    static void Take(ref Voice v, int code)
    {
        var step = Steps[v.Step];
        var d = step >> 3;
        if ((code & 4) != 0) d += step;
        if ((code & 2) != 0) d += step >> 1;
        if ((code & 1) != 0) d += step >> 2;
        v.Last = Math.Clamp(v.Last + ((code & 8) != 0 ? -d : d), -32768, 32767);
        v.Step = Math.Clamp(v.Step + Moves[code & 7], 0, 88);
    }

    static int Code(ref Voice v, int s)
    {
        var d = s - v.Last; var step = Steps[v.Step]; var c = 0;
        if (d < 0) { c = 8; d = -d; }
        if (d >= step) { c |= 4; d -= step; }
        if (d >= step >> 1) { c |= 2; d -= step >> 1; }
        if (d >= step >> 2) c |= 1;
        Take(ref v, c);
        return c;
    }

    /// `pcm`: left, right, left, right…
    public static byte[] Pack(ReadOnlySpan<short> pcm, ushort seq, ref Voice l, ref Voice r)
    {
        var n = pcm.Length / 2; var o = new byte[Header + n];
        o[0] = 0x41; o[1] = 1; o[2] = (byte)(seq >> 8); o[3] = (byte)seq;
        o[4] = (byte)(l.Last >> 8); o[5] = (byte)l.Last; o[6] = (byte)l.Step;
        o[7] = (byte)(r.Last >> 8); o[8] = (byte)r.Last; o[9] = (byte)r.Step;
        for (var i = 0; i < n; i++) { var a = Code(ref l, pcm[i * 2]); o[Header + i] = (byte)(a | Code(ref r, pcm[i * 2 + 1]) << 4); }
        return o;
    }

    /// Null for anything that isn't one of these packets.
    public static (ushort seq, short[] pcm)? Open(ReadOnlySpan<byte> p)
    {
        if (p.Length <= Header || p.Length > Header + 4800 || p[0] != 0x41 || p[1] != 1 || p[6] > 88 || p[9] > 88) return null;
        var l = new Voice { Last = (short)(p[4] << 8 | p[5]), Step = p[6] }; var r = new Voice { Last = (short)(p[7] << 8 | p[8]), Step = p[9] };
        var o = new short[(p.Length - Header) * 2];
        for (var i = Header; i < p.Length; i++) { Take(ref l, p[i] & 15); Take(ref r, p[i] >> 4); o[(i - Header) * 2] = (short)l.Last; o[(i - Header) * 2 + 1] = (short)r.Last; }
        return ((ushort)(p[2] << 8 | p[3]), o);
    }
}

/// Cuts sound into packets, and stops sending once it's been quiet for a moment (so an idle computer sends nothing).
public sealed class SoundSender
{
    readonly Action<byte[]> send;
    readonly short[] hold = new short[SoundCodec.Frames * 2];
    int n, still = Tail + 1; ushort seq; SoundCodec.Voice l, r;
    /// Quiet still sent after the last sound (300 ms), so a short beep gets out of the phone's buffer.
    public const int Tail = 15;
    public SoundSender(Action<byte[]> send) { this.send = send; }

    public void Feed(ReadOnlySpan<short> pcm)
    {
        while (pcm.Length > 0)
        {
            var c = Math.Min(pcm.Length, hold.Length - n);
            pcm[..c].CopyTo(hold.AsSpan(n)); n += c; pcm = pcm[c..];
            if (n == hold.Length) Out();
        }
    }

    /// Nothing is playing (Windows hands over nothing at all then): the same as a stretch of quiet.
    public void Quiet() { if (still <= Tail || n > 0) { Array.Clear(hold, n, hold.Length - n); Out(); } }

    void Out()
    {
        n = 0;
        var loud = false; foreach (var s in hold) if (s is > 2 or < -2) { loud = true; break; }
        still = loud ? 0 : Math.Min(still + 1, Tail + 1);
        if (still <= Tail) send(SoundCodec.Pack(hold, seq++, ref l, ref r));
    }
}

/// What the phone plays from: a little sound kept in hand, so a late packet isn't heard. (Phones have their own copy; this
/// one is for the build's tests.) Counts are moments (left and right together).
public sealed class SoundQueue
{
    readonly Queue<short> q = new();
    public bool Playing { get; private set; }
    public int Have => q.Count / 2;
    /// Start once there's 100 ms; past 300 ms, skip ahead to 100 ms so sound never falls behind the picture.
    public const int Start = 4800, Most = 14_400;

    public void Add(short[] pcm)
    {
        foreach (var s in pcm) q.Enqueue(s);
        if (Have > Most) while (Have > Start) { q.Dequeue(); q.Dequeue(); }
        if (Have >= Start) Playing = true;
    }

    public void Take(Span<short> to)
    {
        to.Clear();
        if (!Playing) return;
        var c = Math.Min(to.Length, q.Count);
        for (var i = 0; i < c; i++) to[i] = q.Dequeue();
        if (c < to.Length) Playing = false;
    }
    public void Clear() { q.Clear(); Playing = false; }
}
