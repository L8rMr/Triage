using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using System.Text.Json.Nodes;

namespace Triage;

/// One published Windows release, as version.json on the GitHub release describes it.
/// Signed: the installer carries Triage's publisher signature, so the updater may run it. Unsigned releases (before
/// signing is set up) are offered as a download for you to run instead; the updater never runs those itself.
public sealed record UpdateInfo(Version Version, string Sha, DateTime? Date, string? Note, string Url, string Sha256, bool Signed = true,
                                string? EdSignature = null);

/// Everything the updater checks before it lets Windows run an installer as administrator:
/// the download comes from this repo's releases, matches the SHA-256 published with it,
/// carries a valid Authenticode signature, and that signature is Triage's publisher's.
public static class UpdateCheck
{
    public const string Repo = "L8rMr/Triage";
    /// The newest Windows release's version.json, kept on its own "windows-feed" release so a Mac release can never
    /// become the "latest" one Windows reads (a plain download, so GitHub's API rate limit never applies).
    public const string Feed = "https://github.com/" + Repo + "/releases/download/windows-feed/version.json";
    public const string DownloadPrefix = "https://github.com/" + Repo + "/releases/download/";

    /// Who signs TriageSetup.exe: the certificate's name. Azure Trusted Signing renews its certificate every few
    /// days, so the name is what stays the same. Change it if the certificate is issued to a company name.
    public const string SignerName = "Alen Lvovich";
    /// Certificates from a PFX (WIN_CERT_PFX_BASE64) can be pinned by thumbprint instead. Upper-case hex, no spaces.
    public static readonly string[] SignerThumbprints = Array.Empty<string>();
    /// The issuing authority's name for Azure Trusted Signing certificates ("Microsoft ID Verified CS EOC CA 01", "… 02").
    public const string SignerIssuer = "Microsoft ID Verified CS";

    /// Reads version.json; null when anything is missing or points somewhere it shouldn't.
    public static UpdateInfo? Parse(string json)
    {
        try
        {
            if (JsonNode.Parse(json) is not JsonObject o) return null;
            var v = o["version"]?.GetValue<string>()?.Trim().TrimStart('v');
            var url = o["url"]?.GetValue<string>()?.Trim();
            var hash = o["sha256"]?.GetValue<string>()?.Trim().ToLowerInvariant();
            if (v == null || !Version.TryParse(v, out var version)) return null;
            if (url == null || !url.StartsWith(DownloadPrefix, StringComparison.OrdinalIgnoreCase) || !url.EndsWith(".exe", StringComparison.OrdinalIgnoreCase) || url.Contains("..")) return null;
            if (hash == null || hash.Length != 64 || !hash.All(Uri.IsHexDigit)) return null;
            DateTime? date = DateTime.TryParse(o["date"]?.GetValue<string>(), out var d) ? d.ToLocalTime() : null;
            var signed = o["signed"] is JsonValue sv && sv.TryGetValue<bool>(out var sb) ? sb : true;
            return new UpdateInfo(Norm(version), o["sha"]?.GetValue<string>() ?? "", date, o["note"]?.GetValue<string>(), url, hash, signed,
                                  o["edSignature"]?.GetValue<string>()?.Trim());
        }
        catch { return null; }
    }

    static Version Norm(Version v) => new(v.Major, v.Minor, Math.Max(v.Build, 0));

    public static bool IsNewer(UpdateInfo u, Version mine) => u.Version > Norm(mine);

    public static string Sha256(Stream s) => Convert.ToHexString(SHA256.HashData(s)).ToLowerInvariant();

    /// Triage's release key: the public half of the Ed25519 key that signs every release (the Mac's Sparkle key too).
    public const string ReleaseKey = "IphfQVKbzG2ffC1stLKPjeMj9sJXm/LKb3vKCNAZAWY=";

    /// An installer without Windows' code signature still installs in the app if the release build signed its bytes
    /// with the release key. Whatever the feed says, a file nobody signed never runs as administrator. Null when valid.
    public static string? RefuseReleaseKey(Stream held, UpdateInfo u)
    {
        const string no = "This update isn't signed by Triage, so it wasn't installed. Try again later, or get it from triage.alenlvovich.com.";
        if (u.EdSignature is not { Length: > 0 } b64) return no;
        try
        {
            var sig = Convert.FromBase64String(b64);
            var v = new Org.BouncyCastle.Crypto.Signers.Ed25519Signer();
            v.Init(false, new Org.BouncyCastle.Crypto.Parameters.Ed25519PublicKeyParameters(Convert.FromBase64String(ReleaseKey), 0));
            held.Position = 0;
            var buf = new byte[1 << 20];
            int n;
            while ((n = held.Read(buf, 0, buf.Length)) > 0) v.BlockUpdate(buf, 0, n);
            return v.VerifySignature(sig) ? null : no;
        }
        catch { return no; }
    }

    /// Not-yet-signed releases: only the published hash. Null when it matches.
    public static string? RefuseHash(Stream held, UpdateInfo u)
    {
        held.Position = 0;
        return Sha256(held) == u.Sha256 ? null : "The download didn't match the published version, so Triage didn't install it. Try again later.";
    }

    /// Null when the installer at `file` may run; otherwise the plain reason it may not.
    /// Hold `file` open with FileShare.Read while checking and starting it, so it can't change in between.
    public static string? Refuse(string file, Stream held, UpdateInfo u)
    {
        held.Position = 0;
        if (Sha256(held) != u.Sha256)
            return "The download didn't match the published version, so Triage didn't install it. Try again later.";
        if (!OperatingSystem.IsWindows()) return "Updates install on Windows only.";
        if (!SignatureTrusted(file))
            return "The update isn't signed, or Windows doesn't trust its signature, so Triage didn't install it.";
        if (!FromPublisher(file))
            return "The update is signed by someone other than Triage's publisher, so Triage didn't install it.";
        return null;
    }

    /// Whether the signer is Triage's publisher (by thumbprint, or by the certificate's name).
    public static bool FromPublisher(string file)
    {
        try
        {
            using var cert = new X509Certificate2(X509Certificate.CreateFromSignedFile(file));
            if (SignerThumbprints.Contains(cert.Thumbprint, StringComparer.OrdinalIgnoreCase)) return true;
            // the name alone isn't enough (anyone can get a certificate in a name): it must also come from the
            // certificate authority Azure Trusted Signing uses
            var issuer = cert.GetNameInfo(X509NameType.SimpleName, true) ?? "";
            return string.Equals(cert.GetNameInfo(X509NameType.SimpleName, false), SignerName, StringComparison.Ordinal)
                && issuer.StartsWith(SignerIssuer, StringComparison.Ordinal);
        }
        catch { return false; }
    }

    // MARK: WinVerifyTrust (Authenticode: signature intact, chain trusted, not revoked)

    static readonly Guid GenericVerifyV2 = new("00AAC56B-CD44-11d0-8CC2-00C04FC295EE");

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct WinTrustFileInfo
    {
        public uint cbStruct;
        [MarshalAs(UnmanagedType.LPWStr)] public string pcwszFilePath;
        public IntPtr hFile;
        public IntPtr pgKnownSubject;
    }

    [StructLayout(LayoutKind.Sequential)]
    struct TrustData
    {
        public uint cbStruct;
        public IntPtr pPolicyCallbackData;
        public IntPtr pSIPClientData;
        public uint dwUIChoice;
        public uint fdwRevocationChecks;
        public uint dwUnionChoice;
        public IntPtr pFile;
        public uint dwStateAction;
        public IntPtr hWVTStateData;
        public IntPtr pwszURLReference;
        public uint dwProvFlags;
        public uint dwUIContext;
        public IntPtr pSignatureSettings;
    }

    [DllImport("wintrust.dll", ExactSpelling = true, SetLastError = false, CharSet = CharSet.Unicode)]
    static extern int WinVerifyTrust(IntPtr hwnd, ref Guid action, ref TrustData data);

    public static bool SignatureTrusted(string file)
    {
        if (!OperatingSystem.IsWindows()) return false;
        var info = new WinTrustFileInfo { cbStruct = (uint)Marshal.SizeOf<WinTrustFileInfo>(), pcwszFilePath = file };
        var pInfo = Marshal.AllocHGlobal(Marshal.SizeOf<WinTrustFileInfo>());
        try
        {
            Marshal.StructureToPtr(info, pInfo, false);
            var data = new TrustData
            {
                cbStruct = (uint)Marshal.SizeOf<TrustData>(),
                dwUIChoice = 2,              // WTD_UI_NONE
                fdwRevocationChecks = 1,     // WTD_REVOKE_WHOLECHAIN
                dwUnionChoice = 1,           // WTD_CHOICE_FILE
                pFile = pInfo,
                dwStateAction = 1,           // WTD_STATEACTION_VERIFY
                dwProvFlags = 0x80,          // WTD_REVOCATION_CHECK_CHAIN_EXCLUDE_ROOT
            };
            var action = GenericVerifyV2;
            var result = WinVerifyTrust(new IntPtr(-1), ref action, ref data);
            data.dwStateAction = 2;          // WTD_STATEACTION_CLOSE
            WinVerifyTrust(new IntPtr(-1), ref action, ref data);
            return result == 0;
        }
        catch { return false; }
        finally
        {
            Marshal.DestroyStructure<WinTrustFileInfo>(pInfo);
            Marshal.FreeHGlobal(pInfo);
        }
    }
}
