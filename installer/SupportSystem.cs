using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Diagnostics.Eventing.Reader;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Xml;
using Microsoft.Win32;

namespace Perpetuity {
// Pure formatting for the allowlisted subset of the Windows Application log.
// No event descriptions, file paths, report identifiers or inventory dumps.
internal static class SupportSystem {
    static readonly string[] Labels={
        null, "Script started", "Free roam ready", "World stopped",
        "Gameplay update failed", "HUD draw failed", "Save failed", "Saving resumed",
        "Native call unavailable", "Slow update", "Menu closed",
        "Contracts", "Crew", "Map", "People", "News", "Options", "Menu overview",
        "Site active", "Encounter", "Raid", "Contract active", "Bodyguard order or arrival",
        "Gameplay recovery", "HUD callback missing", "Script unloading", "Campaign transition",
        "Campaign validation failed", "Script heartbeat", null,
        "Plugin started", "Plugin shut down", "Storage connected", "Storage error",
        "Backup error", "Transaction cancelled", "Transaction committed", "Diagnostic bridge unavailable"
    };
    internal static string EventLabel(int code){
        return code>=0 && code<Labels.Length ? Labels[code] : null;
    }
    // Keep in sync with the source identifiers in source/src/diagnostics.luau.
    static readonly string[] Sources={
        null,"InPerpetuity","inperpetuity_content","inperpetuity_crew","inperpetuity_extended",
        "inperpetuity_gameplay","inperpetuity_handwriting","inperpetuity_letters","inperpetuity_people",
        "inperpetuity_stories","inperpetuity_words","inperpetuity_world"
    };
    internal static string SourceName(int moduleNumber){
        return moduleNumber>0 && moduleNumber<Sources.Length ? Sources[moduleNumber]+".luau" : null;
    }
    static readonly CultureInfo Invariant=CultureInfo.InvariantCulture;
    static readonly string[] KnownModules={
        "PerpetuityStorage.asi","InPerpetuity.asi","vise_core.dll","vise-luau.asi",
        "vise-menu.asi","xinput1_4.dll","vise_kelvaroq_hook.dll","winsqlite3.dll",
        "ntdll.dll","KERNELBASE.dll","kernel32.dll","ucrtbase.dll","vcruntime140.dll",
        "d3d12.dll","D3D12Core.dll","dxgi.dll","nvwgf2umx.dll","amdxx64.dll","vulkan-1.dll"
    };
    internal static HashSet<string> Targets(string runner){
        var files=new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach(string name in Runners.Names(runner)){
            if(name.EndsWith(".exe",StringComparison.OrdinalIgnoreCase)){
                string file=Path.Combine(runner,name);
                if(File.Exists(file) && !Runners.Link(file))files.Add(file);
                if(Path.GetFileName(runner).Equals("native",StringComparison.OrdinalIgnoreCase)){
                    string parent=Path.Combine(Path.GetDirectoryName(runner),name);
                    if(File.Exists(parent) && Runners.IC.Equals(Runners.ResolveFile(parent),runner))files.Add(parent);
                }
            }else if(Runners.IC.Equals(name,Runners.Hook)){
                string root=Path.GetDirectoryName(runner);
                foreach(string dir in new[]{root,Path.Combine(root,"bin"),Path.Combine(root,"native")})
                    foreach(string host in new[]{"coroq.exe","coroq-engine.exe","kelvaroq.exe","kelvaroq-engine.exe"}){
                        string file=Path.Combine(dir,host);
                        if(File.Exists(file) && Runners.IC.Equals(Runners.ResolveFile(file),runner))files.Add(file);
                    }
            }
        }
        return files;
    }
    static string Hex(string value,int digits){
        ulong parsed;
        if(value.StartsWith("0x",StringComparison.OrdinalIgnoreCase))value=value.Substring(2);
        if(value.Length==0 || value.Length>digits || !UInt64.TryParse(value,NumberStyles.AllowHexSpecifier,Invariant,out parsed))return "unknown";
        return "0x"+parsed.ToString("X"+digits,Invariant);
    }
    internal static string Failure(string provider,int id,DateTime utc,string xml,HashSet<string> targets){
        bool crash=id==1000 && provider=="Application Error";
        if(!crash && !(id==1002 && provider=="Application Hang"))return null;
        if(xml==null || xml.Length>65536)return null;
        var fields=new Dictionary<string,string>(StringComparer.OrdinalIgnoreCase);
        List<string> values=new List<string>();
        try{
            var opts=new XmlReaderSettings{DtdProcessing=DtdProcessing.Prohibit,XmlResolver=null,MaxCharactersInDocument=65536};
            using(var input=XmlReader.Create(new StringReader(xml),opts)){
                var doc=new XmlDocument{XmlResolver=null};
                doc.Load(input);
                foreach(XmlNode node in doc.SelectNodes("/*[local-name()='Event']/*[local-name()='EventData']/*[local-name()='Data']")){
                    if(values.Count>=40)return null;
                    string key=((XmlElement)node).GetAttribute("Name");
                    if(key!=""){
                        if(fields.ContainsKey(key))return null;
                        fields.Add(key,node.InnerText);
                    }
                    values.Add(node.InnerText);
                }
            }
        }catch(XmlException){return null;}
        // Older providers sometimes supply only positional event properties.
        Func<string,int,string> read=(name,index)=>{
            string v;
            if(fields.TryGetValue(name,out v))return v;
            return fields.Count==0 && index>=0 && index<values.Count ? values[index] : "";
        };
        string exe=read("AppPath",crash?10:5);
        if(!crash){
            string alternate=read("ExeFileName",-1);
            if(exe=="")exe=alternate;
            else if(alternate.Length>2 && alternate[1]==':' && !Runners.IC.Equals(exe,alternate))return null;
        }
        if(!targets.Contains(exe))return null;
        string when=utc.ToUniversalTime().ToString("yyyy-MM-dd HH:mm 'UTC'",Invariant);
        if(!crash)return when+"  Application hang (1002)";
        string module=read("ModuleName",3);
        string friendly=KnownModules.FirstOrDefault(m=>String.Equals(m,module,StringComparison.OrdinalIgnoreCase));
        if(friendly==null)friendly=Runners.IC.Equals(Path.GetFileName(exe),module) ? "runner" : "other or unknown";
        return when+"  Application error (1000)  module "+friendly+"  exception "+Hex(read("ExceptionCode",6),8)+
            "  offset "+Hex(read("FaultingOffset",7),16);
    }
    static void Events(StringBuilder text,string runner){
        text.AppendLine().AppendLine("Windows Application log for this runner (last 7 days, up to 3 matches)");
        try{
            var targets=Targets(runner);
            if(targets.Count==0){text.AppendLine("No exact executable path available for matching.");return;}
            const string query="*[System[TimeCreated[timediff(@SystemTime) <= 604800000] and "+
                "((Provider[@Name='Application Error'] and EventID=1000) or (Provider[@Name='Application Hang'] and EventID=1002))]]";
            var filter=new EventLogQuery("Application",PathType.LogName,query){ReverseDirection=true};
            int found=0,seen=0;
            Stopwatch time=Stopwatch.StartNew();
            using(var reader=new EventLogReader(filter)){
                while(seen<96 && time.ElapsedMilliseconds<1500 && found<3){
                    using(var record=reader.ReadEvent(TimeSpan.FromMilliseconds(250))){
                        if(record==null)break;
                        seen++;
                        if(!record.TimeCreated.HasValue)continue;
                        string line=Failure(record.ProviderName,record.Id,record.TimeCreated.Value,record.ToXml(),targets);
                        if(line!=null){text.AppendLine(line); found++;}
                    }
                }
            }
            if(found==0)text.AppendLine("No matching error or hang in the records checked.");
            else text.AppendLine("A matching process failure alone cannot establish which component caused it.");
            if(seen==96 || time.ElapsedMilliseconds>=1500)text.AppendLine("Event search reached its time or record limit.");
        }catch(Exception){text.AppendLine("Application log unavailable. Other diagnostics are still included.");}
    }

    [StructLayout(LayoutKind.Sequential)]
    struct Memory {
        internal uint Size,Percent;
        internal ulong Total,Available,Page,FreePage,Virtual,FreeVirtual,Extended;
    }
    [DllImport("kernel32.dll")]
    static extern bool GlobalMemoryStatusEx(ref Memory status);

    [StructLayout(LayoutKind.Sequential,CharSet=CharSet.Unicode)]
    struct Adapter {
        internal int Size;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst=32)]internal string Name;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst=128)]internal string Model;
        internal int Flags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst=128)]internal string Id;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst=128)]internal string Key;
    }
    [DllImport("user32.dll", CharSet=CharSet.Unicode)]
    static extern bool EnumDisplayDevices(string device,uint i,ref Adapter result,uint flags);
    internal static string Chip(string raw,bool gpu){
        // Never echo registry/device strings. Only known vendor names and model tokens.
        if(String.IsNullOrEmpty(raw) || raw.Length>256)return "unknown";
        string value=raw.ToUpperInvariant();
        string pattern=gpu ? @"\b(?:RTX [2453]\d{3}(?: TI)?|GTX \d{3,4}(?: TI)?|RX [45679]\d{3}(?: XT| XTX)?|ARC [AB]\d{3})\b" :
            @"\b(?:I[3579]-\d{4,5}[KFSHTUX]{0,3}|ULTRA [579] \d{3}[KFHUSX]{0,2}|RYZEN [3579] \d{4}[XHGUS]{0,2}(?:3D)?)\b";
        Match model=Regex.Match(value,pattern,RegexOptions.CultureInvariant);
        string vendor=value.Contains("NVIDIA")?"NVIDIA":value.Contains("AMD")?"AMD":value.Contains("INTEL")?"Intel":"unknown";
        return vendor!="unknown" && model.Success ? vendor+" "+model.Value : vendor;
    }
    static string Graphics(){
        var cards=new HashSet<string>();
        for(uint i=0;i<16 && cards.Count<3;i++){
            var adapter=new Adapter{Size=Marshal.SizeOf(typeof(Adapter))};
            if(!EnumDisplayDevices(null,i,ref adapter,0))break;
            if((adapter.Flags&1)==1)cards.Add(Chip(adapter.Model,true));
        }
        return cards.Count>0? String.Join(", ",cards.ToArray()) : "unknown";
    }
    static string Windows(){
        object version=Registry.GetValue(@"HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion","CurrentBuildNumber",null);
        int build;
        return Int32.TryParse(version as string,NumberStyles.None,Invariant,out build) && build>0 && build<1000000 ?
            "build "+build.ToString(Invariant) : "unknown build";
    }
    static string Cpu(){
        return Chip(Registry.GetValue(@"HKEY_LOCAL_MACHINE\HARDWARE\DESCRIPTION\System\CentralProcessor\0","ProcessorNameString",null) as string,false);
    }
    static string Ram(){
        var state=new Memory{Size=(uint)Marshal.SizeOf(typeof(Memory))};
        return GlobalMemoryStatusEx(ref state)? Math.Ceiling(state.Total/1073741824.0).ToString(Invariant)+" GiB" : "unknown";
    }
    static string Optional(Func<string> get){
        try{return get();}catch(Exception){return "unavailable";}
    }
    internal static string Describe(string runner){
        var text=new StringBuilder();
        text.AppendLine("Windows "+Optional(Windows)+(Environment.Is64BitOperatingSystem?" (64-bit)":" (32-bit)"));
        text.AppendLine("CPU  "+Optional(Cpu)+", "+Environment.ProcessorCount.ToString(Invariant)+" logical processors");
        text.AppendLine("RAM  "+Optional(Ram));
        text.AppendLine("Active displays  "+Optional(Graphics));
        Events(text,runner);
        return text.ToString();
    }
}
}
