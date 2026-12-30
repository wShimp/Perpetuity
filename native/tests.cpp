// Offline tests never invoke game code. Fixture bank values are synthetic.
#include "game.hpp"
#include <cassert>
#include <cstdlib>
#include <string>
#include <vector>
#include <bit>
#include <array>

using namespace inperpetuity;
namespace {
int cases=0;
void check(bool ok, const char* name) {
    if (!ok) {
        std::fprintf(stderr,"FAIL %s\n",name);
        std::exit(1);
    }
    ++cases;
}
struct Ledger {
    Sample current{{{17,32},77,88,99,123,7},500};
    bool available=true;
    int reads=0, posts=0;
    int64_t amount=0;
    Submit mode=Submit::submitted;
    bool read(Sample& s) { ++reads; s=current; return available; }
    Submit post(const Actor& owner,int64_t sum) {
        check(owner==current.actor && !posts && sum>0 && current.balance<=ceiling-sum,
              "single bounded post for captured owner");
        ++posts;
        amount=sum;
        return mode;
    }
};

void parserTest() {
    Request req;
    check(parse(R"({"id":1,"amount":250})",req) && req.id==1 && req.amount==250,"Luau request");
    check(parse(" \t{ \"amount\": 1, \"id\":2147483647 } \n",req) && req.id==INT_MAX,"reverse order");
    for (auto s : {"","null","1","{}",R"({"id":1})",R"({"id":-10,"amount":1})",
                   R"({"id":1,"amount":0})",R"({"id":1,"amount":-5})",R"({"id":01,"amount":30})",
                   R"({"id":1,"amount":1.5})",R"({"id":1,"amount":1e3})",R"({"id":1,"amount":2147483648})",
                   R"({"id":1,"amount":"75"})",R"({"id":1,"amount":54,"extra":0})",
                   R"({"id":1,"id":5})",R"({"id":1,"amount":1}[])"})
        check(!parse(s,req),"malformed input");
    char data[160]{};
    Result result{12,Status::paid,1999999,2000000,1};
    check(result.json(data)==R"({"id":12,"status":"paid","before":1999999,"after":2000000,"amount":1})","exact result schema");
}

void sessionTests() {
    for (auto start : {0, 70000, 1'999'999, 2'000'000, 2'000'001}) {
        Ledger b;
        b.current.balance=start;
        Session s;
        check(s.start(b,{4,275},1)==Action::accepted,"accept valid");
        check(s.start(b,{4,275},1)==Action::ignored && s.start(b,{3,275},1)==Action::ignored
              && s.start(b,{5,275},1)==Action::busy,"no concurrent or stale credit");
        auto r=s.advance(b,20);
        if (start>=ceiling) {
            check(r.status==Status::full && !r.amount && r.before==start && r.after==start && !b.posts,"exhausted cap");
        } else {
            check(r.id==0 && b.posts==1 && b.amount==std::min<int64_t>(275,ceiling-start),"clamp to room");
            check(!s.advance(b,119).id && !s.advance(b,120).id,"wait for update");
            b.current.balance+=b.amount;
            r=s.advance(b,220);
            check(r.status==Status::paid && r.amount==b.amount && r.before==start &&
                  r.after==start+b.amount && r.id==4 && !s.frozen,"exact delta");
        }
        check(!s.advance(b,300).id && s.start(b,{4,275},310)==Action::ignored,"no second reply or credit");
    }
    for (int i=0;i<5;++i) {
        Ledger b; Session s;
        if (i==0) b.available=false;
        s.start(b,{1,100},0);
        if (i==1) b.current.actor.ped.lo=9;
        if (i==2) b.current.actor.query=987;
        if (i==3) b.current.balance++;
        const auto r=s.advance(b,i==4?1900:25);
        check(r.status==Status::unavailable && !r.amount && !b.posts,"changed actor/balance or stale before post");
    }
    for (int i=0;i<8;++i) {
        Ledger b; Session s;
        if (i==0) b.mode=Submit::refused;
        if (i==1) b.mode=Submit::fault;
        s.start(b,{1,100},0);
        auto r=s.advance(b,25);
        if (i==0) {
            check(r.status==Status::rejected && !r.amount && !s.frozen,"definite refusal remains queued");
            continue;
        }
        if (i==2) b.current.actor.ped.hi=99;
        if (i==3) b.current.balance+=99;
        if (i==4) b.current.balance+=101;
        if (i==5) b.available=false;
        if (i==6) r=s.advance(b,4000);
        for (uint64_t t=125;t<=2000 && !r.id;t+=100) r=s.advance(b,t);
        check(r.id==1 && r.status==Status::uncertain && !r.amount && s.frozen,"ambiguous result held");
        s.start(b,{2,100},5000);
        check(s.advance(b,5100).status==Status::unavailable && b.posts==1,"no automatic replay after ambiguity");
    }
}

void imageAndPlanTests() {
    vise_target_image_info_v1 i{sizeof(i),game::kStamp,0x100000000ull,game::kImageSize,vise::view("1.0.2.1")};
    check(game::identity(i),"matching metadata");
    i.build=vise::view("1.0.2.2");
    check(!game::identity(i),"unknown build rejected");
    i.build=vise::view("1.0.2.1");
    --i.coff_timestamp;
    check(!game::identity(i),"different timestamp rejected");
    ++i.coff_timestamp; --i.image_size;
    check(!game::identity(i),"different size rejected");
    check(game::storyModel(0x6B13B6B43F959856ULL) && game::storyModel(0xFBF1DAE41545B75DULL)
          && !game::storyModel(0),"story identity filter");
    game::PlanVec plan{};
    plan.capacity=4; plan.count=4; plan.data=plan.inlineBuf;
    check(!game::planMatches(plan,100),"reject empty plan");
    for (int j=0;j<4;++j) {
        auto* entry=plan.inlineBuf+0x38*j;
        entry[0]=1; entry[8]=1; entry[0x30]=1;
        entry[0x20]=static_cast<uint8_t>((j+1)*10);
    }
    check(game::planMatches(plan,100) && !game::planMatches(plan,99) &&
          !game::planMatches(plan,101),"four-tier exact aggregate");
    plan.data[8]=0;
    check(!game::planMatches(plan,100),"unusable entry");
    plan.count=5;
    check(!game::planMatches(plan,100),"overlong plan");
}

struct TestHost {
    vise_event_fn event=nullptr,query=nullptr,watch=nullptr,pointer=nullptr,update=nullptr;
    bool rejectTick=false;
    vise_tick_fn tick=nullptr;
    void* user=nullptr;
    unsigned subscriptions=0;
    int sent=0;
    std::string last;
};

void pluginTest() {
    wchar_t file[MAX_PATH]{};
    check(GetFullPathNameW(L"..\\release\\plugins\\InPerpetuity.asi",MAX_PATH,file,nullptr)!=0,
          "local build output");
    HMODULE module=LoadLibraryExW(file,nullptr,LOAD_LIBRARY_SEARCH_SYSTEM32);
    check(module!=nullptr,"load .asi");
    auto init=std::bit_cast<vise_plugin_entry_fn>(GetProcAddress(module,"vise_plugin_init"));
    auto stop=std::bit_cast<vise_plugin_shutdown_fn>(GetProcAddress(module,"vise_plugin_shutdown"));
    check(init && stop,"expected VISE exports");
    TestHost h;
    vise_host_api_v1 api{};
    api.size=sizeof(api);
    api.abi_major=VISE_ABI_MAJOR; api.abi_minor=VISE_ABI_MINOR;
    api.ctx=&h;
    api.query_capability=[](void*,vise_str_view_t name,int32_t* out) {
        *out=(vise::view(name)=="events" || vise::view(name)=="script_tick")?1:0;
        return VISE_OK;
    };
    api.subscribe_event=[](void* ctx,vise_str_view_t name,vise_event_fn fn,void* user,vise_handle_t* out) {
        auto& m=*static_cast<TestHost*>(ctx);
        if (vise::view(name)=="inperpetuity.slots.query") m.query=fn;
        else if (vise::view(name)=="inperpetuity.wall.watch") m.pointer=fn;
        else if (vise::view(name)=="inperpetuity.pad.watch") m.watch=fn;
        else if (vise::view(name)=="inperpetuity.update.check") m.update=fn;
        else {
        check(vise::view(name)=="inperpetuity.bank.request" || vise::view(name)=="inperpetuity.bank.ping","expected event");
        m.event=fn; m.user=user;
        }
        *out={++m.subscriptions,1};
        return VISE_OK;
    };
    api.unsubscribe_event=[](void* ctx,vise_handle_t) { --static_cast<TestHost*>(ctx)->subscriptions; return VISE_OK; };
    api.register_tick=[](void* ctx,vise_tick_fn fn,void* user,vise_handle_t* out) {
        auto& m=*static_cast<TestHost*>(ctx);
        if(m.rejectTick) return VISE_ERR_UNAVAILABLE;
        m.tick=fn;
        check(user==m.user,"shared plugin state");
        *out={42,1};
        return VISE_OK;
    };
    api.unregister_tick=[](void* ctx,vise_handle_t) { static_cast<TestHost*>(ctx)->tick=nullptr; return VISE_OK; };
    api.emit_event=[](void* ctx,vise_str_view_t name, vise_str_view_t payload,uint32_t flags) {
        auto& m=*static_cast<TestHost*>(ctx);
        if (vise::view(name)=="inperpetuity.slots.current") {m.last=vise::view(payload);return VISE_OK;}
        check(vise::view(name)=="inperpetuity.bank.result" && (flags & VISE_EVENT_EMIT_DEFERRED),"deferred reply");
        ++m.sent;
        m.last=vise::view(payload);
        return VISE_OK;
    };
    vise_plugin_info_v1 info{};
    --api.abi_minor;
    check(init(&api,&info)==VISE_ERR_ABI_MISMATCH,"old SDK rejected");
    ++api.abi_minor;
    h.rejectTick=true;
    check(init(&api,&info)==VISE_ERR_UNAVAILABLE && !h.subscriptions && !h.tick,"init rollback");
    h.rejectTick=false;
    check(init(&api,&info)==VISE_OK && vise::view(info.name)=="InPerpetuity" && vise::view(info.author)=="Perpetuity" && h.subscriptions==6 && h.pointer && h.tick && h.query && h.watch && h.update,"VISE init");
    h.query(nullptr,vise::view("inperpetuity.slots.query"),vise::view("{}"));
    check(!h.last.empty() && h.sent==0,"isolated slot query");
    h.watch(nullptr,vise::view("inperpetuity.pad.watch"),vise::view(R"({"active":true})"));
    check(init(&api,&info)==VISE_ERR_ALREADY_REGISTERED,"duplicate init");
    h.event(h.user,vise::view("inperpetuity.bank.ping"),vise::view("{}"));
    h.tick(h.user,0.016);
    check(h.sent==0,"no ready ping without game");
    auto send=[&]() { h.event(h.user,vise::view(requestName),vise::view(R"({"id":12,"amount":200})")); };
    send();
    check(h.sent==0,"no request reentrancy");
    h.tick(h.user,0.016);
    check(h.sent==1 && h.last==R"({"id":12,"status":"unavailable","before":-1,"after":-1,"amount":0})",
          "no payment on unsupported host");
    send(); h.tick(h.user,0.016);
    check(h.sent==1,"no duplicate delivery");
    stop(&api);
    check(!h.tick && !h.subscriptions,"tick and event cleanup");
    check(init(&api,&info)==VISE_OK,"reload");
    stop(&api);
    check(!h.tick && !h.subscriptions,"reload cleanup");
    FreeLibrary(module);
}
} // namespace

int main() {
    parserTest(); sessionTests(); imageAndPlanTests(); pluginTest();
    std::printf("%d native bank checks passed (simulated, no game started).\n",cases);
}
