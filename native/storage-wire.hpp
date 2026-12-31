#pragma once
#include "storage.hpp"
#include "people-order.hpp"
#include <algorithm>
#include <charconv>
#include <fstream>
#include <vector>

namespace saves {
constexpr string_view requestEvent="inperpetuity.db.request";
constexpr string_view responseEvent="inperpetuity.db.reply";
constexpr size_t maxPart=3800;
struct Request {
    uint64_t id=0;
    string op,key,data;
    unsigned index=1,total=1;
};

// VISE serializes a flat object with integer fields and UTF-8 strings.
// Its writer escapes controls as \u00xx or named escapes.
class Reader {
    string_view s;
    void space(){
        while (!s.empty() && string_view(" \t\n\r").find(s.front())!=string_view::npos)
            s.remove_prefix(1);
    }
    bool eat(char c){
        space();
        if (s.empty() || s.front()!=c) return false;
        s.remove_prefix(1);
        return true;
    }
    template<typename T> T number(){
        space();
        T result{};
        require(!s.empty() && s.front()>='1' && s.front()<='9',"Positive integer required");
        auto [stop,ec]=std::from_chars(s.data(),s.data()+s.size(),result);
        require(ec==std::errc{},"Invalid number");
        s.remove_prefix(stop-s.data());
        return result;
    }
public:
    explicit Reader(string_view input):s(input){}
    string quoted(){
        require(eat('"'),"Expected string");
        string out;
        while(!s.empty()){
            auto c=s.front();s.remove_prefix(1);
            require(static_cast<unsigned char>(c)>=32,"Unescaped control");
            if (c=='"') {
                require(validUtf8(out),"Invalid UTF-8");
                return out;
            }
            if(c=='\\'){
                require(!s.empty(),"Incomplete escape");
                c=s.front();s.remove_prefix(1);
                switch(c) {
                case '"':case '\\':case '/':break;
                case 'n':c='\n';break;
                case 'r':c='\r';break;
                case 'b':c='\b';break;
                case 'f':c='\f';break;
                case 't':c='\t';break;
                case 'u':{
                    require(s.size()>=4,"Incomplete unicode escape");
                    unsigned n=0;
                    const auto [end,ec]=std::from_chars(s.data(),s.data()+4,n,16);
                    require(ec==std::errc{} && end==s.data()+4 && n>0 && n<128,"Unsupported escape");
                    c=static_cast<char>(n);s.remove_prefix(4);
                    break;
                }
                default:throw std::runtime_error("Unknown escape");
                }
            }
            out+=c;
        }
        throw std::runtime_error("Unterminated string");
    }
    void parse(Request& r){
        require(s.size()<=32768 && eat('{'),"Invalid request");
        unsigned seen=0;
        do {
            auto name=quoted();
            require(eat(':'),"Expected field");
            unsigned field=0;
            if(name=="id"){field=1;r.id=number<uint64_t>();}
            else if(name=="op"){field=2;r.op=quoted();}
            else if(name=="key"){field=4;r.key=quoted();}
            else if(name=="index"){field=8;r.index=number<unsigned>();}
            else if(name=="total"){field=16;r.total=number<unsigned>();}
            else if(name=="data"){field=32;r.data=quoted();}
            require(field && !(field&seen),"Invalid field");
            seen|=field;
        } while(eat(','));
        require(eat('}'),"Expected object end");
        space();
        require(s.empty() && (seen&3)==3 && r.id<=9007199254740991ULL,"Malformed request");
        require(r.key.size()<=256 && r.data.size()<=maxPart,"Packet too large");
        for(unsigned char c:r.key) require(c>=32 && c!=127,"Invalid key");
        if (r.op=="set" || r.op=="get" || r.op=="remove") require(!r.key.empty(),"Missing key");
        require(r.index<=r.total && r.total<=65536,"Invalid chunk count");
        if (r.op=="orderRows") require((seen&32) && r.index==1 && r.total==1,"Invalid order packet");
        else if (r.op=="set") require((seen&32)!=0,"Missing value");
        else require(r.index==1 && r.total==1 && r.data.empty(),"Unexpected data");
    }
};

inline string json(string_view value) {
    constexpr char hex[]="0123456789abcdef";
    string result="\"";
    for (unsigned char ch:value) {
        if (ch<32) {
            result+="\\u00";
            result+=hex[ch>>4];
            result+=hex[ch&15];
        } else {
            if (ch=='"' || ch=='\\') result+='\\';
            result+=static_cast<char>(ch);
        }
    }
    result+='"';
    return result;
}
inline string packet(uint64_t id,bool ok,size_t index,size_t total,string_view data) {
    return "{\"id\":"+std::to_string(id)+",\"ok\":"+(ok?"true":"false")+
        ",\"index\":"+std::to_string(index)+",\"total\":"+std::to_string(total)+",\"data\":"+json(data)+"}";
}
template<class Sink> void answer(uint64_t id,const std::optional<string>& value,Sink send) {
    if(!value){send(packet(id,true,1,0,""));return;}
    require(validUtf8(*value),"Invalid response");
    string_view remaining=*value;
    std::vector<string_view> parts;
    do {
        size_t end=std::min(maxPart,remaining.size());
        while (end<remaining.size() && (remaining[end]&0xc0)==0x80) --end;
        parts.push_back(remaining.substr(0,end));
        remaining.remove_prefix(end);
    } while(!remaining.empty());
    for (size_t i=0;i<parts.size();++i) send(packet(id,true,i+1,parts.size(),parts[i]));
}
inline fs::path runnerRoot(){
    // A host can load VISE under a different name. Resolve from this
    // plugin in that case, not the launcher or the process working folder.
    HMODULE core=GetModuleHandleW(L"vise_core.dll");
    HMODULE moduleHandle=core;
    static constexpr wchar_t anchor[]=L"PerpetuityStorage";
    if (!core) require(GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS|
        GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,anchor,&moduleHandle)!=0,"Plugin location unavailable");
    std::wstring module(32768,L'\0');
    auto n=GetModuleFileNameW(moduleHandle,module.data(),static_cast<DWORD>(module.size()));
    require(n && n<module.size(),"Runner path missing");
    module.resize(n);
    auto folder=fs::path(module).parent_path();
    if (!core && _wcsicmp(folder.filename().c_str(),L"plugins")==0) folder=folder.parent_path();
    return folder;
}
inline bool legacyPresent(const fs::path& runner) {
    auto dir=runner/L"scripts";
    if(!regular(dir,true)) return false;
    dir/=L".data";
    if(!regular(dir,true)) return false;
    const auto path=dir/L"InPerpetuity.json";
    if (!regular(path)) return false;
    const auto length=fs::file_size(path);
    if (length<2 || length>64) return true;
    std::ifstream file(path,std::ios::binary);
    string text(length,'\0');
    require(file.read(text.data(),static_cast<std::streamsize>(length)).good() &&
            file.peek()==std::char_traits<char>::eof() && !file.bad(),"Legacy store changed or unreadable");
    std::erase_if(text,[](char c){return c==' ' || c=='\t' || c=='\n' || c=='\r';});
    return text!="{}";
}

class Session {
    Store store;
    PeopleOrder people;
    fs::path runner;
    Request partial;
    bool failed=false;
    uint64_t last=0;
public:
    Session(fs::path folder,fs::path base):store(std::move(folder)),runner(std::move(base)){}
    bool backupFailed(){return store.backupFailed();}
    void cancel(){
        partial={};
        if (store.editing()) {
            failed=true;
            store.abort();
        }
    }
    template<class Sink> void handle(const Request& r,Sink send){
        // VISE has no authenticated sender. This guards against delayed
        // messages and duplicate packets, not hostile in-process code.
        if (r.op!="hello" && !(partial.id && r.op=="set" && r.id==partial.id))
            require(r.id>last,"Stale storage request");
        last=r.id;
        std::optional<string> data=string{};
        if(r.op=="hello" || r.op=="abort") {
            cancel();
            failed=false;
            if (r.op=="hello"){
                people.reset();
                data=store.active()?"ready":(legacyPresent(runner)?"legacy":"new");
                if(r.key=="order1") *data+="+order1";
            }
        } else {
            require(!failed,"Reset required after failed transaction");
            if (partial.id) {
                require(r.op=="set" && partial.id==r.id && partial.index+1==r.index &&
                    r.total==partial.total && r.key==partial.key,"Interrupted write");
            }
            if(r.op=="keys") data=store.keys(r.key=="campaigns");
            else if(r.op=="orderStart") people.reset(true);
            else if(r.op=="orderRows") people.add(r.data);
            else if(r.op=="orderFinish") people.finish();
            else if(r.op=="orderPage") data=people.page(r.key);
            else if(r.op=="orderClear") people.reset();
            else if(r.op=="archive") store.archive(r.key);
            else if(r.op=="get") data=store.read(r.key);
            else if(r.op=="set") {
                if(r.index==1) partial=r;
                else {
                    require(partial.id==r.id,"Missing chunk");
                    partial.data+=r.data;
                    ++partial.index;
                }
                if(r.index<r.total) return;
                store.set(partial.key,partial.data);
                partial={};
            }
            else if(r.op=="remove") store.remove(r.key);
            else if(r.op=="begin") store.begin();
            else if(r.op=="commit") store.commit();
            else if(r.op=="backup") store.backup();
            else throw std::runtime_error("Unknown request");
        }
        answer(r.id,data,send);
    }
};
} // namespace saves
