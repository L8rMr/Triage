using System;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Threading;

namespace Triage.App;

/// A game controller in Triage's window: the south button opens, east goes back, north searches, the shoulders step through the pages,
/// and the pad or left stick moves. It's read only while Rig is on and Triage is in front, so a game never shares it.
static class RigPad
{
    [StructLayout(LayoutKind.Sequential)] struct State { public uint Packet; public ushort Buttons; public byte Left, Right; public short X, Y, X2, Y2; }
    [DllImport("xinput1_4.dll", EntryPoint = "XInputGetState")] static extern int Read(int user, out State s);

    static DispatcherTimer? clock; static ushort was; static DateTime again; static uint packet; static bool missing;

    public static void Start() { if (missing || Demo.On) return; clock ??= Make(); clock.Start(); }
    public static void Stop() { clock?.Stop(); was = 0; }
    static DispatcherTimer Make() { var t = new DispatcherTimer(DispatcherPriority.Input) { Interval = TimeSpan.FromSeconds(2) }; t.Tick += (_, _) => Look(); return t; }

    static void Look()
    {
        var w = TriageApplication.Current?.Main; State s = default; var found = false;
        if (w is { IsActive: true }) try { found = Read(0, out s) == 0; } catch (Exception e) when (e is DllNotFoundException or EntryPointNotFoundException) { missing = true; clock!.Stop(); return; }
        clock!.Interval = found ? TimeSpan.FromMilliseconds(30) : TimeSpan.FromSeconds(2);      // nothing plugged in: a look now and then
        if (!found) { was = 0; return; }
        var b = s.Buttons; const int far = 18000;
        if (s.Y > far) b |= 1; if (s.Y < -far) b |= 2; if (s.X < -far) b |= 4; if (s.X > far) b |= 8;
        var pressed = (ushort)(b & ~was); var held = (b & 15) != 0 && (b & 15) == (was & 15) && DateTime.UtcNow > again;
        if (pressed != 0) again = DateTime.UtcNow.AddMilliseconds(420); else if (held) again = DateTime.UtcNow.AddMilliseconds(110);
        var first = packet == 0; packet = s.Packet; was = b; if (first || pressed == 0 && !held) return;
        RigShell.Used("pad");
        var go = held ? (ushort)(b & 15) : pressed;
        if ((go & 1) != 0) Press(w!, Key.Up); if ((go & 2) != 0) Press(w!, Key.Down); if ((go & 4) != 0) Press(w!, Key.Left); if ((go & 8) != 0) Press(w!, Key.Right);
        if ((pressed & 0x1000) != 0) { if (Keyboard.FocusedElement is ButtonBase k) k.RaiseEvent(new RoutedEventArgs(ButtonBase.ClickEvent, k)); else Press(w!, Key.Enter); }
        if ((pressed & 0x2000) != 0) Press(w!, Key.Escape);
        if ((pressed & 0x4000) != 0 && !w!.Asking && w.Page is CleanPage { CanClear: true } c) c.Dispatcher.BeginInvoke(c.ClearPicked);
        if ((pressed & 0x8000) != 0 && !w!.Asking) w.HeaderSearch?.FocusBox();
        if ((pressed & 0x0010) != 0) Press(w!, Key.Apps);
        if ((pressed & 0x0100) != 0) Step(w!, -1); if ((pressed & 0x0200) != 0) Step(w!, 1);
    }

    /// The same as the key on a keyboard, so everything that works by keyboard works from the couch.
    static void Press(Window w, Key key)
    {
        if (Keyboard.FocusedElement is not UIElement at || PresentationSource.FromVisual(at) == null) { w.MoveFocus(new TraversalRequest(FocusNavigationDirection.First)); return; }
        foreach (var e in new[] { Keyboard.KeyDownEvent, Keyboard.KeyUpEvent }) if (PresentationSource.FromVisual(at) is { } src) InputManager.Current.ProcessInput(new KeyEventArgs(Keyboard.PrimaryDevice, src, Environment.TickCount, key) { RoutedEvent = e });
    }

    static void Step(Shell w, int by)
    {
        if (w.Asking) return;
        var all = Nav.Main; all.AddRange(Nav.Pinned); all.Add(Nav.Settings); var i = all.FindIndex(n => Nav.IsOn(n.Route, w.Route)); if (i < 0) i = 0;
        w.Go(all[(i + by + all.Count) % all.Count].Route);
    }
}
