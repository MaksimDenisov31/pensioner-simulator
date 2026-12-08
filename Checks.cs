using System.IO;
using System.Text.Json;

namespace PensionerSimulator;

public static class Checks
{
    public static int Run(string output)
    {
        var results=new List<string>();
        void Check(bool value,string name) { if(!value) throw new Exception(name); results.Add(name); }
        try
        {
            var g=new Game();
            g.Work(0,0); Check(g.Seeds[0]==7&&g.Beds[0].Kind==0&&g.Energy==94,"Plant consumes seed and energy");
            g.Sleep(); Check(g.Beds[0].Growth==0,"Dry plants do not grow");
            for(int i=0;i<3;i++) { g.Beds[0].Weeds=0; g.Beds[0].Water=true; g.Sleep(); }
            Check(g.Beds[0].Growth==3,"Watered potatoes mature in three nights");
            g.Work(0,0); Check(g.Produce[0]==3&&g.Beds[0].Kind==-1,"Harvest yields three vegetables and frees bed");
            int money=g.Money; g.Use("gate"); Check(g.Money==money+75&&g.Produce[0]==0,"Sale transfers produce to money");
            g.Use("gate"); Check(g.Money==money+75,"No duplicate sale");
            g.Beds[0]=new Bed { Kind=1,Water=true,Weeds=1 }; g.Sleep(); Check(g.Beds[0].Growth==0,"Weeds block growth");
            g.Energy=0; g.Work(1,1); Check(g.Beds[1].Kind==-1,"Exhaustion blocks work without consuming seed");
            g.Day=21; g.Beds[8]=new Bed { Kind=2,Water=true }; g.Beds[1]=new Bed { Kind=0,Water=true }; g.Sleep();
            Check(g.Season==3&&g.Beds[1].Kind==-1&&g.Beds[8].Kind==2&&g.Beds[8].Growth==1,"Winter clears outdoor beds but preserves greenhouse");
            g.Work(1,0); Check(g.Beds[1].Kind==-1,"Outdoor winter planting is blocked");
            g.Work(9,1); Check(g.Beds[9].Kind==1,"Greenhouse supports winter planting");
            g.Energy=20; money=g.Money; g.Use("bath"); Check(g.Energy==65&&g.Money==money-30,"Bath restores energy and costs firewood");
            g.Use("bath"); Check(g.Energy==65,"Bath once per day");
            g.Use("snow"); money=g.Money; g.Use("snow"); Check(g.SnowCleared&&g.Money==money,"Snow reward once per day");
            g.Day=28; g.Sleep(); Check(g.Season==0&&g.Year==2&&g.SeasonDay==1,"Calendar wraps winter into spring of next year");
            g.Day=8; g.TreeGrowth=3; g.Use("tree"); Check(g.Apples==4&&g.TreeGrowth==0,"Summer orchard harvest");
            g.Use("flowers"); g.Sleep(); Check(g.Flowers==1,"Watered flowers bloom after sleep");
            g.Money=0; var seeds=g.Seeds.ToArray(); g.Use("gate",true); Check(g.Seeds.SequenceEqual(seeds),"Unaffordable purchase does not add seeds");
            g.Sleep(); Check(g.Energy==100,"Rest is free and always restores energy");
            string path=Path.Combine(Path.GetTempPath(),"pensioner-test-"+Guid.NewGuid()+".json");
            try { g.Dark=true; g.X=300; g.Save(path); var loaded=Game.Load(path); Check(loaded.Day==g.Day&&loaded.Dark&&loaded.X==300&&loaded.Beds[9].Kind==g.Beds[9].Kind,"Save/load round trip includes crops, calendar, theme and position"); File.WriteAllText(path,"{bad"); bool rejected=false; try { Game.Load(path); } catch(JsonException) { rejected=true; } Check(rejected,"Corrupt save is detected"); }
            finally { if(File.Exists(path)) File.Delete(path); }
            Directory.CreateDirectory(Path.GetDirectoryName(Path.GetFullPath(output))!);
            File.WriteAllText(output,JsonSerializer.Serialize(new { passed=results.Count,tests=results },new JsonSerializerOptions { WriteIndented=true })); return 0;
        }
        catch(Exception ex) { File.WriteAllText(output,JsonSerializer.Serialize(new { passed=results.Count,error=ex.Message,tests=results })); return 1; }
    }
}
