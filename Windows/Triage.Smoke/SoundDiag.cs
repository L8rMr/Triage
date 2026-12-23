using System.Runtime.InteropServices;
namespace Triage;
public static class SoundDiag
{
    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface En { [PreserveSig] int EnumAudioEndpoints(int f, int m, out Col c); [PreserveSig] int GetDefaultAudioEndpoint(int f, int r, out Dev d); }
    [ComImport, Guid("0BD7A1BE-7A1A-44DB-8397-CC5392387B5E"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface Col { [PreserveSig] int GetCount(out uint n); [PreserveSig] int Item(uint i, out Dev d); }
    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface Dev { [PreserveSig] int Activate(ref Guid iid, int ctx, IntPtr p, [MarshalAs(UnmanagedType.IUnknown)] out object o); [PreserveSig] int OpenPropertyStore(int a, out IntPtr p); [PreserveSig] int GetId([MarshalAs(UnmanagedType.LPWStr)] out string id); }
    [ComImport, Guid("C02216F6-8C67-4B5B-9D00-D008E73E0064"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface Meter { [PreserveSig] int GetPeakValue(out float f); }
    [ComImport, Guid("1CB9AD4C-DBFA-4c32-B178-C2F568A703B2"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface Cl { [PreserveSig] int Initialize(int s, uint f, long b, long p, IntPtr fmt, IntPtr g); [PreserveSig] int GetBufferSize(out uint n); [PreserveSig] int L(out long t); [PreserveSig] int P(out uint n); [PreserveSig] int I(int s, IntPtr f, out IntPtr c); [PreserveSig] int GetMixFormat(out IntPtr f); [PreserveSig] int D(out long a, out long b); [PreserveSig] int Start(); [PreserveSig] int Stop(); [PreserveSig] int Reset(); [PreserveSig] int E(IntPtr h); [PreserveSig] int GetService(ref Guid i, [MarshalAs(UnmanagedType.IUnknown)] out object o); }
    [ComImport, Guid("C8ADBD64-E71E-48a0-A4DE-185C395CD317"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface Cap { [PreserveSig] int GetBuffer(out IntPtr d, out uint n, out uint f, out ulong a, out ulong b); [PreserveSig] int ReleaseBuffer(uint n); [PreserveSig] int Next(out uint n); }

    public static void Run()
    {
        void P(string s) => Console.WriteLine("diag sound: " + s);
        try
        {
            var e = (En)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("BCDE0395-E52F-467C-8E3D-C4579291692E"))!)!;
            for (var role = 0; role < 3; role++) { var h = e.GetDefaultAudioEndpoint(0, role, out var dd); string id = ""; if (h >= 0) dd.GetId(out id); P($"role {role}: {h:X8} {id}"); }
            e.EnumAudioEndpoints(0, 1, out var c); c.GetCount(out var n);
            for (uint i = 0; i < n; i++)
            {
                c.Item(i, out var d); d.GetId(out var id); var g = typeof(Meter).GUID; d.Activate(ref g, 23, IntPtr.Zero, out var o); float max = 0; for (var k = 0; k < 40; k++) { ((Meter)o).GetPeakValue(out var f); max = Math.Max(max, f); Thread.Sleep(20); }
                P($"device {i} {id} peak {max:0.000}");
                foreach (var own in new[] { true, false })
                {
                    g = typeof(Cl).GUID; d.Activate(ref g, 23, IntPtr.Zero, out o); var cl = (Cl)o; cl.GetMixFormat(out var mix);
                    var bytes = new byte[18]; Marshal.Copy(mix, bytes, 0, 18); var f2 = mix; uint flags = 0x20000;
                    if (own) { f2 = Marshal.AllocHGlobal(18); foreach (var (v, at, sz) in new[] { (1, 0, 2), (2, 2, 2), (48000, 4, 4), (192000, 8, 4), (4, 12, 2), (16, 14, 2), (0, 16, 2) }) if (sz == 2) Marshal.WriteInt16(f2, at, (short)v); else Marshal.WriteInt32(f2, at, v); flags |= 0x88000000; }
                    var hr = cl.Initialize(0, flags, 2_000_000, 0, f2, IntPtr.Zero); P($"  {own} init {hr:X8}"); if (hr < 0) continue; var cg = typeof(Cap).GUID; cl.GetService(ref cg, out var so); var cap = (Cap)so; cl.Start();
                    uint frames = 0, packs = 0, silent = 0; var loud = 0; for (var k = 0; k < 100; k++) { Thread.Sleep(10); while (cap.Next(out var m) >= 0 && m > 0) { cap.GetBuffer(out var p, out var fr, out var fl, out _, out _); packs++; frames += fr; if ((fl & 2) != 0) silent++; if (own) for (var z = 0; z < fr; z += 7) loud = Math.Max(loud, Math.Abs((int)Marshal.ReadInt16(p, z * 4))); else for (var z = 0; z < fr; z += 7) loud = Math.Max(loud, (int)(Math.Abs(BitConverter.Int32BitsToSingle(Marshal.ReadInt32(p, z * BitConverter.ToUInt16(bytes, 12)))) * 32768)); cap.ReleaseBuffer(fr); } }
                    cl.Stop(); P($"  {(own ? "converted" : "as is")}: init {hr:X8} mix {BitConverter.ToUInt16(bytes, 0):X} {BitConverter.ToUInt16(bytes, 2)}ch {BitConverter.ToInt32(bytes, 4)} · {packs} packets {frames} frames {silent} silent, loudest {loud}");
                }
            }
        }
        catch (Exception x) { P(x.ToString()); }
    }
}
