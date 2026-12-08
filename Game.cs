using System.IO;
using System.Text.Json;

namespace PensionerSimulator;

public sealed class Bed
{
    public int Kind { get; set; } = -1;
    public int Growth { get; set; }
    public bool Water { get; set; }
    public int Weeds { get; set; }
}

public sealed class Game
{
    public static readonly string[] Seasons = ["Весна", "Лето", "Осень", "Зима"];
    public static readonly string[] Crops = ["Картофель", "Помидоры", "Огурцы"];
    public static readonly int[] GrowDays = [3, 4, 3];
    public int Day { get; set; } = 1;
    public int Season => ((Day - 1) / 7) % 4;
    public int SeasonDay => (Day - 1) % 7 + 1;
    public int Year => (Day - 1) / 28 + 1;
    public int Energy { get; set; } = 100;
    public int Money { get; set; } = 500;
    public int[] Seeds { get; set; } = [8, 8, 8];
    public int[] Produce { get; set; } = [0, 0, 0];
    public int Harvest { get; set; }
    public int Apples { get; set; }
    public int TreeGrowth { get; set; }
    public bool TreeWater { get; set; }
    public int Flowers { get; set; }
    public bool FlowerWater { get; set; }
    public bool BathUsed { get; set; }
    public bool Ate { get; set; }
    public bool SnowCleared { get; set; }
    public double X { get; set; } = 405;
    public double Y { get; set; } = 400;
    public bool Dark { get; set; }
    public double Width { get; set; } = 1440;
    public double Height { get; set; } = 900;
    public bool Maximized { get; set; }
    public Bed[] Beds { get; set; } = Enumerable.Range(0, 12).Select(_ => new Bed()).ToArray();
    public string Message { get; set; } = "Добро пожаловать на дачу! Подойдите к грядке и нажмите E.";
    public bool Rain => Season != 3 && Day % 4 == 0;
    public string Weather => Season == 3 ? "Тихий снег · −8°" : Rain ? "Дождь · +14°" : Season == 1 ? "Солнечно · +25°" : Season == 2 ? "Свежо · +11°" : "Солнечно · +17°";
    public bool Spend(int n)
    {
        if (Energy < n) { Message = "Устал… Пора домой: поесть или поспать."; return false; }
        Energy -= n; return true;
    }
    public void Work(int index, int crop)
    {
        Bed b = Beds[index];
        if (index < 8 && Season == 3) { Message = "Земля промёрзла. Зимой выращиваем только в теплице."; return; }
        if (b.Kind < 0)
        {
            if (Seeds[crop] == 0) { Message = "Семена закончились. Купите набор у калитки за 60 ₽."; return; }
            if (!Spend(6)) return;
            Seeds[crop]--; b.Kind = crop; b.Growth = 0; b.Water = Rain && index < 8; b.Weeds = 0;
            Message = $"Посажено: {Crops[crop].ToLower()}. Теперь полейте грядку.";
        }
        else if (b.Growth >= GrowDays[b.Kind])
        {
            if (!Spend(5)) return;
            Produce[b.Kind] += 3; Harvest += 3;
            Message = $"Урожай собран: {Crops[b.Kind].ToLower()} +3. Продать можно у калитки.";
            b.Kind = -1; b.Growth = 0; b.Water = false; b.Weeds = 0;
        }
        else if (b.Weeds > 0)
        {
            if (!Spend(4)) return;
            b.Weeds = 0; Message = "Сорняки убраны. Растениям стало легче дышать.";
        }
        else if (!b.Water)
        {
            if (!Spend(3)) return;
            b.Water = true; Message = "Грядка полита. Рост происходит после сна.";
        }
        else Message = "Грядка в порядке. Пусть растёт до следующего дня.";
    }
    public void Sleep()
    {
        int old = Season;
        for (int i = 0; i < Beds.Length; i++)
        {
            Bed b = Beds[i];
            if (b.Kind < 0) continue;
            if (b.Water && b.Weeds == 0) b.Growth = Math.Min(GrowDays[b.Kind], b.Growth + 1);
            if (Day % 3 == 0 && b.Growth < GrowDays[b.Kind]) b.Weeds = 1;
        }
        if (TreeWater && Season is 1 or 2) TreeGrowth = Math.Min(3, TreeGrowth + 1);
        if (FlowerWater && Season != 3) Flowers = Math.Min(5, Flowers + 1);
        else if (Season != 3) Flowers = Math.Max(0, Flowers - 1);
        Day++; Energy = 100; BathUsed = false; Ate = false; SnowCleared = false; TreeWater = false; FlowerWater = false;
        for (int i = 0; i < Beds.Length; i++)
        {
            if (Season == 3 && i < 8) { Beds[i] = new Bed(); continue; }
            Beds[i].Water = Rain && i < 8;
        }
        if (Season == 3) { Flowers = 0; TreeGrowth = 0; }
        if (SeasonDay == 1) Money += 350;
        Message = old == Season ? $"Доброе утро! {Seasons[Season]}, день {SeasonDay}. Силы восстановлены." : $"Пришла {Seasons[Season].ToLower()}! Пенсия +350 ₽. " + (Season == 3 ? "Открытые грядки ушли на зимовку." : "Впереди новые дачные заботы.");
    }
    public void Use(string target, bool alternate = false)
    {
        switch (target)
        {
            case "house":
                if (!alternate) { Sleep(); return; }
                if (Ate) { Message = "Обед уже был. Следующий — завтра."; return; }
                if (Money < 20) { Message = "На продукты нужно 20 ₽. Сон дома всегда бесплатный."; return; }
                Money -= 20; Energy = Math.Min(100, Energy + 35); Ate = true; Message = "Горячий суп и чай. +35 сил, −20 ₽."; break;
            case "bath":
                if (BathUsed) { Message = "Сегодня уже попарились. Отдохните до завтра."; return; }
                if (Money < 30) { Message = "Нужно 30 ₽ на дрова для бани."; return; }
                Money -= 30; Energy = Math.Min(100, Energy + 45); BathUsed = true; Message = "Баня протоплена! +45 сил. Хорошо-то как…"; break;
            case "tree":
                if (Season == 3) { Message = "Яблони спят под снегом. Весной снова зазеленеют."; return; }
                if (TreeGrowth >= 3 && Season is 1 or 2)
                {
                    if (!Spend(5)) return;
                    Apples += 4; Harvest += 4; TreeGrowth = 0; Message = "Собрано 4 яблока. Ароматные, свои!"; break;
                }
                if (TreeWater) { Message = "Сад уже полит. Яблоки созревают летом и осенью."; return; }
                if (!Spend(4)) return;
                TreeWater = true; Message = "Яблони политы. Урожай — после трёх дней ухода летом или осенью."; break;
            case "flowers":
                if (Season == 3) { Message = "Цветник отдыхает до весны."; return; }
                if (FlowerWater) { Message = "Цветы уже политы. Красота требует заботы каждый день."; return; }
                if (!Spend(3)) return;
                FlowerWater = true; Message = "Цветник полит. Завтра цветы станут пышнее."; break;
            case "gate":
                if (alternate)
                {
                    if (Money < 60) { Message = "Набор семян стоит 60 ₽. Можно дождаться пенсии."; return; }
                    Money -= 60; for (int i = 0; i < 3; i++) Seeds[i] += 6;
                    Message = "Куплено по 6 семян каждого овоща. −60 ₽.";
                }
                else
                {
                    int sum = Produce[0] * 25 + Produce[1] * 40 + Produce[2] * 30 + Apples * 20;
                    Money += sum; Produce = [0, 0, 0]; Apples = 0;
                    Message = sum > 0 ? $"Соседи купили урожай. +{sum} ₽. Спасибо за свежие овощи!" : "Пока нечего продавать. R — купить семена за 60 ₽.";
                }
                break;
            case "snow":
                if (Season != 3) { Message = "Дорожка чистая. Зимой здесь понадобится лопата."; return; }
                if (SnowCleared) { Message = "Дорожка уже расчищена. Соседи благодарны!"; return; }
                if (!Spend(12)) return;
                SnowCleared = true; Money += 25; Message = "Снег убран. Соседка угостила чаем и дала 25 ₽."; break;
        }
    }
    public void Save(string path)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(Path.GetFullPath(path))!);
        string tmp = path + ".tmp";
        File.WriteAllText(tmp, JsonSerializer.Serialize(this, new JsonSerializerOptions { WriteIndented = true }));
        File.Move(tmp, path, true);
    }
    public static Game Load(string path)
    {
        if (!File.Exists(path)) return new();
        var g = JsonSerializer.Deserialize<Game>(File.ReadAllText(path)) ?? throw new InvalidDataException("Пустое сохранение");
        if (g.Day < 1 || g.Day > 1000000 || g.Beds.Length != 12 || g.Seeds.Length != 3 || g.Produce.Length != 3 ||
            g.Beds.Any(b => b == null || b.Kind < -1 || b.Kind > 2 || b.Growth < 0) ||
            g.Seeds.Any(n => n < 0) || g.Produce.Any(n => n < 0) || !double.IsFinite(g.X) || !double.IsFinite(g.Y))
            throw new InvalidDataException("Некорректное сохранение");
        g.X = Math.Clamp(g.X, 52, 1032); g.Y = Math.Clamp(g.Y, 228, 727); g.Energy = Math.Clamp(g.Energy, 0, 100);
        return g;
    }
}
