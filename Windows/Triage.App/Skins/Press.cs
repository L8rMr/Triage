using System;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Automation.Peers;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;

namespace Triage.App;

/// What a skin paints behind something: one part, in one state.
public class Box : Decorator
{
    public static readonly DependencyProperty PartProperty = DependencyProperty.Register(nameof(Part), typeof(Part), typeof(Box), new FrameworkPropertyMetadata(Part.Card, FrameworkPropertyMetadataOptions.AffectsRender));
    public static readonly DependencyProperty HotProperty = DependencyProperty.Register(nameof(Hot), typeof(bool), typeof(Box), new FrameworkPropertyMetadata(false, FrameworkPropertyMetadataOptions.AffectsRender));
    public static readonly DependencyProperty DownProperty = DependencyProperty.Register(nameof(Down), typeof(bool), typeof(Box), new FrameworkPropertyMetadata(false, FrameworkPropertyMetadataOptions.AffectsRender));
    public static readonly DependencyProperty OnProperty = DependencyProperty.Register(nameof(On), typeof(bool), typeof(Box), new FrameworkPropertyMetadata(false, FrameworkPropertyMetadataOptions.AffectsRender));
    public static readonly DependencyProperty LitProperty = DependencyProperty.Register(nameof(Lit), typeof(bool), typeof(Box), new FrameworkPropertyMetadata(false, FrameworkPropertyMetadataOptions.AffectsRender));
    public static readonly DependencyProperty OffProperty = DependencyProperty.Register(nameof(Off), typeof(bool), typeof(Box), new FrameworkPropertyMetadata(false, FrameworkPropertyMetadataOptions.AffectsRender));
    public Part Part { get => (Part)GetValue(PartProperty); set => SetValue(PartProperty, value); }
    public bool Hot { get => (bool)GetValue(HotProperty); set => SetValue(HotProperty, value); }
    public bool Down { get => (bool)GetValue(DownProperty); set => SetValue(DownProperty, value); }
    public bool On { get => (bool)GetValue(OnProperty); set => SetValue(OnProperty, value); }
    /// Has the keyboard.
    public bool Lit { get => (bool)GetValue(LitProperty); set => SetValue(LitProperty, value); }
    public bool Off { get => (bool)GetValue(OffProperty); set => SetValue(OffProperty, value); }
    bool partial, alt;
    public bool Partial { get => partial; set { partial = value; InvalidateVisual(); } }
    public bool Alt { get => alt; set { alt = value; InvalidateVisual(); } }
    public State State => new(Hot, Down, On, Lit, Off, Partial, Alt);
    public Thickness Padding { get; set; }

    public Box() { SnapsToDevicePixels = true; }
    /// With a part's own padding.
    public Box(Part part, UIElement? child = null) : this() { Part = part; Padding = Skin.Current.PadOf(part); Child = child!; }

    protected override Size MeasureOverride(Size a)
    {
        double w = Padding.Left + Padding.Right, h = Padding.Top + Padding.Bottom;
        if (Child == null) return new Size(w, h);
        Child.Measure(new Size(Math.Max(0, a.Width - w), Math.Max(0, a.Height - h)));
        return new Size(Child.DesiredSize.Width + w, Child.DesiredSize.Height + h);
    }
    protected override Size ArrangeOverride(Size f)
    {
        Child?.Arrange(new Rect(Padding.Left, Padding.Top, Math.Max(0, f.Width - Padding.Left - Padding.Right), Math.Max(0, f.Height - Padding.Top - Padding.Bottom)));
        return f;
    }
    protected override void OnRender(DrawingContext dc)
    {
        // hit anywhere in it, even where the skin paints nothing
        dc.DrawRectangle(Brushes.Transparent, null, new Rect(RenderSize));
        Skin.Current.Paint(dc, Part, new Rect(RenderSize), State);
        if (Part == Part.Page) Ground.Draw(dc, new Rect(RenderSize));
    }
}

/// Anything you press: a button, a tab, a tick box, a tool tile. A real button, so the keyboard and screen readers work everywhere,
/// painted by the skin.
public class Press : ButtonBase
{
    public readonly Part Part;
    readonly Box face; readonly ContentPresenter inside = new();
    readonly TranslateTransform move = new();
    bool on, partial;
    public bool On { get => on; set { on = value; Update(); } }
    public bool Partial { get => partial; set { partial = value; Update(); } }
    /// Hover told from outside (a window button under Windows' own snap menu gets no mouse of ours).
    public bool Hot { get => hot; set { if (hot == value) return; hot = value; Update(); } }
    bool hot;
    public AutomationControlType Kind = AutomationControlType.Button;
    /// What to do as the state changes, for insides that aren't just colored text.
    public event Action<State>? Changed;

    public Press(Part part, object? content = null, Action? act = null, string? name = null)
    {
        Part = part; Content = content;
        var s = Skin.Current;
        face = new Box { Part = part };
        Template = null; FocusVisualStyle = null; Cursor = Cursors.Hand; Background = Brushes.Transparent; SnapsToDevicePixels = true;
        Padding = s.PadOf(part); FontFamily = s.Font; FontSize = s.Size(13) * Look.TextScale;
        HorizontalContentAlignment = part is Part.Nav or Part.NavChild or Part.Row or Part.Line or Part.Tile or Part.Act or Part.MenuItem or Part.Head ? HorizontalAlignment.Stretch : HorizontalAlignment.Center;
        VerticalContentAlignment = VerticalAlignment.Center;
        inside.RenderTransform = move;
        face.Child = inside;
        AddVisualChild(face);
        if (name != null) AutomationProperties.SetName(this, name);
        if (act != null) Click += (_, e) => { e.Handled = true; act(); };
        IsEnabledChanged += (_, _) => Update(); MouseEnter += (_, _) => Update(); MouseLeave += (_, _) => Update();
        IsKeyboardFocusedChanged += (_, _) => Update();
        Update();
    }

    protected override void OnIsPressedChanged(DependencyPropertyChangedEventArgs e) { base.OnIsPressedChanged(e); Update(); }
    protected override void OnContentChanged(object was, object now) { base.OnContentChanged(was, now); if (inside != null) inside.Content = now; }

    public State State => new(IsMouseOver && IsEnabled || hot, IsPressed, On, IsKeyboardFocused && InputManager.Current.MostRecentInputDevice is KeyboardDevice, !IsEnabled, Partial);

    void Update()
    {
        var s = State; var k = Skin.Current;
        face.Hot = s.Hover; face.Down = s.Down; face.On = s.On; face.Lit = s.Focus; face.Off = s.Off; face.Partial = s.Partial;
        Foreground = k.InkOf(Part, s);
        var n = k.Nudge(Part, s); move.X = n.X; move.Y = n.Y;
        Changed?.Invoke(s);
    }

    protected override int VisualChildrenCount => 1;
    protected override Visual GetVisualChild(int i) => face;
    protected override Size MeasureOverride(Size a)
    {
        inside.Margin = Padding; inside.HorizontalAlignment = HorizontalContentAlignment; inside.VerticalAlignment = VerticalContentAlignment;
        face.Measure(a); return face.DesiredSize;
    }
    protected override Size ArrangeOverride(Size f) { face.Arrange(new Rect(f)); return f; }

    protected override AutomationPeer OnCreateAutomationPeer() => new Peer(this);
    sealed class Peer : ButtonBaseAutomationPeer, System.Windows.Automation.Provider.IInvokeProvider, System.Windows.Automation.Provider.IToggleProvider
    {
        readonly Press p;
        public Peer(Press p) : base(p) { this.p = p; }
        protected override AutomationControlType GetAutomationControlTypeCore() => p.Part is Part.Tick or Part.Switch ? AutomationControlType.CheckBox : p.Part is Part.Radio or Part.Choice ? AutomationControlType.RadioButton : p.Kind;
        protected override string GetClassNameCore() => "Button";
        public override object GetPattern(PatternInterface i) => i == PatternInterface.Invoke || i == PatternInterface.Toggle && p.Part is Part.Tick or Part.Switch or Part.Radio or Part.Choice ? this : base.GetPattern(i);
        public void Invoke() => p.Dispatcher.BeginInvoke(() => p.RaiseEvent(new RoutedEventArgs(ClickEvent, p)));
        public void Toggle() => Invoke();
        public ToggleState ToggleState => p.Partial ? ToggleState.Indeterminate : p.On ? ToggleState.On : ToggleState.Off;
        protected override string GetNameCore() => AutomationProperties.GetName(p) is { Length: > 0 } n ? n : Ui.WordsIn(p.Content);
    }
}
