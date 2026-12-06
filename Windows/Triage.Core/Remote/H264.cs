using System.Runtime.InteropServices;
using System.Threading.Tasks;

namespace Triage.Remote.Desktop;

/// Windows' own H.264 encoder (Media Foundation), set up for remote desktop: low latency, no B-frames, a keyframe on demand.
/// Output uses the Mac's wire format: "V", codec 0 (H.264), keyframe flag, [SPS/PPS on keyframes], 4-byte length-prefixed NAL units.
public sealed class H264Encoder : IDisposable
{
    readonly IMFTransform mft;
    readonly ICodecAPI? codec;
    readonly int w, h, fps;
    long frame;
    byte[]? sps, pps;
    readonly int outSize;
    static bool started;

    public H264Encoder(int width, int height, int fps, int bitrate)
    {
        w = width; h = height; this.fps = fps;
        if (!started) { Check(MFStartup(0x20070, 0)); started = true; }
        var clsid = new Guid("6ca50344-051a-4ded-9779-a43305165e35");     // Microsoft H.264 encoder MFT
        var iid = typeof(IMFTransform).GUID;
        Check(CoCreateInstance(ref clsid, IntPtr.Zero, 1, ref iid, out var obj));
        mft = (IMFTransform)obj;
        codec = obj as ICodecAPI;

        // rate control and latency have to be chosen before the media types are set
        if (codec != null)
        {
            SetCodec(G.LowLatency, Variant.Bool(true));
            SetCodec(G.RateControl, Variant.U4(0));          // CBR: steady over Wi-Fi and cellular
            SetCodec(G.MeanBitrate, Variant.U4((uint)bitrate));
            SetCodec(G.GopSize, Variant.U4((uint)(fps * 5)));
            SetCodec(G.BFrames, Variant.U4(0));
        }

        Check(MFCreateMediaType(out var outType));
        outType.SetGUID(G.MajorType, G.Video);
        outType.SetGUID(G.Subtype, G.H264);
        outType.SetUINT32(G.AvgBitrate, (uint)bitrate);
        outType.SetUINT64(G.FrameSize, ((ulong)(uint)w << 32) | (uint)h);
        outType.SetUINT64(G.FrameRate, ((ulong)(uint)fps << 32) | 1);
        outType.SetUINT64(G.PixelAspect, (1UL << 32) | 1);
        outType.SetUINT32(G.Interlace, 2);                 // progressive
        outType.SetUINT32(G.Profile, 77);                  // Main
        Check(mft.SetOutputType(0, outType, 0));

        Check(MFCreateMediaType(out var inType));
        inType.SetGUID(G.MajorType, G.Video);
        inType.SetGUID(G.Subtype, G.NV12);
        inType.SetUINT64(G.FrameSize, ((ulong)(uint)w << 32) | (uint)h);
        inType.SetUINT64(G.FrameRate, ((ulong)(uint)fps << 32) | 1);
        inType.SetUINT64(G.PixelAspect, (1UL << 32) | 1);
        inType.SetUINT32(G.Interlace, 2);
        Check(mft.SetInputType(0, inType, 0));

        if (codec != null) SetCodec(G.LowLatency, Variant.Bool(true));     // again, after the types: some versions reset it
        Check(mft.GetOutputStreamInfo(0, out var info));
        outSize = Math.Max(info.cbSize, w * h * 2);
        mft.ProcessMessage(0x10000000, IntPtr.Zero);     // BEGIN_STREAMING
        mft.ProcessMessage(0x10000003, IntPtr.Zero);     // START_OF_STREAM
    }

    void SetCodec(Guid g, Variant v)
    {
        try { codec!.SetValue(ref g, ref v); } catch { }
    }

    /// A new target bitrate mid-stream (the busy-link step-down). False when this encoder won't take it: then make a new one.
    public bool SetBitrate(int bitrate)
    {
        if (codec == null) return false;
        var g = G.MeanBitrate;
        var v = Variant.U4((uint)bitrate);
        try { return codec.SetValue(ref g, ref v) >= 0; } catch { return false; }
    }

    public IEnumerable<byte[]> Encode(byte[] bgra, int stride, bool key)
    {
        if (key && codec != null) SetCodec(G.ForceKey, Variant.U4(1));
        var nv12 = ToNV12(bgra, stride);
        Check(MFCreateMemoryBuffer(nv12.Length, out var buf));
        buf.Lock(out var p, out _, out _);
        Marshal.Copy(nv12, 0, p, nv12.Length);
        buf.Unlock();
        buf.SetCurrentLength(nv12.Length);
        Check(MFCreateSample(out var sample));
        sample.AddBuffer(buf);
        sample.SetSampleTime(frame * 10_000_000 / fps);
        sample.SetSampleDuration(10_000_000 / fps);
        frame++;
        Check(mft.ProcessInput(0, sample, 0));
        Marshal.ReleaseComObject(sample);
        Marshal.ReleaseComObject(buf);
        var outs = new List<byte[]>();
        while (true)
        {
            Check(MFCreateMemoryBuffer(outSize, out var ob));
            Check(MFCreateSample(out var os));
            os.AddBuffer(ob);
            // the raw IMFSample pointer of the encoder-side object (GetComInterfaceForObject would try to build a CCW)
            var unk = Marshal.GetIUnknownForObject(os);
            var sid = typeof(IMFSample).GUID;
            Marshal.QueryInterface(unk, ref sid, out var ptr);
            Marshal.Release(unk);
            var data = new[] { new OutputBuffer { dwStreamID = 0, pSample = ptr } };
            var hr = mft.ProcessOutput(0, 1, data, out _);
            Marshal.Release(ptr);
            if (data[0].pEvents != IntPtr.Zero) Marshal.Release(data[0].pEvents);
            if (hr == unchecked((int)0xC00D6D72)) { Marshal.ReleaseComObject(os); Marshal.ReleaseComObject(ob); break; }   // NEED_MORE_INPUT
            if (hr == unchecked((int)0xC00D6D61))                                                                        // STREAM_CHANGE: renegotiate
            {
                if (mft.GetOutputAvailableType(0, 0, out var t) == 0) mft.SetOutputType(0, t, 0);
                Marshal.ReleaseComObject(os); Marshal.ReleaseComObject(ob);
                continue;
            }
            Check(hr);
            ob.Lock(out var op, out _, out var len);
            var annexB = new byte[len];
            Marshal.Copy(op, annexB, 0, len);
            ob.Unlock();
            var clean = os.GetUINT32(G.CleanPoint, out var cp) == 0 && cp != 0;
            Marshal.ReleaseComObject(os);
            Marshal.ReleaseComObject(ob);
            if (Package(annexB, clean) is byte[] f) outs.Add(f);
        }
        return outs;
    }

    /// Annex B (start codes) → the Mac's wire frame.
    byte[]? Package(byte[] annexB, bool clean)
    {
        var nals = Split(annexB);
        var body = new MemoryStream();
        var key = clean;
        foreach (var n in nals)
        {
            if (n.Length == 0) continue;
            var type = n[0] & 0x1F;
            if (type == 7) { sps = n; key = true; continue; }
            if (type == 8) { pps = n; continue; }
            if (type == 9 || type == 6) continue;          // access unit delimiter, SEI
            if (type == 5) key = true;
            body.Write(new[] { (byte)(n.Length >> 24), (byte)(n.Length >> 16), (byte)(n.Length >> 8), (byte)n.Length });
            body.Write(n);
        }
        if (body.Length == 0) return null;
        var o = new MemoryStream();
        o.Write(new byte[] { 0x56, 0, (byte)(key ? 1 : 0) });
        if (key)
        {
            var sets = new[] { sps, pps }.Where(x => x != null).ToList();
            o.WriteByte((byte)sets.Count);
            foreach (var s in sets) { o.WriteByte((byte)(s!.Length >> 8)); o.WriteByte((byte)s.Length); o.Write(s); }
        }
        body.Position = 0;
        body.CopyTo(o);
        return o.ToArray();
    }

    static List<byte[]> Split(byte[] b)
    {
        var r = new List<byte[]>();
        var starts = new List<(int at, int len)>();
        for (var i = 0; i + 2 < b.Length; i++)
        {
            if (b[i] == 0 && b[i + 1] == 0)
            {
                if (b[i + 2] == 1) { starts.Add((i, 3)); i += 2; }
                else if (i + 3 < b.Length && b[i + 2] == 0 && b[i + 3] == 1) { starts.Add((i, 4)); i += 3; }
            }
        }
        if (starts.Count == 0) return new() { b };
        for (var k = 0; k < starts.Count; k++)
        {
            var from = starts[k].at + starts[k].len;
            var to = k + 1 < starts.Count ? starts[k + 1].at : b.Length;
            if (to > from) r.Add(b[from..to]);
        }
        return r;
    }

    /// BGRA → NV12 (BT.601, video range), rows in parallel.
    byte[] ToNV12(byte[] s, int stride)
    {
        var o = new byte[w * h * 3 / 2];
        var uvBase = w * h;
        Parallel.For(0, h / 2, row =>
        {
            for (var r2 = 0; r2 < 2; r2++)
            {
                var y = row * 2 + r2;
                var si = y * stride;
                var yi = y * w;
                for (var x = 0; x < w; x++, si += 4)
                {
                    int B = s[si], Gc = s[si + 1], R = s[si + 2];
                    o[yi + x] = (byte)(((66 * R + 129 * Gc + 25 * B + 128) >> 8) + 16);
                }
            }
            var s0 = row * 2 * stride;
            var s1 = s0 + stride;
            var ui = uvBase + row * w;
            for (var x = 0; x < w; x += 2)
            {
                var a = s0 + x * 4; var c = s1 + x * 4;
                int B = (s[a] + s[a + 4] + s[c] + s[c + 4]) >> 2;
                int Gc = (s[a + 1] + s[a + 5] + s[c + 1] + s[c + 5]) >> 2;
                int R = (s[a + 2] + s[a + 6] + s[c + 2] + s[c + 6]) >> 2;
                o[ui + x] = (byte)(((-38 * R - 74 * Gc + 112 * B + 128) >> 8) + 128);
                o[ui + x + 1] = (byte)(((112 * R - 94 * Gc - 18 * B + 128) >> 8) + 128);
            }
        });
        return o;
    }

    static void Check(int hr) { if (hr < 0) Marshal.ThrowExceptionForHR(hr); }

    public void Dispose()
    {
        try { mft.ProcessMessage(0x10000001, IntPtr.Zero); } catch { }   // END_STREAMING
        try { Marshal.ReleaseComObject(mft); } catch { }
    }

    static class G
    {
        public static Guid MajorType = new("48eba18e-f8c9-4687-bf11-0a74c9f96a8f");
        public static Guid Subtype = new("f7e34c9a-42e8-4714-b74b-cb29d72c35e5");
        public static Guid AvgBitrate = new("20332624-fb0d-4d9e-bd0d-cbf6786c102e");
        public static Guid FrameSize = new("1652c33d-d6b2-4012-b834-72030849a37d");
        public static Guid FrameRate = new("c459a2e8-3d2c-4e44-b132-fee5156c7bb0");
        public static Guid Interlace = new("e2724bb8-e676-4806-b4b2-a8d6efb44ccd");
        public static Guid Profile = new("ad76a80b-2d5c-4e0b-b375-64e520137036");
        public static Guid PixelAspect = new("c6376a1e-8d0a-4027-be45-6d9a0ad39bb6");
        public static Guid Video = new("73646976-0000-0010-8000-00AA00389B71");
        public static Guid H264 = new("34363248-0000-0010-8000-00AA00389B71");
        public static Guid NV12 = new("3231564E-0000-0010-8000-00AA00389B71");
        public static Guid CleanPoint = new("9cdf01d8-a0f0-43ba-b077-eaa06cbd728a");
        public static Guid LowLatency = new("9c27891a-ed7a-40e1-88e8-b22727a024ee");
        public static Guid RateControl = new("1c0608e9-370c-4710-8a58-cb6181c42423");
        public static Guid MeanBitrate = new("f7222374-2144-4815-b550-a37f8e12ee52");
        public static Guid GopSize = new("95f31b26-95a4-41aa-9303-246a7fc6eef1");
        public static Guid BFrames = new("8d390aac-dc5c-4200-b57f-814d04babab2");
        public static Guid ForceKey = new("398c1b98-8353-475a-9ef2-8f265d260345");
    }

    // MARK: COM

    [StructLayout(LayoutKind.Explicit, Size = 24)]
    struct Variant
    {
        [FieldOffset(0)] public ushort vt;
        [FieldOffset(8)] public uint u4;
        [FieldOffset(8)] public short b;
        public static Variant U4(uint v) => new() { vt = 19, u4 = v };
        public static Variant Bool(bool v) => new() { vt = 11, b = (short)(v ? -1 : 0) };
    }

    [StructLayout(LayoutKind.Sequential)]
    struct OutputBuffer { public uint dwStreamID; public IntPtr pSample; public uint dwStatus; public IntPtr pEvents; }

    [StructLayout(LayoutKind.Sequential)]
    struct OutputStreamInfo { public uint dwFlags; public int cbSize; public int cbAlignment; }

    [ComImport, Guid("bf94c121-5b05-4e6f-8000-ba598961414d"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMFTransform
    {
        [PreserveSig] int GetStreamLimits(out uint a, out uint b, out uint c, out uint d);
        [PreserveSig] int GetStreamCount(out uint i, out uint o);
        [PreserveSig] int GetStreamIDs(uint a, IntPtr b, uint c, IntPtr d);
        [PreserveSig] int GetInputStreamInfo(uint id, IntPtr info);
        [PreserveSig] int GetOutputStreamInfo(uint id, out OutputStreamInfo info);
        [PreserveSig] int GetAttributes(out IntPtr a);
        [PreserveSig] int GetInputStreamAttributes(uint id, out IntPtr a);
        [PreserveSig] int GetOutputStreamAttributes(uint id, out IntPtr a);
        [PreserveSig] int DeleteInputStream(uint id);
        [PreserveSig] int AddInputStreams(uint n, IntPtr ids);
        [PreserveSig] int GetInputAvailableType(uint id, uint idx, out IMFMediaType t);
        [PreserveSig] int GetOutputAvailableType(uint id, uint idx, out IMFMediaType t);
        [PreserveSig] int SetInputType(uint id, IMFMediaType t, uint flags);
        [PreserveSig] int SetOutputType(uint id, IMFMediaType t, uint flags);
        [PreserveSig] int GetInputCurrentType(uint id, out IMFMediaType t);
        [PreserveSig] int GetOutputCurrentType(uint id, out IMFMediaType t);
        [PreserveSig] int GetInputStatus(uint id, out uint flags);
        [PreserveSig] int GetOutputStatus(out uint flags);
        [PreserveSig] int SetOutputBounds(long lo, long hi);
        [PreserveSig] int ProcessEvent(uint id, IntPtr e);
        [PreserveSig] int ProcessMessage(uint msg, IntPtr param);
        [PreserveSig] int ProcessInput(uint id, IMFSample s, uint flags);
        [PreserveSig] int ProcessOutput(uint flags, uint count, [In, Out, MarshalAs(UnmanagedType.LPArray, SizeParamIndex = 1)] OutputBuffer[] buffers, out uint status);
    }

    [ComImport, Guid("44ae0fa8-ea31-4109-8d2e-4cae4997c555"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMFMediaType
    {
        // IMFAttributes
        [PreserveSig] int GetItem(ref Guid k, IntPtr v);
        [PreserveSig] int GetItemType(ref Guid k, out int t);
        [PreserveSig] int CompareItem(ref Guid k, IntPtr v, out bool r);
        [PreserveSig] int Compare(IntPtr a, int t, out bool r);
        [PreserveSig] int GetUINT32(ref Guid k, out uint v);
        [PreserveSig] int GetUINT64(ref Guid k, out ulong v);
        [PreserveSig] int GetDouble(ref Guid k, out double v);
        [PreserveSig] int GetGUID(ref Guid k, out Guid v);
        [PreserveSig] int GetStringLength(ref Guid k, out uint n);
        [PreserveSig] int GetString(ref Guid k, IntPtr s, uint n, out uint l);
        [PreserveSig] int GetAllocatedString(ref Guid k, out IntPtr s, out uint l);
        [PreserveSig] int GetBlobSize(ref Guid k, out uint n);
        [PreserveSig] int GetBlob(ref Guid k, IntPtr b, uint n, out uint l);
        [PreserveSig] int GetAllocatedBlob(ref Guid k, out IntPtr b, out uint l);
        [PreserveSig] int GetUnknown(ref Guid k, ref Guid iid, out IntPtr o);
        [PreserveSig] int SetItem(ref Guid k, IntPtr v);
        [PreserveSig] int DeleteItem(ref Guid k);
        [PreserveSig] int DeleteAllItems();
        [PreserveSig] int SetUINT32(ref Guid k, uint v);
        [PreserveSig] int SetUINT64(ref Guid k, ulong v);
        [PreserveSig] int SetDouble(ref Guid k, double v);
        [PreserveSig] int SetGUID(ref Guid k, ref Guid v);
        [PreserveSig] int SetString(ref Guid k, [MarshalAs(UnmanagedType.LPWStr)] string v);
        [PreserveSig] int SetBlob(ref Guid k, byte[] b, uint n);
        [PreserveSig] int SetUnknown(ref Guid k, IntPtr u);
        [PreserveSig] int LockStore();
        [PreserveSig] int UnlockStore();
        [PreserveSig] int GetCount(out uint n);
        [PreserveSig] int GetItemByIndex(uint i, out Guid k, IntPtr v);
        [PreserveSig] int CopyAllItems(IntPtr dest);
        // IMFMediaType
        [PreserveSig] int GetMajorType(out Guid g);
        [PreserveSig] int IsCompressedFormat(out bool c);
        [PreserveSig] int IsEqual(IntPtr t, out uint f);
        [PreserveSig] int GetRepresentation(Guid g, out IntPtr r);
        [PreserveSig] int FreeRepresentation(Guid g, IntPtr r);
    }

    [ComImport, Guid("c40a00f2-b93a-4d80-ae8c-5a1c634f58e4"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMFSample
    {
        [PreserveSig] int GetItem(ref Guid k, IntPtr v);
        [PreserveSig] int GetItemType(ref Guid k, out int t);
        [PreserveSig] int CompareItem(ref Guid k, IntPtr v, out bool r);
        [PreserveSig] int Compare(IntPtr a, int t, out bool r);
        [PreserveSig] int GetUINT32(ref Guid k, out uint v);
        [PreserveSig] int GetUINT64(ref Guid k, out ulong v);
        [PreserveSig] int GetDouble(ref Guid k, out double v);
        [PreserveSig] int GetGUID(ref Guid k, out Guid v);
        [PreserveSig] int GetStringLength(ref Guid k, out uint n);
        [PreserveSig] int GetString(ref Guid k, IntPtr s, uint n, out uint l);
        [PreserveSig] int GetAllocatedString(ref Guid k, out IntPtr s, out uint l);
        [PreserveSig] int GetBlobSize(ref Guid k, out uint n);
        [PreserveSig] int GetBlob(ref Guid k, IntPtr b, uint n, out uint l);
        [PreserveSig] int GetAllocatedBlob(ref Guid k, out IntPtr b, out uint l);
        [PreserveSig] int GetUnknown(ref Guid k, ref Guid iid, out IntPtr o);
        [PreserveSig] int SetItem(ref Guid k, IntPtr v);
        [PreserveSig] int DeleteItem(ref Guid k);
        [PreserveSig] int DeleteAllItems();
        [PreserveSig] int SetUINT32(ref Guid k, uint v);
        [PreserveSig] int SetUINT64(ref Guid k, ulong v);
        [PreserveSig] int SetDouble(ref Guid k, double v);
        [PreserveSig] int SetGUID(ref Guid k, ref Guid v);
        [PreserveSig] int SetString(ref Guid k, [MarshalAs(UnmanagedType.LPWStr)] string v);
        [PreserveSig] int SetBlob(ref Guid k, byte[] b, uint n);
        [PreserveSig] int SetUnknown(ref Guid k, IntPtr u);
        [PreserveSig] int LockStore();
        [PreserveSig] int UnlockStore();
        [PreserveSig] int GetCount(out uint n);
        [PreserveSig] int GetItemByIndex(uint i, out Guid k, IntPtr v);
        [PreserveSig] int CopyAllItems(IntPtr dest);
        // IMFSample
        [PreserveSig] int GetSampleFlags(out uint f);
        [PreserveSig] int SetSampleFlags(uint f);
        [PreserveSig] int GetSampleTime(out long t);
        [PreserveSig] int SetSampleTime(long t);
        [PreserveSig] int GetSampleDuration(out long d);
        [PreserveSig] int SetSampleDuration(long d);
        [PreserveSig] int GetBufferCount(out uint n);
        [PreserveSig] int GetBufferByIndex(uint i, out IMFMediaBuffer b);
        [PreserveSig] int ConvertToContiguousBuffer(out IMFMediaBuffer b);
        [PreserveSig] int AddBuffer(IMFMediaBuffer b);
        [PreserveSig] int RemoveBufferByIndex(uint i);
        [PreserveSig] int RemoveAllBuffers();
        [PreserveSig] int GetTotalLength(out uint n);
        [PreserveSig] int CopyToBuffer(IMFMediaBuffer b);
    }

    [ComImport, Guid("045FA593-8799-42b8-BC8D-8968C6453507"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMFMediaBuffer
    {
        [PreserveSig] int Lock(out IntPtr p, out int max, out int cur);
        [PreserveSig] int Unlock();
        [PreserveSig] int GetCurrentLength(out int n);
        [PreserveSig] int SetCurrentLength(int n);
        [PreserveSig] int GetMaxLength(out int n);
    }

    [ComImport, Guid("901db4c7-31ce-41a2-85dc-8fa0bf41b8da"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface ICodecAPI
    {
        [PreserveSig] int IsSupported(ref Guid api);
        [PreserveSig] int IsModifiable(ref Guid api);
        [PreserveSig] int GetParameterRange(ref Guid api, IntPtr a, IntPtr b, IntPtr c);
        [PreserveSig] int GetParameterValues(ref Guid api, IntPtr a, IntPtr b);
        [PreserveSig] int GetDefaultValue(ref Guid api, IntPtr v);
        [PreserveSig] int GetValue(ref Guid api, IntPtr v);
        [PreserveSig] int SetValue(ref Guid api, ref Variant v);
    }

    [DllImport("mfplat.dll")] static extern int MFStartup(uint version, uint flags);
    [DllImport("mfplat.dll")] static extern int MFCreateMediaType(out IMFMediaType t);
    [DllImport("mfplat.dll")] static extern int MFCreateSample(out IMFSample s);
    [DllImport("mfplat.dll")] static extern int MFCreateMemoryBuffer(int max, out IMFMediaBuffer b);
    [DllImport("ole32.dll")] static extern int CoCreateInstance(ref Guid clsid, IntPtr outer, uint ctx, ref Guid iid, [MarshalAs(UnmanagedType.IUnknown)] out object o);
}
