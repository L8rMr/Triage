using System.Diagnostics;
using System.Runtime.InteropServices;

/// A real Direct3D window (drawn by the processor, so it works on a build machine) that hands over a steady number of frames.
static class FrameTest
{
    delegate int PresentFn(IntPtr self, uint sync, uint flags);
    delegate uint ReleaseFn(IntPtr self);

    /// How many frames it drew, or 0 if this machine can't.
    public static int Run(int perSecond, double seconds)
    {
        var w = CreateWindowEx(0, "STATIC", "Triage frame test", 0x10CF0000, 50, 50, 320, 240, 0, 0, 0, 0);
        var d = new byte[72];
        void U(int at, uint v) => BitConverter.GetBytes(v).CopyTo(d, at);
        U(0, 320); U(4, 240); U(8, 60); U(12, 1); U(16, 28); U(28, 1); U(36, 0x20); U(40, 2); U(56, 1);
        BitConverter.GetBytes((long)w).CopyTo(d, 48);
        var hr = D3D11CreateDeviceAndSwapChain(0, 5, 0, 0, 0, 0, 7, d, out var chain, out var dev, out _, out var ctx);
        if (hr < 0) { Console.WriteLine($"no test window here (0x{hr:X8})"); return 0; }
        IntPtr Fn(IntPtr o, int i) => Marshal.ReadIntPtr(Marshal.ReadIntPtr(o), i * IntPtr.Size);
        var present = Marshal.GetDelegateForFunctionPointer<PresentFn>(Fn(chain, 8));
        var sw = Stopwatch.StartNew(); var n = 0;
        while (sw.Elapsed.TotalSeconds < seconds)
        {
            present(chain, 0, 0); n++;
            while (PeekMessage(out var m, 0, 0, 0, 1)) DispatchMessage(ref m);
            while (sw.Elapsed.TotalSeconds < n / (double)perSecond) Thread.Sleep(sw.Elapsed.TotalSeconds < n / (double)perSecond - 0.003 ? 1 : 0);
        }
        foreach (var o in new[] { chain, ctx, dev }) Marshal.GetDelegateForFunctionPointer<ReleaseFn>(Fn(o, 2))(o);
        DestroyWindow(w);
        return n;
    }

    [StructLayout(LayoutKind.Sequential)] struct Msg { public IntPtr H; public uint M; public IntPtr W, L; public uint T; public int X, Y; public uint P; }
    [DllImport("d3d11.dll")] static extern int D3D11CreateDeviceAndSwapChain(IntPtr adapter, int type, IntPtr software, uint flags, IntPtr levels, uint nLevels, uint sdk, byte[] desc, out IntPtr chain, out IntPtr device, out int level, out IntPtr context);
    [DllImport("user32.dll", CharSet = CharSet.Unicode, EntryPoint = "CreateWindowExW")] static extern IntPtr CreateWindowEx(uint ex, string cls, string name, uint style, int x, int y, int w, int h, IntPtr parent, IntPtr menu, IntPtr inst, IntPtr p);
    [DllImport("user32.dll")] static extern bool DestroyWindow(IntPtr h);
    [DllImport("user32.dll", EntryPoint = "PeekMessageW")] static extern bool PeekMessage(out Msg m, IntPtr h, uint a, uint b, uint remove);
    [DllImport("user32.dll", EntryPoint = "DispatchMessageW")] static extern IntPtr DispatchMessage(ref Msg m);
}
