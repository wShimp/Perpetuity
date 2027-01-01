using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text.RegularExpressions;
using Microsoft.Win32.SafeHandles;

namespace Perpetuity {
// Does not require the ZIP, a connection, or a working VISE installation.
// Program paths come only from Setup. Save paths mirror native/storage.hpp
// and storage-wire.hpp. Never remove a shared folder or traverse a subtree.
internal sealed class Uninstall {
    internal const string Reader=@"plugins\InPerpetuity.asi";
    internal const string Parked=@"plugins\InPerpetuity.slot-reader.saved";
    internal const string LegacySave=@"scripts\.data\InPerpetuity.json";
    const string Mod=@"Files\Perpetuity\";
    static readonly Regex DatabaseFile=new Regex(
        @"\A(?:(?:Perpetuity|Backup[1-3]|Pending-[0-9]{1,10}-[0-9]{1,20})\.db(?:-wal|-shm|-journal)?|Initialized|Writer\.lock|Diagnostics-(?:Current|Previous|Older)\.log)\z",
        RegexOptions.IgnoreCase|RegexOptions.CultureInvariant);

    // Hashes of the combined companion shipped in Setup 0.5.9 through 0.6.1.
    // Its slot replies are needed to open untagged SARC campaigns again.
    static readonly HashSet<string> Readers=new HashSet<string>{
        "4a9a10db4b989a75d5b30ac8ee58908cc4d821a3058a5141c0885cab50e977cd",
        "d9e366c5dd5c4152430df0fc9fa375f2af4941dadd386e05da05c30ba6faa456",
        "6b0c690f060e6d658beeac317ce81ea3eeb14f57ce95c4282c1ab82da2009915",
        "13b0d0a1e79f02dc15e2f9f1a25eea536fd266cf7b3628f22c7d1ab606f81778",
        "fc6499dea99e6ef8db8a05ddcbe9b5eaf3a78968036e665abe26cfb78be84d89",
        "e250c7f72779f06e146dc9f3e3e46373009cbb94c8e9e4f5d510701eaef5c370",
        "cb1f2c2f18a0e9456790af0a3614346a6bc5a051e0dc72a52429f04a59a11e29",
        "056a43bee3fd93ede7b2d55f2819d98f14ae7d96ae14a0020847f008a554de04",
        "0e30e9a8f634b226240ad611a08d3335f059f374f6f8af882b790b35be39e1fb"
    };
    internal static bool ReleasedReader(string hash){return Readers.Contains(hash);}

    readonly string root;
    readonly bool full;
    readonly SortedDictionary<string,Tuple<long,long>> files=new SortedDictionary<string,Tuple<long,long>>(Runners.IC);
    internal readonly string Campaign;
    internal readonly bool ParkReader;
    internal int Count {get{return files.Count;}}

    void Include(string path,bool diagnostic=false){
        FileAttributes info;
        try{info=File.GetAttributes(path);}
        catch(FileNotFoundException){return;}
        catch(DirectoryNotFoundException){return;}
        if((info&(FileAttributes.Directory|FileAttributes.ReparsePoint|FileAttributes.ReadOnly))!=0)
            throw new IOException("Expected a regular, writable Perpetuity file at\r\n"+path);
        var f=new FileInfo(path);
        if(diagnostic){
            // A collision with an unrelated log must survive a full uninstall.
            if(f.Length<11||f.Length>1824)return;
            using(var input=new FileStream(path,FileMode.Open,FileAccess.Read,FileShare.ReadWrite)){
                byte[] bytes=new byte[32];
                int count=input.Read(bytes,0,bytes.Length);
                if(!Regex.IsMatch(System.Text.Encoding.ASCII.GetString(bytes,0,count),
                    @"\APPT1 [0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\n"))return;
            }
        }
        files.Add(path,Tuple.Create(f.Length,f.LastWriteTimeUtc.Ticks));
    }

    internal Uninstall(string folder,bool deleteSaves){
        root=Path.GetFullPath(folder).TrimEnd('\\');
        full=deleteSaves;
        if(root.Length<=3||Runners.Names(root).Length==0)
            throw new IOException("Select a supported local runner folder.");
        for(int i=0;i<Payload.Files.GetLength(0);i++){
            var name=Payload.Files[i,0];
            if(name.StartsWith(Mod,StringComparison.Ordinal))
                Include(Setup.Target(root,name.Substring(Mod.Length)));
        }
        foreach(var old in Setup.Legacy.Keys)Include(Setup.Target(root,old));
        string reader=Setup.Target(root,Reader);
        Include(reader);
        if(!full){
            ParkReader=files.ContainsKey(reader);
            if(ParkReader && File.Exists(Setup.Target(root,Parked)))
                throw new IOException("A disabled slot reader already exists. Move it to a safe folder first.\r\n"+Path.Combine(root,Parked));
            return; // Do not even inspect campaign files in keep mode.
        }
        Include(Setup.Target(root,Parked));
        Include(Setup.Target(root,LegacySave));
        string local=Environment.GetEnvironmentVariable("LOCALAPPDATA");
        if(!Runners.SafeDir(local)||!Path.IsPathRooted(local)||local.Length<=3)
            throw new IOException("Cannot verify the local campaign directory. No files changed.");
        Campaign=Setup.Target(Path.GetFullPath(local),@"Perpetuity\Runners\"+Setup.CampaignId(root));
        if(File.Exists(Campaign))throw new IOException("Expected a campaign folder at "+Campaign);
        try{
            foreach(string path in Directory.GetFiles(Campaign)){
                string name=Path.GetFileName(path);
                if(DatabaseFile.IsMatch(name))Include(Setup.Target(Campaign,name),name.StartsWith("Diagnostics-",StringComparison.OrdinalIgnoreCase));
            }
        }catch(DirectoryNotFoundException){} // Pre-SQLite or never played.
    }

    // Hold exclusive handles for the complete plan before marking any file.
    // FileDispositionInfo lets us undo pending deletes before closing handles
    // on failure, without copying campaigns into Setup's permanent backups.
    [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)]
    static extern SafeFileHandle CreateFileW(string path,uint access,uint share,IntPtr security,
        uint creation,uint flags,IntPtr template);
    [DllImport("kernel32.dll",SetLastError=true)]
    static extern bool SetFileInformationByHandle(SafeFileHandle file,int kind,ref int value,int bytes);
    static SafeFileHandle Hold(string path){
        const uint ReadDelete=0x80010000, OpenExisting=3, OpenReparsePoint=0x00200000;
        var handle=CreateFileW(path,ReadDelete,0,IntPtr.Zero,OpenExisting,OpenReparsePoint,IntPtr.Zero);
        if(handle.IsInvalid){
            var error=new Win32Exception();
            handle.Dispose();
            throw new IOException("Close the game, runner and any open Perpetuity files.\r\n"+path+"\r\n"+error.Message);
        }
        return handle;
    }
    static bool Mark(SafeFileHandle h,bool remove){
        const int FileDispositionInfo=4;
        int flag=remove?1:0;
        return SetFileInformationByHandle(h,FileDispositionInfo,ref flag,sizeof(int));
    }
    static void RemoveEmpty(string path){
        try{
            if(Runners.SafeDir(path))Directory.Delete(path,false);
        }catch(IOException){}catch(UnauthorizedAccessException){} // Keep user additions.
    }
    internal void Execute(){
        Runners.Closed(root);
        var again=new Uninstall(root,full);
        if(Campaign!=again.Campaign||!files.SequenceEqual(again.files))
            throw new IOException("Perpetuity files changed. Review the selected runner and try again.");
        if(Count==0)return;
        var handles=new List<SafeFileHandle>();
        int marked=0;
        string reader=Path.Combine(root,Reader);
        try{
            foreach(string path in files.Keys.OrderBy(p=>Path.GetFileName(p)=="Writer.lock"?0:1)){
                if(ParkReader && path==reader)continue;
                handles.Add(Hold(path));
            }
            Runners.Closed(root);
            foreach(var handle in handles){
                if(!Mark(handle,true))throw new IOException("Windows refused removal. "+new Win32Exception().Message);
                marked++;
            }
            if(ParkReader)File.Move(Setup.Target(root,Reader),Setup.Target(root,Parked));
        }catch(Exception e){
            bool restored=true;
            for(int i=marked-1;i>=0;i--)restored&=Mark(handles[i],false);
            throw new IOException(e.Message+(restored?"\r\nNo files removed.":"\r\nRollback incomplete. Check the runner before playing."),e);
        }finally{
            for(int i=handles.Count-1;i>=0;i--)handles[i].Dispose();
        }
        if(new Uninstall(root,full).Count!=0)
            throw new IOException("Some Perpetuity files remain. Close the runner and repeat uninstall.");
        foreach(string dir in new[]{@"scripts\InPerpetuityAudio",@"scripts\InPerpetuityFonts",@"scripts\InPerpetuityWalls"})
            RemoveEmpty(Path.Combine(root,dir));
        if(full)RemoveEmpty(Campaign);
    }
}
}
