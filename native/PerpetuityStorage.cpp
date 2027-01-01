#include "storage-wire.hpp"
#include "diagnostics.hpp"
#include <vise.hpp>

namespace {
struct Plugin {
    vise::Host host;
    vise_handle_t subscription{};
    vise_handle_t diagnosticsSubscription{};
    diagnostics::Recorder record;
    std::unique_ptr<saves::Session> session;
    bool receiving=false;
    void send(std::string_view json) const {
        saves::require(host.emit_event(saves::responseEvent,json,VISE_EVENT_EMIT_EXCLUDE_SELF)==VISE_OK,"Storage reply failed");
    }
};
Plugin* active=nullptr;

void VISE_CALL observe(void* user,vise_str_view_t name,vise_str_view_t payload) noexcept {
    if (vise::view(name)==diagnostics::event)
        static_cast<Plugin*>(user)->record.script(vise::view(payload));
}

void VISE_CALL receive(void* user,vise_str_view_t name,vise_str_view_t payload) noexcept {
    auto& p=*static_cast<Plugin*>(user);
    if (p.receiving || vise::view(name)!=saves::requestEvent) return;
    p.receiving=true;
    saves::Request request;
    try {
        saves::Reader(vise::view(payload)).parse(request);
        if (!p.session) {
            saves::require(request.op=="hello","Storage handshake required");
            const auto runner=saves::runnerRoot();
            p.session=std::make_unique<saves::Session>(saves::location(runner),runner);
        }
        p.session->handle(request,[&](auto&& reply){p.send(reply);});
        if (request.op=="hello") p.record.note(diagnostics::handshake);
        else if (request.op=="commit") p.record.note(diagnostics::committed);
        else if (request.op=="abort") p.record.note(diagnostics::aborted);
        if (p.session->backupFailed()) {
            p.record.note(diagnostics::backupError);
            p.host.log(VISE_LOG_WARN,"Perpetuity storage: automatic backup failed. Keep existing backups.");
        }
        p.receiving=false;
        return;
    } catch(const std::exception& e) {
        p.host.log(VISE_LOG_WARN,"Perpetuity storage request failed");
        p.host.log(VISE_LOG_WARN,e.what());
    } catch(...) {
        p.host.log(VISE_LOG_ERROR,"Perpetuity storage unavailable");
    }
    p.record.note(diagnostics::storageError);
    try {
        if(p.session) p.session->cancel();
    } catch(...) {p.session.reset();}
    try {
        if(request.id) p.send(saves::packet(request.id,false,1,0,""));
    } catch(...) {}
    p.receiving=false;
}
}

VISE_PLUGIN_ENTRY(const vise_host_api_v1* host,vise_plugin_info_v1* info) {
    const vise::Host api(host);
    if(auto rc=api.check();rc!=VISE_OK) return rc;
    if(active) return VISE_ERR_ALREADY_REGISTERED;
    if(!api.has_events()) return VISE_ERR_NOT_SUPPORTED;
    if(auto rc=vise::fill_info(info,"PerpetuityStorage",diagnostics::version,"Perpetuity");rc!=VISE_OK) return rc;
    try {
        auto plugin=std::make_unique<Plugin>();
        plugin->host=api;
        const auto rc=api.subscribe_event(saves::requestEvent,receive,plugin.get(),&plugin->subscription);
        if(rc==VISE_OK) {
            active=plugin.release();
            // The storage service must work even if diagnostics cannot
            // create a file or subscribe to the optional event channel.
            bool started=false;
            try {started=active->record.start(saves::location(saves::runnerRoot()));}
            catch(...) {}
            if (!started) api.log(VISE_LOG_WARN,"Perpetuity local diagnostics unavailable");
            else if (api.subscribe_event(diagnostics::event,observe,active,&active->diagnosticsSubscription)!=VISE_OK) {
                active->diagnosticsSubscription={};
                active->record.note(diagnostics::noBridge);
            }
            api.log(VISE_LOG_INFO,"Perpetuity storage 0.7.4 ready");
        }
        return rc;
    } catch(...) {return VISE_ERR_INTERNAL;}
}
VISE_PLUGIN_SHUTDOWN(const vise_host_api_v1* host) {
    if(active && active->host.get()==host) {
        if (vise_handle_valid(active->diagnosticsSubscription))
            active->host.unsubscribe_event(active->diagnosticsSubscription);
        active->host.unsubscribe_event(active->subscription);
        active->session.reset();
        active->record.note(diagnostics::unloaded);
        delete active;
        active=nullptr;
    }
}
