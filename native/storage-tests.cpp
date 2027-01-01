#include "storage-wire.hpp"
#include "diagnostics.hpp"
#include <vise.hpp>
#include <cassert>
#include <cstdlib>
#include <fstream>
#include <iostream>

namespace {
using namespace saves;
unsigned checks=0;
void test(bool condition) {
    ++checks;
    if (!condition) throw std::runtime_error(("Test failed #"+std::to_string(checks)).c_str());
}
template<class F> void rejects(F testCase) {
    try { testCase(); }
    catch (const std::exception&) {test(true);return;}
    test(false);
}

struct Host {
    vise_host_api_v1 api{};
    vise_plugin_shutdown_fn stop{};
    HMODULE plugin{};
    vise_event_fn receive=nullptr;
    vise_event_fn observe=nullptr;
    bool enableDiagnostics=false;
    void* user=nullptr;
    std::vector<string> replies;
    std::vector<string> logs;
    bool sync=true;
    uint64_t id=0;
    static vise_status_t VISE_CALL subscribe(void* context,vise_str_view_t event,vise_event_fn fn,void* userData,vise_handle_t* h) {
        auto& self=*static_cast<Host*>(context);
        if (vise::view(event)==diagnostics::event && self.enableDiagnostics && !self.observe) {
            if (!self.receive || self.user!=userData) return VISE_ERR_INVALID_ARG;
            self.observe=fn;
            *h={2,1};
            return VISE_OK;
        }
        if (vise::view(event)!=requestEvent || self.receive) return VISE_ERR_INVALID_ARG;
        self.receive=fn;self.user=userData;
        *h={1,1};
        return VISE_OK;
    }
    static vise_status_t VISE_CALL unsubscribe(void* context,vise_handle_t h) {
        if (!vise_handle_valid(h)) return VISE_ERR_INVALID_ARG;
        if (h.id==2) static_cast<Host*>(context)->observe=nullptr;
        else static_cast<Host*>(context)->receive=nullptr;
        return VISE_OK;
    }
    static vise_status_t VISE_CALL emit(void* context,vise_str_view_t event,vise_str_view_t value,uint32_t flags) {
        auto& self=*static_cast<Host*>(context);
        if(vise::view(event)!=responseEvent || value.len>VISE_EVENT_MAX_PAYLOAD_BYTES) return VISE_ERR_INVALID_ARG;
        self.sync&=flags==VISE_EVENT_EMIT_EXCLUDE_SELF;
        self.replies.emplace_back(vise::view(value));
        return VISE_OK;
    }
    static void VISE_CALL log(void* context,vise_log_level_t,vise_str_view_t s){
        static_cast<Host*>(context)->logs.emplace_back(vise::view(s));
    }
    static vise_status_t VISE_CALL capability(void*,vise_str_view_t name,int32_t* answer){
        *answer=vise::view(name)=="events";
        return VISE_OK;
    }
    explicit Host(bool withDiagnostics=false):enableDiagnostics(withDiagnostics) {
        api.size=sizeof(api);api.abi_major=VISE_ABI_MAJOR;api.abi_minor=VISE_ABI_MINOR;
        api.ctx=this;api.log=log;api.subscribe_event=subscribe;api.unsubscribe_event=unsubscribe;
        api.emit_event=emit;api.query_capability=capability;
        auto path=runnerRoot().parent_path()/L"release"/L"plugins"/L"PerpetuityStorage.asi";
        plugin=LoadLibraryW(path.c_str());
        test(plugin!=nullptr);
        auto init=std::bit_cast<vise_plugin_entry_fn>(GetProcAddress(plugin,"vise_plugin_init"));
        stop=std::bit_cast<vise_plugin_shutdown_fn>(GetProcAddress(plugin,"vise_plugin_shutdown"));
        test(init && stop);
        vise_plugin_info_v1 info{};
        test(init(&api,&info)==VISE_OK && receive && vise::view(info.version)=="0.7.2");
    }
    ~Host(){
        stop(&api);assert(!receive && !observe && sync);
        FreeLibrary(plugin);
    }
    void record(string_view payload) {
        test(observe!=nullptr);
        observe(user,vise::view(diagnostics::event),vise::view(payload));
    }
    void call(const string& request) {
        replies.clear();
        receive(user,vise::view(requestEvent),vise::view(request));
    }
    void expect(const string& op,const string& key="",const string& data="",bool ok=true,bool missing=false){
        ++id;
        call("{\"op\":"+json(op)+",\"id\":"+std::to_string(id)+",\"key\":"+json(key)+"}");
        test(replies.size()==1 && replies[0]==packet(id,ok,1,missing||!ok?0:1,data));
    }
    void put(const string& key,const string& data,bool success=true) {
        ++id;
        const auto total=std::max<size_t>(1,(data.size()+maxPart-1)/maxPart);
        for(size_t i=0;i<total;++i) {
            call("{\"id\":"+std::to_string(id)+",\"key\":"+json(key)+",\"op\":\"set\",\"index\":"+std::to_string(i+1)+
                 ",\"total\":"+std::to_string(total)+",\"data\":"+json(data.substr(i*maxPart,maxPart))+"}");
            if (i+1<total) test(replies.empty());
            else test(replies.size()==1 && replies[0]==packet(id,success,1,success?1:0,""));
        }
    }
};
void exercise(const fs::path& temp) {
    test(SetEnvironmentVariableW(L"LOCALAPPDATA",temp.c_str())!=0);
    const auto pluginRoot=runnerRoot().parent_path()/L"release";
    const auto root=location(pluginRoot);
    test(root==location(temp,pluginRoot));
    test(root!=location(temp,temp/L"second runner"));
    const auto runner=temp/L"runner";
    directory(runner);
    test(!legacyPresent(runner));
    directory(runner/L"scripts");
    directory(runner/L"scripts"/L".data");
    auto source=runner/L"scripts"/L".data"/L"InPerpetuity.json";
    std::ofstream(source)<<"{}";
    test(!legacyPresent(runner));
    std::ofstream(source)<<"  { }\n";
    test(!legacyPresent(runner));
    std::ofstream(source)<<"{";
    test(legacyPresent(runner));
    std::ofstream(source)<<"";
    test(legacyPresent(runner));
    std::ofstream(source)<<"{\"x\":1}";
    test(legacyPresent(runner));
    const auto original=string("Hello\n\r\t\v\x01\\\" ")+"Márquez";
    test(Reader(json(original)).quoted()==original);
    {
        PeopleOrder order;
        rejects([&]{order.page("1");});
        order.reset(true);
        order.add("1:z15;2:aa7;1:a6;2:aa2;0:1;2:é8;");
        order.finish();
        string result;
        do { result=order.page("1"); } while(result=="pending");
        test(result=="6 1 6 7 2 15 8");
        test(order.page("5")=="6 15 8" && order.page("20")=="6");
        rejects([&]{order.page("0");});
        order.reset(true);
        rejects([&]{order.add("99:lost;");});
        order.reset(true);
        for(int i=1;i<=200;++i) order.add("1:a"+std::to_string(i)+";");
        order.finish();
        do { result=order.page("97"); } while(result=="pending");
        test(result.starts_with("200 97 98 ") && result.ends_with(" 192"));
        order.reset();
        rejects([&]{order.add("1:a3;");});
    }
    const string key="SAVE0011.campaign",other="SARC0001.campaign",prefix="SAVE0011.";
    // Load the actual DLL through the public VISE ABI with a disposable appdata root.
    {
        Host host;
        host.expect("hello","","new");
        host.expect("keys");
        host.expect("get",key,"",true,true);
        host.put(key,"blocked",false);
        host.expect("begin");
        host.put(key,"uncommitted");
        host.expect("get",key,"uncommitted");
        host.expect("commit","","",false); // schema required
        host.expect("abort");
        host.expect("get",key,"",true,true);
        host.expect("begin");
        host.put(key,"open at unload");
    }
    {
        Host host;
        host.expect("hello","","new");
        host.expect("get",key,"",true,true);
        host.expect("begin");
        host.put("PerpetuitySchema","P1n1;");
        host.put(key,original);
        host.put(other,"other slot");
        host.put(prefix+"news","all reports");
        host.put("SAVE0012.beforeSharing.campaign","prior backup");
        host.put("SAVE0013.injury.777","orphan");
        host.expect("commit");
        host.expect("hello","","ready");
        host.expect("get","SAVE0013.campaign","",false);
        host.expect("remove",key,"",false);
        host.expect("keys","campaigns",other+"\n"+key);
        host.expect("begin");
        host.expect("archive",prefix);
        host.expect("get",prefix+"beforeSharing.news","all reports");
        host.expect("abort");
        host.expect("get",prefix+"beforeSharing.news","",true,true);
        host.expect("begin");
        host.expect("archive",prefix);
        host.expect("commit");
        host.expect("begin");
        host.expect("archive",prefix,"",false);
        host.expect("abort");
        host.put(prefix+"beforeSharing.campaign","overwrite",false);
        host.expect("remove",prefix+"beforeSharing.news","",false);
        host.expect("get",prefix+"beforeSharing.campaign",original);
        host.expect("get","SAVE0012.beforeSharing.campaign","prior backup");
        host.expect("get",other,"other slot");
        host.put(key,"new");
        host.call(R"({"id":2,"op":"set","key":"SAVE0011.campaign","data":"late"})");
        test(host.replies.size()==1 && host.replies[0]==packet(2,false,1,0,""));
        host.expect("get",key,"new");
        host.expect("keys","campaigns",other+"\n"+key);
        // More than the entire old VISE cap in one key, plus an independent slot.
        const string big(1400000,'V');
        string longKey(256,'K');
        host.put(longKey,big);
        host.call("{\"op\":\"get\",\"key\":"+json(longKey)+",\"id\":91}");
        host.id=91;
        test(host.replies.size()==(big.size()+maxPart-1)/maxPart);
        for(size_t i=0;i<host.replies.size();++i) {
            test(host.replies[i]==packet(91,true,i+1,host.replies.size(),big.substr(i*maxPart,maxPart)));
        }
        host.expect("remove",longKey);
        host.expect("get",longKey,"",true,true);
        host.call(R"({"id":94,"op":"set","key":"a","data":"left","total":2,"index":1})");
        test(host.replies.empty());
        host.call(R"({"id":94,"op":"set","key":"b","data":"right","total":2,"index":2})");
        host.id=94;
        test(host.replies.size()==1 && host.replies[0]==packet(94,false,1,0,""));
        host.expect("get","a","",true,true);
        host.expect("get","b","",true,true);
        host.expect("backup");
        host.expect("backup");
        host.expect("backup");
        rejects([&]{Store second(root);});
    }
    {
        Host host;
        host.expect("hello","","ready");
        host.expect("get",key,"new");
        host.expect("get",prefix+"beforeSharing.campaign",original);
    }
    for(int i=1;i<=3;++i){
        DB backup;
        backup.open(generation(root,i),SQLITE_OPEN_READONLY);
        test(validate(backup));
        test(Query(backup,"SELECT v FROM records WHERE k='SAVE0011.campaign'").single()=="new");
    }
    const auto path=root/L"Perpetuity.db";
    fs::rename(path,root/L"preserved.db");
    rejects([&]{Store absent(root);});
    test(!fs::exists(path));
    std::ofstream(path)<<"Corrupt file";
    rejects([&]{Store broken(root);});
    test(fs::file_size(path)==12);
    fs::rename(path,root/L"broken.db");
    fs::copy_file(generation(root,1),path);
    Store recovered(root);
    test(recovered.active() && recovered.read(key)=="new");
    // Never cut a Unicode character between packets.
    const string first(3799,'a');
    std::vector<string> pieces;
    answer(9,first+"🦨",[&](auto x){pieces.push_back(x);});
    test(pieces.size()==2 && pieces[0]==packet(9,true,1,2,first) && pieces[1]==packet(9,true,2,2,"🦨"));
}

#include "diagnostics-tests.hpp"
}

int wmain(int argc,wchar_t** argv) {
    try {
        if (argc==2 && std::wstring_view(argv[1])==L"--interrupt") abruptExit();
        if (argc!=1) return 2;
        auto path=runnerRoot()/(L"storage-fixture-"+std::to_wstring(GetCurrentProcessId())+L"-"+std::to_wstring(GetTickCount64()));
        test(fs::create_directory(path));
        exercise(path);
        auto originalChecks=checks;
        checkDiagnostics(path);
        if(path.parent_path()==runnerRoot() && path.filename().native().starts_with(L"storage-fixture-"))
            fs::remove_all(path);
        std::cout<<"PASS "<<originalChecks<<" Perpetuity SQLite checks, VISE ABI, interrupted migration, 1.4 MB value, immutable archives, three backups and recovery\n";
        std::cout<<"PASS Perpetuity diagnostic recorder, abrupt exit, rotation, redaction, load conflicts and disabled bridge\n";
        return 0;
    } catch(const std::exception& e) {
        std::cerr<<e.what()<<'\n';
        return 1;
    }
}
