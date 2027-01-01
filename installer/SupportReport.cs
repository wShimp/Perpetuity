// Local, opt-in export. The allowlist is deliberately narrower than the VISE
// log. Never copy raw lines, exception messages, paths or saved game data.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;

namespace Perpetuity {
internal static class SupportReport {
    static readonly CultureInfo Inv=CultureInfo.InvariantCulture;
    const int Tail=256*1024;
    const int RecordSize=28, Records=64;
    const string Mod=@"Files\Perpetuity\", Vise=@"Files\VISE\";
    const string Main=@"scripts\InPerpetuity.luau";
    static readonly string[] Runtimes={@"xinput1_4.dll",@"vise_core.dll",@"plugins\vise-luau.asi"};
    static readonly string[] Sessions={"Current","Previous","Older"};
    static readonly DateTime Epoch=new DateTime(1970,1,1,0,0,0,DateTimeKind.Utc);
    static readonly Regex Header=new Regex(@"\APPT1 ([0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3})\z");
    static readonly Regex Record=new Regex(@"\A([0-9]{10}) ([0-9]{13}) ([0-9]{2})\n\z");
    static readonly Regex Position=new Regex(@"\A([0-9]{10}) S([0-9]{2})-L([0-9]{5})--- 38\n\z");
    static readonly Regex Trace=new Regex(@"(?<![A-Za-z0-9_.-])(InPerpetuity|inperpetuity_[a-z]{1,24})\.luau:([1-9][0-9]{0,4})(?![0-9])");
    static readonly Regex Release=new Regex(@"\[INFO\] vise_core bootstrap started; version=([0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}); root=");
    static readonly Regex Family=new Regex(@"^("+Runners.Brands+@"|suspect-classic|suspect-native)(?:[-_. ]|$)",RegexOptions.CultureInvariant);
    static readonly HashSet<string> ScriptNames=new HashSet<string>(StringComparer.Ordinal);

    static SupportReport(){
        for(int i=0;i<Payload.Files.GetLength(0);i++){
            string name=Payload.Files[i,0];
            if(name.StartsWith(Mod,StringComparison.Ordinal)&&name.EndsWith(".luau",StringComparison.Ordinal))
                ScriptNames.Add(Path.GetFileNameWithoutExtension(name));
        }
    }
    // Only fixed messages of this type may be shown by the dialog.
    internal sealed class SelectionError : IOException {
        internal SelectionError(string message):base(message){}
    }
    static string Local(string path){
        if(String.IsNullOrWhiteSpace(path)||!Regex.IsMatch(path,@"^[A-Za-z]:[\\/]")||path.IndexOf(':',2)>=0)
            throw new SelectionError("Choose a local drive.");
        string full=Path.GetFullPath(path);
        var type=new DriveInfo(Path.GetPathRoot(full)).DriveType;
        if(type!=DriveType.Fixed&&type!=DriveType.Removable&&type!=DriveType.Ram)
            throw new SelectionError("Choose a local drive.");
        return full;
    }
    static bool Under(string file,string root){
        return file.StartsWith(root.TrimEnd('\\')+"\\",StringComparison.OrdinalIgnoreCase);
    }
    static T Optional<T>(Func<T> read,T fallback){
        try{return read();}
        catch(OperationCanceledException){throw;}
        catch(Exception){return fallback;} // Input errors are never quoted in the report.
    }
    static void Entry(ZipArchive archive,string name,string text){
        using(var writer=new StreamWriter(archive.CreateEntry(name).Open(),new UTF8Encoding(false)))
            writer.Write(text);
    }
    internal static void Generate(string runner,string destinationZip,CancellationToken cancellation){
        Generate(runner,destinationZip,cancellation,SupportSystem.Describe);
    }
    // A fixture can inject a synthetic Windows summary without touching the system log.
    internal static void Generate(string runner,string destinationZip,CancellationToken cancellation,Func<string,string> describe){
        cancellation.ThrowIfCancellationRequested();
        string root=Local(runner).TrimEnd('\\'), dest=Local(destinationZip);
        if(root.Length<=3||!Runners.SafeDir(root))throw new SelectionError("Runner unavailable. Go back and select a local runner.");
        string folder=Path.GetDirectoryName(dest);
        if(!Runners.SafeDir(folder)||Under(dest,root)||!String.Equals(Path.GetExtension(dest),".zip",StringComparison.OrdinalIgnoreCase))
            throw new SelectionError("Choose a local ZIP file outside the runner folder.");
        if(File.Exists(dest)||Directory.Exists(dest)||Runners.Link(dest))
            throw new SelectionError("That name is in use. Choose another ZIP name.");
        string app=Optional(()=>Local(Environment.GetEnvironmentVariable("LOCALAPPDATA")),null);
        if(app!=null&&Under(dest,Path.Combine(app,@"Perpetuity\Runners")))
            throw new SelectionError("Choose a destination outside campaign storage.");
        string log=Activity(root,cancellation);
        string history=History(root,app,cancellation);
        string summary=Summary(root,cancellation,describe);
        cancellation.ThrowIfCancellationRequested();

        // Stage next to the chosen file. Only publish a complete ZIP, and never
        // replace a file another application created while diagnostics ran.
        string temp=Path.Combine(folder,".perpetuity-"+Guid.NewGuid().ToString("N")+".tmp");
        bool created=false;
        try{
            using(var f=new FileStream(temp,FileMode.CreateNew,FileAccess.Write,FileShare.None)){
                created=true;
                using(var zip=new ZipArchive(f,ZipArchiveMode.Create)){
                    Entry(zip,"summary.txt",summary);
                    Entry(zip,"sessions.txt",history);
                    Entry(zip,"activity.txt",log);
                }
            }
            cancellation.ThrowIfCancellationRequested();
            File.Move(temp,dest);
            created=false;
        }finally{
            if(created)try{File.Delete(temp);}catch(IOException){}catch(UnauthorizedAccessException){}
        }
    }

    // Bounded snapshots only. Length can change under us while the game runs.
    static byte[] Snapshot(FileStream file,int limit,bool tail){
        long length=file.Length;
        if(tail&&length>limit)file.Seek(length-limit,SeekOrigin.Begin);
        int size=(int)Math.Min(limit,length);
        var bytes=new byte[size];
        int n=0;
        while(n<size){
            int got=file.Read(bytes,n,size-n);
            if(got==0)break;
            n+=got;
        }
        if(n<size)Array.Resize(ref bytes,n);
        return bytes;
    }
    static FileStream Open(string root,string rel){
        return new FileStream(Setup.Target(root,rel),FileMode.Open,FileAccess.Read,FileShare.ReadWrite|FileShare.Delete);
    }
    static string Fingerprint(string root,string rel,byte[] buffer,CancellationToken cancellation){
        return Optional(delegate{
            using(var f=Open(root,rel)){
                long size=f.Length;
                if(size==0||size>(rel.EndsWith(".luau")?1024*1024:16*1024*1024))return null;
                // Bound reads to the size we observed, even during a concurrent
                // update. Reuse one small buffer across the entire manifest.
                using(var hash=SHA256.Create()){
                    long remaining=size;
                    while(remaining>0){
                        cancellation.ThrowIfCancellationRequested();
                        int n=f.Read(buffer,0,(int)Math.Min(remaining,buffer.Length));
                        if(n==0)return null;
                        hash.TransformBlock(buffer,0,n,null,0);
                        remaining-=n;
                    }
                    if(f.Length!=size)return null;
                    hash.TransformFinalBlock(buffer,0,0);
                    return BitConverter.ToString(hash.Hash).Replace("-","").ToLowerInvariant();
                }
            }
        },null);
    }
    static string Runner(string root){
        if(Runners.IsHook(root))return "Coroq / Kelvaroq hook";
        var rows=new List<string>();
        foreach(string file in SupportSystem.Targets(root)){
            string name=Path.GetFileName(file).ToLowerInvariant();
            if(name=="game_scarlett_master.exe"){rows.Add("Scarlett host");continue;}
            // Targets only includes this host when Setup finds its sibling DLL.
            if(name=="bloody-game.exe"){rows.Add("Bloody");continue;}
            if(!Runners.IsRunner(name)||Runners.Link(file))continue;
            Match m=Family.Match(name);
            if(!m.Success)continue;
            // FileVersionInfo text fields can contain paths, names or custom tags.
            string v=Optional(delegate{
                var x=FileVersionInfo.GetVersionInfo(file);
                if(x.FileMajorPart==0&&x.FileMinorPart==0&&x.FileBuildPart==0&&x.FilePrivatePart==0)return "";
                return String.Format(Inv," {0}.{1}.{2}.{3}",x.FileMajorPart,x.FileMinorPart,x.FileBuildPart,x.FilePrivatePart);
            },"");
            rows.Add(m.Groups[1].Value+v);
            if(rows.Count>=5)break;
        }
        return rows.Count==0?"unknown":String.Join(", ",rows.Distinct());
    }

    static string Summary(string root,CancellationToken cancellation,Func<string,string> describe){
        var report=new StringBuilder();
        report.AppendLine("Perpetuity support report").AppendLine("Created "+DateTime.UtcNow.ToString("yyyy-MM-dd HH:mm:ss 'UTC'",Inv));
        report.AppendLine("Setup "+Setup.Bundled);
        report.AppendLine("Runner candidates in selected folder: "+Optional(()=>Runner(root),"unavailable"));
        string version=Optional(delegate{
            using(var f=Open(root,Main)){
                var v=Setup.ScriptVersion(Snapshot(f,100,false));
                return v!=null&&v.Major<=999&&v.Minor<=999&&v.Build<=999?v.ToString(3):"unknown";
            }
        },"missing or unreadable");
        report.AppendLine("Perpetuity script header: "+version);
        int match=0,missing=0,viseMatch=0,viseTotal=0;
        string plugin="missing or unreadable";
        var binaries=new string[3];
        var buffer=new byte[64*1024];
        for(int i=0;i<Payload.Files.GetLength(0);i++){
            cancellation.ThrowIfCancellationRequested();
            string path=Payload.Files[i,0];
            bool runtime=path.StartsWith(Vise,StringComparison.Ordinal);
            if(!runtime&&path!=Setup.StoragePayload&&!(path.StartsWith(Mod,StringComparison.Ordinal)&&path.EndsWith(".luau")))continue;
            string rel=path.Substring(runtime?Vise.Length:Mod.Length);
            string hash=Fingerprint(root,rel,buffer,cancellation);
            bool same=hash==Payload.Files[i,1];
            if(runtime){
                viseTotal++;
                if(same)viseMatch++;
                int k=Array.IndexOf(Runtimes,rel);
                if(k>=0)binaries[k]=hash;
            }else if(path==Setup.StoragePayload){
                if(hash!=null)plugin=same?"matches Setup":"different build";
            }else if(hash==null)missing++;else if(same)match++;
        }
        report.AppendLine(String.Format(Inv,"Scripts compared with Setup: {0} match, {1} different, {2} missing or unreadable",
            match,ScriptNames.Count-match-missing,missing));
        report.AppendLine("Storage plugin: "+plugin);
        string known=Optional(delegate{
            using(var r=new StreamReader(typeof(Setup).Assembly.GetManifestResourceStream(Setup.Catalog)))
                return Setup.MatchRuntime(binaries,r.ReadToEnd());
        },null);
        string runtimeVersion=viseMatch==viseTotal?Setup.Baseline+" matches Setup":known!=null?known+" binary set":"unknown or unverified";
        report.AppendLine(String.Format(Inv,"VISE: {0} ({1} of {2} files match Setup)",runtimeVersion,viseMatch,viseTotal));
        report.AppendLine("Other versions and custom builds may differ from Setup.");
        report.AppendLine(Optional(()=>Settings(root),"VISE configuration unavailable."));
        cancellation.ThrowIfCancellationRequested();
        report.AppendLine().AppendLine(Optional(()=>describe(root),"System information unavailable."));
        report.AppendLine("See sessions.txt for the rolling history and activity.txt for classified log events.");
        report.AppendLine("When reporting a problem, describe the last action, the expected outcome and what happened.");
        report.AppendLine("Review this ZIP before sharing it. Setup has not submitted it.");
        return report.ToString();
    }

    // Only these four closed categories are useful for HUD and budget faults.
    // A missing key means "unspecified". Do not infer runtime defaults.
    static string Setting(string key,string value){
        if(key=="frame_gen_compat"){
            if(value=="auto"||value=="off"||value=="safe")return value;
            return "custom or invalid";
        }
        switch(value){
            case "65536": return "64 KiB";
            case "131072": return "128 KiB";
            case "262144": return "256 KiB";
            case "524288": return "512 KiB";
            case "1048576": return "1 MiB";
            case "2097152": return "2 MiB";
            case "4194304": return "4 MiB";
            case "8388608": return "8 MiB";
            case "16777216": return "16 MiB";
            case "33554432": return "32 MiB";
            case "67108864": return "64 MiB";
            default: return "custom or invalid";
        }
    }
    static string Settings(string root){
        const int limit=16384;
        byte[] data;
        using(var f=Open(root,"vise.ini")){
            if(f.Length>limit)return "VISE configuration skipped (size).";
            data=Snapshot(f,limit,false);
        }
        var keys=new[]{"max_memory_bytes","max_source_bytes","max_storage_bytes","frame_gen_compat"};
        var values=new Dictionary<string,string>();
        string section="";
        foreach(string line in Encoding.UTF8.GetString(data).TrimStart('\uFEFF').Split('\n')){
            string s=line.Split(new[]{'#',';'},2)[0].Trim().ToLowerInvariant();
            if(s.StartsWith("[")){section=s;continue;}
            int split=s.IndexOf('=');
            if(split<=0)continue;
            string name=s.Substring(0,split).Trim();
            if(!keys.Contains(name)||section!=(name=="frame_gen_compat"?"[vise]":"[luau]"))continue;
            values[name]=values.ContainsKey(name)?"duplicate":Setting(name,s.Substring(split+1).Trim());
        }
        return "VISE configuration hints from vise.ini\r\n"+String.Join("\r\n",keys.Select(k=>
            "  "+k+" = "+(values.ContainsKey(k)?values[k]:"unspecified")));
    }

    static string History(string root,string app,CancellationToken cancellation){
        var history=new StringBuilder();
        history.AppendLine("Rolling Perpetuity history for the selected runner, newest session first.");
        history.AppendLine("Times are UTC. A missing shutdown marker alone cannot establish a crash.");
        history.AppendLine("A forced exit, power loss or unreadable log can have the same result.");
        string folder=app==null||!Runners.SafeDir(app)?null:Optional(()=>Setup.Target(app,@"Perpetuity\Runners\"+Setup.CampaignId(root)),null);
        if(folder==null||!Runners.SafeDir(folder))
            return history.AppendLine("No diagnostic sessions available. Check activity.txt.").ToString();
        foreach(string label in Sessions){
            cancellation.ThrowIfCancellationRequested();
            history.AppendLine().AppendLine(label+" session");
            history.AppendLine(Optional(()=>Session(folder,"Diagnostics-"+label+".log"),"Unavailable or unreadable."));
        }
        return history.ToString();
    }
    static string Session(string folder,string file){
        string path=Setup.Target(folder,file);
        if(!File.Exists(path))return "No record.";
        bool busy=false;
        FileStream f;
        try{f=new FileStream(path,FileMode.Open,FileAccess.Read,FileShare.Read|FileShare.Delete);}
        catch(IOException){
            f=Open(folder,file);
            busy=true;
        }
        string text;
        using(f){
            if(f.Length>RecordSize*Records+32)return "Unexpected recorder format.";
            text=Encoding.ASCII.GetString(Snapshot(f,RecordSize*Records+32,false));
        }
        int offset=text.IndexOf('\n')+1;
        if(offset<1||offset>32||text.Length-offset>RecordSize*Records)return "Unexpected recorder format.";
        Match version=Header.Match(text.Substring(0,offset-1));
        if(!version.Success)return "Unsupported or incomplete recorder header.";
        var events=new SortedDictionary<long,string>();
        var faults=new HashSet<long>();
        var sources=new Dictionary<long,string>();
        bool partial=(text.Length-offset)%RecordSize!=0;
        int last=0;
        long latest=0;
        for(int pos=offset;pos+RecordSize<=text.Length;pos+=RecordSize){
            string raw=text.Substring(pos,RecordSize);
            Match row=Record.Match(raw);
            bool source=!row.Success;
            if(source)row=Position.Match(raw);
            if(!row.Success){partial=true;continue;}
            long sequence=Int64.Parse(row.Groups[1].Value,Inv);
            // The start record stays pinned. A torn wrap can leave a mixture
            // of old and new digits that cannot belong at this physical slot.
            long expected=sequence==1?0:1+(sequence-2)%(Records-1);
            if(sequence<1||sequence>UInt32.MaxValue||expected!=(pos-offset)/RecordSize){partial=true;continue;}
            if(source){
                int index=Int32.Parse(row.Groups[2].Value,Inv);
                int line=Int32.Parse(row.Groups[3].Value,Inv);
                string name=SupportSystem.SourceName(index);
                if(index<1||index>11||line==0||String.IsNullOrEmpty(name)){partial=true;continue;}
                sources[sequence]=name+":"+line.ToString(Inv);
                continue;
            }
            long ms=Int64.Parse(row.Groups[2].Value,Inv);
            int code=Int32.Parse(row.Groups[3].Value,Inv);
            string label=SupportSystem.EventLabel(code);
            if(String.IsNullOrEmpty(label)||code==38||(code==30)!=(sequence==1)||ms<1000000000000L){
                partial=true;
                continue;
            }
            if(sequence>latest){latest=sequence;last=code;}
            if(code==4||code==5)faults.Add(sequence);
            events[sequence]=Epoch.AddMilliseconds(ms).ToString("yyyy-MM-dd HH:mm:ss.fff",Inv)+"  "+label;
        }
        // Bind a position only to its exact previous fault, even across a wrap.
        foreach(var item in sources){
            if(faults.Contains(item.Key-1))events[item.Key]="                         Source "+item.Value;
            else partial=true;
        }
        if(!events.ContainsKey(1))return "No valid session start.";
        var output=new StringBuilder();
        output.AppendLine("Recorder version "+version.Groups[1].Value);
        output.AppendLine(busy?"In use during collection. The session may still be running.":
            last==31?"Plugin shutdown recorded.":"No shutdown marker. Session may have been interrupted.");
        if(partial)output.AppendLine("Some records were incomplete or unknown and were omitted.");
        long prior=0;
        foreach(var item in events){
            if(item.Key>prior+1)output.AppendLine("... earlier events rotated or unavailable ...");
            output.AppendLine(item.Value);
            prior=item.Key;
        }
        return output.ToString();
    }

    static string Frame(string line){
        Match frame=Trace.Match(line);
        if(!frame.Success||!ScriptNames.Contains(frame.Groups[1].Value))return null;
        return frame.Groups[1].Value+".luau:"+frame.Groups[2].Value;
    }

    // VISE 1.2.5+ writes first-chance exceptions from a vectored handler.
    // These can be handled by the runner even if the log says "unhandled".
    // Only translate known codes and stages. Never export an address or module.
    static readonly HashSet<string> Stages=new HashSet<string>(StringComparer.Ordinal){
        "bootstrap","waiting-for-game-image","image-matched","early-plugins","native-discovery",
        "game-ui-hooks","package-scan","plugin-load","luau-watch"
    };
    static readonly Dictionary<string,string> Exceptions=new Dictionary<string,string>(StringComparer.Ordinal){
        {"80000002","misalignment"},{"C0000005","access violation"},{"C0000006","in-page error"},
        {"C000001D","illegal instruction"},{"C0000025","noncontinuable exception"},
        {"C000008C","array bounds"},{"C000008E","float division by zero"},{"C0000090","invalid float operation"},
        {"C0000091","float overflow"},{"C0000093","float underflow"},{"C0000094","integer division by zero"},
        {"C0000095","integer overflow"},{"C0000096","privileged instruction"},{"C00000FD","stack overflow"}
    };
    static readonly Regex Fault=new Regex(@"\A\[ERROR\] vise_core: unhandled exception 0x([A-F0-9]{8}) at 0x[A-F0-9]{1,16}"+
        @"(?: \([^\r\n]{1,780}\+0x[A-F0-9]{1,16}\))?(?: (?:reading|writing) 0x[A-F0-9]{1,16})?(?: \[stage: ([a-z-]{1,24})\])?\z");

    // Only aggregate complete, rate-limited Perpetuity samples. Subtimes in
    // parentheses already contribute to their parent and must not be added.
    const string Info="[INFO] [Perpetuity] ", Time=@"[0-9]{1,7}\.[0-9]", Ms="("+Time+")";
    // VISE includes other plugins in this total. Their arbitrary names are private.
    static readonly Regex Hitch=new Regex(@"\A\[(?:WARN|INFO)\] perf hitch: severe ([0-9]{5,10})us(?: top .{1,358} [0-9]{1,10}us)?\z");
    static readonly Regex Slow=new Regex(@"\ASlow tick "+Ms+@" ms / (load|campaign|population|site|world)\z");
    static readonly Regex Combat=new Regex(@"\ACombat frame ms / target "+Ms+" / labels "+Ms+@"\z");
    static readonly Regex World=new Regex(@"\AWorld slow update ms / total "+Ms+" / pre "+Ms+@" \(target "+Time+" escort "+Time+
        @"\) / models "+Ms+" / scene "+Ms+@" \(stream "+Time+@"\) / people "+Ms+@" \(scan "+Time+@"\) / map "+Ms+
        " / UI and save "+Ms+@" \(autosave "+Time+" labels "+Time+@"\)\z");
    static readonly string[] Phases={"pre","models","scene","people","map","UI and save"};
    sealed class Timing {
        public int Count {get;private set;}
        decimal peak;
        string phase;
        public void Add(decimal duration,string part){
            Count++;
            if(Count==1||duration>peak){peak=duration;phase=part;}
        }
        public void Write(StringBuilder text,string label){
            if(Count==0)return;
            string bucket=peak<10?"under 10":peak<20?"10 to <20":peak<50?"20 to <50":peak<100?"50 to <100":"100+";
            text.AppendLine(String.Format(Inv,"{0}: {1}, peak {2} ms ({3})",label,Count,bucket,phase));
        }
    }
    sealed class LogSample {
        readonly Timing tick=new Timing(),combat=new Timing(),world=new Timing(),host=new Timing();
        int exceptions;
        string stage;
        static decimal Read(Match m,int index){return Decimal.Parse(m.Groups[index].Value,Inv);}
        public string Observe(string line){
            if(line.Length<5||line.Length>2048)return null;
            if(line.StartsWith("[STAGE] ",StringComparison.Ordinal)){
                string value=line.Substring(8);
                if(Stages.Contains(value))stage=value;
                return null;
            }
            if(line.StartsWith("[ERROR] vise_core: unhandled exception",StringComparison.Ordinal)){
                Match m=Fault.Match(line);
                string name;
                if(!m.Success||!Exceptions.TryGetValue(m.Groups[1].Value,out name))return null;
                exceptions++;
                string when=m.Groups[2].Value;
                return "VISE exception 0x"+m.Groups[1].Value+" ("+name+")"+(Stages.Contains(when)?" during "+when:"");
            }
            if(line.StartsWith("[WARN] perf hitch:",StringComparison.Ordinal)||line.StartsWith("[INFO] perf hitch:",StringComparison.Ordinal)){
                Match m=Hitch.Match(line);
                if(m.Success)host.Add(Read(m,1)/1000m,"all tracked VISE scopes");
                return null;
            }
            if(line.StartsWith(Info,StringComparison.Ordinal)){
                string body=line.Substring(Info.Length);
                Match m=Slow.Match(body);
                if(m.Success){
                    tick.Add(Read(m,1),m.Groups[2].Value);
                    return "Slow update tick";
                }
                m=Combat.Match(body);
                if(m.Success){
                    decimal target=Read(m,1),labels=Read(m,2);
                    combat.Add(target+labels,target>labels?"target":labels>target?"labels":"tie");
                    return null;
                }
                m=World.Match(body);
                if(m.Success){
                    int largest=0;
                    for(int i=1;i<Phases.Length;i++)if(Read(m,i+2)>Read(m,largest+2))largest=i;
                    world.Add(Read(m,1),Phases[largest]);
                    return null;
                }
            }
            return Classify(line);
        }
        public void Write(StringBuilder text){
            if(stage!=null)text.AppendLine("Last recognized VISE stage marker: "+stage);
            if(exceptions>0){
                text.AppendLine("First-chance exception lines: "+exceptions.ToString(Inv));
                text.AppendLine("The runner can handle these exceptions. They do not establish a crash or identify its cause.");
            }
            if(host.Count+tick.Count+combat.Count+world.Count==0)return;
            text.AppendLine("Timings are rate-limited samples. Groups can overlap. Perpetuity peaks name the tick phase or largest component.");
            host.Write(text,"VISE hitch reports");
            tick.Write(text,"Slow ticks");
            combat.Write(text,"Combat frames");
            world.Write(text,"World updates");
        }
    }
    // Classify locally. Do not pass arbitrary source excerpts through a redactor.
    static string Classify(string line){
        // This records the route selected by the host. A selected route does
        // not prove a frame was rendered or that VISE Menu was installed.
        switch(line){
            case "[INFO] DX12 ImGui overlay installed (Insert toggle yielded to vise-menu.asi)":
            case "[INFO] DX12 ImGui overlay installed (toggle: Insert)": return "VISE selected the in-game DX12 overlay";
            case "[INFO] External HUD fallback active: vise.ui and native HUD callbacks will render through VISE Menu's external D3D11 overlay":
                return "VISE selected the external D3D11 overlay (requires VISE Menu)";
            case "[WARN] failed to spawn DX12 ImGui overlay installer":return "VISE could not start the DX12 overlay installer";
        }
        const string stamp="[Perpetuity] ";
        int tag=line.IndexOf(stamp,StringComparison.Ordinal);
        if(tag>=0){
            if(line.IndexOf(stamp,tag+stamp.Length,StringComparison.Ordinal)>=0)return null;
            // Recognize a host level, not a second embedded script's tag.
            string prefix=line.Substring(0,tag).TrimEnd();
            if(prefix.EndsWith("]",StringComparison.Ordinal)&&
                !Regex.IsMatch(prefix,@"\[(?:DEBUG|TRACE|INFO|WARN|WARNING|ERROR|FATAL)\]\z"))return null;
        }
        if(tag<0&&line.IndexOf("vise_core bootstrap started",StringComparison.Ordinal)>=0){
            Match version=Release.Match(line);
            return version.Success?"VISE bootstrap "+version.Groups[1].Value+" (log header)":"VISE bootstrap";
        }
        string body=tag<0?line:line.Substring(tag+stamp.Length);
        string frame=Frame(body);
        if(tag>=0&&body.StartsWith("Trace ",StringComparison.Ordinal))
            return frame==null?null:"Luau frame "+frame;
        string s=body.ToLowerInvariant();
        if(s.EndsWith("perpetuity local diagnostics unavailable",StringComparison.Ordinal))return "Local recorder unavailable";
        bool own=tag>=0||frame!=null||s.Contains("perpetuity storage")||s.Contains("inperpetuity.luau")
            ||s.Contains("perpetuitystorage.asi");
        bool luau=s.Contains("luau");
        if(!own&&!luau)return null;
        string at=frame==null?"":" at "+frame;
        if(s.Contains("source limit")||s.Contains("max_source_bytes"))return "Script source limit reached"+at;
        if(s.Contains("step limit")||s.Contains("vm steps")||s.Contains("instruction limit")||s.Contains("instruction budget"))
            return "Script work budget exceeded"+at;
        if(s.Contains("out of memory")||s.Contains("heap near")||s.Contains("memory limit"))return "Luau memory pressure"+at;
        if(!own)return null;
        if(s.StartsWith("menu reset / hud draw failed",StringComparison.Ordinal))return "HUD draw error"+at;
        if(s.StartsWith("menu closed / no hud callback",StringComparison.Ordinal))return "HUD callback absent";
        if(s.StartsWith("hud drawing resumed",StringComparison.Ordinal))return "HUD drawing resumed";
        if(s.StartsWith("menu reset / release timeout",StringComparison.Ordinal))return "Menu controls release timeout";
        if(s.StartsWith("save refused",StringComparison.Ordinal)||s.StartsWith("save failed",StringComparison.Ordinal)
            ||s.Contains("save transaction refused"))return "Save refused";
        if(s.Contains("perpetuity storage request failed"))return "Storage request failed";
        if(s.Contains("perpetuity storage ")&&s.EndsWith(" ready",StringComparison.Ordinal))return "Storage plugin loaded";
        if(s.Contains("perpetuity storage: automatic backup failed"))return "Automatic backup failed";
        if(s.Contains("perpetuity storage unavailable")||s.StartsWith("save database unavailable",StringComparison.Ordinal))return "Storage unavailable";
        if(s.StartsWith("perpetuity sqlite ready",StringComparison.Ordinal))return "SQLite ready";
        if(s.Contains("missing plugin")||s.Contains("not loaded"))return "Component failed to load";
        if(s.StartsWith("slow tick",StringComparison.Ordinal))return "Slow update tick";
        if(s.StartsWith("menu toggle",StringComparison.Ordinal))return "Menu toggled";
        if(s.StartsWith("waiting for free roam",StringComparison.Ordinal))return "Waiting for free roam";
        if(s.StartsWith("free roam active",StringComparison.Ordinal))return "Free roam active";
        if(s.StartsWith("restart complete",StringComparison.Ordinal))return "Mod restarted";
        if(s.StartsWith("encounter ready",StringComparison.Ordinal))return "Encounter ready";
        if(s.StartsWith("raid ended",StringComparison.Ordinal))return "Raid ended";
        if(s.StartsWith("contract lead arrived",StringComparison.Ordinal))return "Contract target arrived";
        if(s.Contains("unavailable:"))return "Native call unavailable";
                if(frame!=null)return "Luau source reference "+frame;
        if(s.Contains("failed")||line.IndexOf("[ERROR]",StringComparison.Ordinal)>=0)return "Unclassified Perpetuity error";
        return null;
    }
    static string Activity(string root,CancellationToken cancellation){
        return Optional(delegate{
            string content;
            using(var f=Open(root,"vise.log")){
                bool cut=f.Length>Tail;
                content=Encoding.UTF8.GetString(Snapshot(f,Tail,true));
                if(cut){
                    int next=content.IndexOf('\n');
                    content=next<0?"":content.Substring(next+1);
                }
            }
            var messages=new Queue<string>();
            var sample=new LogSample();
            string previous=null;
            using(var sr=new StringReader(content)){
                string line;
                while((line=sr.ReadLine())!=null){
                    cancellation.ThrowIfCancellationRequested();
                    string item=sample.Observe(line);
                    if(item==null||item==previous)continue;
                    if(messages.Count==64)messages.Dequeue();
                    messages.Enqueue(item);
                    previous=item;
                }
            }
            var report=new StringBuilder();
            report.AppendLine("Selected activity from the end of vise.log (up to 256 KiB).");
            report.AppendLine("The log may span sessions. Runtime limits can affect multiple scripts.");
            sample.Write(report);
            report.AppendLine().AppendLine("Events are in log order. Repeated entries are collapsed. Raw log messages are excluded.");
            if(messages.Count==0)report.AppendLine("No other recognized events.");
            foreach(string item in messages)report.AppendLine(item);
            return report.ToString();
        },"No readable vise.log. See sessions.txt for recorded activity.");
    }
}
}
