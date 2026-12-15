using System;
using System.Runtime.InteropServices;

namespace Triage.Remote.Desktop;

/// Screen capture through DXGI Desktop Duplication: the GPU hands over the desktop as it's composed, only when it
/// changed. Much faster than GDI at high resolutions and it doesn't stall the desktop. Raw COM through vtables, so
/// Core stays package-free. Anything unusual (secure desktop, rotated screen, remote session) and it steps aside for GDI.
public sealed unsafe class Duplication : IDisposable
{
    IntPtr device, context, dup, staging;
    int sw, sh;
    Rect bounds;
    public bool Broken { get; private set; }
    int failures;

    static readonly Guid IID_IDXGIFactory1 = new("770aae78-f26f-4dba-a829-253c83d1b387");
    static readonly Guid IID_IDXGIOutput1 = new("00cd7d25-0a4a-4fa1-a0f3-b8c76d2b2d29");
    static readonly Guid IID_ID3D11Texture2D = new("6f15aaf2-d208-4e89-9ab4-489535d34f9c");

    [DllImport("dxgi.dll")] static extern int CreateDXGIFactory1(ref Guid riid, out IntPtr factory);
    [DllImport("d3d11.dll")] static extern int D3D11CreateDevice(IntPtr adapter, int driverType, IntPtr software, uint flags, IntPtr levels, uint numLevels, uint sdk, out IntPtr device, out int level, out IntPtr context);

    static void** V(IntPtr o) => *(void***)o;
    static uint Release(IntPtr o) => o == IntPtr.Zero ? 0 : ((delegate* unmanaged[Stdcall]<IntPtr, uint>)V(o)[2])(o);
    static int QI(IntPtr o, Guid iid, out IntPtr r) { IntPtr x; var hr = ((delegate* unmanaged[Stdcall]<IntPtr, Guid*, IntPtr*, int>)V(o)[0])(o, &iid, &x); r = x; return hr; }

    public static Duplication? Create(Rect display)
    {
        if (!Platform.Win) return null;
        var d = new Duplication { bounds = display };
        try { return d.Open() ? d : Fail(d); }
        catch { return Fail(d); }
        static Duplication? Fail(Duplication d) { d.Dispose(); return null; }
    }

    bool Open()
    {
        var iid = IID_IDXGIFactory1;
        if (CreateDXGIFactory1(ref iid, out var factory) < 0) return false;
        try
        {
            for (uint a = 0; ; a++)
            {
                IntPtr adapter;
                if (((delegate* unmanaged[Stdcall]<IntPtr, uint, IntPtr*, int>)V(factory)[12])(factory, a, &adapter) < 0) return false;   // EnumAdapters1
                try
                {
                    for (uint o = 0; ; o++)
                    {
                        IntPtr output;
                        if (((delegate* unmanaged[Stdcall]<IntPtr, uint, IntPtr*, int>)V(adapter)[7])(adapter, o, &output) < 0) break;     // EnumOutputs
                        try
                        {
                            var desc = stackalloc byte[96];                                                                           // DXGI_OUTPUT_DESC
                            if (((delegate* unmanaged[Stdcall]<IntPtr, byte*, int>)V(output)[7])(output, desc) < 0) continue;
                            var r = (int*)(desc + 64);
                            var rotation = *(int*)(desc + 84);
                            if (r[0] != bounds.X || r[1] != bounds.Y || r[2] - r[0] != bounds.W || r[3] - r[1] != bounds.H) continue;
                            if (rotation > 1) return false;                                                                           // rotated screens: GDI handles them
                            if (D3D11CreateDevice(adapter, 0, IntPtr.Zero, 0x20, IntPtr.Zero, 0, 7, out device, out _, out context) < 0) return false;
                            if (QI(output, IID_IDXGIOutput1, out var out1) < 0) return false;
                            try
                            {
                                IntPtr dd;
                                if (((delegate* unmanaged[Stdcall]<IntPtr, IntPtr, IntPtr*, int>)V(out1)[22])(out1, device, &dd) < 0) return false;   // DuplicateOutput
                                dup = dd;
                            }
                            finally { Release(out1); }
                            sw = bounds.W; sh = bounds.H;
                            return MakeStaging();
                        }
                        finally { Release(output); }
                    }
                }
                finally { Release(adapter); }
            }
        }
        finally { Release(factory); }
    }

    bool MakeStaging()
    {
        var t = stackalloc uint[10] { (uint)sw, (uint)sh, 1, 1, 87, 1, 0, 3, 0, 0x20000 };    // BGRA, staging, CPU read
        IntPtr tex;
        if (((delegate* unmanaged[Stdcall]<IntPtr, uint*, IntPtr, IntPtr*, int>)V(device)[5])(device, t, IntPtr.Zero, &tex) < 0) return false;   // CreateTexture2D
        staging = tex;
        return true;
    }

    /// Fills dst (w×h BGRA) with the screen, scaled. False if nothing changed since last time (dst is left as it was)
    /// or capture isn't possible right now (Broken is then set and the caller uses GDI).
    /// `src`/`to` (App mode): just that part of the display (its pixels), into that spot of dst; the rest goes black.
    public bool Grab(byte[] dst, int w, int h, int waitMs, Rect? src = null, Rect? to = null)
    {
        if (Broken || dup == IntPtr.Zero) return false;
        var info = stackalloc byte[64];
        IntPtr res;
        var hr = ((delegate* unmanaged[Stdcall]<IntPtr, uint, byte*, IntPtr*, int>)V(dup)[8])(dup, (uint)waitMs, info, &res);   // AcquireNextFrame
        if (hr == unchecked((int)0x887A0027)) return false;                     // timed out: the screen didn't change
        if (hr < 0) { if (++failures > 3 || hr == unchecked((int)0x887A0026)) Broken = true; return false; }   // access lost (UAC, lock screen, mode change)
        failures = 0;
        try
        {
            var presented = *(long*)info != 0;                                   // 0 when only the mouse moved
            if (!presented) return false;
            if (QI(res, IID_ID3D11Texture2D, out var tex) < 0) return false;
            try { ((delegate* unmanaged[Stdcall]<IntPtr, IntPtr, IntPtr, void>)V(context)[47])(context, staging, tex); }   // CopyResource
            finally { Release(tex); }
            var map = stackalloc byte[16];
            if (((delegate* unmanaged[Stdcall]<IntPtr, IntPtr, uint, int, uint, byte*, int>)V(context)[14])(context, staging, 0, 1, 0, map) < 0) return false;   // Map(READ)
            try
            {
                var px = *(byte**)map; var pitch = *(uint*)(map + 8);
                var s = src ?? new Rect(0, 0, sw, sh);
                var d = to ?? new Rect(0, 0, w, h);
                if (s.X < 0 || s.Y < 0 || s.W < 2 || s.H < 2 || s.X + s.W > sw || s.Y + s.H > sh) s = new Rect(0, 0, sw, sh);
                if (d.X < 0 || d.Y < 0 || d.W < 1 || d.H < 1 || d.X + d.W > w || d.Y + d.H > h) d = new Rect(0, 0, w, h);
                if (d.W != w || d.H != h) Array.Clear(dst);
                Scale(px, (int)pitch, dst, w, s, d);
            }
            finally { ((delegate* unmanaged[Stdcall]<IntPtr, IntPtr, uint, void>)V(context)[15])(context, staging, 0); }   // Unmap
            return true;
        }
        finally
        {
            Release(res);
            ((delegate* unmanaged[Stdcall]<IntPtr, int>)V(dup)[14])(dup);         // ReleaseFrame
        }
    }

    /// Down-scale by averaging a 2×2 neighbourhood at each sample: smooth enough for text, a few ms per frame.
    /// `s`: the part of the display (pixels); `d`: where it goes in dst (w pixels wide).
    void Scale(byte* src, int pitch, byte[] dst, int w, Rect s, Rect d)
    {
        fixed (byte* d0 = dst)
        {
            if (s.W == d.W && s.H == d.H)
            {
                for (var y = 0; y < d.H; y++)
                    Buffer.MemoryCopy(src + (long)(s.Y + y) * pitch + s.X * 4, d0 + ((long)(d.Y + y) * w + d.X) * 4, d.W * 4, d.W * 4);
                return;
            }
            var fx = (double)s.W / d.W; var fy = (double)s.H / d.H;
            var xs = stackalloc int[d.W];
            for (var x = 0; x < d.W; x++) xs[x] = (s.X + Math.Min(s.W - 2, (int)(x * fx + fx * 0.25))) * 4;
            var step = fx >= 1.5 ? 4 : 0;
            for (var y = 0; y < d.H; y++)
            {
                var sy = s.Y + Math.Min(s.H - 2, (int)(y * fy + fy * 0.25));
                var r0 = src + (long)sy * pitch; var r1 = fy >= 1.5 ? r0 + pitch : r0;
                var o = d0 + ((long)(d.Y + y) * w + d.X) * 4;
                for (var x = 0; x < d.W; x++)
                {
                    var a = r0 + xs[x]; var b = r1 + xs[x];
                    o[0] = (byte)((a[0] + a[step] + b[0] + b[step] + 2) >> 2);
                    o[1] = (byte)((a[1] + a[step + 1] + b[1] + b[step + 1] + 2) >> 2);
                    o[2] = (byte)((a[2] + a[step + 2] + b[2] + b[step + 2] + 2) >> 2);
                    o[3] = 255;
                    o += 4;
                }
            }
        }
    }

    public void Dispose()
    {
        Release(staging); Release(dup); Release(context); Release(device);
        staging = dup = context = device = IntPtr.Zero;
    }
}
