using System;
using System.Collections.Generic;
using System.Linq;

namespace Perpetuity {
internal static class SupportSystemTests {
    static int checks;
    static void Check(bool ok,string message){
        if(!ok)throw new Exception(message);
        checks++;
    }
    static string Item(string name,string data){
        return "<Data Name='"+name+"'>"+data+"</Data>";
    }
    const string exe=@"C:\Users\Canary-Secret\A\larp.exe";
    static readonly HashSet<string> targets=new HashSet<string>(StringComparer.OrdinalIgnoreCase){exe};
    static string Event(string data,string provider="Application Error",int id=1000){
        string xml="<Event xmlns='http://schemas.microsoft.com/win/2004/08/events/event'><EventData>"+data+"</EventData></Event>";
        string found=SupportSystem.Failure(provider,id,new DateTime(2027,1,2,3,4,5,DateTimeKind.Utc),xml,targets);
        Check(found==null || (found.IndexOf("Canary",StringComparison.OrdinalIgnoreCase)<0 && !found.Contains(@"\") && !found.Contains("larp.exe")),"private field leaked");
        return found;
    }
    static void Main(){
        const string secret=@"C:\Users\Canary-Secret\Desktop\thing.dll";
        string app=Item("AppPath",exe),code=Item("ExceptionCode","c0000005");
        string data=app+code+Item("FaultingOffset","0x00AB")+Item("ModuleName","VISE_CORE.DLL")+Item("ModulePath",secret)+Item("IntegratorReportId","Canary");
        string summary=Event(data);
        Check(summary!=null && summary.Contains("vise_core.dll") && summary.Contains("0xC0000005") && summary.Contains("0000AB") && summary.Contains("03:04 UTC"),"named exception fields");
        Check(Event(data.Replace("larp.exe","LARP.EXE"))==summary,"case insensitivity");
        Check(Event(data.Replace(@"\A\",@"\B\"))==null,"other runner");
        Check(Event(data.Replace(exe,"larp.exe"))==null,"basename alone");
        Check(Event(data+app)==null && Event("")==null,"duplicate or missing app path");
        Check(Event(data,"Another event") == null && Event(data,"Application Error",1002)==null,"unrelated providers");
        Check(Event(app+Item("ModuleName","larp.exe")).Contains("module runner"),"known runner");
        string scrubbed=Event(app+Item("ModuleName",secret)+Item("ExceptionCode","Canary")+Item("FaultingOffset","12345678123456781"));
        Check(scrubbed.Contains("other or unknown") && scrubbed.Contains("exception unknown") && scrubbed.Contains("offset unknown"),"untrusted fields");
        Check(Event(Item("ExeFileName",exe),"Application Hang",1002).Contains("hang"),"app hang");
        Check(Event(app+Item("ExeFileName",secret),"Application Hang",1002)==null,"ambiguous hang paths");
        Check(SupportSystem.SourceName(0)==null && SupportSystem.SourceName(12)==null,"source range");
        Check(SupportSystem.SourceName(1)=="InPerpetuity.luau" && SupportSystem.SourceName(11)=="inperpetuity_world.luau","source module lookup");
        Check(Event(Item("ExeFileName",secret),"Application Hang",1002)==null,"unrelated hang");
        string old=String.Concat(new[]{"larp.exe","v","time","PerpetuityStorage.asi","v","time","80000003","0001","PID","Start",exe,secret}.Select(s=>"<Data>"+s+"</Data>"));
        Check(Event(old).Contains("PerpetuityStorage.asi"),"old error data");
        Check(Event("<<")==null && Event(new string('x',70000))==null,"corrupt or oversized record");
        Check(SupportSystem.Failure("Application Error",1000,DateTime.UtcNow,"<!DOCTYPE Event><Event/>",targets)==null,"DTD rejected");
        Check(SupportSystem.Chip("Canary Intel(R) Core(TM) i9-14900K Canary",false)=="Intel I9-14900K","cpu family only");
        Check(SupportSystem.Chip("Canary NVIDIA GeForce RTX 5080 - ID Canary",true)=="NVIDIA RTX 5080","gpu model only");
        Check(SupportSystem.Chip("AMD Radeon RX 7900 XTX",true)=="AMD RX 7900 XTX","amd graphics");
        Check(SupportSystem.Chip("AMD Ryzen 7 9800X3D",false)=="AMD RYZEN 7 9800X3D","amd processor");
        Check(SupportSystem.Chip(secret,false)=="unknown" && SupportSystem.Chip(null,true)=="unknown","unknown fields");
        for(int i=-1;i<=64;i++){
            bool defined=(i>=1 && i<=28)||(i>=30 && i<=37);
            Check((SupportSystem.EventLabel(i)!=null)==defined,"invalid diagnostic code "+i);
        }
        Console.WriteLine("Windows diagnostic checks passed: "+checks);
    }
}
}
