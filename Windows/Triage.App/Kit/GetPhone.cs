using System;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;

namespace Triage.App;

/// "Get Triage on your phone": a QR for https://triage.fyi/get/?from=pc. The page sends an iPhone to the App Store
/// (TestFlight for now) and an Android phone to the APK, so one code works for both. Drawn here with QRCoder, the
/// same as pairing; nothing is fetched. Always in Settings › Phone; on Home until a phone has paired once, or it's closed.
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

    public static FrameworkElement Card(Action? close = null)
    {
        qr ??= PairingWindow.Qr(Url);
        var text = Ui.V(6, Ui.Head("Get Triage on your phone"),
            Ui.T("Point your phone's camera at the code. It opens the right place for an iPhone or an Android phone. Then pair it here in a minute, and see how this PC is from anywhere.", 13, color: Look.Secondary, wrap: true),
            // in a narrow card the address goes under the buttons instead of off the edge
            new WrapPanel { Margin = new Thickness(0, 6, 0, 0), Children = { Ui.Btn("iPhone", () => Go(IPhoneUrl)).Also(b => { b.MinWidth = 100; b.Margin = new Thickness(0, 0, 8, 0); }), Ui.Btn("Android", () => Go(AndroidUrl)).Also(b => { b.MinWidth = 100; b.Margin = new Thickness(0, 0, 8, 0); }), Ui.T("or type triage.fyi/get", 13, color: Look.Secondary).Also(t => { t.VerticalAlignment = VerticalAlignment.Center; t.Margin = new Thickness(0, 4, 0, 0); }) } });
        var row = new DockPanel { LastChildFill = true };
        if (close != null)
        {
            var x = Ui.IconBtn("close", close, $"Hide this. It stays in Settings, {Phone.Section}.", 11);
            x.VerticalAlignment = VerticalAlignment.Top;
            DockPanel.SetDock(x, Dock.Right);
            row.Children.Add(x);
        }
        if (qr != null) { var c = Code(qr, 120, "QR code for triage.fyi/get"); c.Margin = new Thickness(0, 0, 20, 0); DockPanel.SetDock(c, Dock.Left); row.Children.Add(c); }
        text.VerticalAlignment = VerticalAlignment.Center;
        row.Children.Add(text);
        return Ui.Card(row);
    }

    /// A code on white, whatever the theme: a camera has to read it.
    public static Border Code(System.Windows.Media.Imaging.BitmapSource qr, double size, string name)
    {
        var img = new Image { Source = qr, Width = size, Height = size, Stretch = Stretch.Uniform };
        RenderOptions.SetBitmapScalingMode(img, BitmapScalingMode.NearestNeighbor);
        System.Windows.Automation.AutomationProperties.SetName(img, name);
        return new Border { Background = Brushes.White, CornerRadius = new CornerRadius(Math.Min(8, Look.Radius)), Padding = new Thickness(6), Child = img, VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Left, Effect = Ground.Upright };
    }
}
