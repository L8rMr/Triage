using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;

namespace Triage;

// MARK: - Wi-Fi (netsh wlan)

public sealed class WifiNet { public string Ssid = ""; public int Rssi, Channel, Bars; public bool Secure, Known; }

public sealed class WiFi
{
    public static readonly WiFi Shared = new();
    public bool PowerOn { get; private set; }
    public string? Ssid { get; private set; }
    public string? Ip { get; private set; }
    public string? Message { get; private set; }
    public int Rssi { get; private set; }
    public double TxRate { get; private set; }
    public bool LocationAllowed { get; private set; } = true;
    /// False when this PC has no Wi-Fi to use: no wireless adapter (a desktop on a cable) or Windows' Wi-Fi service is off.
    public bool HasAdapter { get; private set; } = true;
    /// The wired connection, shown when there's no Wi-Fi: adapter name, speed in Mbps, address.
    public (string Name, long Mbps, string? Ip)? Wired { get; private set; }
    public bool Scanned { get; private set; }
    public List<WifiNet> Networks { get; private set; } = new();
    string iface = "Wi-Fi";

    static string? Val(string text, string key)
    {
        var m = Regex.Match(text, $@"(?m)^\s*{Regex.Escape(key)}\s*:\s*(.+?)\s*$");
        return m.Success ? m.Groups[1].Value : null;
    }

    public void Refresh(bool scan)
    {
        if (!Platform.Win) return;
        var info = Platform.Run("netsh", "wlan show interfaces", 6000);
        Message = null; LocationAllowed = true; Scanned = true;
        Wired = WiredNow();
        // no adapter, or the WLAN AutoConfig service isn't running: nothing to scan (netsh says so, in English or not, with no "Name" line)
        if (info.Contains("no wireless interface", StringComparison.OrdinalIgnoreCase) || info.Contains("wlansvc", StringComparison.OrdinalIgnoreCase) || !Regex.IsMatch(info, @"(?m)^\s*(Name|GUID)\s*:"))
        {
            HasAdapter = false; PowerOn = false; Ssid = null; Networks = new();
            Message = info.Contains("wlansvc", StringComparison.OrdinalIgnoreCase)
                ? "Windows' Wi-Fi service (WLAN AutoConfig) isn't running, so there's nothing to scan."
                : Wired != null ? "This PC has no Wi-Fi adapter. It's online by cable." : "This PC has no Wi-Fi adapter.";
            return;
        }
        HasAdapter = true;
        iface = Val(info, "Name") ?? iface;
        var state = Val(info, "State") ?? "";
        var radio = Val(info, "Radio status") ?? info;
        PowerOn = !radio.Contains("Off", StringComparison.OrdinalIgnoreCase) && !state.Contains("disconnected") || state.Contains("connected");
        Ssid = state.Equals("connected", StringComparison.OrdinalIgnoreCase) ? Val(info, "SSID") : null;
        Rssi = int.TryParse(Val(info, "Signal")?.TrimEnd('%'), out var q) ? q / 2 - 100 : 0;          // Windows gives 0–100% quality
        TxRate = double.TryParse(Val(info, "Transmit rate (Mbps)"), out var tx) ? tx : 0;
        Ip = Bonjour_Lan();
        var known = Platform.Run("netsh", "wlan show profiles", 6000);
        var knownNames = Regex.Matches(known, @"(?m):\s(.+)$").Select(m => m.Groups[1].Value.Trim()).ToHashSet();
        var list = Platform.Run("netsh", "wlan show networks mode=bssid", 8000);
        // Windows 11 24H2 and later: network names need location access, and netsh says so instead of listing them
        if ((info + list).Contains("location", StringComparison.OrdinalIgnoreCase) && (info + list).Contains("permission", StringComparison.OrdinalIgnoreCase))
        {
            LocationAllowed = false;
            Message = "Windows hides Wi-Fi names from apps until location is on: Settings › Privacy & security › Location › Let desktop apps access your location.";
        }
        var nets = new List<WifiNet>();
        foreach (var block in Regex.Split(list, @"(?m)^SSID \d+ : ").Skip(1))
        {
            var ssid = block.Split('\n')[0].Trim();
            if (ssid.Length == 0) continue;
            var auth = Val(block, "Authentication") ?? "";
            var sig = int.TryParse(Val(block, "Signal")?.TrimEnd('%'), out var s) ? s : 0;
            var ch = int.TryParse(Val(block, "Channel"), out var c) ? c : 0;
            nets.Add(new WifiNet { Ssid = ssid, Rssi = sig / 2 - 100, Channel = ch, Bars = sig > 75 ? 3 : sig > 45 ? 2 : 1, Secure = !auth.Equals("Open", StringComparison.OrdinalIgnoreCase), Known = knownNames.Contains(ssid) });
        }
        Networks = nets.OrderByDescending(n => n.Ssid == Ssid).ThenByDescending(n => n.Rssi).ToList();
    }

    static (string, long, string?)? WiredNow()
    {
        try
        {
            var n = System.Net.NetworkInformation.NetworkInterface.GetAllNetworkInterfaces().FirstOrDefault(x =>
                x.OperationalStatus == System.Net.NetworkInformation.OperationalStatus.Up &&
                x.NetworkInterfaceType is System.Net.NetworkInformation.NetworkInterfaceType.Ethernet or System.Net.NetworkInformation.NetworkInterfaceType.GigabitEthernet &&
                !x.Description.Contains("Virtual", StringComparison.OrdinalIgnoreCase) && !x.Description.Contains("Hyper-V", StringComparison.OrdinalIgnoreCase) &&
                x.GetIPProperties().GatewayAddresses.Count > 0);
            if (n == null) return null;
            var ip = n.GetIPProperties().UnicastAddresses.FirstOrDefault(a => a.Address.AddressFamily == System.Net.Sockets.AddressFamily.InterNetwork)?.Address.ToString();
            return (n.Name, n.Speed / 1_000_000, ip);
        }
        catch { return null; }
    }

    static string? Bonjour_Lan() => Remote.Bonjour.LanAddresses().FirstOrDefault()?.ToString();

    public void SetPower(bool on)
    {
        var r = Platform.Run("netsh", $"interface set interface name=\"{iface}\" admin={(on ? "enabled" : "disabled")}", 8000);
        Message = r.Contains("elevation", StringComparison.OrdinalIgnoreCase) || r.Contains("administrator", StringComparison.OrdinalIgnoreCase)
            ? "Windows needs administrator rights to switch Wi-Fi: run Triage as administrator once, or use the Wi-Fi button in the taskbar." : null;
    }

    public void Join(WifiNet n, string? password)
    {
        // a quote in a network's name can't break out of netsh's argument (such a name is refused)
        if (n.Ssid.Contains('"')) { Message = "Triage can't join a network whose name has a quote mark in it. Use the Wi-Fi button in the taskbar."; return; }
        if (!n.Known && n.Secure)
        {
            if (password == null) { Message = "That network needs a password"; return; }
            var hex = Convert.ToHexString(Encoding.UTF8.GetBytes(n.Ssid));
            var xml = $@"<?xml version=""1.0""?><WLANProfile xmlns=""http://www.microsoft.com/networking/WLAN/profile/v1""><name>{Esc(n.Ssid)}</name>
<SSIDConfig><SSID><hex>{hex}</hex><name>{Esc(n.Ssid)}</name></SSID></SSIDConfig><connectionType>ESS</connectionType><connectionMode>auto</connectionMode>
<MSM><security><authEncryption><authentication>WPA2PSK</authentication><encryption>AES</encryption><useOneX>false</useOneX></authEncryption>
<sharedKey><keyType>passPhrase</keyType><protected>false</protected><keyMaterial>{Esc(password)}</keyMaterial></sharedKey></security></MSM></WLANProfile>";
            // a random name, gone again in finally: the password never waits in a file anyone can predict
            var tmp = Path.Combine(Path.GetTempPath(), $"triage-wifi-{Guid.NewGuid():N}.xml");
            try
            {
                File.WriteAllText(tmp, xml);
                Platform.Run("netsh", $"wlan add profile filename=\"{tmp}\" user=current", 8000);
            }
            finally { try { File.Delete(tmp); } catch { } }
        }
        var r = Platform.Run("netsh", $"wlan connect name=\"{n.Ssid}\" ssid=\"{n.Ssid}\"", 10_000);
        Thread.Sleep(4000);
        Refresh(false);
        Message = Ssid == n.Ssid ? $"Joined {n.Ssid}" : r.Trim();
    }

    static string Esc(string s) => System.Security.SecurityElement.Escape(s) ?? s;
}

// MARK: - Sound mixer (Core Audio)

public sealed class MixerApp { public string Id = "", Name = ""; public bool Playing; public float Level; }
public sealed class AudioDevice { public string Id = "", Name = ""; }

/// Master volume, output device and per-app volume (the Volume Mixer), through Windows Core Audio.
public sealed class Mixer
{
    public static readonly Mixer Shared = new();
    public float Master { get; private set; }
    public bool Muted { get; private set; }
    public List<AudioDevice> Devices { get; private set; } = new();
    public int OutputIndex { get; private set; }
    public List<MixerApp> Apps { get; private set; } = new();
    public bool Supported => Platform.Win;
    public string? Problem { get; private set; }
    readonly Dictionary<string, float> before = new();

    IMMDeviceEnumerator Enum() => (IMMDeviceEnumerator)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("BCDE0395-E52F-467C-8E3D-C4579291692E"))!)!;

    public void Refresh()
    {
        if (!Platform.Win) return;
        try
        {
            var en = Enum();
            en.GetDefaultAudioEndpoint(0, 1, out var def);
            if (def == null) { Problem = "This PC has no speakers or headphones to set."; Devices = new(); Apps = new(); return; }
            def.GetId(out var defId);
            var vol = Activate<IAudioEndpointVolume>(def);
            vol.GetMasterVolumeLevelScalar(out var m); Master = m;
            vol.GetMute(out var mu); Muted = mu;
            en.EnumAudioEndpoints(0, 1, out var col);
            col.GetCount(out var n);
            var devs = new List<AudioDevice>();
            for (uint i = 0; i < n; i++)
            {
                col.Item(i, out var d);
                d.GetId(out var id);
                d.OpenPropertyStore(0, out var ps);
                var key = new PROPERTYKEY { fmtid = new Guid("a45c254e-df1c-4efd-8020-67d146a850e0"), pid = 14 };   // PKEY_Device_FriendlyName
                ps.GetValue(ref key, out var pv);
                var name = pv.vt == 31 ? Marshal.PtrToStringUni(pv.p) ?? "Speakers" : "Speakers";
                devs.Add(new AudioDevice { Id = id, Name = name });
                if (id == defId) OutputIndex = (int)i;
            }
            Devices = devs;
            var mgr = Activate<IAudioSessionManager2>(def);
            mgr.GetSessionEnumerator(out var se);
            se.GetCount(out var sc);
            var apps = new Dictionary<string, MixerApp>();
            for (var i = 0; i < sc; i++)
            {
                se.GetSession(i, out var ctl);
                var ctl2 = (IAudioSessionControl2)ctl;
                ctl2.GetProcessId(out var pid);
                if (pid == 0) continue;
                ctl.GetState(out var state);
                var sv = (ISimpleAudioVolume)ctl;
                sv.GetMasterVolume(out var lv);
                var name = Tcp.ProcessName((int)pid);
                var id = name;
                if (apps.TryGetValue(id, out var ex)) { ex.Playing |= state == 1; continue; }
                apps[id] = new MixerApp { Id = id, Name = name, Playing = state == 1, Level = lv };
            }
            Apps = apps.Values.OrderByDescending(a => a.Playing).ThenBy(a => a.Name).ToList();
            Problem = null;
        }
        catch (Exception e) { Problem = "Couldn't read the sound settings: " + e.Message; }
    }

    static T Activate<T>(IMMDevice d)
    {
        var iid = typeof(T).GUID;
        d.Activate(ref iid, 23, IntPtr.Zero, out var o);       // CLSCTX_ALL
        return (T)o;
    }

    public void SetMaster(float v)
    {
        if (Enum().GetDefaultAudioEndpoint(0, 1, out var d) != 0) return;      // nothing to play sound through
        var g = Guid.Empty;
        Activate<IAudioEndpointVolume>(d).SetMasterVolumeLevelScalar(v, ref g);
    }

    public void SetMute(bool m)
    {
        if (Enum().GetDefaultAudioEndpoint(0, 1, out var d) != 0) return;      // nothing to play sound through
        var g = Guid.Empty;
        Activate<IAudioEndpointVolume>(d).SetMute(m, ref g);
    }

    /// The default microphone, muted for every app at once (like the Mac panel's mic button).
    public bool MicMuted
    {
        get
        {
            if (!Platform.Win) return false;
            try { if (Enum().GetDefaultAudioEndpoint(1, 1, out var d) != 0) return false; Activate<IAudioEndpointVolume>(d).GetMute(out var m); return m; }
            catch { return false; }
        }
    }

    public string? MicName
    {
        get
        {
            if (!Platform.Win) return null;
            try { return Enum().GetDefaultAudioEndpoint(1, 1, out var d) == 0 ? NameOf(d) : null; } catch { return null; }
        }
    }

    static string? NameOf(IMMDevice d)
    {
        d.OpenPropertyStore(0, out var ps);
        var key = new PROPERTYKEY { fmtid = new Guid("a45c254e-df1c-4efd-8020-67d146a850e0"), pid = 14 };
        ps.GetValue(ref key, out var pv);
        return pv.vt == 31 ? Marshal.PtrToStringUni(pv.p) : null;
    }

    public void SetMicMute(bool m)
    {
        if (Enum().GetDefaultAudioEndpoint(1, 1, out var d) != 0) return;
        var g = Guid.Empty;
        Activate<IAudioEndpointVolume>(d).SetMute(m, ref g);
    }

    /// Switching the default output goes through the (undocumented but stable) IPolicyConfig every audio switcher uses.
    public void SetOutput(int index)
    {
        if (index < 0 || index >= Devices.Count) return;
        try
        {
            var pc = (IPolicyConfig)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("870af99c-171d-4f9e-af0d-e63df40c2bc9"))!)!;
            for (var role = 0; role < 3; role++) pc.SetDefaultEndpoint(Devices[index].Id, role);
        }
        catch (Exception e) { Problem = "Couldn't switch outputs: " + e.Message; }
    }

    void EachSession(Action<string, ISimpleAudioVolume> f)
    {
        Enum().GetDefaultAudioEndpoint(0, 1, out var d);
        var mgr = Activate<IAudioSessionManager2>(d);
        mgr.GetSessionEnumerator(out var se);
        se.GetCount(out var sc);
        for (var i = 0; i < sc; i++)
        {
            se.GetSession(i, out var ctl);
            ((IAudioSessionControl2)ctl).GetProcessId(out var pid);
            if (pid == 0) continue;
            f(Tcp.ProcessName((int)pid), (ISimpleAudioVolume)ctl);
        }
    }

    public void SetLevel(string id, float v)
    {
        var g = Guid.Empty;
        EachSession((name, sv) => { if (name == id) { sv.GetMasterVolume(out var old); before.TryAdd(id, old); sv.SetMasterVolume(v, ref g); } });
    }

    public void ResetAll()
    {
        var g = Guid.Empty;
        EachSession((name, sv) => sv.SetMasterVolume(1f, ref g));
        before.Clear();
    }

    [StructLayout(LayoutKind.Sequential)] struct PROPERTYKEY { public Guid fmtid; public int pid; }
    [StructLayout(LayoutKind.Explicit, Size = 24)] struct PROPVARIANT { [FieldOffset(0)] public ushort vt; [FieldOffset(8)] public IntPtr p; }

    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDeviceEnumerator
    {
        [PreserveSig] int EnumAudioEndpoints(int flow, int mask, out IMMDeviceCollection col);
        [PreserveSig] int GetDefaultAudioEndpoint(int flow, int role, out IMMDevice d);
    }
    [ComImport, Guid("0BD7A1BE-7A1A-44DB-8397-CC5392387B5E"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDeviceCollection
    {
        [PreserveSig] int GetCount(out uint n);
        [PreserveSig] int Item(uint i, out IMMDevice d);
    }
    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDevice
    {
        [PreserveSig] int Activate(ref Guid iid, int ctx, IntPtr p, [MarshalAs(UnmanagedType.IUnknown)] out object o);
        [PreserveSig] int OpenPropertyStore(int access, out IPropertyStore ps);
        [PreserveSig] int GetId([MarshalAs(UnmanagedType.LPWStr)] out string id);
        [PreserveSig] int GetState(out int s);
    }
    [ComImport, Guid("886d8eeb-8cf2-4446-8d02-cdba1dbdcf99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IPropertyStore
    {
        [PreserveSig] int GetCount(out int n);
        [PreserveSig] int GetAt(int i, out PROPERTYKEY k);
        [PreserveSig] int GetValue(ref PROPERTYKEY k, out PROPVARIANT v);
    }
    [ComImport, Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioEndpointVolume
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
    [ComImport, Guid("77AA99A0-1BD6-484F-8BC7-2C654C9A9B6F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioSessionManager2
    {
        [PreserveSig] int GetAudioSessionControl(IntPtr g, int f, out IntPtr c);
        [PreserveSig] int GetSimpleAudioVolume(IntPtr g, int f, out IntPtr v);
        [PreserveSig] int GetSessionEnumerator(out IAudioSessionEnumerator e);
    }
    [ComImport, Guid("E2F5BB11-0570-40CA-ACDD-3AA01277DEE8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioSessionEnumerator
    {
        [PreserveSig] int GetCount(out int n);
        [PreserveSig] int GetSession(int i, out IAudioSessionControl c);
    }
    [ComImport, Guid("F4B1A599-7266-4319-A8CA-E70ACB11E8CD"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioSessionControl
    {
        [PreserveSig] int GetState(out int s);
    }
    [ComImport, Guid("bfb7ff88-7239-4fc9-8fa2-07c950be9c6d"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioSessionControl2
    {
        [PreserveSig] int GetState(out int s);
        [PreserveSig] int GetDisplayName(out IntPtr n);
        [PreserveSig] int SetDisplayName(string n, ref Guid g);
        [PreserveSig] int GetIconPath(out IntPtr p);
        [PreserveSig] int SetIconPath(string p, ref Guid g);
        [PreserveSig] int GetGroupingParam(out Guid g);
        [PreserveSig] int SetGroupingParam(ref Guid g, ref Guid c);
        [PreserveSig] int RegisterAudioSessionNotification(IntPtr n);
        [PreserveSig] int UnregisterAudioSessionNotification(IntPtr n);
        [PreserveSig] int GetSessionIdentifier(out IntPtr s);
        [PreserveSig] int GetSessionInstanceIdentifier(out IntPtr s);
        [PreserveSig] int GetProcessId(out uint pid);
    }
    [ComImport, Guid("87CE5498-68D6-44E5-9215-6DA47EF883D8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface ISimpleAudioVolume
    {
        [PreserveSig] int SetMasterVolume(float v, ref Guid ctx);
        [PreserveSig] int GetMasterVolume(out float v);
        [PreserveSig] int SetMute([MarshalAs(UnmanagedType.Bool)] bool m, ref Guid ctx);
        [PreserveSig] int GetMute([MarshalAs(UnmanagedType.Bool)] out bool m);
    }
    [ComImport, Guid("f8679f50-850a-41cf-9c72-430f290290c8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IPolicyConfig
    {
        [PreserveSig] int GetMixFormat(string id, IntPtr f);
        [PreserveSig] int GetDeviceFormat(string id, int d, IntPtr f);
        [PreserveSig] int ResetDeviceFormat(string id);
        [PreserveSig] int SetDeviceFormat(string id, IntPtr a, IntPtr b);
        [PreserveSig] int GetProcessingPeriod(string id, int d, IntPtr a, IntPtr b);
        [PreserveSig] int SetProcessingPeriod(string id, IntPtr p);
        [PreserveSig] int GetShareMode(string id, IntPtr m);
        [PreserveSig] int SetShareMode(string id, IntPtr m);
        [PreserveSig] int GetPropertyValue(string id, IntPtr k, IntPtr v);
        [PreserveSig] int SetPropertyValue(string id, IntPtr k, IntPtr v);
        [PreserveSig] int SetDefaultEndpoint([MarshalAs(UnmanagedType.LPWStr)] string id, int role);
        [PreserveSig] int SetEndpointVisibility(string id, int v);
    }
}

// MARK: - Converter

/// Images through Windows' own codecs (WIC, supplied by the app layer); PDFs and documents through the app layer too;
/// data files here; audio and video through FFmpeg when it's installed. Same families and outputs as the Mac.
public static class Converter
{
    public static Func<string, string, string, double, string>? ConvertImage;     // src, ext, destDir, quality → output path
    public static Func<string, string, string, double, List<string>>? ConvertDocument;   // PDFs, documents, image → PDF/text

    static readonly string[] Docs = { "md", "markdown", "txt", "rtf", "html", "htm", "doc", "docx", "odt", "xml", "log" };
    static readonly string[] Data = { "csv", "tsv", "json" };

    static readonly string[] Images = { "jpg", "jpeg", "png", "gif", "bmp", "tif", "tiff", "heic", "heif", "webp", "jxr", "ico" };
    static readonly string[] Video = { "mp4", "mov", "mkv", "avi", "wmv", "m4v", "webm", "flv", "mpg" };
    static readonly string[] Audio = { "mp3", "m4a", "wav", "flac", "aac", "ogg", "wma", "opus", "aiff" };

    public static string FamilyOf(string p)
    {
        var e = Path.GetExtension(p).TrimStart('.').ToLowerInvariant();
        return e == "pdf" ? "pdf" : Data.Contains(e) ? "data" : Docs.Contains(e) ? "document"
            : Images.Contains(e) ? "image" : Video.Contains(e) ? "video" : Audio.Contains(e) ? "audio" : "unknown";
    }

    public static IEnumerable<string> Outputs(string family) => family switch
    {
        "image" => new[] { "png", "jpg", "tiff", "gif", "bmp", "pdf", "txt" },
        "pdf" => new[] { "png", "jpg", "tiff", "txt", "rtf", "docx", "doc", "odt", "html" },
        "document" => new[] { "pdf", "docx", "doc", "rtf", "odt", "html", "txt" },
        "data" => new[] { "csv", "tsv", "json" },
        "video" => Ffmpeg != null ? new[] { "mp4", "mov", "gif", "mp3", "m4a" } : Array.Empty<string>(),
        "audio" => Ffmpeg != null ? new[] { "mp3", "m4a", "wav", "flac" } : Array.Empty<string>(),
        _ => Array.Empty<string>(),
    };

    public static string Describe(string ext) => ext switch
    {
        "jpg" => "JPEG", "png" => "PNG", "tiff" => "TIFF", "bmp" => "Bitmap", "gif" => "GIF", "mp4" => "MP4 video", "mov" => "QuickTime video",
        "mp3" => "MP3 audio", "m4a" => "AAC audio", "wav" => "WAV audio", "flac" => "FLAC (lossless)",
        "txt" => "Text (.txt)", "docx" => "Word (.docx)", "doc" => "Word 97 (.doc)", "odt" => "OpenDocument", "pdf" => "PDF", _ => ext.ToUpperInvariant(),
    };

    static string? ffmpeg;
    public static string? Ffmpeg
    {
        get
        {
            if (ffmpeg != null) return ffmpeg.Length == 0 ? null : ffmpeg;
            var w = Platform.Win ? Platform.Run("where.exe", "ffmpeg", 3000).Split('\n').FirstOrDefault()?.Trim() : null;
            var bundled = Path.Combine(AppContext.BaseDirectory, "ffmpeg.exe");
            ffmpeg = File.Exists(bundled) ? bundled : !string.IsNullOrEmpty(w) && File.Exists(w) ? w : "";
            return ffmpeg.Length == 0 ? null : ffmpeg;
        }
    }

    // MARK: data files: CSV ⇄ TSV ⇄ JSON (an array of objects, first row = keys)

    static string DataFile(string src, string ext, string dest)
    {
        var inExt = Path.GetExtension(src).TrimStart('.').ToLowerInvariant();
        List<List<string>> rows;
        if (inExt == "json")
        {
            using var doc = System.Text.Json.JsonDocument.Parse(File.ReadAllText(src));
            var arr = doc.RootElement.ValueKind == System.Text.Json.JsonValueKind.Array ? doc.RootElement.EnumerateArray().ToList() : new() { doc.RootElement };
            var keys = new List<string>();
            foreach (var o in arr) if (o.ValueKind == System.Text.Json.JsonValueKind.Object) foreach (var p in o.EnumerateObject()) if (!keys.Contains(p.Name)) keys.Add(p.Name);
            rows = new() { keys };
            foreach (var o in arr)
                rows.Add(o.ValueKind == System.Text.Json.JsonValueKind.Object
                    ? keys.Select(k => o.TryGetProperty(k, out var v) ? (v.ValueKind == System.Text.Json.JsonValueKind.String ? v.GetString() ?? "" : v.GetRawText()) : "").ToList()
                    : new List<string> { o.ValueKind == System.Text.Json.JsonValueKind.String ? o.GetString() ?? "" : o.GetRawText() });
        }
        else rows = ParseDelimited(File.ReadAllText(src), inExt == "tsv" ? '\t' : ',');
        string outText;
        if (ext == "json")
        {
            var keys = rows.Count > 0 ? rows[0] : new List<string>();
            var list = rows.Skip(1).Select(r =>
            {
                var o = new Dictionary<string, object?>();
                for (var i = 0; i < keys.Count; i++)
                {
                    var v = i < r.Count ? r[i] : "";
                    o[keys[i]] = double.TryParse(v, System.Globalization.NumberStyles.Float, System.Globalization.CultureInfo.InvariantCulture, out var d) && v.Trim() == v && v.Length > 0 && !(v.Length > 1 && v[0] == '0' && v[1] != '.') ? d
                        : v is "true" or "false" ? v == "true" : v;
                }
                return o;
            }).ToList();
            outText = System.Text.Json.JsonSerializer.Serialize(list, new System.Text.Json.JsonSerializerOptions { WriteIndented = true, Encoder = System.Text.Encodings.Web.JavaScriptEncoder.UnsafeRelaxedJsonEscaping });
        }
        else
        {
            var sep = ext == "tsv" ? "\t" : ",";
            string Cell(string c) => ext == "tsv" ? c.Replace('\t', ' ').Replace("\r", "").Replace('\n', ' ')
                : c.IndexOfAny(new[] { ',', '"', '\n', '\r' }) >= 0 ? "\"" + c.Replace("\"", "\"\"") + "\"" : c;
            outText = string.Join("\r\n", rows.Select(r => string.Join(sep, r.Select(Cell))));
        }
        File.WriteAllText(dest, outText, new System.Text.UTF8Encoding(false));
        return dest;
    }

    static List<List<string>> ParseDelimited(string text, char sep)
    {
        var rows = new List<List<string>>(); var row = new List<string>(); var cell = new System.Text.StringBuilder();
        var quoted = false;
        for (var i = 0; i < text.Length; i++)
        {
            var c = text[i];
            if (quoted)
            {
                if (c == '"') { if (i + 1 < text.Length && text[i + 1] == '"') { cell.Append('"'); i++; } else quoted = false; }
                else cell.Append(c);
            }
            else if (c == '"' && cell.Length == 0) quoted = true;
            else if (c == sep) { row.Add(cell.ToString()); cell.Clear(); }
            else if (c == '\n' || c == '\r')
            {
                if (c == '\r' && i + 1 < text.Length && text[i + 1] == '\n') i++;
                row.Add(cell.ToString()); cell.Clear(); rows.Add(row); row = new();
            }
            else cell.Append(c);
        }
        if (cell.Length > 0 || row.Count > 0) { row.Add(cell.ToString()); rows.Add(row); }
        return rows;
    }

    public static List<string> Convert(string src, string ext, string outDir, double quality) { var made = Make(src, ext, outDir, quality); Tally.Count("files.made", made.Count); return made; }
    static List<string> Make(string src, string ext, string outDir, double quality)
    {
        var fam = FamilyOf(src);
        var dest = Remote.RemoteApi.UniquePath(Path.Combine(outDir, Path.GetFileNameWithoutExtension(src) + "." + ext));
        if (fam is "pdf" or "document" || (fam == "image" && ext is "pdf" or "txt"))
            return (ConvertDocument ?? throw new RemoteError("Document conversion isn't available"))(src, ext, outDir, quality);
        if (fam == "data") return new() { DataFile(src, ext, dest) };
        if (fam == "image")
        {
            if (ConvertImage == null) throw new RemoteError("Image conversion isn't available");
            return new() { ConvertImage(src, ext, outDir, quality) };
        }
        var ff = Ffmpeg ?? throw new RemoteError("Install FFmpeg to convert audio and video (winget install ffmpeg)");
        var args = ext switch
        {
            "gif" => $"-y -i \"{src}\" -vf \"fps=12,scale=640:-1:flags=lanczos\" \"{dest}\"",
            "mp3" => $"-y -i \"{src}\" -vn -b:a 192k \"{dest}\"",
            "m4a" => $"-y -i \"{src}\" -vn -c:a aac -b:a 192k \"{dest}\"",
            "wav" or "flac" => $"-y -i \"{src}\" -vn \"{dest}\"",
            _ => $"-y -i \"{src}\" -c:v libx264 -crf {(int)(30 - quality * 12)} -preset medium -c:a aac \"{dest}\"",
        };
        Platform.Run(ff, args, 60 * 60_000);
        if (!File.Exists(dest)) throw new RemoteError("FFmpeg couldn't convert it");
        return new() { dest };
    }
}
