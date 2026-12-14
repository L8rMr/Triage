using System.Linq;
using Triage.Cloud;
using Triage.Remote;

namespace Triage.App;

/// What to call your phone, from the phones paired with this PC: "iPhone" when they're all iPhones, "Android phone"
/// when they're all Android, "phone" before pairing or with a mix. iCloud only comes up when an iPhone is paired (or
/// this PC is already signed in to iCloud): Android phones get alerts and the way in through Triage push and the relay.
public static class Phone
{
    static (int ios, int android) Count()
    {
        try
        {
            var d = RemoteServer.Shared.DevicesSnapshot();
            return (d.Count(x => x.Os == "ios"), d.Count(x => x.Os == "android"));
        }
        catch { return (0, 0); }
    }

    /// "iPhone", "Android phone", or "phone" (mid-sentence).
    public static string Word { get { var (i, a) = Count(); return i > 0 && a == 0 ? "iPhone" : a > 0 && i == 0 ? "Android phone" : "phone"; } }
    /// Word at the start of a sentence or a heading: "iPhone", "Android phone", or "Phone".
    public static string Cap => Word == "phone" ? "Phone" : Word;
    /// With its article: "an iPhone", "an Android phone", or "a phone".
    public static string A => Word == "phone" ? "a phone" : "an " + Word;
    /// The settings section's name: "iPhone" with only iPhones paired, otherwise "Phone".
    public static string Section => Word == "iPhone" ? "iPhone" : "Phone";
    /// An iPhone is paired, so iCloud is worth mentioning.
    public static bool HasIPhone => Count().ios > 0;
    public static bool ShowICloud => HasIPhone || CloudKitWeb.Shared.HasToken;
}
