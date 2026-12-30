// Perpetuity • VISE 0.5.0 ABI 1.5 • Windows, story mode
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <cstdio>
#include <vise.hpp>
#include "slots.hpp"
#include "cross.hpp"
#include "support.hpp"
#include "wall-pointer.hpp"

namespace {
namespace slots = inperpetuity::slots;
using inperpetuity::PadMode;
constexpr std::string_view query = "inperpetuity.slots.query";
constexpr std::string_view current = "inperpetuity.slots.current";
vise::Host api{};
vise_handle_t subscription{};
vise_handle_t watch{};
inperpetuity::CrossReader pad{};
ULONGLONG expires{}, refresh{};
std::optional<unsigned> previous;
inperpetuity::Sticks previousAxes{};
PadMode padMode=PadMode::off;

void VISE_CALL onWatch(void*, vise_str_view_t, vise_str_view_t payload) noexcept {
    const auto requested=pad.watchMode(vise::view(payload));
    if (requested!=padMode || requested==PadMode::off) previous.reset();
    padMode=requested;
    expires=padMode==PadMode::off ? 0 : GetTickCount64()+1100;
}

// Watch only while the script renews a request. No background thread,
// controller ownership, input simulation or changes to Vodka's bindings.
void VISE_CALL onTick(void*, double) noexcept {
    if (!expires) return;
    const auto now=GetTickCount64();
    if (now>=expires) { expires=0; previous.reset(); return; }
    DWORD foreground=0;
    GetWindowThreadProcessId(GetForegroundWindow(),&foreground);
    if (foreground!=GetCurrentProcessId()) { previous.reset(); return; }
    const auto held=pad.sample(now,padMode);
    if (!held) { previous.reset(); return; }
    if (held==previous && pad.axes==previousAxes && now<refresh) return;
    char payload[96]{};
    if (api.emit_event("inperpetuity.pad.cross",pad.response(payload,*held,padMode,pad.axes),
                       VISE_EVENT_EMIT_DEFERRED | VISE_EVENT_EMIT_EXCLUDE_SELF)==VISE_OK) {
        previous=held;
        previousAxes=pad.axes;
        refresh=now+300;
    }
}

slots::Loaded lookup() noexcept {
    try {
        // The Windows proxy loads vise_core.dll from its own directory and
        // passes that directory to vise_core_bootstrap as the log root.
        const auto core = GetModuleHandleW(L"vise_core.dll");
        if (!core) return {};
        std::wstring module(32768, L'\0');
        const DWORD n = GetModuleFileNameW(core, module.data(), static_cast<DWORD>(module.size()));
        if (!n || n >= module.size()) return {};
        module.resize(n);
        const auto root = std::filesystem::path(module).parent_path();
        return root.is_absolute() ? slots::read(root / L"vise.log") : slots::Loaded{};
    } catch (...) {
        return {};
    }
}

void VISE_CALL onQuery(void*, vise_str_view_t event, vise_str_view_t) noexcept {
    if (vise::view(event) != query) return;
    char payload[64]{};
    const auto response = lookup();
    if (api.emit_event(current, response.json(payload),
                       VISE_EVENT_EMIT_DEFERRED | VISE_EVENT_EMIT_EXCLUDE_SELF) != VISE_OK)
        api.log(VISE_LOG_WARN, "InPerpetuitySlots: response could not be queued");
}
} // namespace

vise_status_t support::start(vise::Host bridge) noexcept {
    const auto rc=bridge.subscribe_event(query,onQuery,nullptr,&subscription);
    if (rc!=VISE_OK) return rc;
    api=bridge;
    wallpointer::start(api);
    if (bridge.subscribe_event("inperpetuity.pad.watch",onWatch,nullptr,&watch)!=VISE_OK) {
        if (vise_handle_valid(watch)) bridge.unsubscribe_event(watch);
        watch={};
        api.log(VISE_LOG_WARN,"Perpetuity: optional DualSense fallback unavailable");
    }
    return VISE_OK;
}
void support::tick() noexcept { onTick(nullptr,0.0); wallpointer::tick(); }
void support::stop() noexcept {
    if (!api) return;
    wallpointer::stop();
    if (vise_handle_valid(watch)) api.unsubscribe_event(watch);
    if (vise_handle_valid(subscription)) api.unsubscribe_event(subscription);
    pad={};
    subscription={}; watch={}; expires=refresh=0; previous.reset();
    padMode=PadMode::off; api={};
}
