using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Net;
using System.Text;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;

namespace Perpetuity {
// Fetch public release metadata on demand. No credentials or local paths are sent.
internal sealed class Update {
    const string Repo="wShimp/Perpetuity";
    const int MaxZip=32*1024*1024;
    internal readonly Version Number;
    internal readonly string Tag,Name,Hash;
    internal readonly int Size;
    internal const string InstallerName="Install-Perpetuity.exe";
    Asset installer;
    internal string Notes { get { return "https://github.com/"+Repo+"/releases/tag/"+Tag; } }
    Update(Version number,string tag,string name,string hash,int size){
        Number=number; Tag=tag; Name=name; Hash=hash; Size=size;
    }

    sealed class Asset {
        public string name {get;set;}
        public string state {get;set;}
        public string digest {get;set;}
        public long size {get;set;}
    }
    sealed class Release {
        public string tag_name {get;set;}
        public bool draft {get;set;}
        public bool prerelease {get;set;}
        public Asset[] assets {get;set;}
    }

    internal static Update Latest(string json){
        var releases=new JavaScriptSerializer{MaxJsonLength=4194304}.Deserialize<Release[]>(json);
        Release best=null;
        Version number=null;
        foreach(var row in releases??new Release[0]){
            if(row==null||row.draft)continue;
            Match match=Regex.Match(row.tag_name??"", @"\Av([0-9]{1,5}\.[0-9]{1,5}\.[0-9]{1,5})(-alpha)?\z");
            Version candidate;
            if(!match.Success||!Version.TryParse(match.Groups[1].Value,out candidate)||candidate.ToString()!=match.Groups[1].Value)continue;
            if(best==null||candidate>number||(candidate==number&&match.Groups[2].Value=="")){
                best=row; number=candidate;
            }
        }
        if(best==null)throw new IOException("No compatible release found on GitHub.");
        string name="Perpetuity-"+number+(best.tag_name.EndsWith("-alpha")?"-Alpha":"")+"-Windows.zip";
        var files=(best.assets??new Asset[0]).Where(a=>a!=null&&a.name==name).ToArray();
        if(files.Length!=1||files[0].state!="uploaded"||files[0].size<1||files[0].size>MaxZip||
                !Regex.IsMatch(files[0].digest??"",@"\Asha256:[a-f0-9]{64}\z"))
            throw new IOException("The latest Windows package or its checksum is unavailable. Try again later.");
        var release=new Update(number,best.tag_name,name,files[0].digest.Substring(7),(int)files[0].size);
        var installers=best.assets.Where(a=>a!=null&&a.name==InstallerName).ToArray();
        if(installers.Length==1)release.installer=installers[0];
        return release;
    }

    static byte[] ReadLimited(Stream input,int max){
        byte[] buf=new byte[65536];
        using(var output=new MemoryStream()){
            int n;
            while((n=input.Read(buf,0,buf.Length))>0){
                if(output.Length+n>max)throw new IOException("The download exceeded its size limit.");
                output.Write(buf,0,n);
            }
            return output.ToArray();
        }
    }
    static byte[] Get(string url,int max){
        // The Framework compiler can otherwise default to legacy TLS on Windows.
        ServicePointManager.SecurityProtocol=SecurityProtocolType.Tls12;
        Uri uri=new Uri(url);
        for(int i=0;i<4;i++){
            if(uri.Scheme!="https"||!uri.IsDefaultPort||uri.UserInfo.Length!=0||
                !new[]{"api.github.com","github.com","raw.githubusercontent.com","release-assets.githubusercontent.com","objects.githubusercontent.com"}.Contains(uri.Host))
                throw new IOException("Unexpected download location. Update cancelled.");
            var request=(HttpWebRequest)WebRequest.Create(uri);
            request.UserAgent="Perpetuity-Setup/"+Setup.Bundled;
            request.AllowAutoRedirect=false;
            request.Timeout=20000;
            request.ReadWriteTimeout=30000;
            using(var response=(HttpWebResponse)request.GetResponse()){
                int status=(int)response.StatusCode;
                if(status>=300&&status<=399&&response.Headers["Location"]!=null){
                    uri=new Uri(uri,response.Headers["Location"]);continue;
                }
                if(status!=200||response.ContentLength>max)throw new IOException("Unexpected response from GitHub.");
                using(var stream=response.GetResponseStream())return ReadLimited(stream,max);
            }
        }
        throw new IOException("Too many redirects from GitHub.");
    }
    internal static Update Check(){
        // GitHub's /latest endpoint omits the public alpha releases.
        return Latest(Encoding.UTF8.GetString(Get("https://api.github.com/repos/"+Repo+"/releases?per_page=30",4194304)));
    }
    // Fetch only official releases. No runner data is sent. Keep only the
    // fixed set of runtime paths and never execute a downloaded installer.
    internal sealed class RuntimeBundle {
        internal string Version;
        internal byte[] MouseKeyboard;
        internal Dictionary<string,byte[]> Files=new Dictionary<string,byte[]>(StringComparer.OrdinalIgnoreCase);
    }
    internal static RuntimeBundle OfficialVise(string selectedZip,bool input=false){
        const string api="https://api.github.com/repos/letilav0/VISE/releases/";
        string tag=null;
        if(selectedZip!=null){
            var m=Regex.Match(Path.GetFileName(selectedZip),@"\AVISE-Runner-Bundle-(\d{1,4}\.\d{1,4}\.\d{1,4})-windows-x64\.zip\z");
            if(!m.Success)throw new IOException("Select the original Windows runner bundle ZIP with its original name.");
            tag="v"+m.Groups[1].Value;
        }
        var row=new JavaScriptSerializer{MaxJsonLength=4194304}.Deserialize<Release>(
            Encoding.UTF8.GetString(Get(api+(tag==null?"latest":"tags/"+tag),4194304)));
        if(row==null||row.draft||!Regex.IsMatch(row.tag_name??"",@"\Av\d{1,4}\.\d{1,4}\.\d{1,4}\z")||
           (tag!=null&&row.tag_name!=tag)||row.prerelease||
           new Version(row.tag_name.Substring(1))<new Version(tag==null?Setup.Baseline:"0.9.8"))
            throw new IOException("Could not identify a supported official VISE release.");
        string version=row.tag_name.Substring(1);
        string name="VISE-Runner-Bundle-"+version+"-windows-x64.zip";
        var assets=(row.assets??new Asset[0]).Where(a=>a!=null&&a.name==name).ToArray();
        if(assets.Length!=1||assets[0].state!="uploaded"||assets[0].size<1||assets[0].size>64*1024*1024||
           !Regex.IsMatch(assets[0].digest??"",@"\Asha256:[a-f0-9]{64}\z"))
            throw new IOException("The official Windows bundle or checksum is unavailable.");
        var asset=assets[0];
        byte[] zip;
        if(selectedZip==null)zip=Get("https://github.com/letilav0/VISE/releases/download/"+row.tag_name+"/"+name,(int)asset.size);
        else using(var file=File.OpenRead(selectedZip))zip=ReadLimited(file,(int)asset.size);
        if(zip.Length!=asset.size||Setup.Hash(zip)!=asset.digest.Substring(7))
            throw new IOException("The VISE ZIP does not match its GitHub release.");
        return ViseFiles(zip,version,input);
    }
    internal static RuntimeBundle ViseFiles(byte[] zip,string version,bool input=false){
        var bundle=new RuntimeBundle{Version=version};
        string prefix="VISE-Runner-Bundle-"+version+"-windows-x64/";
        using(var archive=new ZipArchive(new MemoryStream(zip,false),ZipArchiveMode.Read)){
            long remaining=64*1024*1024;
            const string runtime=@"Files\VISE\";
            var paths=Enumerable.Range(0,Payload.Files.GetLength(0)).Select(i=>Payload.Files[i,0])
                .Where(p=>p.StartsWith(runtime,StringComparison.Ordinal)).Select(p=>p.Substring(runtime.Length)).ToList();
            if(input)paths.Add(Setup.InputPlugin);
            foreach(string rel in paths){
                string key=prefix+rel.Replace('\\','/');
                var matches=archive.Entries.Where(e=>String.Equals(e.FullName,key,StringComparison.OrdinalIgnoreCase)).ToArray();
                if(matches.Length!=1||matches[0].Length<1||matches[0].Length>32000000||(remaining-=matches[0].Length)<0)
                    throw new IOException("Cannot verify "+rel+" in VISE "+version+". Check game and runner compatibility.");
                using(var stream=matches[0].Open()){
                    byte[] bytes=ReadLimited(stream,(int)matches[0].Length);
                    if(bytes.Length!=matches[0].Length)throw new IOException("Truncated VISE component.");
                    if(rel==Setup.InputPlugin)bundle.MouseKeyboard=bytes;
                    else bundle.Files.Add(rel,bytes);
                }
            }
        }
        return bundle;
    }
    string Checksums(){
        return Encoding.UTF8.GetString(Get("https://raw.githubusercontent.com/"+Repo+"/"+Tag+"/SHA256SUMS.txt",16384));
    }
    static void CheckSum(string sums,string name,string hash){
        var rows=sums.TrimStart('\uFEFF').Split('\n').Select(line=>line.TrimEnd('\r'))
            .Where(line=>line.EndsWith("  "+name,StringComparison.Ordinal)).ToArray();
        if(rows.Length!=1||rows[0]!=hash+"  "+name)
            throw new IOException("The release and tagged checksums disagree. No files were installed.");
    }
    internal Dictionary<string,byte[]> Download(){
        CheckSum(Checksums(),Name,Hash);
        return Verify(Get("https://github.com/"+Repo+"/releases/download/"+Tag+"/"+Name,Size));
    }
    internal byte[] DownloadSetup(){
        return DownloadSetup(Checksums(),Get);
    }
    internal byte[] DownloadSetup(string sums,Func<string,int,byte[]> fetch){
        if(Number<=Setup.Bundled||installer==null||installer.state!="uploaded"||
           installer.size<1||installer.size>16*1024*1024||
           !Regex.IsMatch(installer.digest??"",@"\Asha256:[a-f0-9]{64}\z"))
            throw new IOException("A verified newer installer is unavailable. Check the release notes.");
        string hash=installer.digest.Substring(7);
        CheckSum(sums,InstallerName,hash);
        byte[] bytes=fetch("https://github.com/"+Repo+"/releases/download/"+Tag+"/"+InstallerName,(int)installer.size);
        if(bytes.Length!=installer.size||Setup.Hash(bytes)!=hash)
            throw new IOException("Installer verification failed. Your current installer is unchanged.");
        return bytes;
    }
    // Only the running standalone Setup may be replaced. Never update the
    // EXE beside an offline payload because its embedded manifest must match.
    internal void Restart(byte[] bytes,bool offline,string runner,int choice){
        string current=System.Reflection.Assembly.GetExecutingAssembly().Location;
        string folder=Path.GetDirectoryName(current);
        if(current.StartsWith(@"\\")||Runners.Link(folder)||Runners.Link(current))
            throw new IOException("Run Setup from a local folder without links.");
        if(offline){
            folder=Path.Combine(folder,"Online Setup");
            Directory.CreateDirectory(folder);
            if(Runners.Link(folder))throw new IOException("Choose a local folder without links.");
        }
        string destination=offline?Path.Combine(folder,InstallerName):current;
        string id=Guid.NewGuid().ToString("N");
        string args="--resume "+choice+" "+(runner.Length==0?"-":Convert.ToBase64String(Encoding.UTF8.GetBytes(runner)))+
            (offline?"":" "+id);
        ReplaceSetup(bytes,destination,!offline,delegate(string path){
            var start=new System.Diagnostics.ProcessStartInfo(path,args){UseShellExecute=true,WorkingDirectory=folder};
            using(var process=System.Diagnostics.Process.Start(start)){
                if(process==null)throw new IOException("Could not restart Setup.");
            }
        },id);
    }
    // Windows holds the previous image open until the parent exits. Only
    // accept a generated suffix beside this EXE, never a caller-supplied path.
    internal static void CleanPrevious(string id){
        if(!Regex.IsMatch(id,@"\A[0-9a-f]{32}\z"))return;
        string previous=System.Reflection.Assembly.GetExecutingAssembly().Location+"."+id+".tmp.previous";
        System.Threading.Tasks.Task.Run(delegate{
            for(int i=0;i<30&&File.Exists(previous);i++){
                System.Threading.Thread.Sleep(200);
                TryDelete(previous);
            }
        });
    }
    internal void ReplaceSetup(byte[] bytes,string destination,bool replace,Action<string> launch,string id=null){
        if(Number<=Setup.Bundled||installer==null||installer.digest!="sha256:"+Setup.Hash(bytes))
            throw new IOException("Invalid Setup update.");
        if(!replace&&File.Exists(destination))throw new IOException("Online Setup already exists. Run it directly to update it.\r\n"+destination);
        string staged=destination+"."+(id??Guid.NewGuid().ToString("N"))+".tmp";
        string backup=staged+".previous";
        try{
            using(var output=new FileStream(staged,FileMode.CreateNew,FileAccess.Write,FileShare.None)){
                output.Write(bytes,0,bytes.Length);
                output.Flush(true);
            }
            var identity=System.Reflection.AssemblyName.GetAssemblyName(staged);
            if(identity.Name!="Install Perpetuity"||identity.Version!=new Version(Number.Major,Number.Minor,Number.Build,0))
                throw new IOException("The Setup version does not match the release.");
            if(replace)File.Replace(staged,destination,backup);
            else File.Move(staged,destination);
            try{
                using(var file=File.Open(destination,FileMode.Open,FileAccess.Read,FileShare.Read)){
                    if(file.Length!=bytes.Length||installer.digest!="sha256:"+Setup.Hash(ReadLimited(file,bytes.Length)))
                        throw new IOException("The installed Setup failed verification.");
                    launch(destination);
                }
            }catch{
                if(replace){
                    if(File.Exists(destination))File.Replace(backup,destination,null);
                    else File.Move(backup,destination);
                }else File.Delete(destination);
                throw;
            }
            if(replace)TryDelete(backup);
        }finally{TryDelete(staged);}
    }
    static void TryDelete(string path){
        try{File.Delete(path);}catch(IOException){}catch(UnauthorizedAccessException){}
    }
    internal Dictionary<string,byte[]> Verify(byte[] zip){
        if(zip.Length!=Size||Setup.Hash(zip)!=Hash)throw new IOException("ZIP verification failed. No files were installed.");
        // Read only the exact payload paths known to this installer. No extraction,
        // downloaded installer execution, or use of archive names as disk paths.
        var files=new Dictionary<string,byte[]>(StringComparer.Ordinal);
        var names=new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        var allowed=new Dictionary<string,string>(StringComparer.Ordinal);
        for(int i=0;i<Payload.Files.GetLength(0);i++){
            string path=Payload.Files[i,0];
            allowed.Add(path.Replace('\\','/'),path);
        }
        using(var archive=new ZipArchive(new MemoryStream(zip,false),ZipArchiveMode.Read)){
            long remaining=64*1024*1024;
            foreach(var entry in archive.Entries){
                string key=entry.FullName,local;
                if(!names.Add(key)||key.Contains("\\")||key.StartsWith("/")||key.Contains(":")||key.Split('/').Contains(".."))
                    throw new IOException("Ambiguous or invalid ZIP path.");
                if(!allowed.TryGetValue(key,out local)){
                    // This is metadata only. Never extract it into the runner.
                    if(key==Setup.Catalog){
                        using(var stream=entry.Open()) files.Add(key,ReadLimited(stream,16384));
                        continue;
                    }
                    if(key.StartsWith("Files/",StringComparison.OrdinalIgnoreCase))
                        throw new IOException("This release needs a newer installer. See the GitHub release notes.");
                    continue;
                }
                if(entry.Length<1||entry.Length>32000000||(remaining-=entry.Length)<0)
                    throw new IOException("Invalid update size.");
                using(var stream=entry.Open()){
                    var data=ReadLimited(stream,(int)entry.Length);
                    if(data.Length!=entry.Length)throw new IOException("Incomplete update file.");
                    files.Add(local,data);
                }
            }
        }
        if(allowed.Values.Any(path=>!files.ContainsKey(path))||Setup.ScriptVersion(files[@"Files\Perpetuity\scripts\InPerpetuity.luau"])!=Number)
            throw new IOException("Wrong version or missing files. Get the full installer from GitHub.");
        return files;
    }
}
}
