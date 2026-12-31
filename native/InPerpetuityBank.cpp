// InPerpetuityBank - VISE 0.5.0 ABI 1.5, offline story mode only.
#include "game.hpp"
#include "support.hpp"
#include "updates.hpp"

namespace {
using namespace inperpetuity;
constexpr std::string_view pingName = "inperpetuity.bank.ping";
constexpr std::string_view readyName = "inperpetuity.bank.ready";

struct Plugin {
    game::Bank bank{};
    Session session{};
    vise_handle_t requests{}, ping{}, tick{};
    bool waitingPing=false;
    bool announced=false;

    void send(std::string_view name, std::string_view json) noexcept {
        if (json.empty() || bank.host.emit_event(name,json,VISE_EVENT_EMIT_DEFERRED |
                VISE_EVENT_EMIT_EXCLUDE_SELF)!=VISE_OK) {
            bank.host.log(VISE_LOG_ERROR,"InPerpetuityBank: undelivered message, no automatic replay");
        }
    }
    void reply(Result r) noexcept {
        if (!r.id) return;
        char data[196]{};
        char banner[96]{};
        std::snprintf(banner,sizeof(banner),"InPerpetuityBank: request %d %s",r.id,label(r.status));
        bank.host.log(r.status==Status::uncertain ? VISE_LOG_ERROR : VISE_LOG_INFO,banner);
        send(resultName,r.json(data));
    }
    void stop() noexcept {
        if (vise_handle_valid(tick)) bank.host.unregister_tick(tick);
        if (vise_handle_valid(requests)) bank.host.unsubscribe_event(requests);
        if (vise_handle_valid(ping)) bank.host.unsubscribe_event(ping);
        if (session.busy()) bank.host.log(VISE_LOG_WARN,"InPerpetuityBank: shutting down during request, review in News");
        *this=Plugin{};
    }
};
Plugin plugin{};

void VISE_CALL onEvent(void* user,vise_str_view_t name,vise_str_view_t data) noexcept {
    auto& p=*static_cast<Plugin*>(user);
    const auto event=vise::view(name);
    if (event==pingName) {
        p.waitingPing=true;
        return;
    }
    if (event!=requestName) return;
    Request req{};
    if (!parse(vise::view(data),req)) {
        p.bank.host.log(VISE_LOG_WARN,"InPerpetuityBank: invalid event ignored");
        return;
    }
    // Capture the owner now. Only the regular tick can submit a transaction.
    const auto action=p.session.start(p.bank,req,GetTickCount64());
    if (action==Action::busy) p.reply({req.id,Status::rejected});
    else if (action==Action::ignored) p.bank.host.log(VISE_LOG_WARN,"InPerpetuityBank: duplicate or stale id ignored");
}

void VISE_CALL onTick(void* user, double) noexcept {
    updates::tick();
    support::tick();
    auto& p=*static_cast<Plugin*>(user);
    if (p.waitingPing) {
        p.waitingPing=false;
        if (!p.session.frozen && p.bank.match()) {
            p.send(readyName,R"({"version":1})");
            if (!p.announced) p.bank.host.log(VISE_LOG_INFO,"InPerpetuityBank: 1.0.2.1 bank interface matched");
            p.announced=true;
        }
    }
    if (p.session.busy()) p.reply(p.session.advance(p.bank,GetTickCount64()));
}
} // namespace

VISE_PLUGIN_ENTRY(const vise_host_api_v1* host, vise_plugin_info_v1* info) {
    const vise::Host api(host);
    if (auto rc=api.check();rc!=VISE_OK) return rc;
    if (plugin.bank.host) return VISE_ERR_ALREADY_REGISTERED;
    if (!api.has_capability("script_tick") || !api.has_events()) return VISE_ERR_NOT_SUPPORTED;
    if (GetModuleHandleW(L"InPerpetuityBank.asi") || GetModuleHandleW(L"InPerpetuitySlots.asi")) {
        api.log(VISE_LOG_ERROR,"Perpetuity: remove the two obsolete helper plugins before loading InPerpetuity.asi.");
        return VISE_ERR_ALREADY_REGISTERED;
    }
    if (auto rc=vise::fill_info(info,"InPerpetuity","0.6.3","Perpetuity");rc!=VISE_OK) return rc;
    plugin.bank.host=api;
    auto rc=api.subscribe_event(inperpetuity::requestName,onEvent,&plugin,&plugin.requests);
    if (rc==VISE_OK) rc=api.subscribe_event(pingName,onEvent,&plugin,&plugin.ping);
    if (rc==VISE_OK) rc=support::start(api);
    if (rc==VISE_OK) rc=api.register_tick(onTick,&plugin,&plugin.tick);
    if (rc!=VISE_OK) {
        support::stop();
        plugin.stop();
        return rc;
    }
    updates::start(api);
    api.log(VISE_LOG_INFO,"InPerpetuityBank: event bridge active, waiting for Perpetuity");
    return VISE_OK;
}

VISE_PLUGIN_SHUTDOWN(const vise_host_api_v1* host) {
    if (host && plugin.bank.host.get()==host) {
        updates::stop();
        plugin.stop();
        support::stop();
    }
}
