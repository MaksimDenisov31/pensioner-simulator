using System.Diagnostics;
using System.IO;
using System.Text.Json;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Shell;
using System.Windows.Threading;

namespace PensionerSimulator;

public static class Program
{
    [STAThread]
    public static int Main(string[] args)
    {
        if(args.Contains("--self-test")) return Checks.Run(args.Length>1?args[1]:"test-results.json");
        var app=new Application();
        try { app.Run(new MainWindow(args)); return Environment.ExitCode; }
        catch(Exception ex)
        {
            string dir=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"PensionerSimulator");
            Directory.CreateDirectory(dir); File.WriteAllText(Path.Combine(dir,"error.log"),ex.ToString()); return 1;
        }
    }
}

public sealed class MainWindow : Window
{
    readonly string savePath=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"PensionerSimulator","save.json");
    readonly Scene scene;
    readonly Border title=new();
    readonly TextBlock caption=new();
    readonly HashSet<Key> keys=[];
    readonly Stopwatch clock=Stopwatch.StartNew();
    readonly DispatcherTimer timer=new() { Interval=TimeSpan.FromMilliseconds(16.667) };
    double previous, autosave;
    bool saveEnabled=true;
    bool lastDark;
    public MainWindow(string[] args)
    {
        bool smoke=args.Contains("--smoke"); saveEnabled=!smoke;
        Game g;
        try { g=smoke?new Game():Game.Load(savePath); }
        catch(Exception ex) when(ex is IOException or JsonException or InvalidDataException or NullReferenceException)
        {
            // Preserve the damaged save before starting a fresh game.
            File.Copy(savePath,savePath+".backup-"+DateTime.Now.ToString("yyyyMMdd-HHmmss"),false);
            g=new Game { Message="Сохранение не удалось прочитать. Оригинал сохранён в резервной копии." };
        }
        Title="Симулятор пенсионера"; WindowStyle=WindowStyle.None; ResizeMode=ResizeMode.CanResize;
        MinWidth=1000; MinHeight=650; Width=Math.Clamp(g.Width,1000,SystemParameters.WorkArea.Width); Height=Math.Clamp(g.Height,650,SystemParameters.WorkArea.Height);
        MaxWidth=SystemParameters.WorkArea.Width; MaxHeight=SystemParameters.WorkArea.Height;
        WindowStartupLocation=WindowStartupLocation.CenterScreen;
        WindowChrome.SetWindowChrome(this,new WindowChrome { CaptionHeight=0,ResizeBorderThickness=new Thickness(6),CornerRadius=new CornerRadius(14),GlassFrameThickness=new Thickness(0) });
        var grid=new Grid(); grid.RowDefinitions.Add(new RowDefinition { Height=new GridLength(38) }); grid.RowDefinitions.Add(new RowDefinition()); Content=grid;
        title.Padding=new Thickness(10,0,10,0); grid.Children.Add(title);
        var row=new Grid(); row.ColumnDefinitions.Add(new ColumnDefinition { Width=new GridLength(100) }); row.ColumnDefinitions.Add(new ColumnDefinition()); row.ColumnDefinitions.Add(new ColumnDefinition { Width=new GridLength(100) }); title.Child=row;
        var traffic=new StackPanel { Orientation=Orientation.Horizontal,VerticalAlignment=VerticalAlignment.Center };
        row.Children.Add(traffic);
        Traffic(traffic,"#FF5F57","×",Close); Traffic(traffic,"#FEBC2E","−",()=>WindowState=WindowState.Minimized); Traffic(traffic,"#28C840","⤢",ToggleMaximize);
        caption.Text="Симулятор пенсионера  ·  0.1"; caption.FontFamily=new FontFamily("Segoe UI"); caption.FontSize=12; caption.HorizontalAlignment=HorizontalAlignment.Center; caption.VerticalAlignment=VerticalAlignment.Center;
        Grid.SetColumn(caption,1); row.Children.Add(caption);
        row.MouseLeftButtonDown+=(_,e)=> { if(e.ClickCount==2) ToggleMaximize(); else if(e.LeftButton==MouseButtonState.Pressed) DragMove(); };
        scene=new Scene(g) { Help=!smoke&&!File.Exists(savePath) }; Grid.SetRow(scene,1); grid.Children.Add(scene);
        scene.Changed=()=> { SetTheme(); Save(); };
        PreviewKeyDown+=(_,e)=> { if(e.Key==Key.F6) { ((Button)traffic.Children[0]).Focus(); e.Handled=true; return; } if(Keyboard.FocusedElement is Button) return; if(e.IsRepeat) return; keys.Add(e.Key); scene.HandleKey(e.Key); e.Handled=true; };
        PreviewKeyUp+=(_,e)=> { keys.Remove(e.Key); e.Handled=true; };
        Deactivated+=(_,_)=>keys.Clear();
        Closing+=(_,_)=> { Save(); timer.Stop(); };
        Loaded+=(_,_)=> { if(g.Maximized) WindowState=WindowState.Maximized; scene.Focus(); SetTheme(); timer.Start(); if(smoke) Dispatcher.BeginInvoke(new Action(()=>Smoke(args)),DispatcherPriority.ApplicationIdle); };
        timer.Tick+=(_,_)=>
        {
            double now=clock.Elapsed.TotalSeconds,dt=Math.Min(.05,now-previous); previous=now; scene.Time=now;
            if(WindowState==WindowState.Minimized) return;
            if(IsActive&&!scene.Help)
            {
                double dx=(keys.Contains(Key.D)||keys.Contains(Key.Right)?1:0)-(keys.Contains(Key.A)||keys.Contains(Key.Left)?1:0);
                double dy=(keys.Contains(Key.S)||keys.Contains(Key.Down)?1:0)-(keys.Contains(Key.W)||keys.Contains(Key.Up)?1:0);
                double len=Math.Sqrt(dx*dx+dy*dy); if(len>0) scene.Move(dx/len*145*dt,dy/len*145*dt);
            }
            if(now-autosave>5) { Save(); autosave=now; }
            if(lastDark!=scene.G.Dark) SetTheme();
            scene.InvalidateVisual();
        };
    }
    void ToggleMaximize() => WindowState=WindowState==WindowState.Maximized?WindowState.Normal:WindowState.Maximized;
    void Traffic(Panel row,string color,string glyph,Action action)
    {
        var button=new Button { Width=29,Height=29,Background=Brushes.Transparent,BorderThickness=new Thickness(0),Focusable=true };
        var template=new ControlTemplate(typeof(Button)); var g=new FrameworkElementFactory(typeof(Grid));
        var c=new FrameworkElementFactory(typeof(Border)); c.SetValue(Border.WidthProperty,14.0); c.SetValue(Border.HeightProperty,14.0); c.SetValue(Border.CornerRadiusProperty,new CornerRadius(7)); c.SetValue(Border.BackgroundProperty,(Brush)new BrushConverter().ConvertFromString(color)!); g.AppendChild(c);
        var text=new FrameworkElementFactory(typeof(TextBlock)); text.Name="Glyph"; text.SetValue(TextBlock.TextProperty,glyph); text.SetValue(TextBlock.FontSizeProperty,12.0); text.SetValue(TextBlock.ForegroundProperty,Brushes.Black); text.SetValue(TextBlock.HorizontalAlignmentProperty,HorizontalAlignment.Center); text.SetValue(TextBlock.VerticalAlignmentProperty,VerticalAlignment.Center); text.SetValue(UIElement.OpacityProperty,0.0); g.AppendChild(text); template.VisualTree=g;
        var trigger=new Trigger { Property=UIElement.IsMouseOverProperty,Value=true }; trigger.Setters.Add(new Setter(UIElement.OpacityProperty,1.0,"Glyph")); template.Triggers.Add(trigger);
        var keyboard=new Trigger { Property=UIElement.IsKeyboardFocusedProperty,Value=true }; keyboard.Setters.Add(new Setter(UIElement.OpacityProperty,1.0,"Glyph")); template.Triggers.Add(keyboard);
        button.Template=template;
        button.Click+=(_,e)=> { e.Handled=true; action(); }; row.Children.Add(button);
    }
    void SetTheme()
    {
        lastDark=scene.G.Dark; Background=title.Background=(Brush)new BrushConverter().ConvertFromString(lastDark?"#222D2A":"#FFFCF5")!;
        caption.Foreground=(Brush)new BrushConverter().ConvertFromString(lastDark?"#B8C6B9":"#70816D")!;
    }
    void Save()
    {
        if(!saveEnabled) return;
        try
        {
            var g=scene.G;
            if(WindowState==WindowState.Normal) { g.Width=ActualWidth; g.Height=ActualHeight; }
            if(WindowState!=WindowState.Minimized) g.Maximized=WindowState==WindowState.Maximized;
            g.Save(savePath);
        }
        catch(Exception ex) when(ex is IOException or UnauthorizedAccessException) { scene.G.Message="Не удалось сохранить прогресс. Проверьте доступ к папке сохранений."; }
    }
    void Smoke(string[] args)
    {
        try
        {
            int idx=Array.IndexOf(args,"--smoke"); string output=idx+1<args.Length?args[idx+1]:"artifacts"; Directory.CreateDirectory(output);
            if(File.Exists(Path.Combine(output,"smoke-ok.txt"))) File.Delete(Path.Combine(output,"smoke-ok.txt"));
            var checks=new List<string>();
            void Check(bool value,string name) { if(!value) throw new Exception(name); checks.Add(name); }
            scene.G.X=202; scene.G.Y=393; scene.Interact(); Check(scene.G.Day==2,"House interaction advances calendar");
            scene.G.X=380; scene.G.Y=470; scene.Interact(); Check(scene.G.Beds[0].Kind==0,"Nearby interaction plants correct bed");
            scene.Interact(); Check(scene.G.Beds[0].Water,"Second interaction waters bed");
            scene.G.X=202; scene.G.Y=393; scene.Move(0,-100); Check(scene.G.Y==393,"House collision prevents walking through wall");
            scene.HandleKey(Key.D3); Check(scene.Crop==2,"Seed selection keyboard shortcut");
            scene.HandleKey(Key.F1); Check(scene.Help,"Help keyboard shortcut"); scene.HandleKey(Key.Escape); Check(!scene.Help,"Escape closes help");
            var traffic=(StackPanel)((Grid)title.Child).Children[0];
            ((Button)traffic.Children[1]).RaiseEvent(new RoutedEventArgs(Button.ClickEvent)); Check(WindowState==WindowState.Minimized,"Minimize button action");
            WindowState=WindowState.Normal;
            ((Button)traffic.Children[2]).RaiseEvent(new RoutedEventArgs(Button.ClickEvent)); Check(WindowState==WindowState.Maximized,"Maximize button action");
            ((Button)traffic.Children[2]).RaiseEvent(new RoutedEventArgs(Button.ClickEvent)); Check(WindowState==WindowState.Normal,"Restore button action");
            bool hidden=true,shown=true;
            foreach(Button button in traffic.Children)
            {
                button.ApplyTemplate(); var glyph=(TextBlock)button.Template.FindName("Glyph",button);
                hidden &= glyph.Opacity==0;
                button.Focus(); shown &= glyph.Opacity==1;
                scene.Focus();
            }
            Check(hidden,"Window button symbols hidden at rest"); Check(shown,"Window button symbols shown on keyboard focus");
            scene.G=new Game();
            Width=1440; Height=900; WindowState=WindowState.Normal; UpdateLayout();
            for(int s=0;s<4;s++) for(int theme=0;theme<2;theme++)
            {
                scene.G.Day=1+s*7; scene.G.Dark=theme==1; scene.G.X=485; scene.G.Y=415; scene.G.Flowers=s==3?0:4; scene.G.TreeGrowth=s is 1 or 2?3:0;
                for(int i=0;i<12;i++) scene.G.Beds[i]=s==3&&i<8?new Bed():new Bed { Kind=i%3,Growth=i%4,Water=i%2==0,Weeds=i%5==0?1:0 };
                SetTheme(); Snapshot(Path.Combine(output,$"season-{s}-{theme}.png"));
            }
            scene.Help=true; Snapshot(Path.Combine(output,"help.png")); scene.Help=false;
            Width=1000; Height=650; UpdateLayout(); Snapshot(Path.Combine(output,"small-window.png"));
            Width=1440; Height=900; UpdateLayout();
            File.WriteAllText(Path.Combine(output,"ui-checks.json"),JsonSerializer.Serialize(checks,new JsonSerializerOptions { WriteIndented=true }));
            File.WriteAllText(Path.Combine(output,"smoke-ok.txt"),"Rendered all four seasons in both themes and help overlay.");
            ((Button)traffic.Children[0]).RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
        }
        catch(Exception ex) { File.WriteAllText("smoke-error.log",ex.ToString()); Environment.ExitCode=1; Close(); }
    }
    void Snapshot(string path)
    {
        scene.InvalidateVisual(); scene.UpdateLayout();
        var bitmap=new RenderTargetBitmap((int)ActualWidth,(int)ActualHeight,96,96,PixelFormats.Pbgra32); bitmap.Render(this);
        var png=new PngBitmapEncoder(); png.Frames.Add(BitmapFrame.Create(bitmap)); using var stream=File.Create(path); png.Save(stream);
    }
}
