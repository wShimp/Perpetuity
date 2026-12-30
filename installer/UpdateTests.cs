using System;
using System.IO;
using System.IO.Compression;
using System.Text;
using System.Web.Script.Serialization;

namespace Perpetuity {
internal static class UpdateTests {
    static int count;
    static void Assert(bool ok,string label){
        if(!ok)throw new Exception(label);
        count++;
    }
    static void Reject(Action action,string label){
        try{action();}catch(IOException){count++;return;}
        throw new Exception(label);
    }
    static string Release(string number,byte[] data,bool draft=false){
        return new JavaScriptSerializer().Serialize(new{
            tag_name="v"+number+"-alpha",draft=draft,prerelease=true,
            assets=new[]{new{name="Perpetuity-"+number+"-Alpha-Windows.zip",
                state="uploaded",size=data.Length,digest="sha256:"+Setup.Hash(data)}}
        });
    }
    static byte[] Archive(string version,string extra=null,bool omit=false){
        using(var buffer=new MemoryStream()){
            using(var zip=new ZipArchive(buffer,ZipArchiveMode.Create,true)){
                for(int i=0;i<Payload.Files.GetLength(0);i++){
                    string name=Payload.Files[i,0].Replace('\\','/');
                    if(omit&&i==0)continue;
                    using(var writer=new StreamWriter(zip.CreateEntry(name).Open()))
                        writer.Write(name.EndsWith("/InPerpetuity.luau")?"-- Perpetuity "+version+" | test":"fixture");
                }
                if(extra!=null)zip.CreateEntry(extra);
            }
            return buffer.ToArray();
        }
    }
    static void InvalidZip(byte[] zip){
        var release=Update.Latest("["+Release("0.5.11",zip)+"]");
        Reject(()=>release.Verify(zip),"Accepted an invalid ZIP");
    }
    static void ModOnlyTests(){
        string root=Directory.CreateDirectory(Path.Combine(Path.GetTempPath(),"Perpetuity-"+Guid.NewGuid().ToString("N"))).FullName;
        try{
            string lmb=Path.Combine(root,"LARP-More-Better","bin");
            Assert(!Runners.NeedsRunnerWarning(lmb,new[]{"larp.exe","larp-znver5.exe"}),"standard LMB");
            Assert(!Runners.NeedsRunnerWarning(root,new[]{"VODKA.EXE"}),"Vodka in a custom directory");
            Assert(Runners.NeedsRunnerWarning(root,new[]{"cnf-larp.exe"}),"other LARP builds");
            Assert(Runners.NeedsRunnerWarning(root+"-larp-more-better",new[]{"larp.exe"}),"ambiguous LARP build");
            Assert(Runners.NeedsRunnerWarning(lmb,new[]{"larp.exe","victory.exe"}),"shared runner folder");
            Assert(Runners.NeedsRunnerWarning(root,new[]{"vodka.exe","vesper.exe"}),"mixed runner installs");
            File.WriteAllText(Path.Combine(root,"vodka.exe"),"mock");
            File.WriteAllText(Path.Combine(root,"vise.ini"),"custom");
            string loader=Path.Combine(root,"xinput1_4.dll");
            File.WriteAllText(loader,"custom loader");
            Assert(Setup.MissingVise(root)!=null,"loader alone is insufficient");
            byte[] zip=Archive(Setup.Bundled.ToString());
            var files=Update.Latest("["+Release(Setup.Bundled.ToString(),zip)+"]").Verify(zip);
            int modCount=0;
            foreach(var pair in files){
                if(!pair.Key.StartsWith(@"Files\VISE\")){modCount++;continue;}
                string dest=Path.Combine(root,pair.Key.Substring(@"Files\VISE\".Length));
                Directory.CreateDirectory(Path.GetDirectoryName(dest));
                if(dest!=loader)File.WriteAllText(dest,"existing");
            }
            Assert(Setup.MissingVise(root)==null,"complete VISE detected");
            Reject(()=>new Setup(root,root,files),"unknown runtime in normal mode");
            Reject(()=>new Setup(root,root,files,rollback:true,modOnly:true),"mod-only rollback");
            var plan=new Setup(root,root,files,modOnly:true);
            Assert(plan.Runtime==0&&!plan.Ini&&plan.Changes.Count==modCount,"only mod files planned");
            string core=Path.Combine(root,"vise_core.dll");
            File.WriteAllText(core,"");
            Reject(()=>plan.Install(root),"missing component before write");
            Reject(()=>new Setup(root,root,files,modOnly:true),"empty VISE component");
            File.WriteAllText(core,"existing");
            plan.Install(root);
            Assert(File.ReadAllText(loader)=="custom loader"&&File.ReadAllText(Path.Combine(root,"vise.ini"))=="custom","preserve custom loader and config");
            Assert(new Setup(root,root,files,modOnly:true).Changes.Count==0,"mod-only second run");
        }finally{Directory.Delete(root,true);}
    }
    static void Main(){
        ModOnlyTests();
        string exe=Update.InstallerName;
        byte[] image=Encoding.UTF8.GetBytes("test setup");
        string digest=Setup.Hash(image);
        string manifest=digest+"  "+exe+"\n";
        string releaseJson="["+Release("1.2.3",image).Replace("\"assets\":[","\"assets\":[{\"name\":\""+exe+
            "\",\"size\":10,\"digest\":\"sha256:"+digest+"\",\"state\":\"uploaded\"},")+"]";
        var future=Update.Latest(releaseJson);
        Func<string,int,byte[]> fetch=(url,size)=>{
            Assert(url=="https://github.com/wShimp/Perpetuity/releases/download/v1.2.3-alpha/"+exe&&size==image.Length,"fixed setup URL and length");
            return image;
        };
        Assert(future.DownloadSetup(manifest,fetch)==image,"verified Setup download");
        Reject(()=>future.DownloadSetup(manifest+manifest,fetch),"ambiguous checksum");
        Reject(()=>future.DownloadSetup(manifest.Replace(digest,new string('f',64)),fetch),"wrong checksum");
        Reject(()=>future.DownloadSetup(manifest,(url,len)=>new byte[len]),"changed installer");
        Reject(()=>future.DownloadSetup(manifest,(url,len)=>new byte[1]),"truncated installer");
        Reject(()=>Update.Latest("["+Release("1.2.3",image)+"]").DownloadSetup(manifest,fetch),"missing setup");
        Reject(()=>Update.Latest(releaseJson.Replace("1.2.3",Setup.Bundled.ToString())).DownloadSetup(manifest,fetch),"same version loop");
        Reject(()=>Update.Latest(releaseJson.Replace("1.2.3","0.1.0")).DownloadSetup(manifest,fetch),"downgrade");
        string a=new string('a',64),b=new string('b',64),c=new string('c',64);
        string catalog="1.3.1 "+a+" "+b+" "+c;
        Assert(Setup.MatchRuntime(new[]{a,b,c},catalog)=="1.3.1","preserve later verified set");
        Assert(Setup.MatchRuntime(new string[3],catalog)==null,"fresh runner");
        Reject(()=>Setup.MatchRuntime(new[]{a,b,null},catalog),"partial runtime");
        Reject(()=>Setup.MatchRuntime(new[]{a,c,b},catalog),"wrong paths");
        Reject(()=>Setup.MatchRuntime(new[]{a,b,c},"1.3.1 broken"),"malformed catalog");
        Assert(Setup.MatchRuntime(new[]{a,b,c},"1.3.0 "+a+" "+b+" "+a+"\n"+catalog)=="1.3.1","shared components");
        using(var fixture=new MemoryStream()){
            using(var archive=new ZipArchive(fixture,ZipArchiveMode.Create,true)){
                for(int i=0;i<Payload.Files.GetLength(0);i++){
                    string path=Payload.Files[i,0];
                    if(!path.StartsWith(@"Files\VISE\"))continue;
                    using(var w=new StreamWriter(archive.CreateEntry("VISE-Runner-Bundle-1.3.1-windows-x64/"+path.Substring(11).Replace('\\','/')).Open()))w.Write(path);
                }
            }
            var known=Update.ViseFiles(fixture.ToArray(),"1.3.1");
            Assert(known.Files.Count==12&&known.Version=="1.3.1","future bundle");
            Reject(()=>Update.ViseFiles(fixture.ToArray(),"1.3.2"),"unexpected bundle layout");
        }
        byte[] zip=Archive("0.5.11","Install Perpetuity.exe");
        string current=Release("0.5.11",zip);
        var best=Update.Latest("["+Release("0.5.9",zip)+","+Release("0.5.12",zip,true)+","+current+"]");
        Assert(best.Number==new Version(0,5,11),"alpha selection and numeric version ordering");
        Assert(best.Verify(zip).Count==Payload.Files.GetLength(0),"only allowlisted payload files");
        Assert(Setup.ScriptVersion(Encoding.UTF8.GetBytes("-- Perpetuity 0.5.10 | test"))==new Version(0,5,10),"legacy version");
        Assert(Setup.ScriptVersion(null)==null,"clean runner");
        Reject(()=>Update.Latest("[]"),"empty release list");
        Reject(()=>Update.Latest("["+current.Replace("sha256:","unknown:")+"]"),"unsupported digest");
        Reject(()=>Update.Latest("["+current.Replace("Windows.zip","Other.zip")+"]"),"missing Windows asset");
        Reject(()=>Update.Latest("["+current.Replace("v0.5.11-alpha","v0.5.11-alpha/other")+"]"),"invalid tag");
        zip[0]^=1;
        Reject(()=>best.Verify(zip),"corrupt ZIP");
        InvalidZip(Archive("0.5.10"));
        InvalidZip(Archive("0.5.11",null,true));
        InvalidZip(Archive("0.5.11","../escape"));
        InvalidZip(Archive("0.5.11","Files/Perpetuity/plugins/Other.asi"));
        InvalidZip(Archive("0.5.11","Files/Perpetuity/scripts/inperpetuity.luau"));
        Console.WriteLine("Installer update checks passed: "+count);
    }
}
}
