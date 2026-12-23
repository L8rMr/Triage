using System.Runtime.InteropServices;
using System.Runtime.Versioning;

namespace Triage.Remote;

/// The PC's sound during remote desktop: whatever Windows is playing, taken from the output device itself ("loopback"),
/// so it's heard on the phone even with the PC's speakers off. Follows the PC when you plug in headphones. Never the
/// microphone. Mac: Sources/Triage/SoundShare.swift.
public sealed class SoundShare
{
    public static readonly SoundShare Shared = new();
    readonly object gate = new();
    CancellationTokenSource? run;
    public Guid? Owner { get; private set; }
    public string? Problem { get; private set; }
    /// For the sound test: moments Windows has handed over, and the loudest of them.
    public long Moments; public int Loudest;
    const string QuietKey = "sound.quieted";

    /// Starts for one phone (whoever had it before loses it). Answers why not, or null.
    public string? Start(Guid owner, Action<byte[]> send)
    {
        if (!OperatingSystem.IsWindows()) return "Only on Windows";
        lock (gate)
        {
            run?.Cancel();
            var c = run = new CancellationTokenSource();
            Owner = owner; Problem = null;
            var up = new ManualResetEventSlim();
            var t = new Thread(() => { if (OperatingSystem.IsWindows()) Loop(send, c.Token, up); }) { IsBackground = true, Name = "Triage sound", Priority = ThreadPriority.AboveNormal };
            t.SetApartmentState(ApartmentState.MTA);
            t.Start();
            up.Wait(2500);
            return Problem;      // it keeps trying on its own: a PC with nothing to play through may get headphones
        }
    }

    public void Stop(Guid? owner)
    {
        lock (gate) { if (owner != null && owner != Owner) return; run?.Cancel(); run = null; Owner = null; }
        Quiet(false);
    }

    /// The PC's own speakers off while the phone plays. Put back when it stops, and at the next start if Triage was cut off.
    public bool Quiet(bool on)
    {
        if (!OperatingSystem.IsWindows()) return false;
        try
        {
            if (on)
            {
                if (Store.Str(QuietKey) != null) return true;
                if (!Core.Mute(null, true, out var id, out var was) || id == null) return false;
                if (!was) Store.Set(QuietKey, id);
                return true;
            }
            if (Store.Str(QuietKey) is not { } back) return true;
            Store.Set(QuietKey, (string?)null);
            return Core.Mute(back, false, out _, out _);
        }
        catch { return false; }
    }

    /// At start: speakers left off by a Triage that never got to put them back.
    public void PutBack() { if (OperatingSystem.IsWindows() && Owner == null) Quiet(false); }

    [SupportedOSPlatform("windows")]
    void Loop(Action<byte[]> send, CancellationToken stop, ManualResetEventSlim up)
    {
        var sender = new SoundSender(send);
        while (!stop.IsCancellationRequested)
        {
            Core.Tap? tap = null;
            try
            {
                tap = Core.Tap.Open();
                Problem = null; up.Set();
                var empty = 0; var look = DateTime.UtcNow.AddSeconds(1);
                while (!stop.IsCancellationRequested)
                {
                    if (tap.Read(pcm => { Moments += pcm.Length / 2; foreach (var v in pcm) if (Math.Abs((int)v) > Loudest) Loudest = Math.Abs((int)v); sender.Feed(pcm); })) empty = 0;
                    else if (++empty >= 3) { sender.Quiet(); empty = 1; }      // Windows says nothing at all when nothing plays
                    if (DateTime.UtcNow > look) { look = DateTime.UtcNow.AddSeconds(1); if (Core.DefaultId() != tap.Id) break; }      // headphones in, or out
                    Thread.Sleep(10);
                }
            }
            catch (Exception e)
            {
                Problem = e is COMException { HResult: unchecked((int)0x80070490) } ? "This PC has nothing to play sound through. Plug in speakers or headphones, or a monitor with sound." : "Windows didn't share the PC's sound: " + e.Message;
                up.Set();
                stop.WaitHandle.WaitOne(2000);
            }
            finally { tap?.Dispose(); }
        }
    }

    // MARK: Windows Core Audio

    [SupportedOSPlatform("windows")]
    static class Core
    {
        static IMMDeviceEnumerator Enum() => (IMMDeviceEnumerator)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("BCDE0395-E52F-467C-8E3D-C4579291692E"))!)!;
        static void Ok(int hr) { if (hr < 0) throw new COMException($"0x{hr:X8}", hr); }

        public static string? DefaultId()
        {
            if (Enum().GetDefaultAudioEndpoint(0, 1, out var d) < 0 || d == null) return null;
            d.GetId(out var id); return id;
        }

        public static bool Mute(string? id, bool on, out string? device, out bool was)
        {
            device = null; was = false;
            var e = Enum(); IMMDevice? d;
            if ((id == null ? e.GetDefaultAudioEndpoint(0, 1, out d) : e.GetDevice(id, out d)) < 0 || d == null) return false;
            d.GetId(out device);
            var iid = typeof(IVolume).GUID;
            if (d.Activate(ref iid, 23, IntPtr.Zero, out var o) < 0) return false;
            var v = (IVolume)o; var g = Guid.Empty;
            v.GetMute(out was);
            return v.SetMute(on, ref g) >= 0;
        }

        /// The output device, read back as 48,000 stereo 16-bit samples a second whatever its own format is.
        public sealed class Tap : IDisposable
        {
            public string? Id;
            readonly IAudioClient client; readonly IAudioCaptureClient capture;
            short[] buf = new short[9600];
            Tap(IAudioClient c, IAudioCaptureClient p, string? id) { client = c; capture = p; Id = id; }

            public static Tap Open()
            {
                Ok(Enum().GetDefaultAudioEndpoint(0, 1, out var d));
                d!.GetId(out var id);
                var iid = typeof(IAudioClient).GUID; Ok(d.Activate(ref iid, 23, IntPtr.Zero, out var o));
                var c = (IAudioClient)o;
                var f = new WAVEFORMATEX { tag = 1, channels = 2, rate = SoundCodec.Rate, bytes = SoundCodec.Rate * 4, block = 4, bits = 16 };
                // loopback, with Windows doing the converting
                Ok(c.Initialize(0, 0x00020000 | 0x80000000 | 0x08000000, 2_000_000, 0, ref f, IntPtr.Zero));
                var cid = typeof(IAudioCaptureClient).GUID; Ok(c.GetService(ref cid, out var s));
                Ok(c.Start());
                return new Tap(c, (IAudioCaptureClient)s, id);
            }

            public delegate void Sink(ReadOnlySpan<short> pcm);
            /// Everything that's come in since. False: nothing did.
            public bool Read(Sink sink)
            {
                var any = false;
                while (true)
                {
                    Ok(capture.GetNextPacketSize(out var n));
                    if (n == 0) return any;
                    Ok(capture.GetBuffer(out var p, out var frames, out var flags, out _, out _));
                    if (frames > 0)
                    {
                        var c = (int)frames * 2; if (buf.Length < c) buf = new short[c];
                        if ((flags & 2) != 0) Array.Clear(buf, 0, c); else Marshal.Copy(p, buf, 0, c);
                        any = true; sink(buf.AsSpan(0, c));
                    }
                    Ok(capture.ReleaseBuffer(frames));
                }
            }
            public void Dispose() { try { client.Stop(); } catch { } try { Marshal.ReleaseComObject(capture); Marshal.ReleaseComObject(client); } catch { } }
        }

        [StructLayout(LayoutKind.Sequential, Pack = 2)] public struct WAVEFORMATEX { public ushort tag, channels; public int rate, bytes; public ushort block, bits, extra; }

        [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IMMDeviceEnumerator
        {
            [PreserveSig] int EnumAudioEndpoints(int flow, int mask, out IntPtr col);
            [PreserveSig] int GetDefaultAudioEndpoint(int flow, int role, out IMMDevice? d);
            [PreserveSig] int GetDevice([MarshalAs(UnmanagedType.LPWStr)] string id, out IMMDevice? d);
        }
        [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IMMDevice
        {
            [PreserveSig] int Activate(ref Guid iid, int ctx, IntPtr p, [MarshalAs(UnmanagedType.IUnknown)] out object o);
            [PreserveSig] int OpenPropertyStore(int access, out IntPtr ps);
            [PreserveSig] int GetId([MarshalAs(UnmanagedType.LPWStr)] out string id);
        }
        [ComImport, Guid("1CB9AD4C-DBFA-4c32-B178-C2F568A703B2"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IAudioClient
        {
            [PreserveSig] int Initialize(int share, uint flags, long buffer, long period, ref WAVEFORMATEX f, IntPtr session);
            [PreserveSig] int GetBufferSize(out uint n);
            [PreserveSig] int GetStreamLatency(out long t);
            [PreserveSig] int GetCurrentPadding(out uint n);
            [PreserveSig] int IsFormatSupported(int share, IntPtr f, out IntPtr closest);
            [PreserveSig] int GetMixFormat(out IntPtr f);
            [PreserveSig] int GetDevicePeriod(out long a, out long b);
            [PreserveSig] int Start();
            [PreserveSig] int Stop();
            [PreserveSig] int Reset();
            [PreserveSig] int SetEventHandle(IntPtr h);
            [PreserveSig] int GetService(ref Guid iid, [MarshalAs(UnmanagedType.IUnknown)] out object o);
        }
        [ComImport, Guid("C8ADBD64-E71E-48a0-A4DE-185C395CD317"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IAudioCaptureClient
        {
            [PreserveSig] int GetBuffer(out IntPtr data, out uint frames, out uint flags, out ulong pos, out ulong qpc);
            [PreserveSig] int ReleaseBuffer(uint frames);
            [PreserveSig] int GetNextPacketSize(out uint frames);
        }
        [ComImport, Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IVolume
        {
            [PreserveSig] int RegisterControlChangeNotify(IntPtr n);
            [PreserveSig] int UnregisterControlChangeNotify(IntPtr n);
            [PreserveSig] int GetChannelCount(out int n);
            [PreserveSig] int SetMasterVolumeLevel(float db, ref Guid ctx);
            [PreserveSig] int SetMasterVolumeLevelScalar(float v, ref Guid ctx);
            [PreserveSig] int GetMasterVolumeLevel(out float db);
            [PreserveSig] int GetMasterVolumeLevelScalar(out float v);
            [PreserveSig] int SetChannelVolumeLevel(uint c, float db, ref Guid ctx);
            [PreserveSig] int SetChannelVolumeLevelScalar(uint c, float v, ref Guid ctx);
            [PreserveSig] int GetChannelVolumeLevel(uint c, out float db);
            [PreserveSig] int GetChannelVolumeLevelScalar(uint c, out float v);
            [PreserveSig] int SetMute([MarshalAs(UnmanagedType.Bool)] bool m, ref Guid ctx);
            [PreserveSig] int GetMute([MarshalAs(UnmanagedType.Bool)] out bool m);
        }
    }
}
