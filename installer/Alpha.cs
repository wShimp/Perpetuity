using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;
using System.Windows.Forms;
using System.Threading.Tasks;
[assembly: AssemblyTitle("Perpetuity Setup")]
[assembly: AssemblyProduct("Perpetuity")]
[assembly: AssemblyVersion("0.7.5.0")]
[assembly: AssemblyFileVersion("0.7.5.0")]
namespace Perpetuity {
internal static class Runners {
    internal static readonly StringComparer IC = StringComparer.OrdinalIgnoreCase;
    static bool Match(string text,string pattern){return Regex.IsMatch(text,pattern, RegexOptions.IgnoreCase|RegexOptions.CultureInvariant);}
    static string[] Subdirs(string path) {
        try { return Directory.GetDirectories(path); } catch {return new string[0];}
    }
    // Keep the executable allowlist separate from launcher/folder aliases.
    // A brand folder alone never makes an installation target.
    internal const string Brands=@"larp|larpcity|larpslop|larpsandwich|larpmorebetter|lmb|cnf|cointosser|inevitable|fidelity-hustler|hustler|vodka|tequila|victory|revictory|nvictory|vespera?|jaxe|minixs|minivi|aura|scarlett|thanos|kittygasm|dilih|sousa|gimzzy(?:larp)?|gimmzy(?:larp)?|darner|oceandrive|pengvin|wingvin|flint-vi|bandaid|clancy|ctavi|darlinglucia|fatality|justcity|kestrel-next|kovak|leila|leonida|palmline|port|ravana|revive-runtime|sixmoon|vivid|xcl|whiskey|vice-tay|foxhound|ditto|xmem|vice|vibox|yotikz|dagorhir|off-record|ghostx-engine|shadder-v10-engine|vcrr|jhx|legend|viking-engine|sludgemu|jbox|anachronic";
    const string Aliases=@"bloody|app\.skuza\.vodka|app\.tequila\.launcher|suspect|cgbj|sandbar|slaktarnvi|smoothlarp|whiplash|project.*(kovak|revive)|revive|mandy|hitman-v7|longroad|kilo-nvidia|cool_fox|oldwolf|razda4a|fidelity|coroq|kelvaroq|ryuki|rodrion|jordsplayset|delusion|golden-?hour|j-box|darp|funk|sas|kxr|nerr|sacirema|triple-j|ghostx|shadder|offrecord|classy|unvitect|battlemage|slopsoup|soggybiscot|viking";
    static readonly Regex Runner=new Regex(@"^(?:(?:"+Brands+@")(?:[-_. ][a-z0-9_. +()-]+)?|suspect-classic|suspect-native(?:-\d+\.\d+\.\d+(?:[-.][a-z0-9]+)*)?)\.exe$",RegexOptions.IgnoreCase|RegexOptions.CultureInvariant);
    static readonly Regex Package=new Regex(@"^(?:"+Brands+"|"+Aliases+")",RegexOptions.IgnoreCase|RegexOptions.CultureInvariant);
    internal const string Hook="vise_kelvaroq_hook.dll";
    static readonly string[] HookApps={"coroq.exe","coroq-engine.exe","kelvaroq.exe","kelvaroq-engine.exe","coroq-launcher.exe","kelvaroq-launcher.exe"};
    static readonly string[] Children={"bin",@"Larp\bin",@"runtime\bin",@"files\bin","engine","runtime","amd","vesper","LARPSLOP","app","game","classic","native",@"native\native","runner","release","diag","fast","dist"};
    static readonly string[] WrapperDirs={"bin",@"Larp\bin",@"runtime\bin","engine","runtime","amd","vesper","LARPSLOP","target\\release"};
    static bool Wrapper(string name){
        return Match(name,@"^(?:bandaid|ryuki|dilih-stable|gim+m?z+ylarp|golden-?hour|darp|delusion|classy|kxr|nerr|unvitect|yotikz|cnf - inevitable build|larpslop|vibox|anachronic|larpsandwich|leonida larp city|(?:larp|vespera?|funk|jhx|off-record|sas|ghostx|triple-j|jaxe|yotikz|jbox)[ -]?launcher)\.exe$");
    }
    internal static bool IsRunner(string name) {
        return Runner.IsMatch(name) && !Match(name,@"launcher|setup|install|updat|helper|crash|unins|fixer|server|trainer|[-_](test|debug|bench|pack|convert|baker)\.exe$|^(darner-native|tequila-native)");
    }
    static bool Has(string dir,string file){
        var p=Path.Combine(dir,file);
        return File.Exists(p)&&!Link(p);
    }
    internal static bool SafeDir(string path){
        try{
            if(String.IsNullOrWhiteSpace(path)||path.StartsWith(@"\\")||!Directory.Exists(path))return false;
            for(var d=new DirectoryInfo(path);d!=null;d=d.Parent)if(Link(d.FullName))return false;
            return true;
        }catch(IOException){return false;}catch(UnauthorizedAccessException){return false;}catch(ArgumentException){return false;}
    }
    static string[] Exes(string dir){
        return Directory.GetFiles(dir,"*.exe").Where(f=>!Link(f)).Select(Path.GetFileName).ToArray();
    }
    static bool NativeMarker(string dir){
        return Has(dir,"suspect_native.dll")||Has(dir,"darner_native.dll");
    }
    // CNF v2's launch.cmd starts bin\cnf.exe. game.txt points at the game
    // data, and %LOCALAPPDATA%\cnf holds settings and caches, not the engine.
    internal static bool CnfV2(string dir){
        try{
            return IC.Equals(Path.GetFileName(dir),"bin")&&SafeDir(dir)&&
                Has(dir,"cnf.exe")&&Has(dir,"SDL3.dll")&&Has(dir,"settings.md")&&Has(dir,"shaders.bin");
        }catch(IOException){return false;}catch(UnauthorizedAccessException){return false;}
    }
    static string CnfBin(string folder){
        var bin=Path.Combine(folder,"bin");
        return CnfV2(bin)&&Names(bin).Contains("cnf.exe",IC)?bin:null;
    }
    static bool Suspect(string name){return name.StartsWith("suspect-native",StringComparison.OrdinalIgnoreCase)&&IsRunner(name);}
    internal static bool IsHook(string dir){return Has(dir,Hook);}
    static bool HookHost(string dir){
        return HookApps.Any(n=>Has(dir,n)||Has(dir,@"bin\"+n)||Has(dir,@"native\"+n))||Has(dir,"coroq_simd.dll");
    }
    static bool DarnerInner(string root){
        var inner=Path.Combine(root,"native");
        return Has(root,"darner.exe")&&(Has(inner,"xinput1_4.dll")||
            (Has(inner,"xinput1_4.dll.off")&&!Has(root,"xinput1_4.dll")));
    }
    // LMB 0.8.1 has an outer launcher and a working bin runtime. Later
    // builds can retain the same bin copy after moving back to the root.
    static bool LmbBin(string root){
        if(!Has(root,"larp-launcher.exe")||Has(root,"game_scarlett_master.exe"))return false;
        string bin=Path.Combine(root,"bin");
        return SafeDir(bin)&&Has(bin,"larp.exe")&&
            (Has(bin,"larp-znver5.exe")||Has(bin,"SDL3.dll")||SafeDir(Path.Combine(bin,"D3D12")));
    }
    // Macko packages can retain an unused bin next to the launched AMD build.
    static bool UsesAmd(string root){
        var amd=Path.Combine(root,"amd");
        if(!SafeDir(amd)||!(Has(amd,"hustler.exe")||(Has(amd,"hustler_game.dll")&&Has(amd,"game_scarlett_master.exe"))))return false;
        if(Has(amd,"launch.cmd"))return true;
        string play=Path.Combine(root,"PLAY.cmd");
        return Has(root,"PLAY.cmd")&&new FileInfo(play).Length<=65536&&
            File.ReadAllText(play).Replace('/','\\').IndexOf(@"amd\",StringComparison.OrdinalIgnoreCase)>=0;
    }
    // Return the process names for a canonical runtime. Some launch from
    // one directory above the DLLs, so the EXE need not live beside scripts.
    internal static string[] Names(string path) {
        try {
            if(!SafeDir(path))return new string[0];
            if(IsHook(path))return new[]{Hook};
            if(HookHost(path))return new string[0];
            var files=Exes(path);
            var names=files.Where(IsRunner).ToList();
            if(files.Contains("bloody-game.exe",IC)&&Has(path,"bloody.dll"))names.Add("bloody-game.exe");
            var parent=Directory.GetParent(path);
            if(UsesAmd(path)||(parent!=null&&IC.Equals(Path.GetFileName(path),"bin")&&UsesAmd(parent.FullName)))return new string[0];
            if(parent!=null&&IC.Equals(Path.GetFileName(path),"native")){
                var root=parent.FullName;
                if(HookHost(root))return new string[0];
                if(NativeMarker(path))names.AddRange(Exes(root).Where(Suspect));
                if(DarnerInner(root))names.Add("darner.exe");
                if(Has(path,"darner-native.exe")&&names.Count==0)return new string[0];
            }
            if(names.Any(Suspect)&&NativeMarker(Path.Combine(path,"native")))names.RemoveAll(Suspect);
            if(names.Any(Suspect)&&!NativeMarker(path))names.RemoveAll(Suspect);
            if(LmbBin(path))names.RemoveAll(n=>n.StartsWith("larp",StringComparison.OrdinalIgnoreCase));
            if(DarnerInner(path))names.RemoveAll(n=>IC.Equals(n,"darner.exe"));
            if(IC.Equals(Path.GetFileName(path),"bin")&&parent!=null&&Has(parent.FullName,"larp.exe")&&!LmbBin(parent.FullName)&&
                (Has(parent.FullName,"larp-launcher.exe")||Has(parent.FullName,"larp_runtime.dll")||Has(parent.FullName,"larp-manifest.json")||
                 Match(parent.Name,@"^(lmb|larp[- ]?more[- ]?better)")))names.RemoveAll(n=>n.StartsWith("larp",StringComparison.OrdinalIgnoreCase));
            if(files.Any(Wrapper)&&WrapperDirs.Any(d=>Directory.Exists(Path.Combine(path,d))&&
                SafeDir(Path.Combine(path,d))&&Exes(Path.Combine(path,d)).Any(IsRunner)))names.RemoveAll(Wrapper);
            if(names.Count==0&&Has(path,"game_scarlett_master.exe")&&
                new[]{"lmb_native.dll","larp_native.dll","larpmorebetter_native.dll","lmb_game.dll","larp_game.dll","hustler_game.dll"}.Any(n=>Has(path,n)))
                names.Add("game_scarlett_master.exe");
            return names.Distinct(IC).OrderBy(a=>a.Length).ThenBy(a=>a,IC).ToArray();
        }catch{return new string[0];}
    }
    internal static string ResolveFile(string file){
        try{
            string dir=Path.GetDirectoryName(file),name=Path.GetFileName(file);
            if(!SafeDir(dir)||!Has(dir,name))return null;
            if(IC.Equals(name,"launch.cmd"))return CnfBin(dir);
            if(IC.Equals(name,Hook))return dir;
            if(IsRunner(name)){
                var root=IC.Equals(Path.GetFileName(dir),"bin")?Path.GetDirectoryName(dir):dir;
                if(root!=null&&UsesAmd(root))return Path.Combine(root,"amd");
            }
            if((IC.Equals(name,"larp.exe")||IC.Equals(name,"larp-launcher.exe")||IC.Equals(name,"larp-znver5.exe"))&&LmbBin(dir)){
                var bin=Path.Combine(dir,"bin");
                return Names(bin).Contains("larp.exe",IC)?bin:null;
            }
            if(HookApps.Contains(name,IC)){
                string root=Match(Path.GetFileName(dir),"^(native|bin)$")?Path.GetDirectoryName(dir):dir;
                var hook=Path.Combine(root,"VISE-Hook");
                return SafeDir(hook)&&IsHook(hook)?hook:null;
            }
            if(Suspect(name)||(IC.Equals(name,"darner.exe")&&DarnerInner(dir))){
                var inner=Path.Combine(dir,"native");
                if(Names(inner).Contains(name,IC))return inner;
            }
            if(Names(dir).Contains(name,IC))return dir;
            if(Wrapper(name)){
                var options=WrapperDirs.Select(d=>Path.Combine(dir,d)).Where(d=>Names(d).Length>0).ToList();
                if(options.Count==1)return options[0];
            }
        }catch{}
        return null;
    }
    // Setup installs into a directory shared by every runner in it. A plain
    // larp.exe can be any fork. Only identify LMB by its own folder name.
    internal static bool NeedsRunnerWarning(string folder,IEnumerable<string> names) {
        bool lmb=Match(folder,@"(^|[\\/])larp-more-better([\\/]|$)");
        return names.Any(name=>!IC.Equals(name,"vodka.exe") &&
            !(lmb && (IC.Equals(name,"larp.exe") || IC.Equals(name,"larp-znver5.exe"))));
    }
    internal static bool Link(string path){
        try{return (File.GetAttributes(path)&FileAttributes.ReparsePoint)!=0;}
        catch(FileNotFoundException){return false;}catch(DirectoryNotFoundException){return false;}
    }
    static void Check(string folder,HashSet<string> found){
        try{
            if(Directory.Exists(folder)&&!found.Contains(folder)&&Names(folder).Length!=0)
                found.Add(Path.GetFullPath(folder).TrimEnd('\\'));
        }catch{}
    }
    static void Probe(string p,HashSet<string> found){
        if(!SafeDir(p))return;
        Check(p,found);
        Check(Path.Combine(p,"VISE-Hook"),found);
        if(IsHook(p)||HookHost(p))return;
        foreach(string sub in Children)Check(Path.Combine(p,sub),found);
        foreach(string sub in new[]{"target",@"target\x86_64-pc-windows-msvc",@"runtime\target"}){
            var target=Path.Combine(p,sub);
            if(Directory.Exists(target))foreach(string flavor in new[]{"release","diag","dist","fast"})Check(Path.Combine(target,flavor),found);
        }
    }
    static string LocalPath(object value){
        var s=value as string;
        if(String.IsNullOrWhiteSpace(s)||!Match(s.Trim(),@"^[A-Z]:[\\/]"))return null;
        try{
            string p=Path.GetFullPath(s.Trim()).TrimEnd('\\');
            return p.Length>3?p:null;
        }catch{return null;}
    }
    static Dictionary<string,object> Settings(string dir,string file){
        try{
            string path=Path.Combine(dir,file);
            if(Has(dir,file)&&new FileInfo(path).Length<=2000000)
                return new JavaScriptSerializer().Deserialize<Dictionary<string,object>>(File.ReadAllText(path));
        }catch{}
        return null;
    }
    static void Configured(object value,HashSet<string> found){
        string p=LocalPath(value);
        if(p==null)return;
        if(Directory.Exists(p))Probe(p,found);
        else if(File.Exists(p))Check(ResolveFile(p),found);
    }
    static void Collection(string root,HashSet<string> found) {
        if(!SafeDir(root))return;
        Probe(root,found);
        foreach(string pkg in Subdirs(root).Take(125)){
            if(!SafeDir(pkg)||Match(Path.GetFileName(pkg),@"^(data|backup[s]?|cache|shader[s]?|saves|mods|plugins|profiles|scripts|deps|debug|build|target)$"))continue;
            Probe(pkg,found);
            foreach(var child in Subdirs(pkg).Take(100))
                if(Package.IsMatch(Path.GetFileName(child))||IC.Equals(Path.GetFileName(child),"source"))Probe(child,found);
        }
    }
    static void SuspectHome(string dir,HashSet<string> found){
        string home=dir;
        if(Has(dir,"home.txt")){
            string note=Path.Combine(dir,"home.txt");
            if(new FileInfo(note).Length>4096)return;
            home=LocalPath(File.ReadAllText(note));
        }
        if(!SafeDir(home))return;
        Probe(home,found);
        Collection(Path.Combine(home,"versions"),found);
    }
    static IEnumerable<object> Entries(object obj){
        var map=obj as Dictionary<string,object>;
        if(map!=null)return map.Values;
        var list=obj as System.Collections.IList;
        return list==null?Enumerable.Empty<object>():list.Cast<object>();
    }
    static void Americas(string p,HashSet<string> found){
        var cfg=Settings(p,"config.json");
        foreach(var part in new[]{"sources","releases"})Collection(Path.Combine(p,part),found);
        if(cfg==null)return;
        object value;
        if(cfg.TryGetValue("CustomRunnersDir",out value)){
            string root=LocalPath(value);
            if(root!=null){
                Collection(root,found);
                foreach(var part in new[]{"sources","releases"})Collection(Path.Combine(root,part),found);
            }
        }
        foreach(var key in new[]{"MiniXsLinkedDir","DarnerFolder","ReVIctoryFolder","TequilaFolder"})
            if(cfg.TryGetValue(key,out value))Configured(value,found);
        foreach(string key in new[]{"RunnerInstallFolders","PlayerRunnerFolders"})
            if(cfg.TryGetValue(key,out value))
                foreach(var path in Entries(value).Take(125))Configured(path,found);
    }
    static void LauncherPaths(string p,string name,HashSet<string> found){
        if(Match(name,@"^(app\.skuza\.vodka|app\.tequila\.launcher|vodka.*|tequila.*|larp-launcher|vikitlauncher)$")){
            var cfg=Settings(p,IC.Equals(name,"VIKitLauncher")?"config.json":"launcher-config.json");
            object obj;
            if(cfg!=null){
                var paths=cfg.TryGetValue("paths",out obj)?obj as Dictionary<string,object>:cfg;
                if(IC.Equals(name,"VIKitLauncher")){
                    foreach(var field in new[]{"runtimes","runtime_profiles","runtimeProfiles","profiles","games"}){
                        if(!cfg.TryGetValue(field,out obj))continue;
                        foreach(var item in Entries(obj).Take(125).OfType<Dictionary<string,object>>())
                            foreach(var key in new[]{"path","exe","exePath","exe_path","victory_path","victoryPath","runtime_path","runtimePath"})
                                if(item.TryGetValue(key,out obj))Configured(obj,found);
                    }
                }
                if(paths!=null)foreach(var key in new[]{"larpExe","larp_exe","vodkaExe","vodka_exe","exePath","exe_path","victory_path","victoryPath","runtime_path","runtimePath"})
                    if(paths.TryGetValue(key,out obj))Configured(obj,found);
            }
        }
        if(IC.Equals(name,"AmericasLauncher"))Americas(p,found);
        if(Match(name,"^(larp-?launcher|ignition)$"))Collection(p,found);
        if(Match(name,"^(xsemu|vilauncher|vicelauncher|minixslauncher|victorybogdy)$")){
            foreach(string s in new[]{"runners","target","ports","builds",@"launcher\versions"})Collection(Path.Combine(p,s),found);
            var settings=Settings(p,"settings.json");
            object v;
            bool vi=IC.Equals(name,"VILauncher");
            if((vi||IC.Equals(name,"ViceLauncher"))&&settings!=null&&settings.TryGetValue(vi?"install_dir":"WorkspaceRoot",out v)){
                string custom=LocalPath(v);
                if(custom!=null)Collection(vi?Path.Combine(custom,"target"):custom,found);
            }
        }
    }
    static void FindIn(string root,HashSet<string> found){
        if(!SafeDir(root))return;
        foreach(string p in Subdirs(root))try{
            string name=Path.GetFileName(p);
            if(!Package.IsMatch(name)&&!Match(name,"^(AmericasLauncher|Ignition|XSEmu|VILauncher|VIKitLauncher|MiniXSLauncher)$"))continue;
            if(!SafeDir(p))continue;
            if(Match(name,"^(Suspect|VIctorySuspect)$")){SuspectHome(p,found);continue;}
            if(Match(name,@"^cnf(?:$|[-_. (]|v2\b)"))CnfPackages(p,found,1);
            Probe(p,found);
            LauncherPaths(p,name,found);
        }catch(IOException){}catch(UnauthorizedAccessException){}catch(ArgumentException){}
    }
    // Restrict the portable search to CNF extractions, including the extra
    // enclosing directory Windows creates for a zip with its own root.
    static void CnfPackages(string root,HashSet<string> found,int depth){
        if(!SafeDir(root))return;
        try{
            foreach(string folder in Directory.EnumerateDirectories(root,"cnf*")
                    .Where(p=>Match(Path.GetFileName(p),@"^cnf(?:$|[-_. (]|v2\b)")).Take(32)){
                if(!SafeDir(folder))continue;
                var bin=CnfBin(folder);
                if(bin!=null)found.Add(bin);
                else if(depth>1)CnfPackages(folder,found,depth-1);
            }
        }catch(IOException){}catch(UnauthorizedAccessException){}
    }
    [DllImport("shell32.dll",ExactSpelling=true)]
    static extern int SHGetKnownFolderPath(ref Guid id,uint flags,IntPtr token,out IntPtr path);
    static string Downloads(){
        var id=new Guid("374DE290-123F-4565-9164-39C4925E467B");
        IntPtr path=IntPtr.Zero;
        try{
            if(SHGetKnownFolderPath(ref id,0x4000,IntPtr.Zero,out path)==0)
                return LocalPath(Marshal.PtrToStringUni(path));
        }finally{Marshal.FreeCoTaskMem(path);}
        var home=Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
        return String.IsNullOrEmpty(home)?null:Path.Combine(home,"Downloads");
    }
    static IEnumerable<string> ActiveCnf(){
        var paths=new List<string>();
        try{
            foreach(var p in Process.GetProcessesByName("cnf"))using(p){
                try{paths.Add(p.MainModule.FileName);}catch(InvalidOperationException){}catch(System.ComponentModel.Win32Exception){}
            }
        }catch(InvalidOperationException){}
        return paths;
    }
    internal static List<string> DetectLocal(string nearby){
        return Discover(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData),nearby,Downloads(),ActiveCnf());
    }
    internal static List<string> Detect(string local,string roaming,string nearby) {
        return Discover(local,roaming,nearby,null,new string[0]);
    }
    internal static List<string> Discover(string local,string roaming,string nearby,string downloads,IEnumerable<string> active) {
        var found=new HashSet<string>(IC);
        CnfPackages(downloads,found,2);
        foreach(var exe in active){
            string path=LocalPath(exe);
            if(path==null||!IC.Equals(Path.GetFileName(path),"cnf.exe"))continue;
            string bin=Path.GetDirectoryName(path);
            if(CnfV2(bin)&&Names(bin).Contains("cnf.exe",IC))found.Add(bin);
        }
        foreach(var p in new[]{local,roaming})if(!String.IsNullOrEmpty(p)){
            FindIn(p,found);FindIn(Path.Combine(p,"Programs"),found);
        }
        if(!String.IsNullOrEmpty(nearby)){
            Probe(nearby,found);var parent=Directory.GetParent(nearby);
            if(parent!=null)Probe(parent.FullName,found);
        }
        return found.OrderByDescending(a=>a.ToLowerInvariant().Contains("larp-more-better")).ThenBy(a=>a,IC).ToList();
    }
    internal static void Closed(string root){
        var names=Names(root);
        if(names.Length==0)throw new IOException("The runner location changed. Select the active engine again.");
        var folders=new HashSet<string>(IC){root};
        bool hook=IsHook(root);
        if(hook||IC.Equals(Path.GetFileName(root),"native"))folders.Add(Path.GetDirectoryName(root));
        var processes=hook?HookApps:names;
        foreach(string s in processes.Concat(new[]{"game_scarlett_master.exe","darner-native.exe"}).Distinct(IC))
            foreach(Process p in Process.GetProcessesByName(Path.GetFileNameWithoutExtension(s)))using(p){
                bool same=true;
                try {same=hook||folders.Contains(Path.GetDirectoryName(p.MainModule.FileName));}catch{}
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
        // Shared across the runner. Respect explicit budgets on existing setups.
        Set(lines,"luau","max_memory_bytes","33554432",true);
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
    internal const string Baseline="1.2.6";
    internal const string InputPlugin=@"plugins\vise-mnk.asi";
    internal const string InputHash="d88fa876cba1f2313448100560003636d94de8ec6435c196bb143e84799ad22c";
    internal static bool HasBundledInput {
        get {return typeof(Setup).Assembly.GetManifestResourceInfo("vise-mnk.asi")!=null;}
    }
    internal static string InputConflict(string bin){
        if(File.Exists(Target(bin,InputPlugin)))return "VISE keyboard and mouse plugin already present. Keeping your copy.";
        foreach(var ext in new[]{".off",".disabled"})
            if(File.Exists(Target(bin,InputPlugin+ext)))return "Leaving your disabled VISE input plugin in place.";
        // Same native input markers that VISE checks before using its virtual pad.
        foreach(var dir in new[]{bin,Path.GetDirectoryName(bin)})
            foreach(var marker in new[]{"bindings.ini","controls.ini","controls.example.ini","truekeys.ini","truekeys.asi","keymouse.ini"})
                if(File.Exists(Path.Combine(dir,marker)))return "Existing controls detected ("+marker+"). Keeping them unchanged.";
        return null;
    }
    internal bool AddsInput;
    string inputNote;
    // Standard CNF v2 installs include VISE's own virtual controller. Keep
    // existing controls and plugin settings. Use the core's transaction.
    void IncludeInput(Update.RuntimeBundle bundle){
        inputNote=InputConflict(Root);
        if(inputNote!=null)return;
        string version=preserved??Baseline;
        byte[] data;
        if(bundle!=null&&bundle.Version==version&&bundle.MouseKeyboard!=null){
            data=bundle.MouseKeyboard;
        }else{
            if(version!=Baseline||!HasBundledInput)
                throw new IOException("Choose Latest official VISE to get its matching keyboard and mouse plugin.");
            using(var stream=typeof(Setup).Assembly.GetManifestResourceStream("vise-mnk.asi"))
            using(var bytes=new MemoryStream()){stream.CopyTo(bytes);data=bytes.ToArray();}
        }
        string sha=Hash(data);
        if(data.Length==0||(version==Baseline&&sha!=InputHash))
            throw new IOException("The VISE keyboard and mouse plugin could not be verified.");
        Add(InputPlugin,null,data);
        AddsInput=true;
        inputNote="Includes VISE keyboard and mouse support (F2 for mouse look).";
        Runtime++;
    }
    internal const string StoragePlugin=@"plugins\PerpetuityStorage.asi";
    internal const string StoragePayload=@"Files\Perpetuity\"+StoragePlugin;
    [DllImport("kernel32.dll",CharSet=CharSet.Unicode,ExactSpelling=true)]
    static extern int LCMapStringEx(string locale,uint flags,string text,int length,
        [Out] char[] output,int size,IntPtr version,IntPtr reserved,IntPtr handle);
    // Match native/storage.hpp exactly. Never fall back to the shared parent.
    internal static string CampaignId(string root){
        var path=Path.GetFullPath(root).TrimEnd('\\');
        var upper=new char[path.Length];
        if(LCMapStringEx("",0x200,path,path.Length,upper,upper.Length,IntPtr.Zero,IntPtr.Zero,IntPtr.Zero)!=upper.Length)
            throw new IOException("Cannot identify the campaign folder for this runner.");
        ulong id=14695981039346656037UL;
        foreach(char ch in upper)id=unchecked((id^ch)*1099511628211UL);
        return id.ToString("x16");
    }
    internal static string CampaignFolder(string root){
        return Path.Combine(@"%LOCALAPPDATA%\Perpetuity\Runners",CampaignId(root));
    }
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
        "02c46929388a640081b5f0d74c5aff0401fd8e331aa876c33f46c4ec20d14a60", // 1.2.2
        "36fe76529ec4c9fe9b7e860221f28f425bdd757c742f917d308218db3eae161b", // 1.2.5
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
    internal static readonly Dictionary<string,string> Legacy=new Dictionary<string,string>{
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
    internal static string Target(string root,string rel){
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
    internal static readonly Version Bundled=new Version("0.7.5");
    // Presence is sufficient only for leaving the entire shared runtime alone.
    // Never treat this as permission to upgrade or replace a loader.
    internal static string MissingVise(string root){
        const string prefix=@"Files\VISE\";
        bool hook=Runners.IsHook(root);
        for(int i=0;i<Payload.Files.GetLength(0);i++){
            string name=Payload.Files[i,0];
            if(!name.StartsWith(prefix,StringComparison.Ordinal))continue;
            string rel=name.Substring(prefix.Length);
            if(hook&&rel=="xinput1_4.dll")rel=Runners.Hook;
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
    internal readonly bool RestoreReader;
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
        if(!modOnly&&Runners.IsHook(Root))
            throw new IOException("Use Perpetuity only for an existing VISE-Hook installation.");
        if(!Environment.Is64BitOperatingSystem||Root.Length<=3||Runners.Names(Root).Length==0)
            throw new IOException("Select a supported 64-bit runner, such as larp.exe or vodka.exe.");
        if(!File.Exists(Path.Combine(Environment.SystemDirectory,"winsqlite3.dll")))
            throw new IOException("Windows SQLite is missing. Use a supported Windows 10 or 11 installation. No files changed.");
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
        // Only this runner's previously disabled, release-pinned reader can
        // be reactivated. Never load an arbitrary binary out of a save folder.
        byte[] parked=Read(Target(Root,Uninstall.Parked));
        if(parked!=null && !File.Exists(Target(Root,Uninstall.Reader))){
            if(!Uninstall.ReleasedReader(Hash(parked)))
                throw new IOException("Cannot verify the disabled legacy slot reader. Restore your trusted original InPerpetuity.asi or move the disabled copy to a safe folder before installing.\r\n"+Path.Combine(Root,Uninstall.Parked));
            RestoreReader=true;
            Add(Uninstall.Reader,null,parked);
            Add(Uninstall.Parked,parked,null);
        }
        for(int i=0;i<Payload.Files.GetLength(0);i++){
            string name=Payload.Files[i,0];
            string rel=name.Split(new[]{'\\'},3)[2];
            bool runtime=name.StartsWith(@"Files\VISE\");
            if(modOnly&&runtime)continue;
            byte[] data=update==null?Read(Target(source,name)):update[name];
            string wanted=Hash(data);
            if(update!=null&&name==StoragePayload&&wanted!=Payload.Files[i,1])
                throw new IOException("This save plugin needs a matching Setup. Check for updates, approve the Setup restart, then install the mod.");
            if(update!=null&&runtime&&wanted!=Payload.Files[i,1])
                throw new IOException("This package changes the VISE baseline. Download the latest Perpetuity installer.");
            if(wanted==null||(update==null&&wanted!=Payload.Files[i,1]))throw new IOException("Missing or changed file. Extract the entire ZIP again.\r\n"+name);
            byte[] before=Read(Target(Root,rel));
            string current=Hash(before);
            if(name==StoragePayload)observed[rel]=current;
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
        if(!modOnly){
            if(Runners.CnfV2(Root))IncludeInput(rollback?null:targetRuntime??official);
            byte[] ini=Read(Target(Root,"vise.ini"));
            byte[] edited=Config.Apply(ini);
            Ini=Hash(ini)!=Hash(edited);Add("vise.ini",ini,edited);
        }
        // The new entry point must follow the storage plugin and libraries
        // even in Perpetuity-only mode and on VISE-Hook installations.
        Changes=Changes.OrderBy(x=>x.Rel=="xinput1_4.dll"?3:x.Rel==@"scripts\InPerpetuity.luau"?2:x.Rel=="vise.ini"?1:0).ToList();
    }
    internal string Summary(){
        if(modOnly)return (Changes.Count==0?"Perpetuity files match. ":"Perpetuity only. ")+"VISE files and vise.ini stay unchanged.";
        if(Changes.Count==0)return "Perpetuity "+VersionNumber+" and VISE "+(preserved??Baseline)+" match."+
            (UsesNewer?" Choose Restore bundled VISE to return to the packaged version.":"");
        string s=(Runtime>0?"Sets up shared VISE ":"Keeps VISE ")+(preserved??Baseline)+".";
        if(Ini)s+=" Updates vise.ini.";
        if(AnyOld)s+=" Replaces legacy helpers.";
        if(inputNote!=null)s+=" "+inputNote;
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
        if(!modOnly&&Runners.IsHook(Root))throw new IOException("The VISE loader changed. Reopen Setup.");
        if(AddsInput&&(!Runners.CnfV2(Root)||InputConflict(Root)!=null))
            throw new IOException("CNF or its input files changed. Reopen Setup.");
        if(modOnly)RequireVise();
        foreach(var file in observed)
            if(Hash(Read(Target(Root,file.Key)))!=file.Value)
                throw new IOException("The storage plugin or VISE files changed. Reopen Setup before installing.");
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
        if(Runners.IsHook(Folder))return "VISE-Hook   /   "+Path.GetFileName(Path.GetDirectoryName(Folder));
        if(Runners.CnfV2(Folder))return "CNF v2   /   "+Path.GetFileName(Path.GetDirectoryName(Folder))+"     \u00b7     cnf.exe";
        if(names.Any(n=>n.StartsWith("suspect-",StringComparison.OrdinalIgnoreCase))){
            string engine=names.Contains("suspect-classic.exe",Runners.IC)?"Classic":"Native";
            string version=Regex.Match(Folder,@"(?i)\\versions\\([^\\]+)").Groups[1].Value;
            return "Suspect "+engine+(version==""?"":"   /   "+version)+"     \u00b7     "+String.Join(", ",names);
        }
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
    int previousRuntime=-1;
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
    readonly Label path,campaign,summary,action;
    readonly Button install,browse,uninstall,report;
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
        Copy("Choose your runner",31,146,263,36,25,Text1,true);
        report=Btn("Generate Support Report",303,141,246,39,Muted);
        report.ForeColor=Mint;
        report.AccessibleDescription="Create a local ZIP for the selected runner. Nothing is uploaded.";
        tips.SetToolTip(report,report.AccessibleDescription);
        report.Click+=delegate{if(selected<0)PickRunner(report,Report);else Report();};
        uninstall=Btn("Uninstall\u2026",561,141,140,39,Muted);
        uninstall.AccessibleName="Uninstall Perpetuity";
        uninstall.Click+=RemoveMod;
        tips.SetToolTip(uninstall,"Remove Perpetuity from the selected runner. Choose whether to keep your saves.");
        Copy("Pick the runner you use to play. Close it before installing or uninstalling.",33,188,678,27,16,Quiet);
        choices=Btn("Select a runner",35,227,529,37,Muted);
        choices.TextAlign=ContentAlignment.MiddleLeft;choices.Padding=new Padding(10,0,32,0);
        choices.AutoEllipsis=true;choices.UseMnemonic=false; choices.AccessibleName="Detected runners";
        choices.Paint+=delegate(object sender,PaintEventArgs e){
            if(finished)return;
            int x=choices.Width-26;
            e.Graphics.SmoothingMode=SmoothingMode.AntiAlias;
            using(var pen=new Pen(Quiet,2))e.Graphics.DrawLines(pen,new[]{new Point(x,16),new Point(x+6,22),new Point(x+12,16)});
        };
        choices.Click+=delegate{PickRunner(choices,null);};
        browse=Btn("Browse\u2026",578,227,123,37,Muted);browse.Click+=Browse;
        choices.TabIndex=0;browse.TabIndex=1;report.TabIndex=2;uninstall.TabIndex=3;
        path=Copy("",33,272,666,24,14,Quiet);
        campaign=Copy("",33,296,666,24,14,Quiet);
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
        runtimeChoice.Items.AddRange(new object[]{"Latest official VISE (download automatically)","Bundled VISE 1.2.6 / keep a verified newer version","Restore bundled VISE 1.2.6",Required});
        runtimeChoice.SelectedIndex=local?1:0;
        runtimeChoice.SelectedIndexChanged+=delegate{Preview();};
        Controls.Add(runtimeChoice);
        Controls.Add(new Panel{Left=34,Top=534,Width=668,Height=1,BackColor=Muted});
        action=Copy("",33,558,444,52,15,Quiet);
        install=Btn("Install Perpetuity",484,556,217,54,Blue);
        install.Enabled=false;install.Click+=Confirm;
        foreach(string root in paths)options.Add(new Choice(root));
        if(options.Count==1)selected=0;
        else{
            var installed=paths.Where(dir=>File.Exists(Path.Combine(dir,@"scripts\InPerpetuity.luau"))).ToArray();
            if(installed.Length==1&&!paths.Any(Runners.CnfV2))selected=paths.IndexOf(installed[0]);
        }
        Preview();
    }
    internal void ResumeUpdate(string[] args){
        int choice;
        if((args.Length!=3&&args.Length!=4)||args[0]!="--resume"||!int.TryParse(args[1],out choice)||choice<0||choice>ModOnly)return;
        if(args.Length==4)Perpetuity.Update.CleanPrevious(args[3]);
        // Older Setup passes "-" when it doesn't know the player's engine yet.
        // Let the new scan supply the choices and continue the update check.
        if(args[2]=="-"){
            if(selected<0||!Runners.IsHook(paths[selected]))runtimeChoice.SelectedIndex=choice;
            Shown+=delegate{Check(this,EventArgs.Empty);};
            return;
        }
        string dir;
        try{dir=Encoding.UTF8.GetString(Convert.FromBase64String(args[2]));}
        catch(FormatException){return;}
        if(!Regex.IsMatch(dir,@"^[a-zA-Z]:\\")||Runners.Names(dir).Length==0)return;
        if(!paths.Contains(dir,Runners.IC)){paths.Add(dir);options.Add(new Choice(dir));}
        selected=paths.FindIndex(p=>Runners.IC.Equals(p,dir));
        previousRuntime=-1;
        runtimeChoice.SelectedIndex=choice;
        Preview();
        Shown+=delegate{Check(this,EventArgs.Empty);};
    }
    void Browse(object sender,EventArgs e){
        using(var pick=new OpenFileDialog{Title="Select the runner, CNF v2 launch.cmd or installed VISE hook",Filter="Runner, CNF v2 launcher or VISE hook|*.exe;launch.cmd;vise_kelvaroq_hook.dll",CheckFileExists=true,RestoreDirectory=true}){
            if(pick.ShowDialog(this)!=DialogResult.OK)return;
            string dir=Runners.ResolveFile(pick.FileName);
            if(dir==null){
                MessageBox.Show(this,"Choose the active engine executable. For Suspect, start the engine once first. For Coroq or Kelvaroq, select the installed vise_kelvaroq_hook.dll. See INSTALL.txt for details.","Choose a supported runner");return;
            }
            if(!paths.Contains(dir,Runners.IC)){paths.Add(dir);options.Add(new Choice(dir));}
            selected=paths.FindIndex(p=>Runners.IC.Equals(p,dir));Preview();
        }
    }
    void PickRunner(Button anchor,Action after){
        if(busy||finished)return;
        if(options.Count==0){
            Browse(anchor,EventArgs.Empty);
            if(selected>=0&&after!=null)after();
            return;
        }
        var menu=new ContextMenuStrip{Font=Face(16,false),ShowImageMargin=false,ShowCheckMargin=true};
        for(int i=0;i<options.Count;i++){
            int index=i;
            var item=new ToolStripMenuItem(options[i].ToString().Replace("&","&&"));
            item.ToolTipText=options[i].Folder;item.Checked=(index==selected);item.Padding=new Padding(7,6,14,6);
            item.Click+=delegate{
                selected=index;Preview();
                if(after!=null)BeginInvoke(after);
            };
            menu.Items.Add(item);
        }
        menu.Closed+=delegate{BeginInvoke((Action)(()=>menu.Dispose()));};
        menu.Show(anchor,new Point(0,anchor.Height));
    }
    void Report(){
        if(IsDisposed||busy||selected<0)return;
        // Modal ownership freezes this exact selection. Reporting requires
        // neither a working install nor a successful online update check.
        using(var dialog=new ReportDialog(paths[selected]))dialog.ShowDialog(this);
    }
    internal sealed class ReportDialog : Form {
        readonly string runner;
        readonly Label title,location,status;
        readonly TextBox path;
        readonly Button choose,cancel;
        System.Threading.CancellationTokenSource pending;
        bool saved;
        Label Line(string message,int top,int height,int size,Color color,bool bold=false){
            var label=new Label{Text=message,Left=25,Top=top,Width=585,Height=height,
                ForeColor=color,Font=Face(size,bold),UseMnemonic=false};
            Controls.Add(label);
            return label;
        }
        void LocationText(string heading,string value){
            location.Text=path.AccessibleName=heading;
            path.Text=value;
            path.ScrollBars=TextRenderer.MeasureText(value,path.Font,new Size(path.Width,Int32.MaxValue),
                TextFormatFlags.WordBreak|TextFormatFlags.NoPrefix).Height>path.Height || value.Length>120
                ?ScrollBars.Vertical:ScrollBars.None;
            path.Select(0,0);
            path.ScrollToCaret();
        }
        internal ReportDialog(string folder){
            runner=folder;
            Text="Perpetuity   \u00b7   Support report";
            AutoScaleMode=AutoScaleMode.None;BackColor=Ink;ForeColor=Text1;Font=Face(16,false);
            ClientSize=new Size(636,444);FormBorderStyle=FormBorderStyle.FixedDialog;
            StartPosition=FormStartPosition.CenterParent;ShowInTaskbar=false;MaximizeBox=MinimizeBox=false;
            title=Line("Generate Support Report",19,38,25,Text1,true);
            location=Line("",68,24,16,Mint,true);
            path=new TextBox{Left=29,Top=95,Width=576,Height=45,Multiline=true,ReadOnly=true,
                BorderStyle=BorderStyle.None,BackColor=Ink,ForeColor=Quiet,Font=Face(15,false),
                TabIndex=2,AcceptsReturn=false};
            Controls.Add(path);
            LocationText("Selected runner",runner);
            Line("In the ZIP",146,26,17,Text1,true);
            Line("Runner, mod and VISE versions, Windows and hardware details, recent mod activity and available crash codes. Also includes VISE limits for memory, script size and storage, plus frame generation settings.",174,68,16,Quiet);
            Line("Left out",247,26,17,Text1,true);
            Line("Saves, usernames, file paths, raw logs, config files and memory dumps.",274,29,16,Quiet);
            Controls.Add(new Panel{Left=29,Top=308,Width=576,Height=1,BackColor=Muted});
            status=Line("Nothing is uploaded. Review the ZIP before you share it.",326,46,16,Mint);
            cancel=new Button{Text="Cancel",Left=280,Top=375,Width=115,Height=45,
                FlatStyle=FlatStyle.Flat,BackColor=Muted,Cursor=Cursors.Hand,TabIndex=1};
            choose=new Button{Text="Choose location\u2026",Left=407,Top=375,Width=198,Height=45,
                FlatStyle=FlatStyle.Flat,BackColor=Blue,Font=Face(16,true),Cursor=Cursors.Hand,TabIndex=0};
            cancel.FlatAppearance.BorderSize=choose.FlatAppearance.BorderSize=0;
            Controls.Add(cancel);Controls.Add(choose);
            CancelButton=cancel;cancel.DialogResult=DialogResult.None;
            AcceptButton=choose;
            cancel.Click+=delegate{if(pending!=null)RequestCancel();else DialogResult=DialogResult.Cancel;};
            choose.Click+=Choose;
        }
        void RequestCancel(){
            if(pending.IsCancellationRequested)return;
            cancel.Enabled=false;
            status.Text="Cancelling\u2026";
            pending.Cancel();
        }
        protected override void OnFormClosing(FormClosingEventArgs e){
            if(pending!=null){
                RequestCancel();
                if(e.CloseReason==CloseReason.UserClosing){
                    e.Cancel=true;
                    DialogResult=DialogResult.None;
                }
            }
            base.OnFormClosing(e);
        }
        async void Choose(object sender,EventArgs e){
            if(saved){DialogResult=DialogResult.OK;return;}
            if(pending!=null)return;
            try{
                string destination;
                using(var picker=new SaveFileDialog{Title="Save a new Perpetuity support report",
                    Filter="ZIP archive (*.zip)|*.zip",DefaultExt="zip",AddExtension=true,
                    CheckPathExists=true,RestoreDirectory=true,OverwritePrompt=false,DereferenceLinks=false,
                    FileName="Perpetuity-Support-"+DateTime.Now.ToString("yyyyMMdd-HHmmss")+".zip"}){
                    string profile=Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
                    if(Regex.IsMatch(profile,@"^[a-zA-Z]:\\"))picker.InitialDirectory=Path.Combine(profile,"Downloads");
                    if(picker.ShowDialog(this)!=DialogResult.OK)return;
                    destination=picker.FileName;
                }
                await Generate(destination,SupportReport.Generate);
            }catch(Exception){
                if(!IsDisposed)Problem("Could not choose a location. Try a new ZIP name in a local folder.");
            }
        }
        void Problem(string message){
            status.ForeColor=Color.Salmon;
            status.Text=message;
        }
        internal async Task Generate(string destination,Action<string,string,System.Threading.CancellationToken> export){
            if(pending!=null||saved)return;
            if(!String.Equals(Path.GetExtension(destination),".zip",StringComparison.OrdinalIgnoreCase)){
                Problem("Choose a filename ending in .zip.");
                return;
            }
            // Holding Enter after the Save dialog must not activate Cancel.
            AcceptButton=null;
            choose.Enabled=false;
            path.Focus();
            status.ForeColor=Quiet;
            status.Text="Preparing a local ZIP\u2026";
            bool cancelled=false;
            using(var work=new System.Threading.CancellationTokenSource()){
                pending=work;
                try{
                    await Task.Run(()=>export(runner,destination,work.Token),work.Token);
                    if(IsDisposed)return;
                    saved=true;
                    title.Text="Support report saved";
                    LocationText("Saved ZIP",destination);
                    status.ForeColor=Mint;
                    status.Text="Nothing was uploaded. Review the ZIP before attaching it to a bug report.";
                    cancel.Visible=false;
                    choose.Text="Done";
                    CancelButton=choose;
                    choose.DialogResult=DialogResult.OK;
                }catch(OperationCanceledException){
                    cancelled=true;
                }catch(SupportReport.SelectionError problem){
                    // Only display fixed validation text. I/O errors can contain private paths.
                    if(!IsDisposed)Problem(problem.Message);
                }catch(Exception){
                    if(!IsDisposed)Problem("Could not save the report. Choose a new ZIP name in a writable local folder outside the game and runner.");
                }finally{
                    pending=null;
                    if(!IsDisposed){
                        cancel.Enabled=true;
                        choose.Enabled=true;
                        AcceptButton=choose;
                        if(cancelled)DialogResult=DialogResult.Cancel;
                        else choose.Focus();
                    }
                }
            }
        }
    }
    internal sealed class RemoveDialog : Form {
        internal readonly RadioButton Keep,Full;
        internal readonly Button ConfirmRemoval;
        Label Explain(string message,int x,int y,int height){
            var label=new Label{Text=message,Left=x,Top=y,Width=606-x,Height=height,
                ForeColor=Quiet,Font=Face(15,false),UseMnemonic=false};
            Controls.Add(label);return label;
        }
        RadioButton Option(string title,string help,int top){
            var choice=new RadioButton{Text=title,Left=29,Top=top,Width=576,Height=31,
                Font=Face(18,true),Cursor=Cursors.Hand,AccessibleDescription=help};
            Controls.Add(choice);
            var description=Explain(help,46,top+33,47);
            description.Cursor=Cursors.Hand;
            description.Click+=delegate{choice.Checked=true;choice.Focus();};
            return choice;
        }
        internal RemoveDialog(string folder){
            Text="Uninstall Perpetuity";
            AutoScaleMode=AutoScaleMode.None;BackColor=Ink;ForeColor=Text1;Font=Face(16,false);
            ClientSize=new Size(636,444);FormBorderStyle=FormBorderStyle.FixedDialog;
            StartPosition=FormStartPosition.CenterParent;ShowInTaskbar=false;MaximizeBox=MinimizeBox=false;
            var title=Explain("Uninstall Perpetuity",25,19,38);
            title.Font=Face(25,true);title.ForeColor=Text1;
            var target=new TextBox{Text=folder,Left=29,Top=63,Width=576,Height=44,Multiline=true,
                ReadOnly=true,BorderStyle=BorderStyle.None,BackColor=Ink,ForeColor=Mint,
                Font=Face(15,false),TabStop=false,AccessibleName="Selected runner folder"};
            if(TextRenderer.MeasureText(folder,target.Font,new Size(target.Width,Int32.MaxValue),
                TextFormatFlags.WordBreak|TextFormatFlags.NoPrefix).Height>target.Height || folder.Length>120){
                target.ScrollBars=ScrollBars.Vertical;target.TabStop=true;
            }
            Controls.Add(target);
            Keep=Option("Uninstall and keep my saves",
                "Keep Perpetuity campaigns, settings, backups and local diagnostics. Reinstall in this runner folder to continue.",119);
            Full=Option("Full uninstall",
                "Permanently remove the mod and this runner's Perpetuity campaigns, settings, automatic backups, legacy saves and local diagnostics.",205);
            Keep.Checked=true;
            Controls.Add(new Panel{Left=29,Top=299,Width=576,Height=1,BackColor=Muted});
            Explain("Both options keep GTA Story saves, VISE, other mods and runners, Setup backups and exported support ZIPs.",26,313,49);
            var cancel=new Button{Text="Cancel",DialogResult=DialogResult.Cancel,Left=252,Top=375,Width=115,Height=45,
                FlatStyle=FlatStyle.Flat,BackColor=Muted,Cursor=Cursors.Hand};
            ConfirmRemoval=new Button{Text="Uninstall and keep saves",DialogResult=DialogResult.OK,Left=379,Top=375,
                Width=226,Height=45,FlatStyle=FlatStyle.Flat,BackColor=Blue,Font=Face(16,true),Cursor=Cursors.Hand};
            cancel.FlatAppearance.BorderSize=ConfirmRemoval.FlatAppearance.BorderSize=0;
            Controls.Add(cancel);Controls.Add(ConfirmRemoval);CancelButton=cancel;
            Full.CheckedChanged+=delegate{
                ConfirmRemoval.BackColor=Full.Checked?Color.FromArgb(174,47,57):Blue;
                ConfirmRemoval.Text=Full.Checked?"Uninstall and delete saves":"Uninstall and keep saves";
            };
        }
    }
    void RemoveMod(object sender,EventArgs e){
        if(busy||finished||selected<0)return;
        string folder=paths[selected];
        try{
            Runners.Closed(folder);
            bool full;
            using(var dialog=new RemoveDialog(folder)){
                if(dialog.ShowDialog(this)!=DialogResult.OK)return;
                full=dialog.Full.Checked;
            }
            var removal=new Uninstall(folder,full);
            if(removal.Count==0){
                MessageBox.Show(this,full?"No Perpetuity files, saves or local diagnostics found in this runner.":
                    "No installed Perpetuity files found in this runner. Any saved campaigns and local diagnostics remain.",
                    "Nothing to uninstall",MessageBoxButtons.OK,MessageBoxIcon.Information);
                return;
            }
            if(full && MessageBox.Show(this,
                "Permanently remove Perpetuity and all its progress for this runner?\r\n\r\n"+folder+
                "\r\n\r\nAll Perpetuity campaigns, settings, automatic backups and local diagnostics in this folder will be deleted.\r\n"+removal.Campaign+
                "\r\n\r\nIt also removes the older "+Uninstall.LegacySave+" if present. GTA Story saves and exported support ZIPs stay in place. This cannot be undone.",
                "Delete Perpetuity saves?",MessageBoxButtons.YesNo,MessageBoxIcon.Warning,MessageBoxDefaultButton.Button2)!=DialogResult.Yes)return;
            Busy(true);
            removal.Execute();
            summary.ForeColor=Mint;
            summary.Text=full?"Perpetuity, its save data and its local diagnostics were removed from this runner.":
                "Perpetuity was uninstalled. Your saves, settings and local diagnostics remain.\r\nReinstall in this runner folder to continue.";
            action.Text=removal.ParkReader?"Legacy slot reader disabled. Use this Setup to restore it on reinstall.":
                "GTA Story saves, VISE and other mods are unchanged.";
            Finish();
        }catch(Exception error){
            MessageBox.Show(this,error.Message,"Could not uninstall Perpetuity",MessageBoxButtons.OK,MessageBoxIcon.Warning);
        }finally{Busy(false);Preview();}
    }
    void Busy(bool on){
        busy=on;
        choices.Enabled=browse.Enabled=check.Enabled=install.Enabled=runtimeChoice.Enabled=!on;
        uninstall.Enabled=!on&&!finished&&selected>=0;
        report.Enabled=!on;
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
        runtimeChoice.Visible=uninstall.Visible=false;
        report.Left=701-report.Width;
        finished=true;install.Enabled=true;install.Text="Done";choices.Visible=browse.Visible=check.Visible=false;
        Copy(options[selected].ToString(),33,232,661,33,18,Text1,true);
        notes.Visible=false;status.ForeColor=Quiet;status.Text="Keep this installer for future updates. The EXE works on its own.";
        status.Width=666;
    }
    void Preview(){
        if(finished||busy)return;
        install.Enabled=false;install.Text="Install Perpetuity";mode=Mode.None;
        check.Visible=local||latest!=null||selected<0;
        uninstall.Enabled=selected>=0;
        path.Text=campaign.Text="";tips.SetToolTip(summary,null);summary.ForeColor=Mint;action.Text="Installing or updating keeps your saves.";
        choices.Text=selected<0?(options.Count==0?"Browse for a runner\u2026":"Select a runner\u2026"):options[selected].ToString();
        if(selected<0){
            summary.Text=options.Count==0?"No runner found. Browse to larp.exe, vodka.exe or another supported runner.":"Choose one of the "+options.Count+" detected folders or browse to your runner.";
            return;
        }
        path.Text=paths[selected];tips.SetToolTip(path,path.Text);
        try{
            string expected=Setup.CampaignFolder(path.Text);
            campaign.Text="Campaign folder   /   "+expected;
            tips.SetToolTip(campaign,Environment.ExpandEnvironmentVariables(expected));
            bool hook=Runners.IsHook(path.Text);
            runtimeChoice.Enabled=!hook;
            if(hook&&runtimeChoice.SelectedIndex!=ModOnly){
                previousRuntime=runtimeChoice.SelectedIndex;
                runtimeChoice.SelectedIndex=ModOnly;
                return;
            }
            if(!hook&&previousRuntime>=0){
                int restore=previousRuntime;previousRuntime=-1;
                if(runtimeChoice.SelectedIndex!=restore){runtimeChoice.SelectedIndex=restore;return;}
            }
            Version current=Setup.Installed(path.Text);
            string missing=Setup.MissingVise(path.Text);
            string label=missing==null?Detected:Required;
            if(!label.Equals(runtimeChoice.Items[ModOnly]))runtimeChoice.Items[ModOnly]=label;
            bool modOnly=runtimeChoice.SelectedIndex==ModOnly;
            if(modOnly&&missing!=null){
                summary.ForeColor=Color.Salmon;
                summary.Text="Incomplete VISE installation. Missing or empty file: "+missing;
                action.Text=hook?"Repair VISE-Hook in VISE Manager first.":"Select bundled VISE to repair verified files, or restore your existing VISE first.";
                return;
            }
            if(modOnly)action.Text="Existing VISE files and vise.ini stay unchanged. Built for VISE 1.2.6.";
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
                MessageBox.Show(this,Runners.CnfV2(folder)?
                    "CNF v2 support is experimental. This build may not load VISE. Both Perpetuity and VISE keyboard and mouse controls depend on it.\r\n\r\nInstall in "+folder+"?":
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
            bool addInput=!modOnly&&!rollback&&Runners.CnfV2(folder)&&Setup.InputConflict(folder)==null;
            Perpetuity.Update.RuntimeBundle target=null,official=null;
            if(runtimeChoice.SelectedIndex==0){
                summary.Text="Checking the latest official VISE Windows bundle…";
                try{target=await Task.Run(()=>Perpetuity.Update.OfficialVise(null,addInput));}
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
                    official=await Task.Run(()=>Perpetuity.Update.OfficialVise(null,addInput));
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
                        official=await Task.Run(()=>Perpetuity.Update.OfficialVise(zip,addInput));
                    }
                    if(IsDisposed)return;
                    plan=new Setup(folder,source,files,official,target,rollback);
                }
            }
            if(plan.RestoreReader && MessageBox.Show(this,
                "This runner used an older Perpetuity slot reader. Setup verified its saved copy against a released version. Restore InPerpetuity.asi with the mod so it can recognize your original campaigns?",
                "Restore legacy slot reader?",MessageBoxButtons.OKCancel,MessageBoxIcon.Question,MessageBoxDefaultButton.Button2)!=DialogResult.OK)return;
            string warning="Shared files match an official VISE release. Back up your saves before playtesting. Restore bundled VISE selects 1.2.6.";
            if(plan.Changes.Count>0&&plan.VersionNumber==Setup.Bundled&&MessageBox.Show(this,
                "Perpetuity "+Setup.Bundled+" is experimental. You may encounter bugs we haven't found yet.\r\n\r\n"+
                "Setup includes PerpetuityStorage.asi for local SQLite campaigns. Back up your Story Mode saves, the runner's scripts\\.data folder and any existing campaign folder below. Keep the same runner path when updating.\r\n\r\n"+Setup.CampaignFolder(folder)+"\r\n\r\nContinue with the experimental build?",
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
            if(plan.AddsInput)action.Text="For keyboard and mouse, disconnect gamepads. Press F2 in game to toggle mouse look.";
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
            var list=Runners.DetectLocal(root);
            var window=new Window(root,list);
            window.ResumeUpdate(args);
            Application.Run(window);
        } catch(Exception ex){MessageBox.Show(ex.Message,"Perpetuity Setup",MessageBoxButtons.OK,MessageBoxIcon.Warning);}
    }
}
}

