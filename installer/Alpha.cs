using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;
using System.Windows.Forms;
using System.Threading.Tasks;
[assembly: AssemblyTitle("Perpetuity Setup")]
[assembly: AssemblyProduct("Perpetuity")]
[assembly: AssemblyVersion("0.6.1.0")]
[assembly: AssemblyFileVersion("0.6.1.0")]
namespace Perpetuity {
internal static class Runners {
    internal static readonly StringComparer IC = StringComparer.OrdinalIgnoreCase;
    static bool Match(string text,string pattern){return Regex.IsMatch(text,pattern, RegexOptions.IgnoreCase|RegexOptions.CultureInvariant);}
    static string[] Subdirs(string path) {
        try { return Directory.GetDirectories(path); } catch {return new string[0];}
    }
    internal static bool IsRunner(string name) {
        return !Match(name,@"launcher|setup|installer|updater|helper|crash|unins|fixer|server")
          && Match(name,@"^((cnf-)?larp|vodka|victory|revictory|nvictory|vesper|jaxe|minixs|minivi|aura|scarlett|thanos|kittygasm|dilih|sousa|gimzzy|gimmzy|darner|oceandrive|pengvin|flint-vi|bandaid|clancy|ctavi|darlinglucia|fatality|justcity|kestrel-next|kovak|leila|leonida|palmline|port|ravana|revive-runtime|sixmoon|vivid|xcl|whiskey|vice-tay|foxhound|ditto|xmem|vice)([-_. ][a-z0-9_. +()-]+)?\.exe$");
    }
    // Setup installs into a directory shared by every runner in it. A plain
    // larp.exe can be any fork. Only identify LMB by its own folder name.
    internal static bool NeedsRunnerWarning(string folder,IEnumerable<string> names) {
        bool lmb=Match(folder,@"(^|[\\/])larp-more-better([\\/]|$)");
        return names.Any(name=>!IC.Equals(name,"vodka.exe") &&
            !(lmb && (IC.Equals(name,"larp.exe") || IC.Equals(name,"larp-znver5.exe"))));
    }
    internal static string[] Names(string path) {
        try { return Directory.GetFiles(path,"*.exe").Select(Path.GetFileName).Where(IsRunner).OrderBy(a=>a.Length).ToArray(); }
        catch { return new string[0]; }
    }
    internal static bool Link(string path){
        try{return (File.GetAttributes(path)&FileAttributes.ReparsePoint)!=0;}
        catch(FileNotFoundException){return false;}catch(DirectoryNotFoundException){return false;}
    }
    static void Check(string folder,HashSet<string> found){
        try{
            if(Directory.Exists(folder)&&!Link(folder)&&Names(folder).Length>0)found.Add(Path.GetFullPath(folder));
        } catch {}
    }
    static void Probe(string p,HashSet<string> results){
        if(!Directory.Exists(p)) return;
        Check(p,results);
        foreach(string sub in new[]{"bin","app","game","engine","runtime","release","diag","fast","dist"})Check(Path.Combine(p,sub),results);
        foreach(string sub in new[]{"target",@"target\x86_64-pc-windows-msvc",@"runtime\target"})
            foreach(string flavor in new[]{"release","diag","dist","fast"}) Check(Path.Combine(p,sub,flavor),results);
    }
    static string Setting(string dir,string file,string key) {
        try{
            string path=Path.Combine(dir,file);
            if(new FileInfo(path).Length>2000000)return null;
            var conf=new JavaScriptSerializer().Deserialize<Dictionary<string,object>>(File.ReadAllText(path));
            string value=(conf[key] as string).Trim();
            if(Match(value,@"^[A-Z]:[\\/]"))return value;
        }catch{}
        return null;
    }
    static void Collection(string root,HashSet<string> found) {
        if(String.IsNullOrEmpty(root)||!Directory.Exists(root))return;
        Probe(root,found);
        foreach(string pkg in Subdirs(root).Take(125))Probe(pkg,found);
    }
    static void FindIn(string root,HashSet<string> found){
        if(String.IsNullOrEmpty(root)||!Directory.Exists(root))return;
        foreach(string p in Subdirs(root)) {
            string name=Path.GetFileName(p);
            if(Match(name,@"^(larp|cnf|vodka|app\.skuza\.vodka|victory|smoothlarp|cgbj|sandbar|vesper|minixs|jaxe|darlinglucia|whiplash|project.*(kovak|revive))")) Probe(p,found);
            if(name.Equals("AmericasLauncher",StringComparison.OrdinalIgnoreCase)){
                Collection(Path.Combine(p,"sources"),found);
                var custom=Setting(p,"config.json","CustomRunnersDir");
                if(custom!=null)Collection(Path.Combine(custom,"sources"),found);
            }
            if(Match(name,"^(larp-?launcher|ignition)$"))Collection(p,found);
            if(Match(name,"^(xsemu|vilauncher|vicelauncher|minixslauncher|victorybogdy)$"))
                foreach(string s in new[]{"runners","target","ports","builds",@"launcher\versions"})Collection(Path.Combine(p,s),found);
        }
    }
    internal static List<string> Detect(string local,string roaming,string nearby) {
        var found=new HashSet<string>(IC);
        foreach(var p in new[]{local,roaming})if(!String.IsNullOrEmpty(p)){
            FindIn(p,found);FindIn(Path.Combine(p,"Programs"),found);
        }
        if(!String.IsNullOrEmpty(nearby)){
            Probe(nearby,found);var parent=Directory.GetParent(nearby);
            if(parent!=null)Probe(parent.FullName,found);
        }
        return found.OrderByDescending(a=>a.ToLowerInvariant().Contains("larp-more-better")).ThenBy(a=>a).ToList();
    }
    internal static void Closed(string root){
        foreach(string s in Names(root))foreach(Process p in Process.GetProcessesByName(Path.GetFileNameWithoutExtension(s)))using(p){
            bool same=true;
            try {same=IC.Equals(Path.GetDirectoryName(p.MainModule.FileName),root);}catch{}
            if(same)throw new IOException("Close "+s+" and the game, then try again.");
        }
    }
}

internal static class Config {
    // Update only the required keys in their own sections. Preserve comments, unrelated keys, BOM and line endings.
    static void Set(List<string> lines,string section,string key,string wanted,bool freshOnly=false){
        int pos=-1,end=lines.Count;
        for(int i=0;i<lines.Count;i++){
            Match head=Regex.Match(lines[i],@"^\s*\[([^\]]+)\]");
            if(!head.Success)continue;
            if(pos>=0&&end==lines.Count)end=i;
            if(!Runners.IC.Equals(head.Groups[1].Value.Trim(),section))continue;
            if(pos>=0)throw new IOException("Duplicate ["+section+"] in vise.ini. Please merge those sections first.");
            pos=i;
        }
        if(pos<0){
            if(lines.Count>0&&lines.Last().Trim()!="")lines.Add("");
            pos=lines.Count;lines.Add("["+section+"]");end=lines.Count;
        }
        bool seen=false;
        for(int i=pos+1;i<end;i++){
            Match m=Regex.Match(lines[i],@"^(\s*"+key+@"\s*=\s*)([^;#\s]*)(\s*(?:[;#].*)?)$",RegexOptions.IgnoreCase);
            if(!m.Success)continue;
            if(seen)throw new IOException("The "+key+" setting appears twice in vise.ini. Keep one entry.");
            seen=true;
            string old=m.Groups[2].Value;
            long bytes;
            if(freshOnly||Runners.IC.Equals(wanted,old))continue;
            if(key=="max_storage_bytes"&&long.TryParse(old,out bytes)&&bytes>=1048576L)continue;
            if(key=="log_level"&&(old=="trace"||old=="debug"))continue;
            lines[i]=m.Groups[1].Value+wanted+m.Groups[3].Value;
        }
        if(!seen){
            while(end>pos+1&&lines[end-1].Trim()=="")end--;
            lines.Insert(end,key+" = "+wanted);
        }
    }
    internal static byte[] Apply(byte[] old){
        var raw=old??new byte[0];
        Encoding enc=new UTF8Encoding(false,true);
        foreach(Encoding e in new Encoding[]{Encoding.UTF8,Encoding.Unicode,Encoding.BigEndianUnicode}){
            var p=e.GetPreamble();
            if(raw.Take(p.Length).SequenceEqual(p)){enc=e;break;}
        }
        int skip=enc.GetPreamble().Length;
        string s=enc.GetString(raw,skip,raw.Length-skip);
        if(s.IndexOf('\0')>=0||!enc.GetBytes(s).SequenceEqual(raw.Skip(skip)))throw new IOException("Unsupported vise.ini encoding. Save it as UTF-8 first.");
        string nl=s.Contains("\r\n")||s==""?"\r\n":"\n";
        var lines=s.Length==0?new List<string>():s.Replace("\r\n","\n").Split('\n').ToList();
        if(lines.Count>0&&lines.Last()=="")lines.RemoveAt(lines.Count-1);
        Set(lines,"vise","enable_overlay","true");
        Set(lines,"vise","game_tick","frame");
        Set(lines,"vise","log_level","info");
        // The external HUD in auto/safe uses vise-menu, outside this minimal bundle.
        Set(lines,"vise","frame_gen_compat","off",true);
        if(old==null){Set(lines,"vise","tick_hz","60");Set(lines,"vise","enable_luau_watch","true");}
        Set(lines,"luau","max_storage_bytes","1048576");
        var normal=s.Replace("\r\n","\n");
        if(normal.EndsWith("\n"))normal=normal.Substring(0,normal.Length-1);
        if(String.Join("\n",lines)==normal)return raw;
        string next=String.Join(nl,lines)+(s.Length==0||s.EndsWith("\n")?nl:"");
        return enc.GetPreamble().Concat(enc.GetBytes(next)).ToArray();
    }
}

internal sealed class ViseMismatch : IOException {
    internal ViseMismatch(string message):base(message){}
}
internal sealed class Setup {
    internal sealed class Item {
        public string Rel;
        public byte[] Before, After;
    }
    internal List<Item> Changes=new List<Item>();
    internal string Root;
    internal int Runtime;
    readonly bool modOnly;
    internal bool AnyOld,Ini,UpgradeVise;
    internal string Backup;
    internal const string Catalog="VISE-compatible.txt";
    internal const string Baseline="1.2.2";
    static readonly string[] Binaries={@"xinput1_4.dll",@"vise_core.dll",@"plugins\vise-luau.asi"};
    readonly Dictionary<string,string> observed=new Dictionary<string,string>();
    string preserved;
    internal bool UsesNewer { get { return preserved!=null; } }
    // SHA-256 of all 12 path=sha256 rows, ordinal order, forward slashes,
    // joined with LF. Only complete, unmixed official sets may be upgraded.
    static readonly HashSet<string> PreviousRuntimes=new HashSet<string>{
        "542f42e163aa3a6968204a9c08c6d9f6b322fb616872b381bda51526dc9d30e0", // 0.9.1
        "63e2920f0f3d6e078577ea1479210d20f11af53f841567be8c8db44f8c296fce", // 0.9.5
        "a1535e8e86171ab34c3a5e31c66c5864409f16fbaeb4b3a58bfdba8f6eba30ca", // 0.9.7
        "23bc78d20fecf79c25ecd8ee984c7cec6ca88722de520859a84791fb44484ea6", // 0.9.8
        "d120cbce19ddbfb42d830c5554bbd78e957dba57c3bcc3b28f0085e456839237", // 0.9.9
        "dc57678c27f0aae3916bfd66ce198c5fcad65a7b2cfa0791bc5cebfd1b737523", // 0.9.10
        "17b22541e74606417b05f13c0c534c429da76e4538b185faae5a1a9bdbc46c18", // 1.0.0
        "0bbc8754f2a24fefd632566480ae9171d777f2b6bd0ec955c484b539f215c8f2", // 1.0.1
        "64b984a2b2b61f8e3e0c41c59ec15956e90f31208f54f7c1a1be9ae9f6a2af8b", // 1.1.0
        "b26fb5df56d35c38af281c42e384cd2d997f94ba53ad223769e4350432fb04d1", // 1.2.0
        "80b763d60d556db8bf421a4198e372ff7088f6d4533c26da0041547df837a262", // 1.2.1
    };
    bool previousRuntime;
    void CheckPreviousRuntime(){
        const string prefix=@"Files\VISE\";
        var rows=new List<string>();
        for(int i=0;i<Payload.Files.GetLength(0);i++){
            string name=Payload.Files[i,0];
            if(!name.StartsWith(prefix,StringComparison.Ordinal))continue;
            string rel=name.Substring(prefix.Length);
            string sha;
            if(!observed.TryGetValue(rel,out sha))observed[rel]=sha=Hash(Read(Target(Root,rel)));
            if(sha==null)return;
            rows.Add(rel.Replace('\\','/')+"="+sha);
        }
        rows.Sort(StringComparer.Ordinal);
        previousRuntime=PreviousRuntimes.Contains(Hash(Encoding.ASCII.GetBytes(String.Join("\n",rows))));
    }
    // A later verified release can recognize additional full sets. A catalog
    // entry can only preserve files, never authorize replacing another loader.
    internal static string MatchRuntime(string[] hashes,string catalog){
        string partial=null;
        foreach(string line in catalog.Split(new[]{'\r','\n'},StringSplitOptions.RemoveEmptyEntries)){
            var row=line.Split(' ');
            if(row.Length!=4||!Regex.IsMatch(row[0],@"\A\d{1,4}\.\d{1,4}\.\d{1,4}\z")||
               new Version(row[0])<=new Version(Baseline)||row.Skip(1).Any(h=>!Regex.IsMatch(h,@"\A[a-f0-9]{64}\z")))
                throw new IOException("Invalid VISE compatibility list. Download the latest installer.");
            if(hashes.SequenceEqual(row.Skip(1)))return row[0];
            if(hashes.Where((h,i)=>h==row[i+1]).Any())partial=row[0];
        }
        if(partial!=null)throw new ViseMismatch("Incomplete or mixed VISE "+partial+" binaries. Repair with the matching official VISE installer. No files changed.");
        return null;
    }
    void InspectRuntime(Dictionary<string,byte[]> update){
        foreach(string path in Binaries)observed.Add(path,Hash(Read(Target(Root,path))));
        string catalog;
        using(var reader=new StreamReader(typeof(Setup).Assembly.GetManifestResourceStream(Catalog)))
            catalog=reader.ReadToEnd();
        byte[] extra;
        if(update!=null&&update.TryGetValue(Catalog,out extra))catalog+="\n"+Encoding.UTF8.GetString(extra);
        preserved=MatchRuntime(Binaries.Select(p=>observed[p]).ToArray(),catalog);
        if(preserved==null&&observed.Values.All(h=>h!=null))CheckPreviousRuntime();
    }
    static readonly Dictionary<string,string> Legacy=new Dictionary<string,string>{
        { @"plugins\InPerpetuityBank.asi","ded3d84048a1d59b936eada5056ee6da0531a0367e0261dda45a069a34a0005b" },
        { @"plugins\InPerpetuitySlots.asi","317dc257c3864363816bbac6ddb815e4bd8dfc67c45098203208cf056db01a0b" }
    };
    internal static string Hash(byte[] data){
        if(data==null)return null;
        using(var h=SHA256.Create())return BitConverter.ToString(h.ComputeHash(data)).Replace("-","").ToLowerInvariant();
    }
    static byte[] Read(string f){
        if(Directory.Exists(f))throw new IOException("A folder is in the way at "+f);
        if(!File.Exists(f))return null;
        if(new FileInfo(f).Length>32000000)throw new IOException("Unexpected file size at "+f);
        return File.ReadAllBytes(f);
    }
    static string Target(string root,string rel){
        if(Runners.Link(root))throw new IOException("Select the actual runner folder instead of a link.");
        string path=root;
        foreach(string part in rel.Split('\\')){
            if(part==".."||part==""||part.Contains(":"))throw new IOException("Invalid package path.");
            path=Path.Combine(path,part);
            if(Runners.Link(path))throw new IOException("A linked file or folder needs manual setup. See INSTALL.txt.\r\n"+path);
        }
        return path;
    }
    void Add(string rel,byte[] before,byte[] after){
        if(Hash(before)==Hash(after))return;
        Changes.Add(new Item{Rel=rel,Before=before,After=after});
    }
    internal static readonly Version Bundled=new Version("0.6.1");
    // Presence is sufficient only for leaving the entire shared runtime alone.
    // Never treat this as permission to upgrade or replace a loader.
    internal static string MissingVise(string root){
        const string prefix=@"Files\VISE\";
        for(int i=0;i<Payload.Files.GetLength(0);i++){
            string name=Payload.Files[i,0];
            if(!name.StartsWith(prefix,StringComparison.Ordinal))continue;
            string rel=name.Substring(prefix.Length);
            var file=new FileInfo(Target(root,rel));
            if(!file.Exists||file.Length==0)return rel;
        }
        return null;
    }
    void RequireVise(){
        string missing=MissingVise(Root);
        if(missing!=null)throw new IOException("Perpetuity only requires an existing VISE installation. Missing or empty file: "+missing);
    }
    internal readonly Version VersionNumber;
    internal static Version ScriptVersion(byte[] script){
        if(script==null)return null;
        string line=Encoding.UTF8.GetString(script,0,Math.Min(100,script.Length)).TrimStart('\uFEFF');
        var match=Regex.Match(line,@"\A-- Perpetuity ([0-9]+\.[0-9]+\.[0-9]+) \|");
        Version version;
        return match.Success&&Version.TryParse(match.Groups[1].Value,out version)?version:null;
    }
    internal static Version Installed(string root){
        if(root.StartsWith(@"\\")||root.Length<=3)throw new IOException("Choose a local runner folder.");
        return ScriptVersion(Read(Target(root,@"scripts\InPerpetuity.luau")));
    }
    internal Setup(string root,string source,Dictionary<string,byte[]> update=null,Update.RuntimeBundle official=null,
                   Update.RuntimeBundle targetRuntime=null,bool rollback=false,bool modOnly=false){
        this.modOnly=modOnly;
        if(modOnly&&(official!=null||targetRuntime!=null||rollback))
            throw new IOException("Perpetuity only cannot change VISE.");
        Root=Path.GetFullPath(root).TrimEnd('\\');
        if(!Environment.Is64BitOperatingSystem||Root.Length<=3||Runners.Names(Root).Length==0)
            throw new IOException("Select a supported 64-bit runner, such as larp.exe or vodka.exe.");
        if(Root.StartsWith(@"\\")||(update==null&&Runners.IC.Equals(Root,Path.GetFullPath(source).TrimEnd('\\'))))
            throw new IOException("Extract this package to a separate local folder and select a local runner.");
        VersionNumber=update==null?Bundled:ScriptVersion(update[@"Files\Perpetuity\scripts\InPerpetuity.luau"]);
        if(VersionNumber==null||Installed(Root)>VersionNumber)throw new IOException("Setup will not downgrade this installation.");
        foreach(string part in new[]{"scripts","plugins","profiles"}) {
            string folder=Target(Root,part);
            if(File.Exists(folder))throw new IOException("Expected a folder at "+folder);
        }
        if(modOnly)RequireVise();
        else if(official==null)InspectRuntime(update);
        else preserved=official.Version;
        if(rollback&&targetRuntime!=null)throw new IOException("Choose only one VISE version.");
        if(targetRuntime!=null&&preserved!=null&&new Version(preserved)>new Version(targetRuntime.Version))
            throw new IOException("Your VISE is newer. Choose Perpetuity only.");
        foreach(var old in Legacy){
            byte[] data=Read(Target(Root,old.Key));
            if(data==null)continue;
            if(Hash(data)!=old.Value)throw new IOException("Move the old helper out of plugins first. Its version is unknown.\r\n"+old.Key);
            Add(old.Key,data,null); AnyOld=true;
        }
        for(int i=0;i<Payload.Files.GetLength(0);i++){
            string name=Payload.Files[i,0];
            string rel=name.Split(new[]{'\\'},3)[2];
            bool runtime=name.StartsWith(@"Files\VISE\");
            if(modOnly&&runtime)continue;
            byte[] data=update==null?Read(Target(source,name)):update[name];
            string wanted=Hash(data);
            if(update!=null&&runtime&&wanted!=Payload.Files[i,1])
                throw new IOException("This package changes the VISE baseline. Download the latest Perpetuity installer.");
            if(wanted==null||(update==null&&wanted!=Payload.Files[i,1]))throw new IOException("Missing or changed file. Extract the entire ZIP again.\r\n"+name);
            byte[] before=Read(Target(Root,rel));
            string current=Hash(before);
            if(runtime){
                if(observed.ContainsKey(rel)&&observed[rel]!=current)throw new IOException("VISE changed during verification. Retry setup.");
                observed[rel]=current;
                bool knownBinary=preserved!=null&&Binaries.Contains(rel);
                if(official!=null&&current!=Hash(official.Files[rel]))
                    throw new ViseMismatch("Cannot verify "+rel+" against VISE "+preserved+". Repair the matching VISE build before retrying. No files changed.");
                if(official==null&&!knownBinary&&!previousRuntime&&before!=null&&current!=wanted)
                    throw new ViseMismatch("Another loader or unverified VISE file at "+rel+" ("+current.Substring(0,12)+"). No files changed. Verify the installed VISE files before replacing them.");
                if(targetRuntime!=null)data=targetRuntime.Files[rel];
                else if(!rollback&&(knownBinary||official!=null))continue;
                if(current==Hash(data))continue;
                if(before!=null)UpgradeVise=true;
                Runtime++;
            }
            Add(rel,before,data);
        }
        if(rollback)preserved=null;
        if(targetRuntime!=null)preserved=targetRuntime.Version;
        if(modOnly)return;
        byte[] ini=Read(Target(Root,"vise.ini"));
        byte[] edited=Config.Apply(ini);
        Ini=Hash(ini)!=Hash(edited);Add("vise.ini",ini,edited);
        Changes=Changes.OrderBy(x=>x.Rel=="xinput1_4.dll"?3:x.Rel==@"scripts\InPerpetuity.luau"?2:x.Rel=="vise.ini"?1:0).ToList();
    }
    internal string Summary(){
        if(modOnly)return (Changes.Count==0?"Perpetuity files match. ":"Perpetuity only. ")+"VISE files and vise.ini stay unchanged.";
        if(Changes.Count==0)return "Perpetuity "+VersionNumber+" and VISE "+(preserved??Baseline)+" match."+
            (UsesNewer?" Choose Restore bundled VISE to return to the packaged version.":"");
        string s=(Runtime>0?"Sets up shared VISE ":"Keeps VISE ")+(preserved??Baseline)+".";
        if(Ini)s+=" Updates vise.ini.";
        if(AnyOld)s+=" Replaces legacy helpers.";
        return s;
    }
    static void Exchange(string path,byte[] data,string expected){
        string temp=path+"."+Guid.NewGuid().ToString("N")+".tmp";
        try{
            if(data!=null)File.WriteAllBytes(temp,data);
            if(Hash(Read(path))!=expected)throw new IOException("File changed while installing. Close the runner and retry.\r\n"+path);
            if(data==null)File.Delete(path);
            else if(expected==null)File.Move(temp,path);
            else File.Replace(temp,path,null);
        }finally{ if(File.Exists(temp))File.Delete(temp); }
    }
    internal void Install(string backupRoot){
        if(Changes.Count==0)return;
        Runners.Closed(Root);
        if(modOnly)RequireVise();
        foreach(var file in observed)
            if(Hash(Read(Target(Root,file.Key)))!=file.Value)
                throw new IOException("VISE files changed. Reopen Setup before installing.");
        if(Changes.Any(x=>x.Before!=null)){
            Backup=Path.Combine(backupRoot,DateTime.Now.ToString("yyyyMMdd-HHmmss")+"-"+Guid.NewGuid().ToString("N").Substring(0,6));
            foreach(var item in Changes.Where(x=>x.Before!=null)){
                string b=Path.Combine(Backup,item.Rel);
                Directory.CreateDirectory(Path.GetDirectoryName(b));File.WriteAllBytes(b,item.Before);
                if(Hash(Read(b))!=Hash(item.Before))throw new IOException("Could not verify the backup.");
            }
            File.WriteAllLines(Path.Combine(Backup,"restore.txt"),new[]{Root}.Concat(Changes.Select(i=>(i.Before==null?"Added   ":"Saved   ")+i.Rel)));
        }
        var done=new Stack<Item>();
        var created=new Stack<string>();
        try{
            foreach(var item in Changes){
                var dest=Target(Root,item.Rel);
                if((File.Exists(dest)&&(File.GetAttributes(dest)&FileAttributes.ReadOnly)!=0))throw new IOException("Read-only file at "+dest);
                if(Hash(Read(dest))!=Hash(item.Before))throw new IOException("Runner files changed. Please reopen Setup.");
            }
            foreach(var item in Changes){
                string dest=Target(Root,item.Rel);
                string parent=Path.GetDirectoryName(dest);
                if(!Directory.Exists(parent)){
                    string upper=Path.GetDirectoryName(parent);
                    if(!Directory.Exists(upper)){Directory.CreateDirectory(upper);created.Push(upper);}
                    Directory.CreateDirectory(parent);created.Push(parent);
                }
                Exchange(dest,item.After,Hash(item.Before));done.Push(item);
            }
            foreach(var item in Changes)if(Hash(Read(Target(Root,item.Rel)))!=Hash(item.After))throw new IOException("Could not verify "+item.Rel);
        } catch(Exception err){
            var failed=new List<string>();
            foreach(Item item in done)try{Exchange(Target(Root,item.Rel),item.Before,Hash(item.After));}catch{failed.Add(item.Rel);}
            foreach(string createdDir in created)try{Directory.Delete(createdDir,false);}catch{}
            if(failed.Count!=0)throw new IOException(err.Message+"\r\nCould not restore "+String.Join(", ",failed)+"\r\n"+Backup);
            throw new IOException(err.Message+"\r\nNo installation changes were kept.");
        }
    }
}

internal sealed class Choice {
    public string Folder;
    public Choice(string p){Folder=p;}
    public override string ToString(){
        var names=Runners.Names(Folder);
        string label=Folder.ToLowerInvariant().Contains("larp-more-better")?"Larp More Better":Path.GetFileNameWithoutExtension(names.FirstOrDefault()??"Runner");
        var m=Regex.Match(Folder,@"\\sources\\([^\\]+)\\target\\",RegexOptions.IgnoreCase);
        if(m.Success)label="AmericasLauncher   /   "+m.Groups[1].Value+"   /   "+Path.GetFileName(Folder);
        return label+"     \u00b7     "+String.Join(", ",names);
    }
}
internal sealed class Window : Form {
    const int ModOnly=3;
    const string Detected="Perpetuity only (VISE detected)";
    const string Required="Perpetuity only (requires VISE)";
    readonly ComboBox runtimeChoice;
    readonly bool local;
    readonly Button check,notes;
    readonly Label status;
    Update latest;
    enum Mode { None, Check, Online, Offline, VerifyVise, Done }
    Mode mode;
    bool busy;
    static readonly Color Ink=Color.FromArgb(16,18,24),Text1=Color.FromArgb(246,247,251),Quiet=Color.FromArgb(184,193,207),
        Muted=Color.FromArgb(42,46,57),Blue=Color.FromArgb(24,110,222),Mint=Color.FromArgb(83,226,183);
    readonly string source;
    readonly Button choices;
    readonly List<Choice> options=new List<Choice>();
    int selected=-1;
    readonly Label path,summary,action;
    readonly Button install,browse;
    readonly ToolTip tips=new ToolTip();
    readonly List<string> paths;
    bool finished;
    static Font Face(int size,bool bold){return new Font(bold?"Segoe UI Semibold":"Segoe UI",size,FontStyle.Regular,GraphicsUnit.Pixel);}
    Label Copy(string message,int x,int y,int w,int h,int size, Color col, bool bold=false){
        var l=new Label{Text=message,Left=x,Top=y,Width=w,Height=h,ForeColor=col,BackColor=Ink,Font=Face(size,bold),UseMnemonic=false,AutoEllipsis=true};
        Controls.Add(l);
        return l;
    }
    Button Btn(string s,int x,int y,int w,int h,Color col){
        var b=new Button{FlatStyle=FlatStyle.Flat,BackColor=col,ForeColor=Text1,Text=s,Left=x,Top=y,Width=w,Height=h,Font=Face(16,true),Cursor=Cursors.Hand,UseVisualStyleBackColor=false};
        b.FlatAppearance.BorderSize=0;
        Controls.Add(b);return b;
    }
    internal Window(string package,List<string> detected){
        source=package;paths=detected;
        local=File.Exists(Path.Combine(source,@"Files\Perpetuity\scripts\InPerpetuity.luau"));
        AutoScaleMode=AutoScaleMode.None;BackColor=Ink;ForeColor=Text1;Font=Face(16,false);
        Icon=Icon.ExtractAssociatedIcon(Assembly.GetExecutingAssembly().Location);
        Text="Perpetuity   \u00b7   Setup "+Setup.Bundled+" Experimental";StartPosition=FormStartPosition.CenterScreen;
        FormBorderStyle=FormBorderStyle.FixedDialog;MaximizeBox=false;ClientSize=new Size(736,634);
        using(var s=Assembly.GetExecutingAssembly().GetManifestResourceStream("Title.png"))
        using(var img=Image.FromStream(s)){
            Controls.Add(new PictureBox{Image=new Bitmap(img),SizeMode=PictureBoxSizeMode.Zoom,Left=32,Top=17,Width=210,Height=92});
        }
        Copy("SETUP    /    "+Setup.Bundled+"    /    EXPERIMENTAL",278,30,423,36,18,Mint,true).TextAlign=ContentAlignment.MiddleRight;
        Copy("There may be bugs we haven't found yet. Back up your saves.",254,72,447,36,15,Text1).TextAlign=ContentAlignment.MiddleRight;
        Controls.Add(new Panel{Left=34,Top=126,Width=668,Height=1,BackColor=Muted});
        Copy("Choose your runner",31,146,672,36,25,Text1,true);
        Copy("Close the game and runner first. Select the copy you use to play.",33,188,678,27,16,Quiet);
        choices=Btn("Select a runner",35,227,529,37,Muted);
        choices.TextAlign=ContentAlignment.MiddleLeft;choices.Padding=new Padding(10,0,32,0);
        choices.AutoEllipsis=true;choices.UseMnemonic=false; choices.AccessibleName="Detected runners";
        choices.Paint+=delegate(object sender,PaintEventArgs e){
            if(finished)return;
            int x=choices.Width-26;
            e.Graphics.SmoothingMode=SmoothingMode.AntiAlias;
            using(var pen=new Pen(Quiet,2))e.Graphics.DrawLines(pen,new[]{new Point(x,16),new Point(x+6,22),new Point(x+12,16)});
        };
        choices.Click+=delegate{
            if(options.Count==0){Browse(choices,EventArgs.Empty);return;}
            var menu=new ContextMenuStrip{Font=Face(16,false),ShowImageMargin=false,ShowCheckMargin=true};
            for(int i=0;i<options.Count;i++){
                int index=i;
                var item=new ToolStripMenuItem(options[i].ToString().Replace("&","&&"));
                item.ToolTipText=options[i].Folder;item.Checked=(index==selected);item.Padding=new Padding(7,6,14,6);
                item.Click+=delegate{selected=index;Preview();};menu.Items.Add(item);
            }
            menu.Closed+=delegate{BeginInvoke((Action)(()=>menu.Dispose()));};
            menu.Show(choices,new Point(0,choices.Height));
        };
        browse=Btn("Browse\u2026",578,227,123,37,Muted);browse.Click+=Browse;
        path=Copy("",33,272,666,49,14,Quiet);
        Controls.Add(new Panel{Left=34,Top=323,Width=668,Height=1,BackColor=Muted});
        status=Copy(local?"Offline package   /   "+Setup.Bundled:"GitHub   /   Windows releases",33,346,344,34,16,Quiet,true);
        check=Btn("Check for updates",518,341,183,40,Muted);check.Click+=Check;
        notes=Btn("Release notes",374,341,132,40,Muted);notes.Visible=false;
        notes.Click+=delegate{
            try{Process.Start(new ProcessStartInfo(latest.Notes){UseShellExecute=true});}
            catch{MessageBox.Show(this,latest.Notes,"Release notes");}
        };
        summary=Copy("",33,404,669,74,17,Mint,true);
        runtimeChoice=new ComboBox{Left=35,Top=486,Width=665,Font=Face(16,false),DropDownStyle=ComboBoxStyle.DropDownList,AccessibleName="VISE version"};
        runtimeChoice.Items.AddRange(new object[]{"Latest official VISE (download automatically)","Bundled VISE 1.2.2 / keep a verified newer version","Restore bundled VISE 1.2.2",Required});
        runtimeChoice.SelectedIndex=local?1:0;
        runtimeChoice.SelectedIndexChanged+=delegate{Preview();};
        Controls.Add(runtimeChoice);
        Controls.Add(new Panel{Left=34,Top=534,Width=668,Height=1,BackColor=Muted});
        action=Copy("Your saves and campaign stay in place.",33,558,444,52,15,Quiet);
        install=Btn("Install Perpetuity",484,556,217,54,Blue);
        install.Enabled=false;install.Click+=Confirm;
        foreach(string root in paths)options.Add(new Choice(root));
        if(options.Count==1)selected=0;
        else{
            var installed=paths.Where(dir=>File.Exists(Path.Combine(dir,@"scripts\InPerpetuity.luau"))).ToArray();
            if(installed.Length==1)selected=paths.IndexOf(installed[0]);
        }
        Preview();
    }
    internal void ResumeUpdate(string[] args){
        int choice;
        if((args.Length!=3&&args.Length!=4)||args[0]!="--resume"||!int.TryParse(args[1],out choice)||choice<0||choice>ModOnly)return;
        if(args.Length==4)Perpetuity.Update.CleanPrevious(args[3]);
        runtimeChoice.SelectedIndex=choice;
        string dir;
        try{dir=Encoding.UTF8.GetString(Convert.FromBase64String(args[2]));}
        catch(FormatException){return;}
        if(!Regex.IsMatch(dir,@"^[a-zA-Z]:\\")||Runners.Names(dir).Length==0)return;
        if(!paths.Contains(dir,Runners.IC)){paths.Add(dir);options.Add(new Choice(dir));}
        selected=paths.FindIndex(p=>Runners.IC.Equals(p,dir));
        Preview();
        Shown+=delegate{Check(this,EventArgs.Empty);};
    }
    void Browse(object sender,EventArgs e){
        using(var pick=new OpenFileDialog{Title="Select your runner executable, such as larp.exe or vodka.exe",Filter="Runner executable (*.exe)|*.exe",CheckFileExists=true,RestoreDirectory=true}){
            if(pick.ShowDialog(this)!=DialogResult.OK)return;
            string dir=Path.GetDirectoryName(pick.FileName);
            if(!Runners.IsRunner(Path.GetFileName(pick.FileName))){
                string bin=Path.Combine(dir,"bin");
                if(Path.GetFileName(pick.FileName).StartsWith("larp-launcher",StringComparison.OrdinalIgnoreCase)&&Runners.Names(bin).Length!=0)dir=bin;
                else{MessageBox.Show(this,"Choose the game runner itself, such as bin\\larp.exe or target\\release\\vodka.exe. See INSTALL.txt for manual setup.","Choose a supported runner");return;}
            }
            if(!paths.Contains(dir,Runners.IC)){paths.Add(dir);options.Add(new Choice(dir));}
            selected=paths.FindIndex(p=>Runners.IC.Equals(p,dir));Preview();
        }
    }
    void Busy(bool on){
        busy=on;
        choices.Enabled=browse.Enabled=check.Enabled=install.Enabled=runtimeChoice.Enabled=!on;
        UseWaitCursor=on;
    }
    async void Check(object sender,EventArgs e){
        if(busy||finished)return;
        Busy(true);
        latest=null; notes.Visible=false;tips.SetToolTip(status,null);
        status.ForeColor=Quiet;status.Text="Checking GitHub for Windows releases\u2026";
        try{
            latest=await Task.Run<Update>(()=>Perpetuity.Update.Check());
            if(IsDisposed)return;
            status.ForeColor=Mint;
            status.Text="GitHub   /   "+latest.Tag+"     \u00b7     "+(latest.Size/1048576.0).ToString("0.0")+" MB";
            notes.Visible=true;
            check.Text="Check again";
            if(latest.Number>Setup.Bundled){
                string change=local?"Your offline kit stays intact. Keep using the new EXE in the Online Setup folder.":
                    "Setup will replace this EXE in place and reopen.";
                if(MessageBox.Show(this,"Update Perpetuity Setup from "+Setup.Bundled+" to "+latest.Number+"?\r\n\r\n"+
                    "Download and run the unsigned installer from github.com/wShimp/Perpetuity after checksum verification.\r\n\r\n"+
                    change+" Your game files will only change after a separate install step.\r\n\r\nChoose No to continue with this installer.",
                    "Update Setup and restart?",MessageBoxButtons.YesNo,MessageBoxIcon.Question,MessageBoxDefaultButton.Button2)==DialogResult.Yes){
                    try{
                        status.Text="Verifying Setup "+latest.Number+"…";
                        byte[] bytes=await Task.Run(()=>latest.DownloadSetup());
                        if(IsDisposed)return;
                        latest.Restart(bytes,local,selected<0?"":paths[selected],runtimeChoice.SelectedIndex);
                        Close();
                    }catch(Exception error){
                        if(IsDisposed)return;
                        status.Text="Setup update failed. See release notes.";
                        status.ForeColor=Color.Salmon;
                        MessageBox.Show(this,error.Message+"\r\nNo game files were changed. Check the release page for the standalone installer.",
                            "Setup update stopped",MessageBoxButtons.OK,MessageBoxIcon.Warning);
                    }
                }
            }
        }catch(Exception ex){
            if(IsDisposed)return;
            status.ForeColor=Color.Salmon;status.Text="GitHub check failed. Try again later.";
            tips.SetToolTip(status,ex.Message);
        }finally{
            if(!IsDisposed){Busy(false);Preview();}
        }
    }
    void Finish(){
        runtimeChoice.Visible=false;
        finished=true;install.Enabled=true;install.Text="Done";choices.Visible=browse.Visible=check.Visible=false;
        Copy(options[selected].ToString(),33,232,661,33,18,Text1,true);
        notes.Visible=false;status.ForeColor=Quiet;status.Text="Keep this installer for future updates. The EXE works on its own.";
        status.Width=666;
    }
    void Preview(){
        if(finished||busy)return;
        install.Enabled=false;install.Text="Install Perpetuity";mode=Mode.None;
        check.Visible=local||latest!=null||selected<0;
        path.Text="";tips.SetToolTip(summary,null);summary.ForeColor=Mint;action.Text="Your saves and campaign stay in place.";
        choices.Text=selected<0?(options.Count==0?"Browse for a runner\u2026":"Select a runner\u2026"):options[selected].ToString();
        if(selected<0){
            summary.Text=options.Count==0?"No runner found. Browse to larp.exe, vodka.exe or another supported runner.":"Choose one of the "+options.Count+" detected folders or browse to your runner.";
            return;
        }
        path.Text=paths[selected];tips.SetToolTip(path,path.Text);
        try{
            Version current=Setup.Installed(path.Text);
            string missing=Setup.MissingVise(path.Text);
            string label=missing==null?Detected:Required;
            if(!label.Equals(runtimeChoice.Items[ModOnly]))runtimeChoice.Items[ModOnly]=label;
            bool modOnly=runtimeChoice.SelectedIndex==ModOnly;
            if(modOnly&&missing!=null){
                summary.ForeColor=Color.Salmon;
                summary.Text="Incomplete VISE installation. Missing or empty file: "+missing;
                action.Text="Select bundled VISE to repair verified files, or restore your existing VISE first.";
                return;
            }
            if(modOnly)action.Text="Existing VISE files and vise.ini stay unchanged. Built for VISE 1.2.2.";
            else if(missing==null)action.Text="Already have working VISE? Choose Perpetuity only to keep it unchanged.";
            string installed=current==null?"No version detected.":"Installed   /   "+current;
            if(latest!=null&&(current==null||latest.Number>=current)&&(!local||latest.Number>Setup.Bundled)){
                mode=Mode.Online;
                summary.Text=installed+"    Setup will download and verify the update.";
                install.Text=current==latest.Number?"Verify / repair":(current==null?"Install ":"Update to ")+latest.Number;
                if(current==latest.Number)summary.Text=installed+"    Up to date. Verify files or repair a missing component.";
                if(!modOnly)action.Text="Changed files are backed up first. Check compatibility if other mods share VISE.";
                install.Enabled=true;return;
            }
            if(!local||current>Setup.Bundled){
                if(latest!=null){
                    summary.Text=installed+"    "+(current==latest.Number?"You're up to date.":"Your copy is newer than the GitHub release.");
                    install.Text="Done";mode=Mode.Done;install.Enabled=true;
                }else{
                    summary.Text=installed+"    You choose whether to install after checking GitHub.";
                    check.Visible=false;install.Text="Check for updates";mode=Mode.Check;install.Enabled=true;
                }
                return;
            }
            if(runtimeChoice.SelectedIndex==0){
                mode=Mode.Offline;install.Enabled=true;install.Text="Install / verify";
                summary.Text="Setup will verify the newest official Windows VISE bundle on GitHub.";
                return;
            }
            var plan=new Setup(path.Text,source,null,null,null,runtimeChoice.SelectedIndex==2,modOnly);
            summary.Text=plan.Summary();mode=Mode.Offline;install.Enabled=true;
            if(plan.Changes.Count==0){
                install.Text="Done";mode=Mode.Done;
                if(latest!=null&&!plan.UsesNewer&&!modOnly)summary.Text="Perpetuity "+current+" is up to date. All required files match.";
                action.Text="In free roam, press F3 or hold R3 and tap D-pad Down.";
            }else{
                if(current!=null)install.Text=current==Setup.Bundled?"Repair installation":"Update to "+Setup.Bundled;
                if(plan.Changes.Any(i=>i.Before!=null))action.Text="Changed files will be backed up first. Saves and campaign data stay in place.";
            }
        }catch(ViseMismatch e){
            summary.ForeColor=Color.Salmon;summary.Text=e.Message;tips.SetToolTip(summary,e.Message);
            action.Text=Setup.MissingVise(path.Text)==null
                ?"Verify VISE or select Perpetuity only to leave your loader in place."
                :"Verify the original VISE bundle before repairing. Keep any other loader in place.";
            mode=Mode.VerifyVise;install.Enabled=true;install.Text="Verify VISE";
        }catch(Exception e){summary.ForeColor=Color.Salmon;summary.Text=e.Message;tips.SetToolTip(summary,e.Message);}
    }
    async void Confirm(object o,EventArgs e){
        if(busy)return;
        if(finished||mode==Mode.Done){Close();return;}
        if(mode==Mode.None)return;
        if(mode==Mode.Check){Check(o,e);return;}
        string folder=paths[selected];
        var release=mode==Mode.Online?latest:null;
        Busy(true);
        try{
            Runners.Closed(folder);
            if(Runners.NeedsRunnerWarning(folder,Runners.Names(folder)) &&
                MessageBox.Show(this,
                    "Perpetuity has been tested primarily with Vodka and LARP More Better. Other runners may work, but compatibility is unverified. You may experience issues with menus, controls or other features.\r\n\r\nContinue with installation?",
                    "Runner compatibility",MessageBoxButtons.YesNo,MessageBoxIcon.Warning,MessageBoxDefaultButton.Button2)!=DialogResult.Yes)return;
            Dictionary<string,byte[]> files=null;
            if(release!=null){
                summary.Text="Downloading and verifying "+release.Tag+" from GitHub\u2026";
                files=await Task.Run<Dictionary<string,byte[]>>(()=>release.Download());
                if(IsDisposed)return;
            }
            bool rollback=runtimeChoice.SelectedIndex==2;
            bool modOnly=runtimeChoice.SelectedIndex==ModOnly;
            Perpetuity.Update.RuntimeBundle target=null,official=null;
            if(runtimeChoice.SelectedIndex==0){
                summary.Text="Checking the latest official VISE Windows bundle…";
                try{target=await Task.Run(()=>Perpetuity.Update.OfficialVise(null));}
                catch(Exception ex){
                    throw new IOException("Could not verify the newest VISE. No files changed. Choose Perpetuity only or use the offline ZIP.\r\n"+ex.Message);
                }
                if(IsDisposed)return;
            }
            Setup plan=null;
            ViseMismatch mismatch=null;
            try{
                plan=new Setup(folder,source,files,null,target,rollback,modOnly);
            }catch(ViseMismatch ex){mismatch=ex;}
            if(mismatch!=null){
                // A complete newer build can be recognized against GitHub even
                // before it appears in Perpetuity's offline compatibility list.
                if(target!=null)official=target;
                else if(MessageBox.Show(this,mismatch.Message+"\r\n\r\nCheck the latest official VISE bundle online? Only matching files can be changed.",
                        "VISE not verified",MessageBoxButtons.YesNo,MessageBoxIcon.Warning)==DialogResult.Yes){
                    summary.Text="Checking the installed VISE files against GitHub…";
                    official=await Task.Run(()=>Perpetuity.Update.OfficialVise(null));
                }
                if(IsDisposed)return;
                try{
                    if(official==null)throw new ViseMismatch(mismatch.Message);
                    plan=new Setup(folder,source,files,official,target,rollback);
                }catch(ViseMismatch){plan=null;}
                if(plan==null){
                    if(MessageBox.Show(this,mismatch.Message+
                        (Setup.MissingVise(folder)==null?"\r\n\r\nIf VISE already works, choose Cancel and select "+Detected+" from the dropdown.":"")+
                        "\r\n\r\nTo check another version, choose its original Windows bundle ZIP. Setup verifies it against GitHub. Do not remove another loader.",
                        "Unverified VISE files",MessageBoxButtons.OKCancel,MessageBoxIcon.Warning)!=DialogResult.OK)return;
                    using(var pick=new OpenFileDialog{Title="Select the official VISE Windows runner ZIP",Filter="VISE bundle|VISE-Runner-Bundle-*-windows-x64.zip"}){
                        if(pick.ShowDialog(this)!=DialogResult.OK)return;
                        string zip=pick.FileName;
                        official=await Task.Run(()=>Perpetuity.Update.OfficialVise(zip));
                    }
                    if(IsDisposed)return;
                    plan=new Setup(folder,source,files,official,target,rollback);
                }
            }
            string warning="Shared files match an official VISE release. Back up your saves before playtesting. Restore bundled VISE selects 1.2.2.";
            if(plan.Changes.Count>0&&plan.VersionNumber==Setup.Bundled&&MessageBox.Show(this,
                "Perpetuity "+Setup.Bundled+" is experimental. You may encounter bugs we haven't found yet.\r\n\r\n"+
                "Before installing, back up your Story Mode saves and the runner's scripts\\.data folder together.\r\n\r\nContinue with the experimental build?",
                "Perpetuity Experimental",MessageBoxButtons.YesNo,MessageBoxIcon.Warning,MessageBoxDefaultButton.Button2)!=DialogResult.Yes)return;
            if(modOnly&&plan.Changes.Count>0&&MessageBox.Show(this,
                "Setup found the required VISE files but has not verified their origin or compatibility. Continue only if you trust this loader and VISE already works in this runner.\r\n\r\n"+
                "Only Perpetuity files will change. Your loader, VISE plugins, profiles, shared libraries and vise.ini stay unchanged. Check INSTALL.txt for required settings.",
                "Install Perpetuity only?",MessageBoxButtons.YesNo,MessageBoxIcon.Warning,MessageBoxDefaultButton.Button2)!=DialogResult.Yes)return;
            bool untested=!rollback&&(target!=null||official!=null||plan.UsesNewer);
            if((plan.Runtime>0||untested)&&MessageBox.Show(this,
                plan.Summary()+"\r\n"+(untested?warning+"\r\n":"")+
                (plan.Runtime>0?"This affects other mods sharing VISE. Changed files will be backed up first.\r\n":"")+"Continue?",
                rollback?"Restore bundled VISE?":"Confirm VISE setup",MessageBoxButtons.YesNo,MessageBoxIcon.Warning,MessageBoxDefaultButton.Button2)!=DialogResult.Yes)return;
            plan.Install(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"Perpetuity","Backups"));
            var verify=new Setup(folder,source,files,rollback?null:target??official,modOnly:modOnly);
            if(verify.Changes.Count!=0)throw new IOException("Setup could not confirm every file. Close the game and run setup again.");
            summary.Text="Perpetuity "+plan.VersionNumber+" is installed. Start Story Mode and wait for free roam.\r\nPress F3 or hold R3 and tap D-pad Down.";
            action.Text=plan.Backup==null?"Files verified. Launch the game as usual.":"Backup saved in %LOCALAPPDATA%\\Perpetuity\\Backups";
            if(plan.Backup!=null)tips.SetToolTip(action,plan.Backup);
            Finish();
        }catch(Exception ex){
            if(!IsDisposed)MessageBox.Show(this,ex.Message,"Could not complete setup",MessageBoxButtons.OK,MessageBoxIcon.Warning);
        }finally{if(!IsDisposed){Busy(false);Preview();}}
    }
}
internal static class App {
    [STAThread] static void Main(string[] args){
        Application.EnableVisualStyles();Application.SetCompatibleTextRenderingDefault(false);
        try {
            string root=AppDomain.CurrentDomain.BaseDirectory;
            var list=Runners.Detect(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData),root);
            var window=new Window(root,list);
            window.ResumeUpdate(args);
            Application.Run(window);
        } catch(Exception ex){MessageBox.Show(ex.Message,"Perpetuity Setup",MessageBoxButtons.OK,MessageBoxIcon.Warning);}
    }
}
}

