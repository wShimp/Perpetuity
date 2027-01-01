// Hidden WinForms fixtures. No runner detection, file picker, real event log or network.
using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace Perpetuity {
internal static class SupportUiTests {
    static int checks;
    static void Check(bool ok,string reason){
        if(!ok)throw new InvalidOperationException(reason);
        checks++;
    }
    static void Wait(Task task){
        var timeout=System.Diagnostics.Stopwatch.StartNew();
        while(!task.IsCompleted&&timeout.ElapsedMilliseconds<5000){
            Application.DoEvents();
            Thread.Sleep(5);
        }
        Check(task.IsCompleted,"Report worker timed out");
        task.GetAwaiter().GetResult();
    }
    static Button Report(Window w){
        return w.Controls.OfType<Button>().Single(b=>b.Text=="Generate Support Report");
    }
    static bool Explains(Form f,string text){
        return f.Controls.OfType<Label>().Any(l=>l.Text.Contains(text));
    }
    static void Exercise(string temp){
        string runner=Directory.CreateDirectory(Path.Combine(temp,"runner")).FullName;
        File.WriteAllText(Path.Combine(runner,"vodka.exe"),"test fixture");
        using(var empty=new Window(temp,new List<string>()))
            Check(Report(empty).Enabled,"Report should still offer manual runner selection");
        string cnf=Directory.CreateDirectory(Path.Combine(temp,@"cnf-portable\bin")).FullName;
        foreach(var file in new[]{"cnf.exe","SDL3.dll","shaders.bin","settings.md"})
            File.WriteAllText(Path.Combine(cnf,file),"fixture");
        using(var window=new Window(temp,new List<string>{cnf})){
            Check(!window.Controls.OfType<CheckBox>().Any(),"CNF uses standard Setup without input choices");
            Check(window.Controls.OfType<Button>().Single(b=>b.AccessibleName=="Detected runners").Text.Contains("CNF v2"),"recognizable CNF picker entry");
        }
        using(var window=new Window(temp,new List<string>{runner})){
            var report=Report(window);
            Check(report.Enabled&&report.TabStop,"Support available without a mod install");
            Check(report.AccessibleDescription.Contains("Nothing is uploaded"),"Privacy hint");
            foreach(var button in window.Controls.OfType<Button>().Where(b=>b!=report))
                Check(!button.Bounds.IntersectsWith(report.Bounds),"Support button overlaps another action");
            Check(window.Controls.OfType<Button>().Single(b=>b.AccessibleName=="Detected runners").TabIndex<report.TabIndex,
                "Select a runner before reporting in keyboard order");
        }

        using(var remove=new Window.RemoveDialog(runner)){
            Check(remove.Keep.Checked&&remove.Keep.AccessibleDescription.Contains("local diagnostics"),
                "Keeping saves also preserves diagnostic history");
            remove.Full.Checked=true;
            Check(remove.Full.AccessibleDescription.Contains("local diagnostics")&&Explains(remove,"exported support ZIPs"),
                "Full uninstall clears history and leaves exported reports alone");
        }
        int main=Thread.CurrentThread.ManagedThreadId;
        string output=Path.Combine(temp,"support.zip");
        using(var d=new Window.ReportDialog(runner)){
            var choose=(Button)d.AcceptButton;
            var cancel=(Button)d.CancelButton;
            var path=d.Controls.OfType<TextBox>().Single();
            Check(choose.Enabled&&cancel.Enabled&&cancel.Text=="Cancel","Enter and Esc");
            Check(path.ReadOnly&&path.Text==runner,"Exact selected runner before confirmation");
            Check(Explains(d,"Nothing is uploaded")&&Explains(d,"memory dumps"),"Coverage and exclusions");
            Check(Explains(d,"memory, script size and storage")&&Explains(d,"frame generation"),"VISE configuration disclosure");
            int calls=0;
            Wait(d.Generate(output+".txt",delegate{calls++;}));
            Check(calls==0&&Explains(d,".zip"),"Wrong extension");
            Wait(d.Generate(output,delegate{throw new IOException("private exception content");}));
            Check(choose.Enabled&&cancel.Enabled&&Explains(d,"Could not save")&&!Explains(d,"private exception content"),
                "Retry after error without leaking input");
            string taken=Path.Combine(temp,"taken.zip");
            File.WriteAllText(taken,"existing");
            Wait(d.Generate(taken,(root,file,token)=>SupportReport.Generate(root,file,token,r=>"Fixture system")));
            Check(Explains(d,"name is in use")&&File.ReadAllText(taken)=="existing","Avoid overwriting an existing report");
            Wait(d.Generate(Path.Combine(runner,"unsafe.zip"),
                (root,file,token)=>SupportReport.Generate(root,file,token,r=>"Fixture system")));
            Check(Explains(d,"outside the runner")&&!File.Exists(Path.Combine(runner,"unsafe.zip")),"Unsafe destination");
            int worker=0;
            Wait(d.Generate(output,(root,file,token)=>{
                worker=Thread.CurrentThread.ManagedThreadId;
                if(root!=runner||file!=output)throw new InvalidOperationException("Selection changed");
                SupportReport.Generate(root,file,token,r=>"Fixture system");
            }));
            Check(worker!=0&&worker!=main,"Export off the UI thread");
            Check(path.Text==output&&choose.Text=="Done"&&d.CancelButton==choose,"Success and keyboard close");
            using(var stream=File.OpenRead(output))
            using(var zip=new ZipArchive(stream,ZipArchiveMode.Read))
                Check(zip.GetEntry("summary.txt")!=null,"ZIP created");
        }
        using(var d=new Window.ReportDialog(runner+new string('x',240)))
            Check(d.Controls.OfType<TextBox>().Single().ScrollBars==ScrollBars.Vertical,"Scrollable long path");

        // Closing an in-progress export asks the worker to stop. A report already
        // committed by the worker must still be shown as saved.
        foreach(bool committed in new[]{false,true}){
            using(var d=new Window.ReportDialog(runner))
            using(var started=new ManualResetEvent(false)){
                var unused=d.Handle;
                int calls=0;
                var choose=(Button)d.AcceptButton;
                var work=d.Generate(output,(root,file,token)=>{
                    started.Set();
                    if(!token.WaitHandle.WaitOne(5000))throw new TimeoutException();
                    if(!committed)token.ThrowIfCancellationRequested();
                });
                Check(started.WaitOne(2000)&&!choose.Enabled&&d.AcceptButton==null,"Busy state");
                Wait(d.Generate(output,delegate{calls++;}));
                Check(calls==0,"No parallel writes");
                d.Close();
                Check(!d.IsDisposed,"Wait for worker cleanup");
                Wait(work);
                Check(committed?Explains(d,"Support report saved"):d.DialogResult==DialogResult.Cancel,
                    "Cancel must respect the commit point");
            }
        }
    }
    internal static void Run(){
        string old=Environment.GetEnvironmentVariable("LOCALAPPDATA");
        string temp=Directory.CreateDirectory(Path.Combine(Path.GetTempPath(),"Perpetuity-ui-"+Guid.NewGuid().ToString("N"))).FullName;
        try{
            Environment.SetEnvironmentVariable("LOCALAPPDATA",Directory.CreateDirectory(Path.Combine(temp,"local")).FullName);
            Exercise(temp);
            Console.WriteLine("Support UI checks passed  "+checks);
        }finally{
            Environment.SetEnvironmentVariable("LOCALAPPDATA",old);
            Directory.Delete(temp,true);
        }
    }
    [STAThread] static void Main(){Run();}
}
}
