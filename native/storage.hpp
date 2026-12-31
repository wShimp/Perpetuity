#pragma once
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <winsqlite/winsqlite3.h>
#pragma comment(lib, "winsqlite3.lib")
#include <array>
#include <atomic>
#include <chrono>
#include <filesystem>
#include <memory>
#include <mutex>
#include <optional>
#include <stdexcept>
#include <string>
#include <string_view>
#include <thread>

namespace saves {
namespace fs=std::filesystem;
using std::string;
using std::string_view;

inline void require(bool ok,const char* why) {
    if (!ok) throw std::runtime_error(why);
}
inline string utf8(std::wstring_view value) {
    const auto length=static_cast<int>(value.size());
    auto n=WideCharToMultiByte(CP_UTF8,WC_ERR_INVALID_CHARS,value.data(),length,nullptr,0,nullptr,nullptr);
    require(n>0,"Path encoding failed");
    string bytes(n,'\0');
    require(WideCharToMultiByte(CP_UTF8,WC_ERR_INVALID_CHARS,value.data(),length,bytes.data(),n,nullptr,nullptr)==n,"Path encoding failed");
    return bytes;
}
inline bool validUtf8(string_view s) {
    return s.empty() || (s.size()<=INT_MAX && s.find('\0')==string_view::npos &&
        MultiByteToWideChar(CP_UTF8,MB_ERR_INVALID_CHARS,s.data(),static_cast<int>(s.size()),nullptr,0)>0);
}
inline bool regular(const fs::path& path,bool directory=false) {
    auto f=GetFileAttributesW(path.c_str());
    if (f==INVALID_FILE_ATTRIBUTES) {
        require(GetLastError()==ERROR_FILE_NOT_FOUND,"Storage path inaccessible");
        return false;
    }
    require(!(f&FILE_ATTRIBUTE_REPARSE_POINT) && !!(f&FILE_ATTRIBUTE_DIRECTORY)==directory,"Unexpected storage path");
    return true;
}
inline void directory(const fs::path& path) {
    if (!regular(path,true)) {
        require(CreateDirectoryW(path.c_str(),nullptr) || GetLastError()==ERROR_ALREADY_EXISTS,"Cannot create storage folder");
        require(regular(path,true),"Storage folder unavailable");
    }
}
inline fs::path location(const fs::path& local,const fs::path& runner) {
    require(local.is_absolute() && runner.is_absolute() && regular(local,true),"Invalid database root");
    // Stable, case-insensitive directory identifier. No script-provided paths.
    auto raw=runner.lexically_normal().native();
    auto count=static_cast<int>(raw.size());
    std::wstring folded(count,L'\0');
    require(LCMapStringEx(LOCALE_NAME_INVARIANT,LCMAP_UPPERCASE,raw.c_str(),count,
            folded.data(),count,nullptr,nullptr,0)==count,"Cannot normalize runner path");
    unsigned long long id=14695981039346656037ULL;
    for (auto ch:folded) id=(id^ch)*1099511628211ULL;
    wchar_t token[17]{};
    swprintf_s(token,L"%016llx",id);
    auto root=local/L"Perpetuity";
    directory(root);
    directory(root/=L"Runners");
    directory(root/=token);
    return root;
}
inline fs::path location(const fs::path& runner) {
    std::wstring local(32768,L'\0');
    auto n=GetEnvironmentVariableW(L"LOCALAPPDATA",local.data(),static_cast<DWORD>(local.size()));
    require(n && n<local.size(),"LOCALAPPDATA missing");
    local.resize(n);
    return location(local,runner);
}
struct Handle {
    HANDLE h=INVALID_HANDLE_VALUE;
    Handle()=default;
    Handle(const Handle&)=delete;
    Handle& operator=(const Handle&)=delete;
    ~Handle(){if (h!=INVALID_HANDLE_VALUE) CloseHandle(h);}
};
struct DB {
    sqlite3* p=nullptr;
    DB()=default;
    DB(const DB&)=delete;
    DB& operator=(const DB&)=delete;
    ~DB(){if(p) sqlite3_close_v2(p);}
    void open(const fs::path& f,int flags) {
        for (auto tail:{L"",L"-wal",L"-shm",L"-journal"}) regular(f.native()+tail);
        require(sqlite3_open_v2(utf8(f.native()).c_str(),&p,flags,nullptr)==SQLITE_OK,"SQLite open failed");
        sqlite3_busy_timeout(p,100);
        sql("PRAGMA trusted_schema=OFF");
    }
    void sql(const char* text) {
        require(sqlite3_exec(p,text,nullptr,nullptr,nullptr)==SQLITE_OK,"SQLite command failed");
    }
};
struct Query {
    sqlite3_stmt* s=nullptr;
    Query(DB& db,const char* sql) {
        require(sqlite3_prepare_v2(db.p,sql,-1,&s,nullptr)==SQLITE_OK,"SQLite prepare failed");
    }
    Query(const Query&)=delete;
    Query& operator=(const Query&)=delete;
    ~Query(){sqlite3_finalize(s);}
    void bind(int col,string_view v) {
        require(v.size()<=INT_MAX && sqlite3_bind_text(s,col,v.empty()?"":v.data(),static_cast<int>(v.size()),SQLITE_TRANSIENT)==SQLITE_OK,"SQLite binding failed");
    }
    bool next() {
        const auto rc=sqlite3_step(s);
        require(rc==SQLITE_DONE || rc==SQLITE_ROW,"SQLite statement failed");
        return rc==SQLITE_ROW;
    }
    string text() const {
        const auto data=sqlite3_column_text(s,0);
        require(data!=nullptr,"Unreadable value");
        return string(reinterpret_cast<const char*>(data),sqlite3_column_bytes(s,0));
    }
    string single() {
        require(next(),"Missing database field");
        auto value=text();
        require(!next(),"Ambiguous database field");
        return value;
    }
};
inline bool validate(DB& db) {
    require(Query(db,"PRAGMA application_id").single()=="1347572784" &&
            Query(db,"PRAGMA user_version").single()=="1","Unknown database format");
    require(Query(db,"PRAGMA quick_check").single()=="ok","Corrupt database");
    auto ready=Query(db,"SELECT active FROM state WHERE id=1").single();
    require(ready=="0" || ready=="1","Invalid migration status");
    if(ready=="1") {
        require(Query(db,"SELECT v FROM records WHERE k='PerpetuitySchema'").single()=="P1n1;","Unsupported data version");
    } else {
        Query partial(db,"SELECT 1 FROM records LIMIT 1");
        require(!partial.next(),"Uncommitted legacy import");
    }
    return ready=="1";
}
inline fs::path generation(const fs::path& root,int i) {
    return root/(L"Backup"+std::to_wstring(i)+L".db");
}
inline void checkpoint(const fs::path& root) {
    auto target=generation(root,1);
    for (int i=1;i<=3;++i) {
        auto file=generation(root,i);
        if (!regular(file)) {target=file;break;}
        if (fs::last_write_time(file)<fs::last_write_time(target)) target=file;
    }
    // Never replace an existing generation until a separate verified file
    // is closed. A crash mid-copy leaves older generations intact.
    auto tmp=root/(L"Pending-"+std::to_wstring(GetCurrentProcessId())+L"-"+std::to_wstring(GetTickCount64())+L".db");
    require(!regular(tmp),"Backup path busy");
    try {
        DB src,dst;
        src.open(root/L"Perpetuity.db",SQLITE_OPEN_READONLY);
        dst.open(tmp,SQLITE_OPEN_READWRITE|SQLITE_OPEN_CREATE);
        auto copy=sqlite3_backup_init(dst.p,"main",src.p,"main");
        require(copy!=nullptr,"Backup unavailable");
        const auto rc=sqlite3_backup_step(copy,-1);
        const auto final=sqlite3_backup_finish(copy);
        require(rc==SQLITE_DONE && final==SQLITE_OK,"Backup interrupted");
        dst.sql("PRAGMA journal_mode=DELETE");
        require(validate(dst),"Backup incomplete");
    } catch (...) {
        DeleteFileW(tmp.c_str());
        throw;
    }
    require(MoveFileExW(tmp.c_str(),target.c_str(),MOVEFILE_REPLACE_EXISTING|MOVEFILE_WRITE_THROUGH)!=0,"Backup rotation failed");
}
class Store {
    fs::path root;
    Handle writer;
    DB db;
    bool ready=false;
    bool dirty=false;
    std::thread worker;
    std::atomic<bool> copying=false;
    std::atomic<bool> failed=false;
    ULONGLONG nextCopy=0;
    void join(){if(worker.joinable()) worker.join();}
    void automatic() noexcept {
        if (GetTickCount64()<nextCopy || copying) return;
        try {
            join();
            nextCopy=GetTickCount64()+15*60*1000;
            copying=true;
            worker=std::thread([this]{
                try {checkpoint(root);} catch (...) {failed=true;}
                copying=false;
            });
        } catch (...) {copying=false;failed=true;}
    }
    void marker() {
        auto mark=root/L"Initialized";
        if (regular(mark)) return;
        Handle file;
        file.h=CreateFileW(mark.c_str(),GENERIC_WRITE,0,nullptr,CREATE_NEW,FILE_ATTRIBUTE_NORMAL,nullptr);
        require(file.h!=INVALID_HANDLE_VALUE,"Cannot create recovery marker");
    }
    static bool campaign(string_view k){
        return k.size()==17 && k.substr(8)==".campaign" && (k.starts_with("SAVE")||k.starts_with("SARC"))
            && k.substr(4,4).find_first_not_of("0123456789")==string_view::npos;
    }
    void changed() {
        if (!sqlite3_changes(db.p)) return;
        if (editing()) dirty=true;
        else automatic();
    }
public:
    explicit Store(fs::path folder):root(std::move(folder)) {
        const auto path=root/L"Perpetuity.db";
        const auto guard=root/L"Writer.lock";
        regular(guard);
        writer.h=CreateFileW(guard.c_str(),GENERIC_READ|GENERIC_WRITE,0,nullptr,OPEN_ALWAYS,FILE_ATTRIBUTE_NORMAL,nullptr);
        require(writer.h!=INVALID_HANDLE_VALUE,"Storage already in use or inaccessible");
        bool existing=regular(path);
        bool prior=regular(root/L"Initialized");
        for(int i=1;i<=3;i++) prior=regular(generation(root,i)) || prior;
        require(existing || !prior,"Database missing. Recover a backup.");
        if (existing) require(fs::file_size(path)>0,"Database empty. Recover a backup.");
        db.open(path,SQLITE_OPEN_READWRITE|(existing?0:SQLITE_OPEN_CREATE));
        if (!existing) {
            db.sql("BEGIN IMMEDIATE;PRAGMA application_id=1347572784;PRAGMA user_version=1;"
                "CREATE TABLE state(id INTEGER PRIMARY KEY CHECK(id=1),active INTEGER NOT NULL CHECK(active IN (0,1)));"
                "INSERT INTO state VALUES(1,0);"
                "CREATE TABLE records(k TEXT PRIMARY KEY NOT NULL,v TEXT NOT NULL) WITHOUT ROWID;COMMIT");
        }
        ready=validate(db);
        require(ready || !prior,"Incomplete database. Recover a backup.");
        db.sql("PRAGMA journal_mode=WAL;PRAGMA synchronous=FULL");
        if (ready) marker();
    }
    ~Store(){join();}
    bool backupFailed(){return failed.exchange(false);}
    bool active() const{return ready;}
    bool editing() const{return !sqlite3_get_autocommit(db.p);}
    void begin(){
        require(!editing(),"Transaction already open");
        db.sql("BEGIN IMMEDIATE");
        dirty=false;
    }
    void abort() {
        if (editing()) db.sql("ROLLBACK");
    }
    void commit() {
        require(editing(),"No transaction");
        if (!ready) {
            require(read("PerpetuitySchema")=="P1n1;","Import incomplete");
            db.sql("UPDATE state SET active=1 WHERE id=1");
        }
        db.sql("COMMIT");
        if (!ready) {ready=true;marker();}
        if (dirty) automatic();
    }
    void backup(){
        require(ready && !editing(),"Backup requires committed data");
        join();
        checkpoint(root);
        nextCopy=GetTickCount64()+15*60*1000;
    }
    std::optional<string> read(string_view k) {
        Query q(db,"SELECT v FROM records WHERE k=?");
        q.bind(1,k);
        if (!q.next()) {
            if (ready && campaign(k)) {
                const string base(k.substr(0,8));
                Query orphan(db,"SELECT 1 FROM records WHERE k>=? AND k<? LIMIT 1");
                orphan.bind(1,base+".");orphan.bind(2,base+"/");
                require(!orphan.next(),"Missing campaign with surviving records. Recover a backup.");
            }
            return std::nullopt;
        }
        auto v=q.text();
        require(validUtf8(v),"Unreadable text");
        return v;
    }
    string keys(bool campaigns) {
        Query q(db,campaigns?
            "SELECT k FROM records WHERE k GLOB 'SAVE[0-9][0-9][0-9][0-9].campaign' "
            "OR k GLOB 'SARC[0-9][0-9][0-9][0-9].campaign' ORDER BY k":
            "SELECT k FROM records ORDER BY k");
        string keys;
        while (q.next()) {
            if (!keys.empty()) keys+='\n';
            keys+=q.text();
        }
        return keys;
    }
    void archive(string_view prefix) {
        require(editing() && ready,"Archive requires transaction");
        require(prefix.size()==9 && prefix.back()=='.' && (prefix.starts_with("SAVE")||prefix.starts_with("SARC")) &&
                prefix.substr(4,4).find_first_not_of("0123456789")==string_view::npos,"Invalid campaign prefix");
        const string base(prefix),dst=base+"beforeSharing.";
        require(read(base+"campaign").has_value(),"No source campaign");
        Query check(db,"SELECT 1 FROM records WHERE k>=? AND k<? LIMIT 1");
        check.bind(1,dst);check.bind(2,base+"beforeSharing/");
        require(!check.next(),"Archive exists");
        Query copy(db,"INSERT INTO records(k,v) SELECT ?1 || substr(k,10),v FROM records WHERE k>=?2 AND k<?3");
        copy.bind(1,dst);copy.bind(2,prefix);copy.bind(3,base.substr(0,8)+"/");
        require(!copy.next() && sqlite3_changes(db.p)>0,"Archive failed");
        changed();
    }
    void writable(string_view k) const {
        require(!ready || (k!="PerpetuitySchema" && k.find(".beforeSharing.")==string_view::npos),"Protected record");
        require(ready||editing(),"Import required");
    }
    void set(string_view k,string_view v) {
        writable(k);
        // Skip identical writes without rewiring pages or advancing the WAL.
        Query q(db,"INSERT OR REPLACE INTO records(k,v) SELECT ?1,?2 "
                   "WHERE NOT EXISTS(SELECT 1 FROM records WHERE k=?1 AND v=?2)");
        q.bind(1,k);q.bind(2,v);
        require(!q.next(),"Unexpected result");
        changed();
    }
    void remove(string_view k){
        writable(k);
        require(!campaign(k) && k!="PerpetuitySharing1" && k!="PerpetuityTagCounter1","Protected record");
        Query q(db,"DELETE FROM records WHERE k=?");
        q.bind(1,k);
        require(!q.next(),"Unexpected result");
        changed();
    }
};
} // namespace saves
