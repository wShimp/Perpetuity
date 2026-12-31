#pragma once
#include "storage.hpp"
#include <algorithm>
#include <charconv>
#include <future>
#include <vector>

namespace saves {
// Temporary, per-session sort. Never read from the database on the worker.
// Only the resulting ID sequence survives completion. The caller sends
// already-localised keys in journal order, so ties preserve recency.
class PeopleOrder {
    using Row=std::pair<string,uint64_t>;
    using IDs=std::vector<uint64_t>;
    std::vector<Row> rows;
    std::future<IDs> pending;
    IDs sorted;
    bool collecting=false,complete=false;
    static uint64_t number(string_view s){
        uint64_t value{};
        auto parsed=std::from_chars(s.data(),s.data()+s.size(),value);
        require(parsed.ec==std::errc{} && parsed.ptr==s.data()+s.size() && value<=9007199254740991ULL,"Invalid People number");
        return value;
    }
public:
    void reset(bool start=false){
        // A worker owns its entire input. A changed filter discards its
        // result, and unloading always joins before the DLL is released.
        pending={};
        std::vector<Row>().swap(rows);
        IDs().swap(sorted);
        collecting=start;
        complete=false;
    }
    void add(string_view text){
        require(collecting,"People order not open");
        while(!text.empty()){
            const auto colon=text.find(':');
            require(colon!=string_view::npos,"Missing name length");
            const auto length=number(text.substr(0,colon));
            text.remove_prefix(colon+1);
            require(length<=256 && length<text.size(),"Invalid sort field");
            const auto label=text.substr(0,static_cast<size_t>(length));
            text.remove_prefix(static_cast<size_t>(length));
            const auto end=text.find(';');
            require(end!=string_view::npos,"Missing identity");
            const auto uid=number(text.substr(0,end));
            require(uid && validUtf8(label),"Invalid People identity");
            rows.emplace_back(string(label),uid);
            text.remove_prefix(end+1);
        }
    }
    void finish(){
        require(collecting,"People order not open");
        collecting=false;
        pending=std::async(std::launch::async,[input=std::move(rows)]() mutable {
            std::stable_sort(input.begin(),input.end(),[](const Row& a,const Row& b){return a.first<b.first;});
            IDs ids;
            ids.reserve(input.size());
            for(const auto& item:input) ids.push_back(item.second);
            return ids;
        });
    }
    string page(string_view first){
        if(!complete){
            require(pending.valid(),"People order not started");
            if(pending.wait_for(std::chrono::seconds(0))!=std::future_status::ready) return "pending";
            sorted=pending.get();
            complete=true;
        }
        auto offset=number(first);
        require(offset>0,"Invalid offset");
        string result=std::to_string(sorted.size());
        for(auto i=offset-1;i<sorted.size() && i<offset-1+96;++i){
            result+=' ';
            result+=std::to_string(sorted[static_cast<size_t>(i)]);
        }
        return result;
    }
};
} // namespace saves
