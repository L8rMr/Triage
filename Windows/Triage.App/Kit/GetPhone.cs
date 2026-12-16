using System;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;

namespace Triage.App;

/// "Get Triage on your phone": a QR for https://triage.fyi/get/?from=pc. The page sends an iPhone to the App Store
/// (TestFlight for now) and an Android phone to the APK, so one code works for both. Drawn here with QRCoder, the
/// same as pairing; nothing is fetched. Always in Settings › iPhone; on Home until a phone has paired once, or it's closed.
public static class GetPhone
{
    public const string Url = "https://triage.fyi/get/?from=pc";
    public const string IPhoneUrl = "https://triage.fyi/get/?p=ios&from=pc";
    public const string AndroidUrl = "https://triage.fyi/get/?p=android&from=pc";
    static System.Windows.Media.Imaging.BitmapSource? qr;

    static void Go(string url) { try { Platform.Open(url); } catch { } }

    /// Home's copy shows only until a phone has paired once (remembered, so forgetting them all doesn't bring it back).
    public static bool ShowOnHome()
    {
        if (Triage.Remote.RemoteServer.Shared.DevicesSnapshot().Count > 0) Store.Set("getPhone.everPaired", true);
        return !Store.Bool("getPhone.everPaired") && !Store.Bool("getPhone.dismissed");
    }

    public static Border Card(Action? close = null)
    {
        qr ??= PairingWindow.Qr(Url);
        var text = Ui.V(6,
            Ui.T("Get Triage on your phone", 16, FontWeights.SemiBold, wrap: true),
            Ui.T("Point your phone's camera at the code. It opens the right place for an iPhone or an Android phone. Then pair it here in a minute: vitals on your home screen, and help from the couch.", 12, color: Look.Secondary, wrap: true),
            Ui.H(8, Ui.Btn("iPhone", () => Go(IPhoneUrl), small: true), Ui.Btn("Android", () => Go(AndroidUrl), small: true),
                Ui.T("or type triage.fyi/get", 12, color: Look.Secondary).Also(t => t.VerticalAlignment = VerticalAlignment.Center)));
        var row = new DockPanel { LastChildFill = true };
        if (close != null)
        {
            var x = Ui.IconBtn("xmark", close, $"Hide this. It stays in Settings › {Phone.Section}.", 10);
            x.VerticalAlignment = VerticalAlignment.Top;
            DockPanel.SetDock(x, Dock.Right);
            row.Children.Add(x);
        }
        if (qr != null)
        {
            var img = new Image { Source = qr, Width = 120, Height = 120, Stretch = Stretch.Uniform };
            RenderOptions.SetBitmapScalingMode(img, BitmapScalingMode.NearestNeighbor);
            System.Windows.Automation.AutomationProperties.SetName(img, "QR code for triage.fyi/get");
            var tile = new Border { Background = Brushes.White, CornerRadius = new CornerRadius(8), Padding = new Thickness(6), Child = img, Margin = new Thickness(0, 0, 18, 0), VerticalAlignment = VerticalAlignment.Center };
            DockPanel.SetDock(tile, Dock.Left);
            row.Children.Add(tile);
        }
        text.VerticalAlignment = VerticalAlignment.Center;
        row.Children.Add(text);
        return Ui.Card(row);
    }
}
