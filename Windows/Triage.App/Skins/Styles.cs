using System;
using System.Globalization;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Markup;

namespace Triage.App;

/// Windows' own controls (menus, drop-downs, sliders, text boxes, scroll bars, tooltips) drawn with the skin's parts, so they match
/// without a page doing anything. A skin changes them by painting Part.Menu, MenuItem, Field, Thumb, Knob, and Tip its way.
public static class Styles
{
    static ResourceDictionary? put;

    public static void Apply(Skin s)
    {
        var app = Application.Current;
        if (app == null) return;
        try
        {
            var d = (ResourceDictionary)XamlReader.Parse(Xaml(s));
            d["skin.font"] = s.Font; d["skin.small"] = s.SmallFont;
            var all = new ResourceDictionary(); all.MergedDictionaries.Add(d);
            // a skin's own templates come last, so they win
            if (s.MoreStyles is { Length: > 0 } own) all.MergedDictionaries.Add((ResourceDictionary)XamlReader.Parse($"<ResourceDictionary xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation' xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml' xmlns:t='clr-namespace:Triage.App;assembly=Triage'>{own}</ResourceDictionary>"));
            if (put != null) app.Resources.MergedDictionaries.Remove(put);
            app.Resources.MergedDictionaries.Add(put = all);
        }
        catch (Exception e)
        {
            Store.Trouble("styling the controls", e);
            if (TriageApplication.Current?.ShotsDir is string dir) System.IO.File.AppendAllText(System.IO.Path.Combine(dir, "errors.txt"), $"styles for {s.Id}: {e}\n");
        }
    }

    static string N(double v) => v.ToString("0.##", CultureInfo.InvariantCulture);
    static string N(Thickness t) => $"{N(t.Left)},{N(t.Top)},{N(t.Right)},{N(t.Bottom)}";
    static string H(System.Windows.Media.Color c) => $"#{c.A:X2}{c.R:X2}{c.G:X2}{c.B:X2}";

    static string Xaml(Skin s)
    {
        var t = s.T; var body = s.Size(13) * Look.TextScale; var small = s.Size(11) * Look.TextScale; var bar = s.BarWidth; var zoom = s.ZoomNow is var z && Math.Abs(z - 1) > 0.001 ? $"<Setter Property='LayoutTransform'><Setter.Value><ScaleTransform ScaleX='{z.ToString(CultureInfo.InvariantCulture)}' ScaleY='{z.ToString(CultureInfo.InvariantCulture)}'/></Setter.Value></Setter>" : "";
        // a skin that doesn't draw its own drop-downs shows them as fields
        var pop = double.IsNaN(s.HeightOf(Part.Popup)) ? Part.Field : Part.Popup;
        // and one that doesn't draw its own line in a menu gets a plain one
        var rule = double.IsNaN(s.HeightOf(Part.MenuLine)) ? $"<Border Height='1' Background='{H(t.LineUp)}' Margin='{N(s.PadOf(Part.MenuItem).Left)},5,{N(s.PadOf(Part.MenuItem).Right)},5'/>"
            : $"<t:Box Part='MenuLine' Height='{N(s.HeightOf(Part.MenuLine))}' Margin='{N(s.PadOf(Part.MenuLine))}'/>";
        var lead = double.IsNaN(s.ControlLeading) ? "" : $"<Setter Property='TextBlock.LineHeight' Value='{N(s.ControlLeading)}'/><Setter Property='TextBlock.LineStackingStrategy' Value='BlockLineHeight'/>";
        string Triggers(string face) => $@"<Trigger Property='IsMouseOver' Value='True'><Setter TargetName='{face}' Property='Hot' Value='True'/></Trigger>";
        return $@"
<ResourceDictionary xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation' xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml' xmlns:t='clr-namespace:Triage.App;assembly=Triage'>
<Style TargetType='ToolTip'>
  {lead}<Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='HasDropShadow' Value='False'/><Setter Property='FontFamily' Value='{{DynamicResource skin.small}}'/><Setter Property='FontSize' Value='{N(small)}'/>{zoom}
  <Setter Property='Foreground' Value='{H(((System.Windows.Media.SolidColorBrush)s.InkOf(Part.Tip, default)).Color)}'/><Setter Property='MaxWidth' Value='420'/>
  <Setter Property='ContentTemplate'><Setter.Value><DataTemplate><TextBlock Text='{{Binding}}' TextWrapping='Wrap'/></DataTemplate></Setter.Value></Setter>
  <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ToolTip'><t:Box Part='Tip'><ContentPresenter Margin='{N(s.PadOf(Part.Tip))}'/></t:Box></ControlTemplate></Setter.Value></Setter>
</Style>
<Style TargetType='ContextMenu'>
  {lead}<Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='HasDropShadow' Value='{s.MenuShadow}'/>{zoom}<Setter Property='FontFamily' Value='{{DynamicResource skin.font}}'/><Setter Property='FontSize' Value='{N(body)}'/><Setter Property='Foreground' Value='{H(t.Ink)}'/>
  <Setter Property='Grid.IsSharedSizeScope' Value='True'/>
  <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ContextMenu'>
    <t:Box x:Name='shell' Part='Menu'><ScrollViewer VerticalScrollBarVisibility='Auto' CanContentScroll='False' Margin='{N(s.PadOf(Part.Menu))}'><ItemsPresenter KeyboardNavigation.DirectionalNavigation='Cycle'/></ScrollViewer></t:Box>
  </ControlTemplate></Setter.Value></Setter>
</Style>
<Style TargetType='MenuItem'>
  <Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='FontWeight' Value='{s.MenuWeight}'/><Setter Property='Foreground' Value='{H(t.Ink)}'/><Setter Property='FocusVisualStyle' Value='{{x:Null}}'/>
  <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='MenuItem'>
    <Grid MinHeight='{N(s.HeightOf(Part.MenuItem))}' MinWidth='150'>
      <t:Box x:Name='face' Part='MenuItem'/>
      <Grid Margin='{N(s.PadOf(Part.MenuItem))}'>
        <Grid.ColumnDefinitions><ColumnDefinition Width='Auto' MinWidth='{N(s.MenuMark)}' SharedSizeGroup='mark'/><ColumnDefinition/><ColumnDefinition Width='Auto' SharedSizeGroup='keys'/><ColumnDefinition Width='Auto'/></Grid.ColumnDefinitions>
        <t:Sign x:Name='tick' Symbol='check' Size='14' Margin='0,0,{N(s.MenuMark > 0 ? Math.Max(0, s.MenuMark - 14) : 8)},0' Visibility='Collapsed'/>
        <ContentPresenter x:Name='words' Grid.Column='1' ContentSource='Header' RecognizesAccessKey='True' VerticalAlignment='Center'/>
        <TextBlock x:Name='keys' Grid.Column='2' Text='{{TemplateBinding InputGestureText}}' Margin='28,0,0,0' VerticalAlignment='Center' Foreground='{H(t.Dim)}'/>
        <t:Sign x:Name='more' Grid.Column='3' Symbol='forward' Size='14' Margin='16,0,-4,0' Visibility='Collapsed'/>
      </Grid>
      <Popup x:Name='PART_Popup' AllowsTransparency='True' Placement='Right' HorizontalOffset='2' VerticalOffset='-5' IsOpen='{{Binding IsSubmenuOpen, RelativeSource={{RelativeSource TemplatedParent}}}}' Focusable='False' PopupAnimation='None'>
        <t:Box Part='Menu'><ScrollViewer CanContentScroll='False' VerticalScrollBarVisibility='Auto' MaxHeight='520' Margin='{N(s.PadOf(Part.Menu))}'><ItemsPresenter Grid.IsSharedSizeScope='True' KeyboardNavigation.DirectionalNavigation='Cycle'/></ScrollViewer></t:Box>
      </Popup>
    </Grid>
    <ControlTemplate.Triggers>
      <Trigger Property='IsHighlighted' Value='True'><Setter TargetName='face' Property='Hot' Value='True'/><Setter Property='Foreground' Value='{H(((System.Windows.Media.SolidColorBrush)s.InkOf(Part.MenuItem, new State(Hover: true))).Color)}'/></Trigger>
      <Trigger Property='IsChecked' Value='True'><Setter TargetName='tick' Property='Visibility' Value='Visible'/></Trigger>
      <Trigger Property='IsCheckable' Value='True'><Setter TargetName='tick' Property='Visibility' Value='Hidden'/></Trigger>
      <MultiTrigger><MultiTrigger.Conditions><Condition Property='IsCheckable' Value='True'/><Condition Property='IsChecked' Value='True'/></MultiTrigger.Conditions><Setter TargetName='tick' Property='Visibility' Value='Visible'/></MultiTrigger>
      <Trigger Property='HasItems' Value='True'><Setter TargetName='more' Property='Visibility' Value='Visible'/></Trigger>
      <Trigger Property='IsEnabled' Value='False'><Setter Property='Foreground' Value='{H(t.Faint)}'/><Setter Property='FontWeight' Value='Normal'/></Trigger>
    </ControlTemplate.Triggers>
  </ControlTemplate></Setter.Value></Setter>
</Style>
<Style x:Key='{{x:Static MenuItem.SeparatorStyleKey}}' TargetType='Separator'>
  <Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='Separator'>{rule}</ControlTemplate></Setter.Value></Setter>
</Style>
<Style TargetType='TextBox'>
  {lead}<Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='FocusVisualStyle' Value='{{x:Null}}'/><Setter Property='FontSize' Value='{N(body)}'/>
  <Setter Property='Foreground' Value='{H(t.Ink)}'/><Setter Property='CaretBrush' Value='{H(t.Ink)}'/><Setter Property='SelectionBrush' Value='{H(s.Accent)}'/><Setter Property='Padding' Value='{N(s.PadOf(Part.Field))}'/>
  <Setter Property='MinHeight' Value='{N(s.HeightOf(Part.Field))}'/><Setter Property='BorderThickness' Value='1'/><Setter Property='VerticalContentAlignment' Value='Center'/><Setter Property='KeyboardNavigation.TabNavigation' Value='None'/><Setter Property='AllowDrop' Value='True'/>
  <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='TextBox'>
    <Grid><t:Box x:Name='face' Part='Search'/><DockPanel>
      <t:Sign x:Name='sign' DockPanel.Dock='Left' Symbol='{{TemplateBinding t:Aid.Sign}}' Size='16' Margin='{N(s.SignPad)}' VerticalAlignment='Center' Opacity='0.75' IsHitTestVisible='False'/>
      <Grid><TextBlock x:Name='hint' Text='{{TemplateBinding t:Aid.Hint}}' Foreground='{H(t.Dim)}' {s.HintLook} Margin='{{TemplateBinding Padding}}' Padding='2,0,0,0' VerticalAlignment='{{TemplateBinding VerticalContentAlignment}}' IsHitTestVisible='False' TextTrimming='CharacterEllipsis' Visibility='Collapsed'/>
      <ScrollViewer x:Name='PART_ContentHost' VerticalAlignment='{{TemplateBinding VerticalContentAlignment}}' Focusable='False'/></Grid></DockPanel></Grid>
    <ControlTemplate.Triggers>
      <Trigger Property='t:Aid.Sign' Value=''><Setter TargetName='sign' Property='Visibility' Value='Collapsed'/><Setter TargetName='face' Property='Part' Value='Field'/></Trigger>
      <Trigger Property='Text' Value=''><Setter TargetName='hint' Property='Visibility' Value='Visible'/></Trigger>
      <Trigger Property='IsKeyboardFocused' Value='True'><Setter TargetName='face' Property='Lit' Value='True'/></Trigger>
      <Trigger Property='IsEnabled' Value='False'><Setter TargetName='face' Property='Off' Value='True'/><Setter Property='Foreground' Value='{H(t.Faint)}'/></Trigger>
      <Trigger Property='BorderThickness' Value='0'><Setter TargetName='face' Property='Visibility' Value='Collapsed'/></Trigger>
    </ControlTemplate.Triggers>
  </ControlTemplate></Setter.Value></Setter>
</Style>
<Style TargetType='PasswordBox'>
  {lead}<Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='FocusVisualStyle' Value='{{x:Null}}'/><Setter Property='FontSize' Value='{N(body)}'/><Setter Property='Foreground' Value='{H(t.Ink)}'/><Setter Property='CaretBrush' Value='{H(t.Ink)}'/>
  <Setter Property='MinHeight' Value='{N(s.HeightOf(Part.Field))}'/><Setter Property='Padding' Value='{N(s.PadOf(Part.Field))}'/>
  <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='PasswordBox'><Grid><t:Box x:Name='face' Part='Field'/><ScrollViewer x:Name='PART_ContentHost' VerticalAlignment='Center' Focusable='False'/></Grid>
    <ControlTemplate.Triggers><Trigger Property='IsKeyboardFocused' Value='True'><Setter TargetName='face' Property='Lit' Value='True'/></Trigger></ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>
</Style>
<Style TargetType='ComboBoxItem'>
  {lead}<Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='FocusVisualStyle' Value='{{x:Null}}'/><Setter Property='Foreground' Value='{H(t.Ink)}'/>
  <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ComboBoxItem'>
    <Grid MinHeight='{N(s.HeightOf(Part.MenuItem))}'><t:Box x:Name='face' Part='MenuItem'/><ContentPresenter Margin='{N(s.PadOf(Part.MenuItem))}' VerticalAlignment='Center'/></Grid>
    <ControlTemplate.Triggers><Trigger Property='IsHighlighted' Value='True'><Setter TargetName='face' Property='Hot' Value='True'/><Setter Property='Foreground' Value='{H(((System.Windows.Media.SolidColorBrush)s.InkOf(Part.MenuItem, new State(Hover: true))).Color)}'/></Trigger></ControlTemplate.Triggers>
  </ControlTemplate></Setter.Value></Setter>
</Style>
<Style TargetType='ComboBox'>
  {lead}<Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='FontWeight' Value='{s.MenuWeight}'/><Setter Property='FocusVisualStyle' Value='{{x:Null}}'/><Setter Property='FontSize' Value='{N(body)}'/>
  <Setter Property='Foreground' Value='{H(t.Ink)}'/><Setter Property='MinHeight' Value='{N(s.HeightOf(pop))}'/><Setter Property='VerticalAlignment' Value='Center'/>
  <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ComboBox'>
    <Grid>
      <t:Box x:Name='face' Part='{pop}'/>
      <ToggleButton x:Name='press' Focusable='False' ClickMode='Press' IsChecked='{{Binding IsDropDownOpen, Mode=TwoWay, RelativeSource={{RelativeSource TemplatedParent}}}}'><ToggleButton.Template><ControlTemplate TargetType='ToggleButton'><Border Background='Transparent'/></ControlTemplate></ToggleButton.Template></ToggleButton>
      <ContentPresenter x:Name='words' IsHitTestVisible='False' Content='{{TemplateBinding SelectionBoxItem}}' ContentTemplate='{{TemplateBinding SelectionBoxItemTemplate}}' Margin='{N(s.PadOf(pop).Left)},0,30,0' VerticalAlignment='Center'/>
      <TextBox x:Name='PART_EditableTextBox' BorderThickness='0' Visibility='Collapsed' Margin='0,0,26,0' Background='Transparent'/>
      <t:Sign Symbol='{s.PopupSign}' Size='16' HorizontalAlignment='Right' Margin='0,0,10,0' IsHitTestVisible='False'/>
      <Popup x:Name='PART_Popup' AllowsTransparency='True' Placement='Bottom' VerticalOffset='4' IsOpen='{{TemplateBinding IsDropDownOpen}}' Focusable='False'>
        <t:Box Part='Menu' MinWidth='{{Binding ActualWidth, RelativeSource={{RelativeSource TemplatedParent}}}}'><ScrollViewer MaxHeight='{{TemplateBinding MaxDropDownHeight}}' Margin='{N(s.PadOf(Part.Menu))}' CanContentScroll='False' VerticalScrollBarVisibility='Auto'><ItemsPresenter KeyboardNavigation.DirectionalNavigation='Contained'/></ScrollViewer></t:Box>
      </Popup>
    </Grid>
    <ControlTemplate.Triggers>
      <Trigger Property='IsEditable' Value='True'><Setter TargetName='PART_EditableTextBox' Property='Visibility' Value='Visible'/><Setter TargetName='words' Property='Visibility' Value='Collapsed'/></Trigger>
      <Trigger Property='IsKeyboardFocusWithin' Value='True'><Setter TargetName='face' Property='Lit' Value='True'/></Trigger>
      {Triggers("face")}
      <Trigger Property='IsEnabled' Value='False'><Setter TargetName='face' Property='Off' Value='True'/><Setter Property='Foreground' Value='{H(t.Faint)}'/></Trigger>
    </ControlTemplate.Triggers>
  </ControlTemplate></Setter.Value></Setter>
</Style>
<Style TargetType='Slider'>
  <Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='FocusVisualStyle' Value='{{x:Null}}'/><Setter Property='IsMoveToPointEnabled' Value='True'/><Setter Property='VerticalAlignment' Value='Center'/>
  <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='Slider'>
    <Grid Height='{N(s.HeightOf(Part.Knob))}' Background='Transparent'>
      <t:Meter Live='True' VerticalAlignment='Center' Value='{{TemplateBinding Value}}' From='{{TemplateBinding Minimum}}' To='{{TemplateBinding Maximum}}' Inset='{N(s.KnobWidth / 2)}'/>
      <Track x:Name='PART_Track'><Track.Thumb><Thumb x:Name='knob'><Thumb.Template><ControlTemplate TargetType='Thumb'><t:Box x:Name='face' Part='Knob' Width='{N(s.KnobWidth)}' Height='{N(s.HeightOf(Part.Knob))}'/><ControlTemplate.Triggers>{Triggers("face")}<Trigger Property='IsDragging' Value='True'><Setter TargetName='face' Property='Down' Value='True'/></Trigger></ControlTemplate.Triggers></ControlTemplate></Thumb.Template></Thumb></Track.Thumb></Track>
      <t:Box x:Name='ring' Part='Row' Visibility='Collapsed' IsHitTestVisible='False'/>
    </Grid>
    <ControlTemplate.Triggers><Trigger Property='IsKeyboardFocused' Value='True'><Setter TargetName='ring' Property='Visibility' Value='Visible'/><Setter TargetName='ring' Property='Lit' Value='True'/></Trigger></ControlTemplate.Triggers>
  </ControlTemplate></Setter.Value></Setter>
</Style>
<Style TargetType='ProgressBar'>
  <Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ProgressBar'><t:Meter Live='True' VerticalAlignment='Center' Value='{{TemplateBinding Value}}' From='{{TemplateBinding Minimum}}' To='{{TemplateBinding Maximum}}'/></ControlTemplate></Setter.Value></Setter>
</Style>
{(s.ScrollBars != null ? s.ScrollBars : $@"<Style TargetType='ScrollBar'>
  <Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='Background' Value='Transparent'/><Setter Property='Width' Value='{N(bar)}'/><Setter Property='MinWidth' Value='{N(bar)}'/>
  <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ScrollBar'><Grid Background='Transparent'><Track x:Name='PART_Track' IsDirectionReversed='True'>
    <Track.DecreaseRepeatButton><RepeatButton Command='ScrollBar.PageUpCommand' Opacity='0' Focusable='False'/></Track.DecreaseRepeatButton><Track.IncreaseRepeatButton><RepeatButton Command='ScrollBar.PageDownCommand' Opacity='0' Focusable='False'/></Track.IncreaseRepeatButton>
    <Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType='Thumb'><Grid Background='Transparent'><t:Box x:Name='b' Part='Thumb' Margin='{N(s.ThumbInset)},2'/></Grid><ControlTemplate.Triggers><Trigger Property='IsMouseOver' Value='True'><Setter TargetName='b' Property='Hot' Value='True'/><Setter TargetName='b' Property='Margin' Value='{N(Math.Max(1, s.ThumbInset - 2))},2'/></Trigger></ControlTemplate.Triggers></ControlTemplate></Thumb.Template></Thumb></Track.Thumb></Track></Grid></ControlTemplate></Setter.Value></Setter>
  <Style.Triggers><Trigger Property='Orientation' Value='Horizontal'>
    <Setter Property='Width' Value='Auto'/><Setter Property='MinWidth' Value='0'/><Setter Property='Height' Value='{N(bar)}'/><Setter Property='MinHeight' Value='{N(bar)}'/>
    <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ScrollBar'><Grid Background='Transparent'><Track x:Name='PART_Track'>
      <Track.DecreaseRepeatButton><RepeatButton Command='ScrollBar.PageLeftCommand' Opacity='0' Focusable='False'/></Track.DecreaseRepeatButton><Track.IncreaseRepeatButton><RepeatButton Command='ScrollBar.PageRightCommand' Opacity='0' Focusable='False'/></Track.IncreaseRepeatButton>
      <Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType='Thumb'><Grid Background='Transparent'><t:Box Part='Thumb' Margin='2,{N(s.ThumbInset)}'/></Grid></ControlTemplate></Thumb.Template></Thumb></Track.Thumb></Track></Grid></ControlTemplate></Setter.Value></Setter>
  </Trigger></Style.Triggers>
</Style>")}
</ResourceDictionary>";
    }
}

/// An icon that can be named in a style.
public sealed class Sign : Decorator
{
    public static readonly DependencyProperty SymbolProperty = DependencyProperty.Register(nameof(Symbol), typeof(string), typeof(Sign), new PropertyMetadata("", (o, _) => ((Sign)o).Draw()));
    double size = 14;
    public string Symbol { get => (string)GetValue(SymbolProperty); set => SetValue(SymbolProperty, value); }
    public double Size { get => size; set { size = value; Draw(); } }
    void Draw() => Child = string.IsNullOrEmpty(Symbol) ? null : Skin.Current.Icon(Symbol, size, null).Also(i => { i.Width = i.Height = size; });
}
