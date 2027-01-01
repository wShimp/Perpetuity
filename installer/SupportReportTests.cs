using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Text;
using System.Threading;

namespace Perpetuity {
// This suite never consults a player's runner, storage, hardware or Windows logs.
internal static class SupportReportTests {
    const string Secret="DO_NOT_EXPORT_48";
    static int checks;
    static void Check(bool ok,string description){
        if(!ok)throw new InvalidOperationException("Support report: "+description);
        checks++;
    }
    static string Record(int seq,int code){
        return String.Format(CultureInfo.InvariantCulture,"{0:D10} {1:D13} {2:D2}\n",seq,1767225600000L+seq,code);
    }
    static void Write(string path,string text){
        Directory.CreateDirectory(Path.GetDirectoryName(path));
        File.WriteAllText(path,text,new UTF8Encoding(false));
    }
    static Dictionary<string,string> Contents(string path){
        var output=new Dictionary<string,string>();
        using(var stream=File.OpenRead(path))
        using(var zip=new ZipArchive(stream,ZipArchiveMode.Read)){
            Check(zip.Entries.Count==3,"exact entry count");
            foreach(var entry in zip.Entries){
                Check(entry.Length<32768,"bounded entry");
                using(var r=new StreamReader(entry.Open()))output.Add(entry.FullName,r.ReadToEnd());
            }
        }
        Check(output.ContainsKey("summary.txt")&&output.ContainsKey("sessions.txt")&&output.ContainsKey("activity.txt"),"fixed file names");
        foreach(string text in output.Values){
            Check(!text.Contains(Secret)&&!text.Contains("SARC0015")&&!text.Contains("123.456.789.123")
                &&!text.Contains("PASSWORD")&&!text.Contains("victim@example.test")&&!text.Contains("untrusted_module")
                &&!text.Contains("51808390")&&!text.Contains("denied at")&&!text.Contains("Ada Kay")
                &&!text.Contains(@":\")&&!text.Contains("https:")&&!text.Contains("Bearer "),"no raw details");
        }
        return output;
    }
    static void Export(string root,string path){
        SupportReport.Generate(root,path,CancellationToken.None,r=>{
            Check(r==root,"only selected runner handed to system formatter");
            return "Synthetic Windows test";
        });
    }
    static void Refused(string root,string path){
        bool refused=false;
        try{Export(root,path);}catch(IOException){refused=true;}
        Check(refused,"unsafe file target refused");
    }
    static void LargeFixture(string runner,string zip,string plugin){
        // Compare export's streaming read with Setup's whole-file fingerprint,
        // including the last partial buffer. Substitute a synthetic test digest
        // in this process only. Never read a player's own plugin.
        int row=Enumerable.Range(0,Payload.Files.GetLength(0)).Single(i=>Payload.Files[i,0]==Setup.StoragePayload);
        string original=Payload.Files[row,1];
        byte[] data=new byte[3*65536+13];
        new Random(703).NextBytes(data);
        try{
            Payload.Files[row,1]=Setup.Hash(data);
            File.WriteAllBytes(plugin,data);
            Export(runner,zip);
            Check(Contents(zip)["summary.txt"].Contains("Storage plugin: matches Setup"),"multi-block fingerprint");
            File.Delete(zip);
            data[data.Length-1]^=1;
            File.WriteAllBytes(plugin,data);
            Export(runner,zip);
            Check(Contents(zip)["summary.txt"].Contains("Storage plugin: different build"),"changed final byte");
            File.Delete(zip);
        }finally{Payload.Files[row,1]=original;Write(plugin,Secret);}
    }
    static void BloodyFixture(string temp,string zip){
        string bin=Path.Combine(temp,"Bloody"+Secret,@"files\bin");
        Write(Path.Combine(bin,"bloody-game.exe"),Secret);
        Write(Path.Combine(bin,"bloody-game-"+Secret+".exe"),Secret);
        Export(bin,zip);
        Check(Contents(zip)["summary.txt"].Contains("selected folder: unknown"),"unpaired Bloody executable");
        File.Delete(zip);
        Write(Path.Combine(bin,"bloody.dll"),Secret);
        Export(bin,zip);
        Check(Contents(zip)["summary.txt"].Contains("selected folder: Bloody"+Environment.NewLine),
            "exact Bloody family without launcher details");
        File.Delete(zip);
    }
    static void RecentLog(string runner,string log,string zip,string malicious){
        const string info="[INFO] [Perpetuity] ";
        const string fault="[ERROR] vise_core: unhandled exception 0x";
        const string hits="C000001D at 0xC0FFEEEE (untrusted_module.dll+0xCADE) [stage: luau-watch]";
        const string world="World slow update ms / total 52.7 / pre 2.1 (target 0.8 escort 0.3) / models 1.1 / scene 1.0 "+
            "(stream 0.9) / people 0.9 (scan 0.4) / map 20.4 / UI and save 27.2 (autosave 15.0 labels 10.0)";
        Write(log,"[STAGE] bootstrap\r\n[INFO] vise_core bootstrap started; version=1.2.6; root="+malicious+"\r\n"+
            "[STAGE] plugin-load\n"+fault+"C0000005 at 0x400000 (module (2).dll+0xCAD) writing 0x0 [stage: plugin-load]\n"+
            "[STAGE] luau-watch\n"+fault+hits+"\n"+fault+hits+"\n"+
            "[INFO] DX12 ImGui overlay installed (toggle: Insert)\n"+
            "[INFO] External HUD fallback active: vise.ui and native HUD callbacks will render through VISE Menu's external D3D11 overlay\n"+
            info+"Menu closed / no HUD callback\n"+
            fault+"C00000FD at 0xC0FFEEEE\n"+
            "[INFO] [Other] [STAGE] package-scan\n[STAGE] "+malicious+"\n"+
            "[ERROR] [Other] "+fault+hits+"\n"+fault+hits+" "+malicious+"\n"+fault+"DEADBEEF at 0xBAAD [stage: bootstrap]\n"+
            "[WARN] perf hitch: severe 26000us top "+Secret+" 15000us, untrusted_module 11000us\n"+
            "[WARN] perf hitch: severe 17999us\n"+
            info+"Slow tick 29.2 ms / population\n"+info+"Slow tick 100.5 ms / site\n"+info+"Slow tick 22.4 ms / load\n"+
            info+"Combat frame ms / target 7.6 / labels 0.3\n"+info+"Combat frame ms / target 1.4 / labels 9.0\n"+
            info+world+"\n"+info+world+" "+malicious+"\n"+
            info+"Slow tick 51808390.0 ms / world\n[INFO] [Other] "+info+"Slow tick 999.9 ms / world\n"+
            info+"Combat frame ms / target 999.9 / labels 0.3 "+malicious+"\n");
        Export(runner,zip);
        string activity=Contents(zip)["activity.txt"];
        Check(activity.Contains("VISE bootstrap 1.2.6")&&activity.Contains("Last recognized VISE stage marker: luau-watch"),
            "latest official VISE stage and version");
        Check(activity.Contains("in-game DX12 overlay")&&activity.Contains("external D3D11 overlay (requires VISE Menu)")&&
            activity.Contains("HUD callback absent"),"overlay selection distinguished from actual callback");
        Check(activity.Contains("First-chance exception lines: 4")&&activity.Contains("do not establish a crash")
            &&activity.Contains("0xC0000005 (access violation) during plugin-load")
            &&activity.Split('\n').Count(s=>s.Contains("0xC000001D (illegal instruction) during luau-watch"))==1,
            "first-chance exceptions, folded repeats and stages");
        Check(activity.Contains("0xC00000FD (stack overflow)")&&!activity.Contains("(stack overflow) during")
            &&!activity.Contains("DEADBEEF")&&!activity.Contains("C0FFEEEE")&&!activity.Contains("CADE")
            &&!activity.Contains("module (2)")&&!activity.Contains("0x400000")&&!activity.Contains("writing 0x0"),
            "stage is never inferred, memory addresses and unknown codes are omitted");
        Check(activity.Contains("VISE hitch reports: 2, peak 20 to <50 ms (all tracked VISE scopes)")
            &&activity.Contains("rate-limited")&&!activity.Contains("26000"),"host totals separate from script costs");
        Check(activity.Contains("Slow ticks: 3, peak 100+ ms (site)")&&activity.Contains("Combat frames: 2, peak 10 to <20 ms (labels)")
            &&activity.Contains("World updates: 1, peak 50 to <100 ms (UI and save)")&&!activity.Contains("100.5"),
            "timing buckets, largest components and strict sample shapes");
        File.Delete(zip);

        // VISE 1.2.5 could log the same handled exception many times a second.
        Write(log,"[STAGE] bootstrap\n"+String.Concat(Enumerable.Repeat(fault+hits+"\n",4096))+
            info+"Save refused / "+malicious+"\n");
        Export(runner,zip);
        activity=Contents(zip)["activity.txt"];
        Check(activity.Length<1024&&activity.Contains("Save refused")&&!activity.Contains("bootstrap")
            &&activity.Split('\n').Count(s=>s.Contains("0xC000001D"))==1&&!activity.Contains("Timing"),
            "bounded exception flood keeps later activity and omits stale summaries");
        File.Delete(zip);
    }
    static void Exercise(string temp){
        string home=Path.Combine(temp,"Home"+Secret);
        Directory.CreateDirectory(home);
        Environment.SetEnvironmentVariable("LOCALAPPDATA",home);
        string runner=Path.Combine(temp,"Runner-"+Secret);
        Directory.CreateDirectory(runner);
        string data=Environment.ExpandEnvironmentVariables(Setup.CampaignFolder(runner));
        string zip=Path.Combine(temp,"report.zip");
        string now=Path.Combine(data,"Diagnostics-Current.log");
        string prior=Path.Combine(data,"Diagnostics-Previous.log");
        string older=Path.Combine(data,"Diagnostics-Older.log");
        string log=Path.Combine(runner,"vise.log");
        string ini=Path.Combine(runner,"vise.ini");
        string dump=Path.Combine(runner,"crash.dmp");
        string campaign=Path.Combine(data,"campaign.db");
        string exe=Path.Combine(runner,"vodka-"+Secret+".exe");
        string script=Path.Combine(runner,@"scripts\InPerpetuity.luau");
        string plugin=Path.Combine(runner,@"plugins\PerpetuityStorage.asi");
        Write(exe,Secret);
        Write(script,"-- Perpetuity 0.7.4 | "+Secret);
        Write(plugin,Secret);
        Write(dump,Secret);
        Write(Path.Combine(runner,@"scripts\.data\secret.dat"),Secret);
        Write(Path.Combine(runner,@"scripts\lib\othermod.luau"),Secret);
        Export(runner,zip);
        var result=Contents(zip);
        Check(!Directory.Exists(data),"no database folder created");
        Check(result["sessions.txt"].Contains("No diagnostic sessions"),"absent recorder");
        Check(result["activity.txt"].Contains("No readable"),"missing VISE log");
        Check(result["summary.txt"].Contains("header: 0.7.4")&&result["summary.txt"].Contains("vodka")
            &&result["summary.txt"].Contains("different build")&&result["summary.txt"].Contains("unknown or unverified"),"runner family without suffix, trusted vs unverified builds");
        string initial=Setup.Hash(File.ReadAllBytes(zip));
        Refused(runner,zip);
        Check(initial==Setup.Hash(File.ReadAllBytes(zip)),"original zip survives collision");
        File.Delete(zip);
        Write(campaign,Secret);
        Refused(runner,Path.Combine(runner,"test.zip"));
        Refused(runner,Path.Combine(data,"test.zip"));
        Refused(runner,Path.Combine(temp,"test.txt"));
        Refused(runner,Path.Combine(temp,"test.txt:test.zip"));
        Refused(runner,@"\\invalid\test\report.zip");
        Refused(runner,"report.zip");
        Refused(runner,Path.Combine(temp,"missing","report.zip"));
        Refused(Path.Combine(temp,"missing"),zip);
        var token=new CancellationTokenSource();
        bool cancelled=false;
        try{
            SupportReport.Generate(runner,zip,token.Token,r=>{token.Cancel();return "";});
        }catch(OperationCanceledException){cancelled=true;}
        Check(cancelled&&!File.Exists(zip)&&!Directory.GetFiles(temp,"*.tmp").Any(),"cancel leaves no files");
        bool outputRace=false;
        try{
            SupportReport.Generate(runner,zip,CancellationToken.None,r=>{Write(zip,Secret);return "";});
        }catch(IOException){outputRace=true;}
        Check(outputRace&&File.ReadAllText(zip)==Secret&&!Directory.GetFiles(temp,"*.tmp").Any(),"atomic export and partial cleanup");
        File.Delete(zip);
        const string header="PPT1 0.7.4\n";
        Write(now,header+Record(1,30)+Record(2,12)+Record(3,23)+Record(4,4).Substring(0,17));
        // Slot 1 has wrapped. Retain start and order subsequent events by sequence.
        var ring=new StringBuilder(header+Record(1,30)+Record(65,31));
        for(int seq=3;seq<=64;seq++)ring.Append(Record(seq,seq==64?5:16));
        Write(prior,ring.ToString());
        Write(older,header+Record(1,30)+Record(2,99)+Record(3,9)+Record(4,8));
        Write(Path.Combine(Environment.ExpandEnvironmentVariables(Setup.CampaignFolder(runner+"-other")),"Diagnostics-Current.log"),
            header+Record(1,30)+Record(2,3));
        string malicious=@"C:\Users\"+Secret+@"\SARC0015\Ada Kay PASSWORD=51808390 victim@example.test https://example.test Bearer "+Secret;
        Write(ini,"[luau]\r\nmax_memory_bytes=33554432 ; "+malicious+
            "\r\nmax_storage_bytes=1048576\r\nmax_source_bytes=262144\r\n[vise]\r\nFRAME_GEN_COMPAT = safe\r\nname="+malicious);
        Write(log,"[INFO] vise_core bootstrap started; version=1.2.2; root="+malicious+"\r\n"+
            "[INFO] [Perpetuity] Save refused / "+malicious+"\r\n"+
            "[INFO] [Perpetuity] Menu reset / HUD draw failed / "+malicious+"\n"+
            "[INFO] [Perpetuity] Trace InPerpetuity.luau:4321\n"+
            "[INFO] [Perpetuity] Trace lib/inperpetuity_extended.luau:12 "+malicious+"\n"+
            "[INFO] [Perpetuity] Trace untrusted_module.luau:22 "+malicious+"\n"+
            "[WARN] [Perpetuity] Trace inperpetuity_hidden.luau:364\n"+
            "[ERROR] InPerpetuity.luau:123456\n"+
            "[ERROR] C:\\Users\\"+Secret+"\\InPerpetuity.luau:53 denied at "+malicious+"\n"+
            "[WARN] [Perpetuity] InPerpetuity.luau:45 step limit 51808390\n"+
            "[INFO] [Perpetuity] Menu toggle / "+malicious+"\n"+
            "[INFO] [Perpetuity] Menu toggle / pad / false\n"+
            "[WARN] Perpetuity local diagnostics unavailable\n"+
            "[INFO] Perpetuity storage 0.7.4 ready\n"+
            "[INFO] [Perpetuity] [Perpetuity] Trace InPerpetuity.luau:11111\n"+
            "[INFO] [Untrusted] [Perpetuity] Trace InPerpetuity.luau:22222\n"+
            "[INFO] [Untrusted] "+malicious+"\n");
        using(File.Open(campaign,FileMode.Open,FileAccess.ReadWrite,FileShare.None))
        using(File.Open(dump,FileMode.Open,FileAccess.ReadWrite,FileShare.None))
        using(File.Open(now,FileMode.Open,FileAccess.Write,FileShare.Read)){
            Export(runner,zip);
        }
        result=Contents(zip);
        string sessions=result["sessions.txt"],activity=result["activity.txt"];
        Check(sessions.Contains("In use")&&sessions.Contains("Plugin shutdown recorded")&&sessions.Contains("may have been interrupted"),"active, clean, interrupted distinguished");
        Check(sessions.Contains("Crew")&&sessions.Contains("Gameplay recovery")&&!sessions.Contains("World stopped"),"per-runner session scope");
        Check(sessions.Contains("earlier events rotated")&&sessions.Contains("incomplete or unknown"),"unknown or torn records");
        Check(sessions.IndexOf("HUD draw failed",StringComparison.Ordinal)<sessions.IndexOf("Plugin shut down",StringComparison.Ordinal),"chronological ring");
        Check(sessions.Contains("2026-01-01 00:00:00.001")&&sessions.Contains("Recorder version 0.7.4"),"time and recorder version");
        Check(result["summary.txt"].Contains("max_memory_bytes = 32 MiB")&&result["summary.txt"].Contains("max_storage_bytes = 1 MiB")&&
            result["summary.txt"].Contains("max_source_bytes = 256 KiB")&&result["summary.txt"].Contains("frame_gen_compat = safe"),"closed configuration buckets");
        Check(activity.Contains("Local recorder unavailable")&&activity.Contains("Storage plugin loaded"),"unavailable recorder hint");
        Check(!activity.Contains("11111")&&!activity.Contains("22222"),"ambiguous tags excluded");
        Check(activity.Contains("VISE bootstrap 1.2.2")&&activity.Contains("HUD draw error")&&activity.Contains("Save refused"),"classified failures");
        Check(activity.Contains("Luau frame InPerpetuity.luau:4321")&&activity.Contains("Luau frame inperpetuity_extended.luau:12")
            &&activity.Contains("source reference InPerpetuity.luau:53")&&activity.Contains("budget exceeded at InPerpetuity.luau:45"),"source references");
        Check(!activity.Contains("hidden")&&!activity.Contains(":12345")&&!activity.Contains("123456"),"allowlisted frame sources and range");
        Check(activity.IndexOf("Menu toggled",StringComparison.Ordinal)==activity.LastIndexOf("Menu toggled",StringComparison.Ordinal)&&activity.Contains("Menu toggled"),"collapsed adjacent events");
        Check(File.ReadAllText(campaign)==Secret&&File.ReadAllText(dump)==Secret&&File.ReadAllText(exe)==Secret&&File.ReadAllText(plugin)==Secret,"user data unchanged");
        File.Delete(zip);
        Export(runner,zip);
        Check(!Contents(zip)["sessions.txt"].Contains("In use"),"abandoned writer does not look active");
        File.Delete(zip);
        LargeFixture(runner,zip,plugin);
        BloodyFixture(temp,zip);
        RecentLog(runner,log,zip,malicious);
        // Native positions are non-time records, valid only immediately after a
        // gameplay/update fault. A preceding fault may be in the last ring slot.
        Write(now,header+Record(1,30)+Record(2,4)+"0000000003 S01-L00042--- 38\n"
            +"0000000004 S01-L01234--- 38\n"+Record(5,5)+"0000000006 S99-L99999--- 38\n"
            +Record(7,5)+"0000000008 S11-L00000--- 38\n"+Record(9,38));
        var wrapped=new StringBuilder(header+Record(1,30)+"0000000065 S11-L99999--- 38\n");
        for(int i=3;i<=64;i++)wrapped.Append(Record(i,i==64?5:16));
        Write(prior,wrapped.ToString());
        Write(older,header+Record(1,30)+Record(99,31)+Record(3,5)+"0000000004 S01-L10001--- 38".Substring(0,26));
        Write(ini,"[luau]\nmax_memory_bytes=51808390\nmax_source_bytes=262144\nmax_source_bytes=1048576\n"+
            "[other]\nmax_storage_bytes=1048576\n[vise]\nframe_gen_compat="+malicious);
        Export(runner,zip);
        result=Contents(zip);
        sessions=result["sessions.txt"];
        Check(sessions.Contains("Source InPerpetuity.luau:42")&&sessions.Contains("Source inperpetuity_world.luau:99999"),"paired traces, including 64 to 65 wrap");
        Check(sessions.Split('\n').Count(s=>s.Contains("Source "))==2&& !sessions.Contains("shutdown recorded"),"no orphaned source, bogus shutdown or torn tail");
        Check(result["summary.txt"].Contains("max_memory_bytes = custom or invalid")&&result["summary.txt"].Contains("frame_gen_compat = custom or invalid")
            &&result["summary.txt"].Contains("max_storage_bytes = unspecified")&&result["summary.txt"].Contains("max_source_bytes = duplicate"),
            "configuration buckets omit custom text and ignore unrelated sections");
        File.Delete(zip);
        Write(ini,new string('x',16385));
        Write(now,header+new string('0',8192));
        Write(prior,Secret+"\n"+Record(1,30));
        Write(older,"PPT1 123.456.789.123\n"+Record(1,30));
        Write(script,"-- Perpetuity 123.456.789.123 | "+Secret);
        Write(log,"[INFO] [Perpetuity] Save refused / "+malicious+"\n"+new string('x',1024*1024)+"\n"+
            String.Concat(Enumerable.Repeat("[INFO] [Perpetuity] Slow tick\n[INFO] [Perpetuity] Native unavailable: "+Secret+"\n",4096)));
        Export(runner,zip);
        result=Contents(zip);
        Check(result["summary.txt"].Contains("configuration skipped"),"configuration size bound");
        Check(!result["activity.txt"].Contains("Save refused"),"only tail read");
        Check(result["activity.txt"].Split('\n').Count(s=>s.Contains("Slow update tick"))==32,"bounded event count");
        Check(!result["sessions.txt"].Contains("Plugin started"),"invalid session records excluded");
        File.Delete(zip);
        using(File.Open(log,FileMode.Open,FileAccess.Write,FileShare.None)){
            SupportReport.Generate(runner,zip,CancellationToken.None,r=>{throw new IOException(malicious);});
        }
        result=Contents(zip);
        Check(result["summary.txt"].Contains("System information unavailable")&&result["activity.txt"].Contains("No readable"),"partial report survives locked inputs");
    }
    public static int Main(){
        string temp=Path.Combine(Path.GetTempPath(),"Perpetuity-support-"+Guid.NewGuid().ToString("N"));
        string local=Environment.GetEnvironmentVariable("LOCALAPPDATA");
        Directory.CreateDirectory(temp);
        try{
            Exercise(temp);
            Console.WriteLine("Support report checks passed: "+checks);
            return 0;
        }finally{
            Environment.SetEnvironmentVariable("LOCALAPPDATA",local);
            Directory.Delete(temp,true);
        }
    }
}
}
