// Uses the existing mock VISE Host and a real, locally compiled plugin.
[[noreturn]] void abruptExit() {
    std::wstring local(32768,L'\0');
    auto n=GetEnvironmentVariableW(L"LOCALAPPDATA",local.data(),static_cast<DWORD>(local.size()));
    test(n && n<local.size());
    local.resize(n);
    const fs::path path(local);
    test(path.parent_path().parent_path()==runnerRoot() && path.filename()==L"diagnostic-test"
        && path.parent_path().filename().native().starts_with(L"storage-fixture-"));
    Host host(true);
    host.expect("hello","","new");
    host.record(R"({"code":1})");
    host.record(R"({"code":31})"); // Only the native shutdown callback can report 31.
    host.record(R"({"code":6,"message":"Private NPC text"})");
    host.put("SARC0001.campaign","Test player",false);
    host.expect("abort");
    host.expect("begin");
    host.put("SARC0001.campaign","Never commit this");
    host.record(R"({"code":1100048})"); // Unpaired location.
    host.record(R"({"code":4})");
    host.record(R"({"code":1100042})");
    host.record(R"({"code":1100043})"); // Only one frame per error.
    host.record(R"({"code":21})");
    std::_Exit(77); // No stack unwinding or plugin shutdown notification.
}

string readLog(const fs::path& file) {
    std::ifstream input(file,std::ios::binary);
    test(input.good());
    return {std::istreambuf_iterator<char>(input),std::istreambuf_iterator<char>()};
}

// Independent validation of the exporter's fixed-width format. Do not assume
// file order is chronological once the writer wraps.
std::vector<unsigned> events(const fs::path& file) {
    const auto bytes=readLog(file);
    test(bytes.starts_with("PPT1 0.7.4\n") && bytes.size()<=1803 && (bytes.size()-11)%28==0);
    std::vector<std::pair<unsigned,unsigned>> parsed;
    for (size_t i=11;i<bytes.size();i+=28) {
        const auto row=bytes.substr(i,28);
        test(row[10]==' ' && row[24]==' ' && row[27]=='\n');
        const bool source=row[11]=='S';
        for (size_t j=0;j<27;++j) if(j!=10 && j!=24 && !(source && j>=11 && j<24))
            test(row[j]>='0' && row[j]<='9');
        if (source) {
            test(row.substr(25,2)=="38" && (row.substr(11,13)=="S01-L00042---" || row.substr(11,13)=="S11-L99999---"));
        } else {
            const auto time=std::stoull(row.substr(11,13));
            test(time>=1000000000000ULL && time<=diagnostics::utcMs()+1000);
        }
        parsed.emplace_back(std::stoul(row.substr(0,10)),std::stoul(row.substr(25,2)));
    }
    std::sort(parsed.begin(),parsed.end());
    test(!parsed.empty() && parsed[0].first==1 && parsed[0].second==30);
    std::vector<unsigned> result;
    for (const auto& entry:parsed) {
        if (result.size()>1) test(entry.first==parsed[result.size()-1].first+1);
        if (entry.second==38) test(!result.empty() && (result.back()==4 || result.back()==5));
        result.push_back(entry.second);
    }
    return result;
}

void checkDiagnostics(const fs::path& path) {
    using namespace diagnostics;
    test(parse(R"({"code":1})")==1 && parse(" { \"code\" : 28 }\n")==28);
    for (auto message:{"","{}","null","{\"code\":0}","{\"code\":01}","{\"code\":-1}","{\"code\":+1}",
        "{\"code\":1e1}","{\"code\":1.0}","{\"code\":29}","{\"code\":31}","{\"code\":\"4\"}",
        "{\"code\":8,\"code\":1}","{\"code\":3}x","{\"code\":9999999999999999999999999}"})
        test(!parse(message));
    test(!parse(string(50000,'x')));
    test(parse(R"({"code":1100001})")==1100001 && parse(R"({"code":2199999})")==2199999);
    for (auto n:{38,1000000,1099999,1100000,1200000,2100000,2200000,2200001})
        test(!parse("{\"code\":"+std::to_string(n)+"}"));
    test(!recognized("PPT1 fake!\n",11));
    test(!recognized("PPT1 1.1.1\n0000000001 1767225600000 31\n",39));
    test(recognized("PPT1 0.7.10\n0000000001 1767225600000 30\n01",42));

    auto local=path/L"diagnostic-test";
    test(fs::create_directory(local) && SetEnvironmentVariableW(L"LOCALAPPDATA",local.c_str()));
    const auto root=location(runnerRoot().parent_path()/L"release");
    const auto current=root/currentFile,previous=root/previousFile,older=root/olderFile;

    // The child can only touch a root inside this fixture. Observe the
    // persisted timeline from another process after the child's early exit.
    const auto application=runnerRoot()/L"storage-tests.exe";
    auto command=L"\""+application.native()+L"\" --interrupt";
    STARTUPINFOW start{};
    start.cb=sizeof(start);
    PROCESS_INFORMATION child{};
    test(CreateProcessW(application.c_str(),command.data(),nullptr,nullptr,FALSE,CREATE_NO_WINDOW,
        nullptr,nullptr,&start,&child)!=FALSE);
    CloseHandle(child.hThread);
    Handle process;
    process.h=child.hProcess;
    DWORD code=0;
    test(WaitForSingleObject(process.h,15000)==WAIT_OBJECT_0 && GetExitCodeProcess(process.h,&code) && code==77);
    test(events(current)==std::vector<unsigned>{30,32,1,33,35,4,38,21});
    test(readLog(current).find("0000000007 S01-L00042--- 38\n")!=string::npos);
    test(!fs::exists(previous) && !fs::exists(older));
    {
        Host host(true);
        host.expect("hello","","new");
        host.expect("get","SARC0001.campaign","",true,true);
        host.record("  {\"code\" : 2} ");
        host.record("{\"code\":4,\"path\":\"Private street\"}");
        host.expect("begin");
        host.put("PerpetuitySchema","P1n1;");
        host.put("SAVE0002.campaign","Private player text");
        host.record(R"({"code":5})");
        host.record(R"({"code":2199999})");
        host.record(R"({"code":4})");
        host.expect("commit");
        host.record(R"({"code":1100042})"); // Interleaved commit cancels the association.
        Recorder blocked;
        test(!blocked.start(root));
        test(events(current)==std::vector<unsigned>{30,32,2,5,38,4,36});
        test(events(previous)==std::vector<unsigned>{30,32,1,33,35,4,38,21});
        test(!fs::exists(older));
    }
    test(events(current)==std::vector<unsigned>{30,32,2,5,38,4,36,31});
    {
        Host host; // Only the original storage channel is available.
        host.expect("hello","","ready");
        host.expect("get","SAVE0002.campaign","Private player text");
    }
    test(events(current)==std::vector<unsigned>{30,37,32,31});
    test(events(previous)==std::vector<unsigned>{30,32,2,5,38,4,36,31});
    test(events(older)==std::vector<unsigned>{30,32,1,33,35,4,38,21});
    {
        Host host(true);
        for (int pass=0;pass<3;++pass) {
            if (pass) Sleep(275);
            for (int i=1;i<=28;++i) host.record("{\"code\":"+std::to_string(i)+"}");
        }
    }
    const auto wrapped=events(current);
    test(wrapped.size()==64 && wrapped.back()==31 && wrapped[62]==27);
    test(events(previous)==std::vector<unsigned>{30,37,32,31});
    test(events(older)==std::vector<unsigned>{30,32,2,5,38,4,36,31});
    // An occupied diagnostic filename or a link must only disable diagnostics.
    auto held=root/L"sentinel.txt";
    fs::rename(current,held);
    fs::create_hard_link(held,current);
    {
        Host host(true);
        test(!host.observe);
        host.expect("hello","","ready");
        host.expect("get","SAVE0002.campaign","Private player text");
    }
    test(events(held)==wrapped && fs::equivalent(current,held));
    fs::remove(current);
    std::ofstream(current)<<"Unrelated data";
    {
        Host host(true);
        test(!host.observe);
        host.expect("hello","","ready");
    }
    test(readLog(current)=="Unrelated data");
    test(events(previous)==std::vector<unsigned>{30,37,32,31});
    test(events(older)==std::vector<unsigned>{30,32,2,5,38,4,36,31});
}
