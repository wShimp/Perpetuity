#pragma once
#include <atomic>
#include <bit>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <windows.h>
#include <cstdio>
#include <vise.hpp>

union SDL_Event;
// Observe input only for the foreground game while the wall renews its
// short lease. Never change device registration or consume a message.
namespace wallpointer {
inline HHOOK hook{},rawHook{};
inline DWORD thread{},rawThread{};
inline std::atomic<ULONGLONG> until{};
inline std::atomic<int> wheel{}, rawWheel{}, motionX{}, motionY{}, moveX{}, moveY{};
inline std::atomic<unsigned> generation{};
inline std::atomic<LONG> initialX{},initialY{};
inline bool refresh{};
inline bool announced{},emitWarned{};
inline POINT previous{};
inline bool havePrevious{};
inline vise_handle_t subscription{};
inline vise::Host host{};
// The same physical motion or wheel event can arrive on several paths,
// even on adjacent frames. Select a single source per kind of input.
struct Source {
    int selected{};
    ULONGLONG last{};
    constexpr int choose(bool raw,bool sdl,bool legacy,ULONGLONG now) noexcept {
        const int best=raw ? 1 : sdl ? 2 : legacy ? 3 : 0;
        if (!best) return 0;
        if (selected && selected!=best && now-last<45 &&
            !(selected==1 ? raw : selected==2 ? sdl : legacy)) return 0;
        selected=best; last=now;
        return best;
    }
};
inline Source movement{};
struct Wheel {
    int remainder{};
    Source source{};
    constexpr int steps(int raw,int legacy,ULONGLONG now,int sdl=0) noexcept {
        const auto path=source.choose(raw!=0,sdl!=0,legacy!=0,now);
        if (!path) return 0;
        remainder+=path==1 ? raw : path==2 ? sdl : legacy;
        const int result=remainder/WHEEL_DELTA;
        remainder%=WHEEL_DELTA;
        return result;
    }
};
inline Wheel scroll{};
// SDL3's public event ABI since 3.2.0. Only read the documented fields
// with memcpy, without depending on the full size of the SDL_Event union.
// https://wiki.libsdl.org/SDL3/SDL_MouseMotionEvent
// https://wiki.libsdl.org/SDL3/SDL_MouseWheelEvent
// https://wiki.libsdl.org/SDL3/SDL_EventType
struct SdlMotion {
    std::atomic<int> x{},y{},ticks{};
    template<class T> static T field(const void* event,unsigned offset) noexcept {
        T value;
        std::memcpy(&value,static_cast<const unsigned char*>(event)+offset,sizeof value);
        return value;
    }
    static int scaled(float v,int scale) noexcept {
        if (!std::isfinite(v) || std::abs(v)>32768) return 0;
        return static_cast<int>(std::lround(v*static_cast<float>(scale)));
    }
    void record(std::uint32_t type,const void* event) noexcept {
        if (type==0x400) {
            // Keep fractional relative motion across callbacks.
            x+=scaled(field<float>(event,36),64);
            y+=scaled(field<float>(event,40),64);
        } else if (type==0x403) {
            const int sign=field<std::uint32_t>(event,32)==1 ? -1 : 1;
            ticks+=sign*scaled(field<float>(event,28),WHEEL_DELTA);
        }
    }
    static int take(std::atomic<int>& axis) noexcept {
        const int units=axis.exchange(0);
        axis+=units%64;
        return units/64;
    }
    void clear() noexcept { x=0; y=0; ticks=0; }
};
// https://wiki.libsdl.org/SDL3/SDL_AddEventWatch
// https://wiki.libsdl.org/SDL3/SDL_RemoveEventWatch
// https://wiki.libsdl.org/SDL3/SDL_EventFilter
struct SdlWatch {
    using Filter=bool (__cdecl *)(void*,SDL_Event*);
    using Add=bool (__cdecl *)(Filter,void*);
    using Remove=void (__cdecl *)(Filter,void*);
    using Version=int (__cdecl *)();
    HMODULE module{};
    Remove remove{};
    std::atomic<bool> active{};
    std::atomic<unsigned> readers{};
    SdlMotion motion{};
    static bool __cdecl observe(void* data,SDL_Event* event) noexcept {
        auto& self=*static_cast<SdlWatch*>(data);
        self.readers.fetch_add(1);
        if (event && self.active.load()) {
            const auto type=SdlMotion::field<std::uint32_t>(event,0);
            if ((type==0x400 || type==0x403) && GetTickCount64()<until.load()) {
                DWORD pid=0;
                GetWindowThreadProcessId(GetForegroundWindow(),&pid);
                if (pid==GetCurrentProcessId()) self.motion.record(type,event);
            }
        }
        if (self.readers.fetch_sub(1)==1 && !self.active.load()) self.readers.notify_all();
        return true;
    }
    bool attach(Add add,Remove drop) noexcept {
        if (!add || !drop || !add(observe,this)) return false;
        remove=drop;
        active=true;
        return true;
    }
    void start() noexcept {
        if (active.load()) return;
        // Borrow a reference to an already loaded module for the duration
        // of the watch. Never search for or load a new SDL runtime.
        if (!GetModuleHandleExW(0,L"SDL3.dll",&module)) return;
        const auto version=std::bit_cast<Version>(GetProcAddress(module,"SDL_GetVersion"));
        const auto add=std::bit_cast<Add>(GetProcAddress(module,"SDL_AddEventWatch"));
        const auto drop=std::bit_cast<Remove>(GetProcAddress(module,"SDL_RemoveEventWatch"));
        const int v=version ? version() : 0;
        if (v>=3002000 && v<4000000 && attach(add,drop)) return;
        FreeLibrary(module); module=nullptr;
    }
    void stop() noexcept {
        active=false;
        if (remove) { remove(observe,this); remove=nullptr; }
        for (auto n=readers.load();n;n=readers.load()) readers.wait(n);
        if (module) { FreeLibrary(module); module=nullptr; }
        motion.clear();
    }
};
inline SdlWatch sdl{};
inline constexpr bool centered(POINT p,RECT r) noexcept {
    return p.x==r.right/2 && p.y==r.bottom/2;
}
// Windows can deliver WM_INPUT to a different message-only window in
// this game process. Observe its existing registration without replacing it.
inline DWORD inputThread() noexcept {
    RAWINPUTDEVICE devices[32]{};
    UINT count=32;
    const UINT n=GetRegisteredRawInputDevices(devices,&count,sizeof(RAWINPUTDEVICE));
    if (n>32) return 0;
    for (UINT i=0;i<n;++i) {
        const auto& d=devices[i];
        if (d.usUsagePage!=1 || d.usUsage!=2 || !d.hwndTarget) continue;
        DWORD pid=0;
        const auto tid=GetWindowThreadProcessId(d.hwndTarget,&pid);
        if (pid==GetCurrentProcessId()) return tid;
    }
    return 0;
}
inline LRESULT CALLBACK message(int code,WPARAM wp,LPARAM lp) noexcept {
    if (code==HC_ACTION && wp==PM_REMOVE && lp && GetTickCount64()<until.load()) {
        const auto& m=*reinterpret_cast<const MSG*>(lp);
        if (m.message!=WM_MOUSEMOVE && m.message!=WM_INPUT && m.message!=WM_MOUSEWHEEL)
            return CallNextHookEx(nullptr,code,wp,lp);
        DWORD pid=0;
        const auto foreground=GetForegroundWindow();
        GetWindowThreadProcessId(foreground,&pid);
        if (pid==GetCurrentProcessId()) {
            if (m.message==WM_MOUSEWHEEL) {
                wheel.fetch_add(GET_WHEEL_DELTA_WPARAM(m.wParam),std::memory_order_relaxed);
            } else if (m.message==WM_INPUT) {
                RAWINPUT sample{};
                UINT size=sizeof(sample);
                const auto read=GetRawInputData(reinterpret_cast<HRAWINPUT>(m.lParam),RID_INPUT,&sample,&size,sizeof(RAWINPUTHEADER));
                if (read>=sizeof(RAWINPUTHEADER)+sizeof(RAWMOUSE) && read<=sizeof(sample) && sample.header.dwType==RIM_TYPEMOUSE) {
                    const auto& mouse=sample.data.mouse;
                    if (mouse.usButtonFlags&RI_MOUSE_WHEEL) rawWheel+=static_cast<SHORT>(mouse.usButtonData);
                    if (!(mouse.usFlags&MOUSE_MOVE_ABSOLUTE)) {
                        motionX+=mouse.lLastX;
                        motionY+=mouse.lLastY;
                    }
                }
            } else if (m.hwnd==foreground) {
                // Some runners reset the OS cursor between ticks. Preserve
                // intervening movement but discard the warp to center.
                thread_local POINT prev{};
                thread_local unsigned epoch{};
                const auto now=generation.load();
                const POINT p{static_cast<SHORT>(LOWORD(m.lParam)),static_cast<SHORT>(HIWORD(m.lParam))};
                RECT rect{};
                if (epoch!=now) prev={initialX.load(),initialY.load()};
                if (GetClientRect(m.hwnd,&rect) && !centered(p,rect)) {
                    moveX+=p.x-prev.x; moveY+=p.y-prev.y;
                }
                prev=p; epoch=now;
            }
        }
    }
    return CallNextHookEx(nullptr,code,wp,lp);
}
inline void release() noexcept {
    sdl.stop();
    if (hook) UnhookWindowsHookEx(hook);
    if (rawHook) UnhookWindowsHookEx(rawHook);
    hook=nullptr; rawHook=nullptr; thread=0; rawThread=0; havePrevious=false;
    ++generation; movement={}; scroll={};
    motionX=0; motionY=0; moveX=0; moveY=0; wheel=0; rawWheel=0;
}
inline void VISE_CALL request(void*,vise_str_view_t,vise_str_view_t data) noexcept {
    const bool open=vise::view(data).find("true")!=std::string_view::npos;
    until=open ? GetTickCount64()+1000 : 0;
    refresh=open;
    if (!open) release();
}
inline void start(vise::Host api) noexcept {
    host=api;
    if (api.subscribe_event("inperpetuity.wall.watch",request,nullptr,&subscription)!=VISE_OK)
        api.log(VISE_LOG_WARN,"Perpetuity: pointer input unavailable");
}
inline void tick() noexcept {
    if (!until) return;
    if (GetTickCount64()>=until) { until=0; release(); return; }
    HWND hwnd=GetForegroundWindow();
    DWORD owner=0;
    const auto tid=GetWindowThreadProcessId(hwnd,&owner);
    if (!tid || owner!=GetCurrentProcessId()) { release(); return; }
    RECT r{};
    POINT p{};
    if (!GetClientRect(hwnd,&r) || r.right<320 || r.bottom<200) return;
    const bool positioned=GetCursorPos(&p) && ScreenToClient(hwnd,&p);
    if (!positioned) p={r.right/2,r.bottom/2};
    if (thread!=tid) {
        release();
        initialX=p.x; initialY=p.y;
        thread=tid;
        hook=SetWindowsHookExW(WH_GETMESSAGE,message,nullptr,tid);
        refresh=true;
        if (!announced) {
            host.log(hook ? VISE_LOG_INFO : VISE_LOG_WARN,hook ?
                "Perpetuity: wall mouse bridge active" : "Perpetuity: wall mouse using cursor position fallback");
            announced=true;
        }
    }
    // Optional input plugins can move their raw registration to a
    // message-only window while the foreground window remains unchanged.
    if (refresh) {
        refresh=false;
        sdl.start();
        const auto target=inputThread();
        if (target!=rawThread) {
            if (rawHook) UnhookWindowsHookEx(rawHook);
            rawHook=nullptr;
            rawThread=target;
        }
        if (!hook) hook=SetWindowsHookExW(WH_GETMESSAGE,message,nullptr,tid);
        if (rawThread && rawThread!=tid && !rawHook)
            rawHook=SetWindowsHookExW(WH_GETMESSAGE,message,nullptr,rawThread);
    }
    const auto now=GetTickCount64();
    int dx=motionX.exchange(0),dy=motionY.exchange(0);
    const int lx=moveX.exchange(0),ly=moveY.exchange(0);
    const int sx=SdlMotion::take(sdl.motion.x),sy=SdlMotion::take(sdl.motion.y);
    const bool absolute=positioned && havePrevious && !centered(p,r) && (p.x!=previous.x || p.y!=previous.y);
    const int path=movement.choose(dx || dy,sx || sy,lx || ly || absolute,now);
    if (path==2) { dx=sx; dy=sy; }
    else if (path==3) {
        if (lx || ly) { dx=lx; dy=ly; }
        else { dx=p.x-previous.x; dy=p.y-previous.y; }
    } else if (!path) { dx=0; dy=0; }
    const int delta=scroll.steps(rawWheel.exchange(0),wheel.exchange(0),now,sdl.motion.ticks.exchange(0));
    const bool moved=positioned && (!havePrevious || p.x!=previous.x || p.y!=previous.y);
    previous=p; havePrevious=positioned;
    if (!moved && !dx && !dy && !delta) return;
    char msg[196]{};
    std::snprintf(msg,sizeof(msg),R"({"x":%ld,"y":%ld,"w":%ld,"h":%ld,"dx":%d,"dy":%d,"wheel":%d,"relative":true})",
                  p.x,p.y,r.right,r.bottom,dx,dy,delta);
    const auto rc=host.emit_event("inperpetuity.wall.pointer",msg,VISE_EVENT_EMIT_DEFERRED|VISE_EVENT_EMIT_EXCLUDE_SELF);
    if (rc!=VISE_OK && !emitWarned) {
        host.log(VISE_LOG_WARN,"Perpetuity: wall mouse event could not be queued");
        emitWarned=true;
    }
}
inline void stop() noexcept {
    if (vise_handle_valid(subscription)) host.unsubscribe_event(subscription);
    until=0; release(); subscription={}; host={}; announced=false; emitWarned=false;
}
}
