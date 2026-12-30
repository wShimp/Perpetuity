#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include "slots.hpp"
#include "cross.hpp"
#include "wall-pointer.hpp"
using inperpetuity::CrossReader;
using inperpetuity::PadMode;
using inperpetuity::Sticks;
static_assert(Sticks::axis(32767,0,65535)==0 && Sticks::axis(32768,0,65535)==0);
static_assert(Sticks::axis(0,0,65535)==-1000 && Sticks::axis(65535,0,65535)==1000);
static_assert(Sticks::axis(0,2,2)==0 && Sticks::axis(9,10,255)==-1000);
static_assert([] {
    JOYCAPSW caps{};
    caps.wXmax=caps.wYmax=caps.wRmax=65535;
    JOYINFOEX state{};
    state.dwXpos=state.dwRpos=65535;
    if (Sticks::read(state,caps)!=Sticks{1000,1000,0,true}) return false;
    caps.wCaps=JOYCAPS_HASR;
    return Sticks::read(state,caps)==Sticks{1000,1000,-1000,true};
}());
static_assert(wallpointer::centered({800,450},{0,0,1600,900}));
static_assert(!wallpointer::centered({832,450},{0,0,1600,900}));
static_assert([] {
    wallpointer::Source mux{};
    return mux.choose(true,true,true,100)==1 && mux.choose(false,true,false,105)==0
        && mux.choose(false,true,true,160)==2 && mux.choose(false,false,true,165)==0
        && mux.choose(false,false,true,220)==3;
}());
static_assert([] {
    wallpointer::Wheel wheel{};
    return wheel.steps(120,120,100,120)==1 && wheel.steps(0,0,108,120)==0
        && wheel.steps(0,120,166,120)==1 && wheel.steps(0,120,173)==0;
}());
static_assert([] {
    wallpointer::Wheel wheel{};
    return wheel.steps(60,0,100)==0 && wheel.steps(60,120,110)==1
        && wheel.steps(0,120,120)==0 && wheel.steps(-240,0,130)==-2
        && wheel.steps(0,-120,230)==-1 && wheel.steps(120,120,300)==1;
}());
static_assert(CrossReader::matches(0x054c,0x0ce6,15));
static_assert(!CrossReader::matches(0x054c,0x0ce6,11));
static_assert(!CrossReader::matches(0x045e,0x0ce6,15));
static_assert(!CrossReader::matches(0x054c,0x1234,15));
static_assert(CrossReader::cross(2) && CrossReader::cross(6) && !CrossReader::cross(13));
static_assert(CrossReader::watchMode(R"({"active":true})")==PadMode::menu);
static_assert(CrossReader::watchMode(R"({"active":true,"drive":false,"query":false})")==PadMode::menu);
static_assert(CrossReader::watchMode(R"({"active":true,"drive":true})")==PadMode::drive);
static_assert(CrossReader::watchMode(R"({"query":false,"active":true,"drive":true})")==PadMode::drive);
static_assert(CrossReader::watchMode(R"( { "query" : true, "active": true, "drive": false } )")==PadMode::query);
static_assert(CrossReader::watchMode(R"({"active":false,"query":true})")==PadMode::off);
static_assert(CrossReader::watchMode(R"({"drive":true,"active":false})")==PadMode::off);
static_assert(CrossReader::watchMode(R"({"query":true})")==PadMode::off);
static_assert(CrossReader::watchMode(R"({"active":true,"drive":true,"query":true})")==PadMode::off);
static_assert(CrossReader::watchMode(R"({"active":true,"active":false})")==PadMode::off);
static_assert(CrossReader::watchMode(R"({"active":"true"})")==PadMode::off);
static_assert(CrossReader::watchMode(R"({"active":true,})")==PadMode::off);
static_assert(CrossReader::watchMode(R"({"active":true}x)")==PadMode::off);
static_assert(CrossReader::navigation(2,JOY_POVCENTERED,PadMode::menu)==1);
static_assert(CrossReader::navigation(4,JOY_POVCENTERED,PadMode::menu)==2);
static_assert(CrossReader::navigation(16,JOY_POVCENTERED,PadMode::menu)==4);
static_assert(CrossReader::navigation(32,JOY_POVCENTERED,PadMode::menu)==8);
static_assert(CrossReader::navigation(0,0,PadMode::menu)==16);
static_assert(CrossReader::navigation(0,18000,PadMode::menu)==32);
static_assert(CrossReader::navigation(0,27000,PadMode::menu)==64);
static_assert(CrossReader::navigation(0,9000,PadMode::menu)==128);
static_assert(CrossReader::navigation(0x800,18000,PadMode::drive)==288);
static_assert(CrossReader::navigation(0x7ff,0,PadMode::drive)==0);
static_assert(CrossReader::navigation(0x800,18000,PadMode::menu)==288);
static_assert(CrossReader::navigation(0x40,9000,PadMode::menu)==128);
static_assert(CrossReader::navigation(0x40,9000,PadMode::drive)==0);
static_assert(CrossReader::navigation(0x40,JOY_POVCENTERED,PadMode::query)==512);
static_assert(CrossReader::navigation(0,9000,PadMode::query)==128);
static_assert(CrossReader::navigation(0xffffffffu,9000,PadMode::query)==640);
static_assert(CrossReader::navigation(0xffffffbfu,18000,PadMode::query)==0);
static_assert(CrossReader::navigation(0,4500,PadMode::query)==0);
static_assert(CrossReader::navigation(0xffffffffu,9000,PadMode::off)==0);
#include <iostream>
#include <sstream>

namespace slots = inperpetuity::slots;
using namespace std::string_literals;
using std::string_view;

namespace {
int passed = 0;
int failed = 0;
wallpointer::SdlWatch::Filter callback{};
void* context{};
int removed{};
bool __cdecl subscribe(wallpointer::SdlWatch::Filter fn,void* user) {
    callback=fn; context=user; return true;
}
void __cdecl unsubscribe(wallpointer::SdlWatch::Filter fn,void* user) {
    if (fn==callback && user==context) ++removed;
    callback=nullptr; context=nullptr;
}
bool checkWatch() {
    using namespace wallpointer;
    SdlWatch watch;
    if (watch.attach(subscribe,nullptr) || !watch.attach(subscribe,unsubscribe) || !callback) return false;
    unsigned char data[128]{};
    const auto put=[&](unsigned at,auto value) { std::memcpy(data+at,&value,sizeof value); };
    put(0,0x400u); put(36,4.5f); put(40,-2.5f);
    // No lease, never read from the desktop, never consume an event.
    if (!callback(context,reinterpret_cast<SDL_Event*>(data)) || watch.motion.x!=0) return false;
    watch.motion.record(0x400,data); watch.motion.record(0x400,data);
    if (SdlMotion::take(watch.motion.x)!=9 || SdlMotion::take(watch.motion.y)!=-5) return false;
    put(0,0x403u); put(28,1.5f); put(32,1u);
    watch.motion.record(0x403,data);
    if (watch.motion.ticks!=-180) return false;
    watch.stop(); watch.stop();
    return !callback && !watch.active && removed==1 && watch.motion.ticks==0;
}

void checkPad(string_view request,DWORD buttons,DWORD pov,string_view expected) {
    char out[96]{};
    const auto mode=CrossReader::watchMode(request);
    const auto actual=CrossReader::response(out,CrossReader::navigation(buttons,pov,mode),mode);
    if (actual==expected) {
        ++passed;
    } else {
        ++failed;
        std::cerr << request << " expected " << expected << ", received " << actual << '\n';
    }
}

void check(string_view name, const slots::Loaded& actual, unsigned generation, string_view slot) {
    char out[64]{};
    const auto json = actual.json(out);
    const auto expected = R"({"generation":)"s + std::to_string(generation) +
                          R"(,"slot":")" + std::string(slot) + R"("})";
    if (json == expected) {
        ++passed;
    } else {
        ++failed;
        std::cerr << name << " expected " << expected << ", received " << json << '\n';
    }
}

void test(string_view name, const std::string& text, unsigned gen = 0, string_view slot = {}) {
    std::istringstream in(text);
    check(name, slots::parse(in), gen, slot);
}
} // namespace

int wmain(int argc, wchar_t** argv) {
    if (!checkWatch()) return 1;
    char payload[96]{};
    if (CrossReader::response(payload,1,PadMode::menu,{500,-500,1000,true})
        !=R"({"down":true,"nav":1,"drive":false,"lx":500,"ly":-500,"ry":1000})") return 1;
    if (CrossReader::response(payload,0,PadMode::drive,{500,-500,1000,true})
        !=R"({"down":false,"nav":0,"drive":true})") return 1;
    checkPad(R"({"active":true})",JOY_BUTTON2,JOY_POVCENTERED,
             R"({"down":true,"nav":1,"drive":false})");
    checkPad(R"({"active":true,"drive":true})",0xffffffffu,18000,
             R"({"down":false,"nav":288,"drive":true})");
    checkPad(R"({"active":true,"query":true})",0xffffffffu,9000,
             R"({"down":false,"nav":640,"drive":false,"query":true})");
    checkPad(R"({"query":true,"active":true})",JOY_BUTTON2,JOY_POVCENTERED,
             R"({"down":false,"nav":0,"drive":false,"query":true})");
    const auto boot = "[INFO] vise_core bootstrap started; root=D:\\Test Runner\n"s;
    const auto first = "[INFO] save blob: SARC0015 read by the title (read_async, caller +0x55DF989): 0 of ours, new generation\n"s;
    const auto same = "[INFO] save blob: SARC0015 read by the title (read_async, caller +0x55DF989): 0 of ours, same load\r\n"s;
    const auto next = "[INFO] save blob: SARC0000 read by the title (read_blobs, caller +0xabc): 16 of ours, new generation\r\n"s;
    const auto noise = "[INFO] save blob: Example into SARC0000, 120 bytes (hr 0x00000000)\n"
                       "[INFO] save blob: Example read late from SARC0000: found\n"
                       "[INFO] save blob: Example removed from SARC0000 (hr 0x00000000)\n"s;

    const auto versioned = "[INFO] vise_core bootstrap started; version=0.9.1; root=D:\\Test Runner\r\n"s;
    const auto updated = "[INFO] vise_core bootstrap started; version=0.9.7; root=D:\\Test Runner\r\n"s;
    test("VISE 1.2.0 reload", "[INFO] vise_core bootstrap started; version=1.2.0; root=D:\\Test Runner\r\n" + first + same + next, 2, "SARC0000");
    test("VISE 1.2.2 reload", "[INFO] vise_core bootstrap started; version=1.2.2; root=D:\\Test Runner\r\n" + first + same + next, 2, "SARC0000");
    test("VISE 0.9.7 reload", updated + first + same + next, 2, "SARC0000");
    const auto reset = "[INFO] save blob: playthrough reset; cleared blobs, generation 2\n"s;
    test("reset unbinds the old slot", updated + first + reset);
    test("resume after reset", updated + first + reset + next, 3, "SARC0000");
    test("reset with missing generation", updated + reset + next);
    test("bad reset", updated + first + reset.substr(0,reset.size()-1) + "x\n" + next);
    test("VISE 0.9.1 first", versioned + first, 1, "SARC0015");
    test("VISE 0.9.1 reload", versioned + first + same + next, 2, "SARC0000");
    test("new VISE session", boot + first + next + versioned + first, 1, "SARC0015");
    test("bootstrap fallback", "[INFO] vise_core bootstrap started; version=0.7.1; root=D:\\Test\n" + first, 1, "SARC0015");
    test("empty version", boot + first + "[INFO] vise_core bootstrap started; version=; root=X\n" + next);
    test("invalid version", "[INFO] vise_core bootstrap started; version=0.x; root=X\n" + first);
    test("missing version field", "[INFO] vise_core bootstrap started; version=0..1; root=X\n" + first);
    test("unexpected field", "[INFO] vise_core bootstrap started; version=0.9.1; field=X; root=X\n" + first);
    test("empty versioned root", "[INFO] vise_core bootstrap started; version=0.9.1; root=\n" + first);
    test("partial versioned load", versioned + first + next.substr(0, 50));
    test("versioned stale read", versioned + next + same);
    test("empty", "");
    test("first boot", boot);
    test("missing bootstrap", first);
    test("no title read", boot + noise);
    test("first load", boot + first, 1, "SARC0015");
    test("duplicate", boot + first + same + same, 1, "SARC0015");
    test("writes and late reads", boot + first + noise, 1, "SARC0015");
    test("change", boot + first + same + next, 2, "SARC0000");
    test("same slot reloaded", boot + first + first, 2, "SARC0015");
    test("return to slot", boot + first + next + first, 3, "SARC0015");
    test("new session", boot + first + next + boot + first, 1, "SARC0015");
    test("new session still loading", boot + first + boot);
    test("orphan duplicate", boot + same);
    test("inconsistent duplicate", boot + next + same);
    test("partial first load", boot + first.substr(0, first.size() - 1));
    test("partial slot change", boot + first + next.substr(0, 50));
    test("partial new session", boot + first + boot.substr(0, 25));
    test("malformed title record", boot + first + "[INFO] save blob: SARC0008 read by the title (x)\n");
    test("invalid slot", boot + first + std::string(next).replace(next.find("SARC0000"), 8, "SARC00X4"));
    test("slot too long", boot + first + std::string(next).replace(next.find("SARC0000"), 8, "SARC00001"));
    test("malformed caller", boot + first + std::string(next).replace(next.find("0xabc"), 5, "0x"));
    test("wrong log source", boot + first + "[INFO] other: " + next, 1, "SARC0015");
    test("recovered at bootstrap", boot + same + boot + first, 1, "SARC0015");
    check("missing file", slots::read(std::filesystem::path{}), 0, "");
    // Optional local reference log with SARC0015, its same-load read, then SARC0000.
    if (argc == 2) check("reference log", slots::read(argv[1]), 2, "SARC0000");
    std::cout << "InPerpetuitySlots: " << passed << " passed, " << failed << " failed\n";
    return failed || argc > 2 ? 1 : 0;
}
