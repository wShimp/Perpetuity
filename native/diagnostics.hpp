#pragma once
#include "storage.hpp"
#include <charconv>
#include <cstdio>

namespace diagnostics {
using namespace saves;
constexpr string_view event="inperpetuity.diagnostics";
constexpr string_view header="PPT1 0.7.2\n";
constexpr auto version=header.substr(5,header.size()-6);
constexpr size_t recordSize=28;
constexpr unsigned capacity=64;
constexpr auto currentFile=L"Diagnostics-Current.log";
constexpr auto previousFile=L"Diagnostics-Previous.log";
constexpr auto olderFile=L"Diagnostics-Older.log";

// Script event numbers 1..28 are fixed by the runtime. For one source
// location the script sends 1000000 + module * 100000 + line. Never log
// payloads, campaign IDs, filenames, native arguments or free text.
enum Code : unsigned {
    started=30, unloaded, handshake, storageError, backupError, aborted, committed, noBridge
};
inline unsigned parse(string_view payload) noexcept {
    if (payload.empty() || payload.size()>48) return 0;
    auto space=[&] {
        auto first=payload.find_first_not_of(" \t\n\r");
        payload.remove_prefix(first==string_view::npos ? payload.size() : first);
    };
    auto eat=[&](string_view part) {
        if (!payload.starts_with(part)) return false;
        payload.remove_prefix(part.size());
        space();
        return true;
    };
    space();
    if (!eat("{") || !eat("\"code\"") || !eat(":") || payload.empty() || payload.front()=='0') return 0;
    unsigned code{};
    auto [stop,ec]=std::from_chars(payload.data(),payload.data()+payload.size(),code);
    if (ec!=std::errc{} || code==0) return 0;
    if (code>28 && (code<1100001 || code>2199999 || code%100000==0)) return 0;
    payload.remove_prefix(stop-payload.data());
    space();
    return eat("}") && payload.empty() ? code : 0;
}

// Recognize earlier PPT1 versions too. A partial last record after a
// shutdown is fine. A complete first record must be the pinned start.
inline bool recognized(string_view bytes,uint32_t size) noexcept {
    if (!bytes.starts_with("PPT1 ")) return false;
    size_t pos=5;
    for (unsigned i=0;i<3;++i) {
        const auto end=bytes.find_first_not_of("0123456789",pos);
        if (end==string_view::npos || end<=pos || end-pos>3 || bytes[end]!=(i==2?'\n':'.')) return false;
        pos=end+1;
    }
    if (size<pos || size-pos>capacity*recordSize) return false;
    if (size-pos<recordSize) return true;
    auto first=bytes.substr(pos,recordSize);
    return first.starts_with("0000000001 ") && first.ends_with(" 30\n")
        && first.substr(11,13).find_first_not_of("0123456789")==string_view::npos;
}

// Refuse unrelated files, links, or another live writer. The sharing mode
// conflicts with the writer's GENERIC_WRITE access for its entire lifetime.
inline bool ours(const fs::path& path) {
    if (!regular(path)) return false;
    Handle file;
    file.h=CreateFileW(path.c_str(),GENERIC_READ,FILE_SHARE_READ,nullptr,OPEN_EXISTING,
        FILE_FLAG_OPEN_REPARSE_POINT,nullptr);
    BY_HANDLE_FILE_INFORMATION info{};
    char bytes[32+recordSize]{};
    DWORD read=0;
    require(file.h!=INVALID_HANDLE_VALUE && GetFileInformationByHandle(file.h,&info)
        && !(info.dwFileAttributes&FILE_ATTRIBUTE_REPARSE_POINT) && info.nNumberOfLinks==1
        && info.nFileSizeHigh==0 && ReadFile(file.h,bytes,sizeof(bytes),&read,nullptr)
        && recognized(string_view(bytes,read),info.nFileSizeLow),
        "Diagnostics unavailable");
    return true;
}

inline ULONGLONG utcMs() noexcept {
    FILETIME time;
    GetSystemTimeAsFileTime(&time);
    ULARGE_INTEGER n{};
    n.LowPart=time.dwLowDateTime;
    n.HighPart=time.dwHighDateTime;
    return n.QuadPart/10000ULL-11644473600000ULL;
}

// No hooks, crash callbacks or worker threads. Each event goes directly
// to the OS cache. An abrupt process exit leaves the last complete records.
// Never wait for a physical flush in a frame or during exception handling.
class Recorder {
    Handle file;
    unsigned sequence=0;
    ULONGLONG sourceUntil=0;
    bool disabled=false;
    std::array<ULONGLONG,noBridge+1> next{};
    bool write(const char* data,DWORD size) noexcept {
        DWORD wrote=0;
        if (WriteFile(file.h,data,size,&wrote,nullptr) && wrote==size) return true;
        disabled=true;
        return false;
    }
    void append(const char* buffer,int length) noexcept {
        // Sequence 1 pins the session start. The rest of the file is a ring.
        auto index=sequence ? 1+(sequence-1)%(capacity-1) : 0;
        LARGE_INTEGER pos{};
        pos.QuadPart=header.size()+index*recordSize;
        if (length!=recordSize || !SetFilePointerEx(file.h,pos,nullptr,FILE_BEGIN)) {
            disabled=true;
            return;
        }
        if (write(buffer,static_cast<DWORD>(recordSize))) ++sequence;
    }
    void add(unsigned code) noexcept {
        if (disabled || file.h==INVALID_HANDLE_VALUE || sequence==UINT_MAX) return;
        auto now=GetTickCount64();
        auto pending=sourceUntil;
        sourceUntil=0;
        char buffer[recordSize+1]{};
        // Only an immediately adjacent source after an actual recorded
        // script or HUD fault. A throttled fault cannot reuse another slot.
        if (code>=1100001 && code<=2199999 && code%100000!=0 && now<pending) {
            auto width=sprintf_s(buffer,"%010u S%02u-L%05u--- 38\n",sequence+1,code/100000-10,code%100000);
            append(buffer,width);
            return;
        }
        if (!code || code>noBridge || now<next[code]) return;
        // Keep rare failures visible when saves, hitches or bad scripts loop.
        auto interval=code==committed ? 15000 : code==28 ? 10000 :
            (code==storageError || code==backupError || code==8 || code==9) ? 3000 : 250;
        next[code]=now+interval;
        auto utc=utcMs();
        if (utc<1000000000000ULL || utc>9999999999999ULL) {disabled=true;return;}
        auto width=sprintf_s(buffer,"%010u %013llu %02u\n",sequence+1,utc,code);
        append(buffer,width);
        if (!disabled && (code==4 || code==5)) sourceUntil=now+1000;
    }
public:
    bool start(const fs::path& root) noexcept {
        if (file.h!=INVALID_HANDLE_VALUE || disabled) return false;
        try {
            // Serialize the short ownership check and rotation. A concurrent
            // second loader must leave the first process's session intact.
            Handle rotation;
            auto name=L"Local\\Perpetuity-Diagnostics-"+root.filename().native();
            SetLastError(ERROR_SUCCESS);
            auto lock=CreateMutexW(nullptr,FALSE,name.c_str());
            if (!lock) return false;
            auto existing=GetLastError()==ERROR_ALREADY_EXISTS;
            rotation.h=lock;
            if (existing) return false;
            auto current=root/currentFile;
            auto previous=root/previousFile;
            auto older=root/olderFile;
            if (ours(current)) {
                if (ours(previous)) {
                    ours(older);
                    if (!MoveFileExW(previous.c_str(),older.c_str(),MOVEFILE_REPLACE_EXISTING)) return false;
                }
                if (!MoveFileExW(current.c_str(),previous.c_str(),MOVEFILE_REPLACE_EXISTING)) return false;
            }
            file.h=CreateFileW(current.c_str(),GENERIC_WRITE,FILE_SHARE_READ,nullptr,CREATE_NEW,
                FILE_ATTRIBUTE_NORMAL|FILE_FLAG_OPEN_REPARSE_POINT,nullptr);
            if (file.h==INVALID_HANDLE_VALUE || !write(header.data(),static_cast<DWORD>(header.size()))) return false;
            add(started);
            return !disabled && sequence==1;
        } catch(...) {return false;}
    }
    void note(Code code) noexcept {add(code);}
    void script(string_view payload) noexcept {add(parse(payload));}
};
} // namespace diagnostics
