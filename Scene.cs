using System.Globalization;
using System.Windows;
using System.Windows.Input;
using System.Windows.Media;

namespace PensionerSimulator;

public sealed class Scene : FrameworkElement
{
    public Game G;
    public int Crop;
    public bool Help;
    public double Time;
    public Action? Changed;
    private DrawingContext d = null!;
    private readonly Dictionary<int, Typeface> fonts = new();
    private readonly List<(Rect box, Action action)> buttons = new();
    private Point mouse;
    private int focus = -1;
    private static readonly string[] Greens = ["#78A55B", "#6E9C4B", "#AD9D64", "#D6E4E4"];
    private string Panel => G.Dark ? "#222D2A" : "#FFFCF5";
    private string Ink => G.Dark ? "#F1F1DF" : "#293D31";
    private string Muted => G.Dark ? "#A4B8AC" : "#7B8977";
    private string Soft => G.Dark ? "#33433A" : "#EEEFE3";
    private static readonly Dictionary<string,SolidColorBrush> brushes = new();
    private static SolidColorBrush B(string c) { if(brushes.TryGetValue(c,out var cached)) return cached; var b = new SolidColorBrush((Color)ColorConverter.ConvertFromString(c)); b.Freeze(); brushes[c]=b; return b; }
    public Scene(Game g)
    {
        G = g; Focusable = true; Cursor = Cursors.Arrow;
        MouseMove += (_, e) => { mouse = Logical(e.GetPosition(this)); InvalidateVisual(); };
        MouseDown += (_, e) =>
        {
            Focus(); Point p = Logical(e.GetPosition(this));
            foreach (var b in buttons.ToArray()) if (b.box.Contains(p)) { b.action(); Changed?.Invoke(); InvalidateVisual(); return; }
            if (Help) return;
            for (int i = 0; i < 12; i++) if (BedRect(i).Contains(p)) { InteractBed(i); Changed?.Invoke(); return; }
        };
    }
    public Point Logical(Point p) => new(p.X * 1440 / Math.Max(1, ActualWidth), p.Y * 860 / Math.Max(1, ActualHeight));
    public static Rect BedRect(int i) => i < 8 ? new Rect(350 + i % 4 * 72, 450 + i / 4 * 108, 60, 84) : new Rect(694 + (i - 8) % 2 * 104, 512 + (i - 8) / 2 * 84, 88, 65);
    public static readonly (string id, Point at, string label)[] Places = [
        ("house",new(202,393),"Дом · E: спать / R: пообедать — 20 ₽"),
        ("bath",new(880,392),"Баня · E: попариться — 30 ₽"),
        ("tree",new(160,554),"Яблони · E: полить / собрать"),
        ("flowers",new(211,658),"Цветник · E: полить"),
        ("gate",new(512,714),"Калитка · E: продать / R: семена — 60 ₽"),
        ("snow",new(770,713),"Дорожка · E: убрать снег")];
    public (int bed, string place, string hint) Target()
    {
        double dist = 95; int bed = -1; string place = "", hint = "Подойдите к грядке, дому, бане или саду";
        for (int i = 0; i < 12; i++)
        {
            var r = BedRect(i); double n = (new Point(G.X, G.Y) - new Point(r.X + r.Width / 2, r.Y + r.Height / 2)).Length;
            if (n < dist) { dist = n; bed = i; place = ""; var b = G.Beds[i]; hint = b.Kind < 0 ? $"E · Посадить: {Game.Crops[Crop]}" : b.Growth >= Game.GrowDays[b.Kind] ? "E · Собрать урожай" : b.Weeds > 0 ? "E · Прополоть" : b.Water ? "Грядка полита · рост после сна" : "E · Полить грядку"; }
        }
        foreach (var p in Places)
        {
            double n = (new Point(G.X, G.Y) - p.at).Length;
            if (n < dist) { dist = n; place = p.id; bed = -1; hint = p.label; }
        }
        if(bed is >=0 and <8 && G.Season==3) hint="Грядка замёрзла · зимой выращиваем в теплице";
        return (bed, place, hint);
    }
    public void Interact(bool alternate = false)
    {
        var t = Target();
        if (t.bed >= 0) G.Work(t.bed, Crop);
        else if (t.place != "") G.Use(t.place, alternate);
        else G.Message = "Подойдите поближе. WASD или стрелки — ходить.";
        Changed?.Invoke(); InvalidateVisual();
    }
    private void InteractBed(int i)
    {
        Rect r = BedRect(i);
        if ((new Point(G.X, G.Y) - new Point(r.X + r.Width / 2, r.Y + r.Height / 2)).Length <= 95) G.Work(i, Crop);
        else G.Message = "Сначала подойдите к этой грядке. WASD или стрелки — ходить.";
        InvalidateVisual();
    }
    public void Move(double dx, double dy)
    {
        double speed = G.Season == 3 && !G.SnowCleared ? 0.72 : 1;
        bool Free(double x, double y) => !new Rect(84, 217, 240, 150).Contains(x,y) && !new Rect(780,241,207,122).Contains(x,y);
        double x = Math.Clamp(G.X + dx * speed, 52, 1032), y = Math.Clamp(G.Y + dy * speed, 228, 727);
        if (Free(x, G.Y)) G.X = x;
        if (Free(G.X, y)) G.Y = y;
    }
    public void HandleKey(Key key)
    {
        if (key == Key.F1) Help = !Help;
        if (key == Key.Escape) Help = false;
        if (key is Key.D1 or Key.NumPad1) Crop = 0;
        if (key is Key.D2 or Key.NumPad2) Crop = 1;
        if (key is Key.D3 or Key.NumPad3) Crop = 2;
        if (key == Key.Tab) { focus = (focus + 1) % Math.Max(1, buttons.Count); InvalidateVisual(); }
        if (key == Key.Enter && focus >= 0 && focus < buttons.Count) { buttons[focus].action(); Changed?.Invoke(); }
        if (!Help && key == Key.E) Interact();
        if (!Help && key == Key.R) Interact(true);
        InvalidateVisual();
    }
    private void R(double x, double y, double w, double h, string color, double rad = 0, string? stroke = null)
        => d.DrawRoundedRectangle(B(color), stroke == null ? null : new Pen(B(stroke), 1.5), new Rect(x,y,w,h), rad,rad);
    private void E(double x, double y, double rx, double ry, string c) => d.DrawEllipse(B(c),null,new Point(x,y),rx,ry);
    private void L(double x, double y, double xx, double yy, string c, double width = 2) => d.DrawLine(new Pen(B(c),width),new(x,y),new(xx,yy));
    private void P(string c, params Point[] points)
    {
        var g = new StreamGeometry(); using (var ctx = g.Open()) { ctx.BeginFigure(points[0],true,true); ctx.PolyLineTo(points.Skip(1).ToArray(),true,false); } g.Freeze(); d.DrawGeometry(B(c),null,g);
    }
    private void T(string text, double x, double y, double size = 15, string? color = null, bool bold = false, double max = 1000)
    {
        int k = bold ? 1 : 0;
        if (!fonts.ContainsKey(k)) fonts[k] = new Typeface(new FontFamily("Segoe UI"),FontStyles.Normal,bold ? FontWeights.SemiBold : FontWeights.Normal,FontStretches.Normal);
        var ft = new FormattedText(text,CultureInfo.GetCultureInfo("ru-RU"),FlowDirection.LeftToRight,fonts[k],size,B(color ?? Ink),1.0) { MaxTextWidth = max, Trimming = TextTrimming.CharacterEllipsis };
        d.DrawText(ft,new(x,y));
    }
    private void Button(string text, double x, double y, double w, Action action, bool active = false)
    {
        Rect box = new(x,y,w,40); int idx = buttons.Count;
        R(x,y,w,40,active ? "#427755" : box.Contains(mouse) ? (G.Dark ? "#495E4D" : "#E2E9D8") : Soft,12,focus == idx ? "#D1A958" : null);
        T(text,x+13,y+10,14,active ? "#FFFFFF" : Ink,true,w-23); buttons.Add((box,action));
    }
    protected override void OnRender(DrawingContext dc)
    {
        d = dc; buttons.Clear();
        d.PushTransform(new ScaleTransform(ActualWidth / 1440,ActualHeight / 860));
        R(0,0,1440,860,G.Dark ? "#18231F" : "#F1F0E7");
        T("ТИХАЯ ЖИЗНЬ НА СВОЕЙ ЗЕМЛЕ",28,19,11,Muted,true);
        T("Симулятор пенсионера",28,37,29,Ink,true);
        T("Никуда не спешить. Растить своё. Радоваться простому.",30,78,13,Muted);
        for(int i=0;i<4;i++)
        {
            double x=545+i*122; R(x,27,112,54,i==G.Season ? "#427755" : Panel,17);
            T(Game.Seasons[i],x+18,35,15,i==G.Season ? "#FFFFFF" : Muted,true);
            T(i==G.Season ? $"День {G.SeasonDay} из 7" : new[]{"Посадки", "Урожай", "Запасы", "Отдых"}[i],x+18,56,11,i==G.Season ? "#D7E8D0" : Muted);
        }
        Button(G.Dark ? "Светлая тема" : "Тёмная тема",1104,30,158,()=>G.Dark=!G.Dark);
        Button("?  Помощь",1272,30,140,()=>Help=!Help);
        R(20,115,1050,638,"#B7C7A1",26);
        d.PushClip(new RectangleGeometry(new Rect(20,115,1050,638),26,26));
        DrawWorld(); d.Pop();
        DrawSidebar();
        R(20,768,1050,73,Panel,18);
        T(Target().hint,40,780,16,Ink,true,1010);
        T(G.Message,40,807,13,Muted,false,1000);
        T("WASD / ↑↓←→  ходить     E  действие     R  второе действие     1–3  семена     F1  помощь",32,846,10,Muted);
        if (Help) DrawHelp();
        d.Pop();
    }
    private void DrawWorld()
    {
        string grass = Greens[G.Season];
        R(20,115,1050,638,grass);
        R(20,115,1050,86,G.Season == 3 ? "#AFCCCE" : "#B2C7A1");
        for(int i=0;i<15;i++)
        {
            double x=30+i*81; E(x,163,58,43,G.Season==2?"#977E4C":G.Season==3?"#9EBABD":"#6D925C");
            E(x+30,178,42,38,G.Season==2?"#C1A15B":G.Season==3?"#C4D8D6":"#7C9F64");
        }
        // Quiet texture, kept deterministic across frames.
        var rng=new Random(31);
        for(int i=0;i<360;i++)
        {
            double x=rng.Next(35,1060),y=rng.Next(214,747);
            if(G.Season==3) E(x,y,1.8,1,"#F1F6ED");
            else { L(x,y,x+2,y-4,G.Season==2?"#BBA76C":"#8AAE65",1); }
        }
        // Paths between the house, greenhouse and gate.
        string path=G.Season==3&&!G.SnowCleared?"#E7EFEB":"#CFC3A0";
        R(181,349,50,373,path,18); R(184,384,720,40,path,16); R(488,399,48,350,path,18); R(509,690,500,40,path,14);
        for(int i=0;i<17;i++) E(510+(i%2)*9,428+i*17,9,3,G.Season==3&&!G.SnowCleared?"#CFDEDE":"#B7AD8D");
        // Fence with an opening at the gate.
        L(38,227,1051,227,"#D8D0AD",7); L(38,742,469,742,"#D8D0AD",7); L(559,742,1051,742,"#D8D0AD",7);
        for(int x=40;x<1060;x+=27)
        {
            R(x,206,7,37,"#EEE4C5",2);
            if(x<467||x>560) R(x,726,7,35,"#EEE4C5",2);
        }
        R(40,222,6,523,"#D8D0AD"); R(1044,222,6,523,"#D8D0AD");
        Building(87,231,236,133,false); Building(785,259,201,105,true);
        // Greenhouse glass, timber frame and raised beds.
        E(824,672,164,18,"#00000018");
        R(667,476,294,207,G.Season==3?"#BACDC0":"#A1BA8C",8,"#DAE6D3");
        P("#CADCC5",new(663,478),new(815,424),new(967,478));
        P("#DCE9DB",new(667,477),new(815,429),new(815,477));
        L(815,427,815,678,"#EAF1DB",5); L(667,477,961,477,"#F2F1D9",5);
        for(int x=667;x<=961;x+=98) L(x,478,x,681,"#E8EDD8",4);
        T("ТЕПЛИЦА",759,487,11,"#3F6651",true);
        for(int i=0;i<12;i++) DrawBed(i);
        // Garden trees: bare branches in winter, warm crowns in autumn.
        Tree(113,504,1); Tree(216,493,2);
        R(72,607,216,62,G.Season==3?"#C5D6D1":"#7A573E",15);
        for(int i=0;i<18;i++)
        {
            double x=89+(i%9)*22,y=625+(i/9)*24;
            if(G.Season!=3)
            {
                L(x,y+7,x,y-2,"#456843",2);
                if(G.Flowers>0) { for(int a=0;a<5;a++) E(x+Math.Cos(a*1.257)*4,y+Math.Sin(a*1.257)*4,3.8,3.8,i%2==0?"#ECD086":"#EBA8A0"); E(x,y,2,2,"#F9E8A6"); }
                else E(x,y,4,3,"#688E51");
            }
        }
        // Well, bench, firewood and small details.
        E(613,329,26,10,"#00000022"); R(590,291,47,37,"#969F91",8); E(613,292,24,10,"#D2D1AE"); E(613,292,16,6,"#4D7B84");
        L(588,286,588,252,"#77583A",5); L(638,286,638,252,"#77583A",5); P("#AF744F",new(578,257),new(613,235),new(648,257));
        R(338,286,58,13,"#B98A54",3); L(345,299,345,312,"#5F6345",4); L(389,299,389,312,"#5F6345",4);
        for(int i=0;i<5;i++) { R(953+(i%2)*14,389+(i/2)*10,20,9,"#8F6745",4); E(955+(i%2)*14,394+(i/2)*10,4,4,"#D7AF75"); }
        // World labels sit above objects, leaving the play area open.
        Label("ДОМ",152,202,99); Label("БАНЯ",839,227,91); Label("ЯБЛОНЕВЫЙ САД",71,562,218);
        Label("ЦВЕТНИК",122,682,114); Label("ОГОРОД",405,426,132);
        Label("ПРОДАТЬ УРОЖАЙ",420,734,191);
        if(G.Season==3 && !G.SnowCleared) for(int i=0;i<5;i++) E(688+i*43,710,23,9,"#F3F6EF");
        DrawGrandpa();
        if(G.Rain)
        {
            for(int i=0;i<70;i++) { double x=35+(i*137)%1020,y=120+(i*79+Time*170)%622; L(x,y,x-5,y+13,"#D7E5D77F",1); }
        }
        if(G.Season==3)
            for(int i=0;i<60;i++) { double x=25+(i*173+Math.Sin(Time+i)*10)%1040,y=120+(i*83+Time*(12+i%4*5))%620; E(x,y,1.4+i%3*0.4,1.4+i%3*0.4,"#F9FCF2"); }
        // Context ring around the selected interaction.
        var target=Target();
        if(target.bed>=0) { var b=BedRect(target.bed); d.DrawRoundedRectangle(null,new Pen(B("#FFF1BC"),3),new(b.X-3,b.Y-3,b.Width+6,b.Height+6),9,9); }
        R(40,130,220,47,"#FFFCF5E8",15); T(G.Weather,55,144,14,"#3C5943",true);
        R(850,132,195,43,"#FFFCF5E8",14); T($"Год {G.Year} · Участок № 67",864,144,13,"#3C5943");
    }
    private void Label(string t,double x,double y,double w) { R(x,y,w,23,"#F6F1DFCF",8); T(t,x+10,y+5,10,"#4C6249",true); }
    private void Building(double x,double y,double w,double h,bool bath)
    {
        E(x+w/2+7,y+h+9,w/2+10,14,"#00000020");
        R(x,y,w,h,bath?"#B98F5B":"#D8B77E",5);
        for(int j=0;j<h;j+=15) L(x+3,y+j,x+w-3,y+j,bath?"#A77D4F":"#C6A46F",2);
        R(x+w*.39,y+h-65,43,65,bath?"#74573F":"#856545",4); E(x+w*.39+34,y+h-31,2,2,"#E6C780");
        foreach(double xx in new[]{x+22,x+w-62}) { R(xx,y+35,39,39,"#E8DBB2",3); R(xx+4,y+39,31,31,"#7DADB1",2); L(xx+19,y+40,xx+19,y+70,"#EEE0B3",3); L(xx+4,y+54,xx+35,y+54,"#EEE0B3",3); }
        R(x+w-56,y-44,22,47,"#8B6850",2);
        P(bath?"#6F7F6B":"#A2604C",new(x-17,y+14),new(x+w/2,y-62),new(x+w+17,y+14));
        P(bath?"#8D9A7B":"#BB795D",new(x-17,y+14),new(x+w/2,y-62),new(x+w/2+14,y+14));
        L(x-15,y+16,x+w+15,y+16,"#F2D2A0",5);
        if(G.Season==3) { L(x-17,y+7,x+w/2,y-64,"#F3F5E9",8); L(x+w/2,y-64,x+w+17,y+7,"#F3F5E9",8); }
        if(bath && G.BathUsed) for(int i=0;i<5;i++) E(x+w-45+Math.Sin(Time+i)*9,y-53-i*12-(Time*8%12),10+i*2,8,"#DAE2D485");
    }
    private void Tree(double x,double y,int index)
    {
        E(x,y+16,43,12,"#00000017"); R(x-7,y-50,14,70,"#806346",4);
        L(x,y-20,x-27,y-70,"#806346",6); L(x,y-34,x+25,y-80,"#806346",5);
        if(G.Season==3) { L(x-25,y-70,x-15,y-69,"#FFFFFF",4); return; }
        string crown=G.Season==2?"#BF9B4D":"#4F7F4B";
        E(x-22,y-67,34,32,crown); E(x+22,y-74,34,32,crown); E(x,y-96,35,35,G.Season==2?"#D2AA55":"#6F9851"); E(x,y-62,40,28,G.Season==2?"#BE9246":"#66914C");
        if(G.TreeGrowth>=3) for(int i=0;i<6;i++) E(x-28+i%3*27,y-98+i/3*27,5,5,"#CA634E");
        if(G.Season==0) for(int i=0;i<8;i++) E(x-28+i%4*18,y-99+i/4*24,3,3,"#F2DEC2");
        if(G.TreeWater) E(x+5,y+24,4,2,"#90C9CB");
    }
    private void DrawBed(int i)
    {
        var r=BedRect(i); var b=G.Beds[i];
        R(r.X-3,r.Y-3,r.Width+6,r.Height+6,"#AD895B",7);
        R(r.X,r.Y,r.Width,r.Height,i<8&&G.Season==3?"#E2EAE2":b.Water?"#674B37":"#826044",5);
        for(int j=0;j<3;j++) L(r.X+8,r.Y+14+j*(r.Height-20)/3,r.Right-8,r.Y+14+j*(r.Height-20)/3,"#99734F",1);
        if(b.Kind<0) { if(i>=8||G.Season!=3) T("+",r.X+r.Width/2-5,r.Y+r.Height/2-12,21,"#BA9A6E"); return; }
        for(int j=0;j<6;j++)
        {
            double x=r.X+14+j%2*(r.Width-28),y=r.Y+16+j/2*(r.Height-28)/2;
            double size=4+b.Growth*1.1;
            L(x,y+5,x,y-5,"#41603E",2); E(x-4,y-2,size,size*.6,"#83A65A"); E(x+4,y-5,size,size*.6,"#66934C");
            if(b.Growth>=Game.GrowDays[b.Kind])
            {
                if(b.Kind==0) E(x,y+5,5,3.5,"#D5B276");
                else if(b.Kind==1) E(x,y+1,4,4,"#D9694E");
                else E(x,y+1,3,6,"#A8C75D");
            }
        }
        if(b.Weeds>0) { T("!",r.Right-13,r.Y+2,18,"#F9D995",true); L(r.X+9,r.Bottom-8,r.X+4,r.Bottom-21,"#B4BD67",2); }
        else if(!b.Water&&b.Growth<Game.GrowDays[b.Kind]) E(r.Right-8,r.Y+8,3,5,"#A8CCDB");
    }
    private void DrawGrandpa()
    {
        double x=G.X,y=G.Y; double bob=Math.Sin(Time*7)*.7;
        E(x+2,y+7,17,7,"#00000028");
        R(x-11,y-4,9,12,"#3E4F56",3); R(x+3,y-4,9,12,"#3E4F56",3);
        R(x-15,y-31+bob,29,30,G.Season==3?"#8C6C4E":"#82938B",8);
        L(x-15,y-25,x-21,y-8,"#C7AE8B",6); L(x+14,y-25,x+20,y-8,"#C7AE8B",6);
        L(x+24,y-12,x+24,y+10,"#735A40",3);
        E(x,y-42+bob,13,14,"#E2C49B"); E(x-11,y-45+bob,4,9,"#DEDAC8"); E(x+11,y-45+bob,4,9,"#DEDAC8");
        E(x,y-55+bob,16,6,"#C2BD9A"); R(x-12,y-62+bob,24,8,"#ADAE90",4);
        E(x-4,y-42+bob,1.5,1.5,"#4D4B3D"); E(x+5,y-42+bob,1.5,1.5,"#4D4B3D");
        L(x-3,y-34+bob,x+5,y-34+bob,"#EDE2CE",3);
    }
    private void DrawSidebar()
    {
        R(1088,115,332,638,Panel,23);
        E(1129,160,20,20,"#E4E9D6"); T("67",1117,148,19,"#537249",true);
        T("Дедушка",1163,135,22,Ink,true); T("67 лет · хозяин участка",1164,166,12,Muted);
        T("СИЛЫ",1110,207,11,Muted,true); T($"{G.Energy} / 100",1324,205,13,Ink,true);
        R(1110,231,286,9,Soft,5); if(G.Energy>0) R(1110,231,286*G.Energy/100,9,G.Energy<25?"#BF8652":"#80A773",5);
        T($"{G.Money:N0} ₽",1110,260,32,Ink,true); T("На семена и маленькие радости",1111,302,12,Muted);
        L(1110,336,1396,336,Soft,2);
        T("ЧТО ПОСАДИМ?",1110,356,11,Muted,true);
        for(int i=0;i<3;i++)
        {
            int c=i; Button($"{i+1}   {Game.Crops[i]}   ·   {G.Seeds[i]}",1110,381+i*49,286,()=>Crop=c,Crop==i);
        }
        T("В КОРЗИНЕ",1110,547,11,Muted,true);
        T($"Картофель  {G.Produce[0]}    Томаты  {G.Produce[1]}",1110,572,14);
        T($"Огурцы  {G.Produce[2]}    Яблоки  {G.Apples}",1110,596,14);
        L(1110,630,1396,630,Soft,2);
        string goal=G.Harvest>=30?"Настоящий дачник!":"Первый урожай";
        T(goal,1110,650,17,Ink,true); T($"Собрано: {G.Harvest} / 30    ·    Цветник: {G.Flowers}/5",1110,678,12,Muted);
        R(1110,707,286,6,Soft,3); if(G.Harvest>0) R(1110,707,286*Math.Min(30,G.Harvest)/30,6,"#C2A264",3);
        R(1088,768,332,73,Panel,18); T("День заканчивается дома",1107,780,15,Ink,true);
        T("Подойдите к двери и нажмите E.",1107,807,12,Muted);
    }
    private void DrawHelp()
    {
        buttons.Clear();
        R(0,0,1440,860,"#B0111B17"); R(355,133,730,600,Panel,26);
        T("Добро пожаловать на дачу",392,165,30,Ink,true); T("Небольшой симулятор спокойной жизни · версия 0.1",394,211,14,Muted);
        string[] lines=[
            "WASD или стрелки — ходить по участку. E — действие рядом.",
            "1, 2, 3 — выбрать овощ. На грядке E: посадить, полить, прополоть.",
            "Политые грядки без сорняков растут после сна. Урожай — через 3–4 дня.",
            "Дом: E — новый день, R — обед. Баня: E — восстановить силы.",
            "Калитка: E — продать всё из корзины, R — купить набор семян.",
            "Каждый сезон длится 7 дней. В начале сезона приходит пенсия.",
            "Зимой грядки замерзают; теплица работает круглый год.",
            "Летом и осенью яблони дают урожай. Цветы любят ежедневный полив.",
            "Зимой можно чистить дорожку справа от калитки за небольшую плату.",
            "Прогресс сохраняется после действий, при ходьбе и при выходе.",
            "Tab / Enter — выбрать / нажать кнопку. F1 / Esc — закрыть помощь."
        ];
        for(int i=0;i<lines.Length;i++) T(lines[i],394,259+i*31,14,Ink,false,655);
        Button("Пора на участок",394,642,650,()=>Help=false,true);
    }
}
