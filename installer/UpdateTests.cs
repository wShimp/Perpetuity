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
                    if(Payload.Files[i,0]==Setup.StoragePayload){
                        string file=Path.Combine(AppDomain.CurrentDomain.BaseDirectory,Setup.StoragePayload);
                        using(var source=File.OpenRead(file))
                        using(var dest=zip.CreateEntry(name).Open())source.CopyTo(dest);
                        continue;
                    }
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
            string plugin=Path.Combine(root,Setup.StoragePlugin);
            string script=Path.Combine(root,@"scripts\InPerpetuity.luau");
            Assert(Setup.Hash(File.ReadAllBytes(plugin))==Setup.Hash(files[Setup.StoragePayload]),"verified storage plugin");
            var genuine=files[Setup.StoragePayload];
            files[Setup.StoragePayload]=Encoding.UTF8.GetBytes("unexpected native payload");
            Reject(()=>new Setup(root,root,files,modOnly:true),"storage binary must match Setup");
            files[Setup.StoragePayload]=genuine;
            // A previously verified plugin can disappear between preview and install.
            File.WriteAllText(script,"-- Perpetuity 0.6.4 | test");
            var staged=new Setup(root,root,files,modOnly:true);
            File.Delete(plugin);
            Reject(()=>staged.Install(root),"storage vanished before install");
            Assert(Setup.Installed(root)==new Version(0,6,4),"failed preflight preserved entry point");
            string legacy=Fixture(root,@"plugins\InPerpetuity.asi","old companion");
            string oldStore=Fixture(root,@"scripts\.data\InPerpetuity.json","old campaign");
            string userData=Fixture(root,@"scripts\.data\other-mod.json","untouched");
            var upgrade=new Setup(root,root,files,modOnly:true);
            Assert(upgrade.Changes.Count==2&&upgrade.Changes[0].Rel==Setup.StoragePlugin&&
                upgrade.Changes[1].Rel==@"scripts\InPerpetuity.luau","0.6.4 installs storage before script");
            // Refuse replacing the last file after the ASI has already landed.
            // Setup must remove its own new plugin and keep the old script.
            using(var held=File.Open(script,FileMode.Open,FileAccess.Read,FileShare.Read)){
                Reject(()=>upgrade.Install(Path.Combine(root,"backups")),"locked entry point");
            }
            Assert(!File.Exists(plugin)&&Setup.Installed(root)==new Version(0,6,4)&&
                File.ReadAllText(oldStore)=="old campaign","interrupted upgrade rolled back plugin");
            upgrade.Install(Path.Combine(root,"backups"));
            Assert(File.ReadAllText(legacy)=="old companion"&&File.ReadAllText(oldStore)=="old campaign"&&
                File.ReadAllText(userData)=="untouched","upgrade preserves legacy companion and all campaigns");
            Assert(File.ReadAllText(Path.Combine(upgrade.Backup,@"scripts\InPerpetuity.luau"))=="-- Perpetuity 0.6.4 | test"
                &&File.ReadAllText(Path.Combine(upgrade.Backup,"restore.txt")).Contains("Added   "+Setup.StoragePlugin),
                "restore list identifies added storage plugin and original script");
            File.WriteAllText(plugin,"old storage plugin");
            var repair=new Setup(root,root,files,modOnly:true);
            Assert(repair.Changes.Count==1&&repair.Changes[0].Rel==Setup.StoragePlugin,"storage-only repair");
            repair.Install(Path.Combine(root,"backups"));
            Assert(File.ReadAllText(Path.Combine(repair.Backup,Setup.StoragePlugin))=="old storage plugin"
                &&new Setup(root,root,files,modOnly:true).Changes.Count==0,"repair saved original plugin");
        }finally{Directory.Delete(root,true);}
    }
    static string Fixture(string dir,string name,string data="mock"){
        string file=Path.Combine(dir,name);
        Directory.CreateDirectory(Path.GetDirectoryName(file));
        File.WriteAllText(file,data);
        return file;
    }
    static string Cnf(string folder){
        Fixture(folder,"launch.cmd","never execute this file");
        var bin=Path.Combine(folder,"bin");
        foreach(var f in new[]{"cnf.exe","SDL3.dll","settings.md","shaders.bin"})Fixture(bin,f);
        return bin;
    }
    static void CnfTests(){
        var temp=Directory.CreateDirectory(Path.Combine(Path.GetTempPath(),"Perpetuity-"+Guid.NewGuid().ToString("N"))).FullName;
        try{
            var downloads=Path.Combine(temp,"Downloads");
            var bin=Cnf(Path.Combine(downloads,@"cnf-ee424ca0e9\cnf-ee424ca0e9"));
            var direct=Cnf(Path.Combine(downloads,"CNF v2"));
            var moved=Cnf(Path.Combine(temp,"portable"));
            var local=Path.Combine(temp,"Local");
            var managed=Cnf(Path.Combine(local,@"cnf\cnf-build"));
            var bad=Fixture(downloads,@"cnf-incomplete\launch.cmd");
            Fixture(downloads,@"cnf-incomplete\bin\cnf.exe");
            Fixture(local,@"cnf\game.txt",Path.Combine(temp,"game"));
            Cnf(Path.Combine(downloads,"cnfake"));
            Cnf(Path.Combine(downloads,@"cnf-root\cnf-copy\cnf-extra"));
            var exe=Path.Combine(bin,"cnf.exe");
            Assert(Runners.ResolveFile(exe)==bin&&Runners.ResolveFile(Path.Combine(Path.GetDirectoryName(bin),"launch.cmd"))==bin,"CNF launch.cmd and executable resolve to same bin");
            Assert(Runners.ResolveFile(bad)==null,"arbitrary launch.cmd rejected");
            var found=Runners.Discover(local,null,null,downloads,new[]{exe,Path.Combine(moved,"cnf.exe"),bad});
            Assert(found.Count==4&&found.Contains(bin)&&found.Contains(direct)&&found.Contains(moved)&&found.Contains(managed),"CNF nested, portable, moved, local, deduplicated and bounded");
            Assert(Runners.Discover(null,null,null,downloads,new string[0]).Count==2,"CNF discovery after closing game");
            Assert(new Choice(bin).ToString().Contains("CNF v2")&&new Choice(bin).ToString().Contains("ee424ca0e9"),"distinguish CNF builds");
            Assert(Runners.NeedsRunnerWarning(bin,Runners.Names(bin)),"CNF test warning retained");
            Fixture(direct,"truekeys.ini");
            Assert(Setup.InputConflict(direct)!=null&&Setup.InputConflict(bin)==null,"local input detection");
            Fixture(Path.GetDirectoryName(moved),"bindings.ini");
            Assert(Setup.InputConflict(moved)!=null,"check parent input markers");
            // Builds without -ViseZip do not carry the offline resource.
            if(!Setup.HasBundledInput)return;
            string source=AppDomain.CurrentDomain.BaseDirectory;
            var save=Fixture(bin,@"scripts\.data\campaign");
            var ini=Fixture(bin,@"plugins\vise-mnk.ini","custom");
            var plugin=Path.Combine(bin,Setup.InputPlugin);
            var plan=new Setup(bin,source);
            Assert(plan.AddsInput&&plan.Changes.FindAll(c=>c.Rel==Setup.InputPlugin).Count==1&&plan.Summary().Contains("F2"),"CNF automatically includes VISE controls");
            plan.Install(temp);
            Assert(Setup.Hash(File.ReadAllBytes(plugin))==Setup.InputHash,"fresh CNF plugin verified");
            File.Delete(plugin);
            Assert(Setup.MissingVise(bin)==null&&new Setup(bin,source,modOnly:true).Changes.Count==0,"mod-only keeps original VISE installation intact");
            Assert(!new Setup(direct,source).AddsInput,"existing input protected");
            var other=Path.Combine(temp,"other");
            Fixture(other,"larp.exe");
            Assert(!new Setup(other,source).AddsInput,"no change for other runners");
            var wrong=new Update.RuntimeBundle{Version=Setup.Baseline,MouseKeyboard=new byte[]{1}};
            for(int i=0;i<Payload.Files.GetLength(0);i++){
                string path=Payload.Files[i,0];
                if(path.StartsWith(@"Files\VISE\"))wrong.Files.Add(path.Substring(11),File.ReadAllBytes(Path.Combine(source,path)));
            }
            Reject(()=>new Setup(bin,source,targetRuntime:wrong),"changed official plugin rejected");
            wrong.Version="1.3.1";
            Assert(new Setup(bin,source,targetRuntime:wrong).Changes.Find(c=>c.Rel==Setup.InputPlugin).After==wrong.MouseKeyboard,"newer official runtime uses matching plugin");
            wrong.MouseKeyboard=null;
            Reject(()=>new Setup(bin,source,targetRuntime:wrong),"no plugin mix across versions");
            var add=new Setup(bin,source);
            Assert(add.Changes.Count==1&&add.Changes[0].Rel==Setup.InputPlugin,"repair missing CNF input");
            var marker=Fixture(bin,"controls.ini");
            Reject(()=>add.Install(temp),"controls changed before install");
            File.Delete(marker);
            add.Install(temp);
            Assert(Setup.Hash(File.ReadAllBytes(plugin))==Setup.InputHash,"verified VISE plugin");
            Assert(File.ReadAllText(ini)=="custom"&&File.ReadAllText(save)=="mock","input settings and campaign preserved");
            var again=new Setup(bin,source);
            Assert(again.Changes.Count==0,"idempotent input install");
            File.WriteAllText(plugin,"custom");
            Assert(new Setup(bin,source).Changes.Count==0&&File.ReadAllText(plugin)=="custom","keeps existing plugin");
            Fixture(managed,"xinput1_4.dll","custom loader");
            Reject(()=>new Setup(managed,source),"no replacing a second loader");
        }finally{Directory.Delete(temp,true);}
    }
    static void RunnerTests(){
        string root=Directory.CreateDirectory(Path.Combine(Path.GetTempPath(),"Perpetuity-"+Guid.NewGuid().ToString("N"))).FullName;
        try{
            string local=Path.Combine(root,"local"),roam=Path.Combine(root,"roaming");
            foreach(string stem in new[]{"larp-znver5","vodka-rdna","victory-amd","larpslop","LarpCity","lmb","LarpMoreBetter",
                "CNF","Inevitable","CoinTosser","Tequila","Anachronic","GimzzyLarp","Fidelity-Hustler","Hustler-AMD",
                "Vespera","WingVIn","VIBox","Yotikz","Dagorhir","Off-Record","GhostX-Engine","Shadder-V10-Engine",
                "VCRR","JHX","Legend-FAC","Viking-Engine","Sludgemu","JBox","Leonida Larp City","Suspect-Classic","Suspect-Native"})
                Assert(Runners.IsRunner(stem+".EXE"),"runner "+stem);
            foreach(string stem in new[]{"Suspect-Launcher","larp-launcher","larp-shader-baker","larp-convert","larp-pack",
                "larp-debug","vodka-helper","Tequila-native","victory_test","coroq","kelvaroq","darner-native",
                "Vesper-Updater","Game_Scarlett_Master","unrelated","Suspect-Native-setup","JBox-Installer"})
                Assert(!Runners.IsRunner(stem+".exe"),"wrong target "+stem);

            string classic=Fixture(local,@"Suspect\classic\suspect-classic.exe");
            string older=Fixture(local,@"Suspect\versions\v3.1.0\suspect-classic.exe");
            string bootstrap=Fixture(local,@"Suspect\native\suspect-native.exe");
            string inner=Path.Combine(local,@"Suspect\native\native");
            Fixture(inner,"suspect_native.dll");
            string generated=Fixture(inner,"suspect-native.exe");
            string cmd=Fixture(local,@"Suspect\Suspect-Launcher.exe");
            string wrong=Fixture(local,@"Suspect\cache\suspect-classic.exe");
            string outer=Path.GetDirectoryName(bootstrap);
            string alias=Fixture(roam,@"Programs\LarpSandwich\LarpSandwich.exe");
            string sandwich=Fixture(roam,@"Programs\LarpSandwich\bin\larp.exe");
            string darner=Fixture(local,@"Darner\darner.exe");
            string darnerDir=Path.Combine(local,@"Darner\native");
            Fixture(darnerDir,"xinput1_4.dll");
            Fixture(darnerDir,"darner-native.exe");
            string lmb=Fixture(local,@"larp-more-better\larp.exe");
            string stale=Fixture(local,@"larp-more-better\bin\larp.exe");
            var dual=Fixture(local,@"LMB-0.8.1\larp.exe");
            var gui=Fixture(local,@"LMB-0.8.1\larp-launcher.exe");
            var actual=Fixture(local,@"LMB-0.8.1\bin\larp.exe");
            var runtime=Path.GetDirectoryName(actual);
            var launcher=Path.GetDirectoryName(dual);
            Assert(Runners.ResolveFile(dual)==launcher,"do not redirect for an unmarked bin");
            Fixture(runtime,"SDL3.dll");
            Assert(Runners.ResolveFile(dual)==runtime&&Runners.ResolveFile(gui)==runtime&&
                Runners.ResolveFile(actual)==runtime,"LMB 0.8.1 picks bin via either launcher");
            var dualFound=Runners.Detect(local,roam,inner);
            Assert(dualFound.Contains(runtime)&&!dualFound.Contains(launcher),"show only one live LMB path");
            Fixture(launcher,"game_scarlett_master.exe");
            Assert(Runners.ResolveFile(dual)==launcher&&Runners.ResolveFile(actual)==null,"prefer newer LMB root");
            string bloody=Fixture(local,@"Bloody\files\bin\bloody-game.exe");
            string bloodyDir=Path.GetDirectoryName(bloody);
            Assert(Runners.ResolveFile(bloody)==null,"Bloody requires its runtime DLL");
            Fixture(bloodyDir,"bloody.dll");
            Assert(Runners.ResolveFile(bloody)==bloodyDir,"resolve Bloody native host");
            string custom=Path.Combine(root,"Custom runners");
            string shared=Fixture(custom,@"foo\source\target\release\victory.exe");
            string release=Fixture(local,@"AmericasLauncher\releases\fork\runtime\bin\JBox.exe");
            string moved=Fixture(root,@"Elsewhere\wingvin.exe");
            string customPlayer=Fixture(root,@"Player\vicE.exe");
            string viaKit=Fixture(root,@"Portable\victory.exe");
            string amd=Fixture(local,@"Hustler-AMD-Macko\amd\hustler.exe");
            string unused=Fixture(local,@"Hustler-AMD-Macko\bin\hustler.exe");
            Fixture(local,@"Hustler-AMD-Macko\PLAY.cmd",@"cd .\amd\");
            var json=new JavaScriptSerializer();
            Fixture(local,@"VIKitLauncher\config.json",json.Serialize(new{runtimes=new[]{new{exePath=viaKit}}}));
            Fixture(local,@"AmericasLauncher\config.json",json.Serialize(new{CustomRunnersDir=custom,
                RunnerInstallFolders=new{wingvin=Path.GetDirectoryName(moved)},PlayerRunnerFolders=new[]{Path.GetDirectoryName(customPlayer)}}));
            string tequila=Fixture(root,@"Custom Engine\tequila.exe");
            Fixture(roam,@"app.tequila.launcher\launcher-config.json",json.Serialize(new{paths=new{larp_exe=tequila}}));
            Fixture(local,@"app.skuza.vodka\launcher-config.json","{bad");
            string corr=Fixture(local,@"Coroq\native\coroq-engine.exe");
            string hook=Fixture(local,@"Coroq\VISE-Hook\vise_kelvaroq_hook.dll");
            string hookRoot=Path.GetDirectoryName(hook);
            var found=Runners.Detect(local,roam,inner);
            foreach(var file in new[]{classic,older,generated,sandwich,lmb,shared,release,moved,tequila,hook,customPlayer,viaKit,amd}){
                string dir=Path.GetDirectoryName(file);
                Assert(found.Contains(dir)&&Runners.ResolveFile(file)==dir,"detect and browse "+file);
            }
            Assert(found.Count==16&&found.Contains(launcher)&&found.Contains(bloodyDir),"only expected canonical targets: "+String.Join(", ",found));
            Assert(Runners.ResolveFile(unused)==Path.GetDirectoryName(amd),"Macko AMD preference");
            Assert(!found.Contains(outer)&&Runners.ResolveFile(bootstrap)==inner,"Suspect bootstrap redirect");
            Assert(Runners.ResolveFile(alias)==Path.GetDirectoryName(sandwich),"GUI wrapper redirect");
            Assert(!found.Contains(Path.GetDirectoryName(stale)),"ignore stale LMB bin");
            Assert(found.Contains(darnerDir)&&Runners.ResolveFile(darner)==darnerDir,"Darner native preference");
            Assert(Runners.ResolveFile(cmd)==null&&!found.Contains(Path.GetDirectoryName(wrong)),"no launchers or caches");
            Assert(new Choice(inner).ToString().Contains("Suspect Native")&&new Choice(Path.GetDirectoryName(older)).ToString().Contains("v3.1.0"),"distinct menu labels");
            Assert(Runners.ResolveFile(corr)==hookRoot&&!found.Contains(Path.GetDirectoryName(corr)),"script hook only");
            var zip=Archive(Setup.Bundled.ToString());
            var files=Update.Latest("["+Release(Setup.Bundled.ToString(),zip)+"]").Verify(zip);
            Reject(()=>new Setup(hookRoot,root,files),"no proxy over hook");
            Reject(()=>new Setup(hookRoot,root,files,modOnly:true),"incomplete hook");
            foreach(var entry in files)if(entry.Key.StartsWith(@"Files\VISE\")&&!entry.Key.EndsWith("xinput1_4.dll"))
                Fixture(hookRoot,entry.Key.Substring(11));
            var plan=new Setup(hookRoot,root,files,modOnly:true);
            Assert(plan.Runtime==0&&!plan.Ini&&plan.Changes.Exists(x=>x.Rel==Setup.StoragePlugin)
                &&plan.Changes.TrueForAll(x=>x.Rel.StartsWith(@"scripts\")||x.Rel==Setup.StoragePlugin),
                "hook installs scripts and Perpetuity storage only");
            Reject(()=>new Setup(outer,root,files),"no outer install");
            string portable=Path.Combine(root,"Moved Suspect");
            string other=Fixture(portable,@"native\Suspect-Native-3.0.0.exe");
            string leaf=Path.Combine(portable,@"native\native");
            Fixture(leaf,"darner_native.dll");
            Fixture(local,@"Suspect\home.txt",portable+Environment.NewLine);
            var relocated=Runners.Detect(local,null,null);
            Assert(relocated.Contains(leaf)&&Runners.ResolveFile(other)==leaf&&!relocated.Contains(inner),"custom Suspect home and versioned launcher");
        }finally{Directory.Delete(root,true);}
    }
    static void UninstallTests(){
        string temp=Directory.CreateDirectory(Path.Combine(Path.GetTempPath(),"Perpetuity-"+Guid.NewGuid().ToString("N"))).FullName;
        string oldLocal=Environment.GetEnvironmentVariable("LOCALAPPDATA");
        try{
            string local=Directory.CreateDirectory(Path.Combine(temp,"Local")).FullName;
            Environment.SetEnvironmentVariable("LOCALAPPDATA",local);
            string root=Path.Combine(temp,"Runner");
            string other=Path.Combine(temp,"Elsewhere");
            string db=Path.Combine(local,@"Perpetuity\Runners",Setup.CampaignId(root));
            string app=AppDomain.CurrentDomain.BaseDirectory;
            string runner=Fixture(root,"vodka.exe");
            string shared=Fixture(root,@"scripts\.data\AnotherMod.json","other mod");
            string story=Fixture(root,@"saves\SARC0001","Story");
            string cache=Fixture(root,@"shader_cache\cache.bin");
            string restore=Fixture(local,@"Perpetuity\Backups\previous\restore.txt");
            string second=Fixture(local,Path.Combine(@"Perpetuity\Runners",Setup.CampaignId(other),"Perpetuity.db"),"second");
            Assert(new Uninstall(root,false).Count==0 && new Uninstall(root,true).Count==0,"clean runner, no saves");
            Assert(!Directory.Exists(db),"preview never creates a campaign");
            Reject(()=>new Uninstall(other,true),"no recognized runner");
            string legacy=Fixture(root,Uninstall.LegacySave,"old data");
            string custom=Fixture(root,@"scripts\InPerpetuityWalls\my.png");
            string extra=Fixture(root,@"scripts\lib\inperpetuity_custom.luau");
            string keepDb=Fixture(db,"Backup4.db","manual copy");
            string customDb=Fixture(db,"Perpetuity.db.personal");
            string unknown=Fixture(db,"Pending-copy-3.db");
            string otherLog=Fixture(db,"Diagnostics-Custom.log");
            string nested=Fixture(db,@"other\Perpetuity.db");
            var saves=new[]{"Perpetuity.db","Perpetuity.db-wal","Perpetuity.db-shm","Perpetuity.db-journal",
                "Initialized","Writer.lock","Diagnostics-Current.log","Diagnostics-Previous.log","Diagnostics-Older.log",
                "Backup1.db","Backup2.db","Backup3.db","Backup3.db-journal",
                "Pending-123-456.db","Pending-123-456.db-wal"};
            Func<string,string> fixtureText=name=>name.StartsWith("Diagnostics-")?"PPT1 0.7.3\n0000000001 1767225600000 30\n":"saved "+name;
            foreach(string name in saves)Fixture(db,name,fixtureText(name));
            byte[] zip=Archive(Setup.Bundled.ToString());
            var files=Update.Latest("["+Release(Setup.Bundled.ToString(),zip)+"]").Verify(zip);
            foreach(var pair in files)if(pair.Key.StartsWith(@"Files\VISE\"))Fixture(root,pair.Key.Substring(@"Files\VISE\".Length));
            string ini=Fixture(root,"vise.ini","unchanged");
            new Setup(root,app,files,modOnly:true).Install(temp);
            string companion=Fixture(root,Uninstall.Reader,"local reader");
            string parked=Path.Combine(root,Uninstall.Parked);
            string plugin=Path.Combine(root,Setup.StoragePlugin);
            string script=Path.Combine(root,@"scripts\InPerpetuity.luau");
            var preserve=new Uninstall(root,false);
            Assert(preserve.Count==files.Count-12+1&&preserve.ParkReader,"mod plus old reader, no shared files");
            // The last operation (parking the reader) fails after all other
            // handles were marked. Check that cancellation restores every file.
            using(var held=File.Open(companion,FileMode.Open,FileAccess.Read,FileShare.Read))
                Reject(()=>preserve.Execute(),"reader cannot be renamed");
            Assert(File.Exists(companion)&&!File.Exists(parked)&&new Setup(root,app,files,modOnly:true).Changes.Count==0,
                "pending deletes cancelled after failed rename");
            using(var held=File.Open(legacy,FileMode.Open,FileAccess.Read,FileShare.None))preserve.Execute();
            Assert(!File.Exists(companion)&&File.ReadAllText(parked)=="local reader"&&!File.Exists(script)&&!File.Exists(plugin),
                "keep removes active files and disables reader");
            Assert(new Uninstall(root,false).Count==0 && File.Exists(custom)&&File.Exists(extra)&&
                !Directory.Exists(Path.Combine(root,@"scripts\InPerpetuityFonts")),"repeat keep and remove only empty mod directories");
            foreach(string name in saves)Assert(File.ReadAllText(Path.Combine(db,name))==fixtureText(name),"kept "+name);
            Assert(File.ReadAllText(legacy)=="old data"&&Setup.MissingVise(root)==null,"old campaign and VISE kept");
            Reject(()=>new Setup(root,app,files,modOnly:true),"do not reactivate an unknown native reader");
            File.Delete(parked);
            new Setup(root,app,files,modOnly:true).Install(temp);
            Assert(Setup.Installed(root)==Setup.Bundled && File.ReadAllText(Path.Combine(db,"Perpetuity.db"))=="saved Perpetuity.db",
                "reinstall after keep uses the same runner and store");
            File.Delete(Path.Combine(root,"vise_core.dll")); // uninstall does not need functioning VISE
            Fixture(root,Uninstall.Reader);
            foreach(var old in Setup.Legacy.Keys)Fixture(root,old);
            var all=new Uninstall(root,true);
            Assert(all.Campaign==db && all.Count==files.Count-12+3+1+saves.Length,"full removal scope");
            using(var held=File.Open(Path.Combine(db,"Writer.lock"),FileMode.Open,FileAccess.ReadWrite,FileShare.None))
                Reject(()=>all.Execute(),"refuse a busy storage writer");
            using(var held=File.Open(legacy,FileMode.Open,FileAccess.Read,FileShare.Read))
                Reject(()=>all.Execute(),"refuse a locked legacy store");
            File.AppendAllText(legacy," changed");
            Reject(()=>all.Execute(),"changed save before confirmation");
            Assert(File.Exists(script)&&File.Exists(plugin)&&File.Exists(companion)&&File.Exists(Path.Combine(db,"Perpetuity.db")),
                "failed full uninstall leaves campaign and mod intact");
            File.SetAttributes(legacy,FileAttributes.ReadOnly);
            try{Reject(()=>new Uninstall(root,true),"read-only save");}
            finally{File.SetAttributes(legacy,FileAttributes.Normal);}
            new Uninstall(root,true).Execute();
            Assert(!File.Exists(script)&&!File.Exists(plugin)&&!File.Exists(companion)&&!File.Exists(parked)&&
                !File.Exists(legacy)&&new Uninstall(root,true).Count==0,"full removes mod and old store");
            foreach(string name in saves)Assert(!File.Exists(Path.Combine(db,name)),"deleted "+name);
            foreach(var old in Setup.Legacy.Keys)Assert(!File.Exists(Path.Combine(root,old)),"retired helper removed");
            string collision=Fixture(db,"Diagnostics-Current.log","Unrelated local log");
            Assert(new Uninstall(root,true).Count==0 && File.Exists(collision),"foreign diagnostic log is preserved");
            Assert(File.ReadAllText(ini)=="unchanged"&&File.ReadAllText(story)=="Story"&&File.ReadAllText(second)=="second"&&
                File.ReadAllText(shared)=="other mod"&&File.ReadAllText(keepDb)=="manual copy","other mods, Story and second runner unaffected");
            foreach(string item in new[]{runner,cache,restore,custom,extra,customDb,unknown,nested,otherLog})
                Assert(File.ReadAllText(item)=="mock","unrelated file preserved "+Path.GetFileName(item));
            string hook=Path.Combine(temp,@"Kelvaroq\VISE-Hook");
            string loader=Fixture(hook,Runners.Hook);
            string hookDb=Path.Combine(local,@"Perpetuity\Runners",Setup.CampaignId(hook));
            Fixture(hookDb,"Perpetuity.db");
            Fixture(hook,Uninstall.Parked);
            new Uninstall(hook,true).Execute();
            Assert(File.Exists(loader)&&!Directory.Exists(hookDb)&&!File.Exists(Path.Combine(hook,Uninstall.Parked)),
                "full uninstall after previous keep preserves hook and removes empty database folder");
            Fixture(hook,Uninstall.LegacySave);
            var changed=new Uninstall(hook,true);
            File.Delete(loader);
            Reject(()=>changed.Execute(),"missing runner after confirmation");
            Assert(File.Exists(Path.Combine(hook,Uninstall.LegacySave)),"runner change protects legacy store");
            using(var dialog=new Window.RemoveDialog(root)){
                Assert(dialog.Keep.Checked&&!dialog.Full.Checked&&dialog.CancelButton!=null,"keep saves is the default, Esc available");
                dialog.Full.Checked=true;
                Assert(!dialog.Keep.Checked&&dialog.ConfirmRemoval.Text.Contains("delete saves"),"full removal button names the consequence");
            }
        }finally{
            Environment.SetEnvironmentVariable("LOCALAPPDATA",oldLocal);
            Directory.Delete(temp,true);
        }
    }
    [STAThread] static void Main(){
        byte[] fresh=Config.Apply(null);
        Assert(Encoding.UTF8.GetString(fresh).Contains("[luau]\r\nmax_storage_bytes = 1048576\r\nmax_memory_bytes = 33554432"),"new 32 MiB script allowance");
        Assert(Setup.Hash(fresh)==Setup.Hash(Config.Apply(fresh)),"repeat setup keeps identical configuration");
        var custom=Encoding.UTF8.GetBytes("[luau]\nmax_memory_bytes = 20971520 ; intentional\n[another]\nmax_memory_bytes = 333\n");
        var edited=Encoding.UTF8.GetString(Config.Apply(custom));
        Assert(edited.Contains("20971520 ; intentional")&&edited.Contains("333")&&!edited.Contains("33554432"),"explicit shared budgets preserved");
        var existing=Encoding.UTF8.GetBytes("[luau]\nmax_storage_bytes = 2097152\n[another]\nmax_memory_bytes = 123\n");
        edited=Encoding.UTF8.GetString(Config.Apply(existing));
        Assert(edited.Contains("2097152\nmax_memory_bytes = 33554432\n[another]\nmax_memory_bytes = 123"),"only add missing Luau budget");
        Reject(()=>Config.Apply(Encoding.UTF8.GetBytes("[luau]\nmax_memory_bytes=123\nmax_memory_bytes=123\n")),"reject duplicate VM budgets");
        Assert(Setup.CampaignFolder(@"C:\Test Runner\Larp\")==@"%LOCALAPPDATA%\Perpetuity\Runners\7e5a238d7ff64463","storage directory identity");
        Assert(Setup.CampaignFolder("C:\\J\u00f6hn\\suspect\\NATIVE").EndsWith(@"\24d8b2aee097891e"),"Unicode runner identity");
        RunnerTests();
        CnfTests();
        ModOnlyTests();
        UninstallTests();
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
            Reject(()=>Update.ViseFiles(fixture.ToArray(),"1.3.1",true),"CNF needs matching input");
            using(var aZip=new ZipArchive(fixture,ZipArchiveMode.Update,true))
                using(var f=aZip.CreateEntry("VISE-Runner-Bundle-1.3.1-windows-x64/plugins/vise-mnk.asi").Open())f.WriteByte(7);
            var cnf=Update.ViseFiles(fixture.ToArray(),"1.3.1",true);
            Assert(cnf.Files.Count==12&&cnf.MouseKeyboard[0]==7&&
                Update.ViseFiles(fixture.ToArray(),"1.3.1").MouseKeyboard==null,"only read version-matched input for CNF");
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
