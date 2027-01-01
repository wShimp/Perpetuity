local duty=(Extended and Extended.duty) or require("./duty")
-- Perpetuity | VISE 1.2.2 runtime. Keep every native on the game tick.
local nativeHost=type(vise)=="table"
local function launch(vise,C,cfg,S,Display,Nav,NPC,Input,GameKit,appearance,testBridge)
    local CREW=C.player
    local services=content.services
    local Home=modules.gameplay.home
    local enabled=S.enabled
    local Incident,Ownership=personnel.encounters,personnel.ownership
    S.storyApi=vise.story
    Display.useGroups(C.groups)
    local function log(text) vise.log("[Perpetuity] "..tostring(text)) end
    local diag=Extended.diagnostics.open(nativeHost and vise.events,log)
    diag.note(1)
    local vault
    if nativeHost or testBridge then
        vault=Extended.vault.open(vise,log)
        vise=setmetatable({storage=vault},{__index=vise})
    end
    local radio=Radio.open(vise,cfg,log)
    local tags=Extended.campaigns(vise)
    local guide=Extended.guide.open(vise,"__PERPETUITY_VERSION__")
    -- Optional verified appearance provider. Never infer features from a model.
    local studio=if type(appearance)=="function" then Display.newPortrait(vise.ui) else nil
    local function handle(h) return type(h)=="string" and #h==16 and h~=string.rep("\0",16) end
    local errors={}
    local spatial=services.positions()
    local function call(name,sig,...)
        if services.moves[name] then spatial.forget(...) end
        if name=="PED::GET_CURRENT_TARGET_FOR_PED" or name=="PED::GET_MELEE_TARGET_FOR_PED" then
            if errors[name] or not services.targetReady(call,errors,...) then return nil end
        end
        local ok,a,b,c,d=pcall(vise.native.call,name,sig,...)
        if ok then return a,b,c,d end
        if not errors[name] then errors[name]=true diag.note(8) log(name.." unavailable: "..tostring(a)) end
        return nil
    end
    local function exists(h) return handle(h) and call("ENTITY::DOES_ENTITY_EXIST","h->b",h)==true end
    local function dead(h) return call("ENTITY::IS_ENTITY_DEAD","h->b",h) end
    local pos=spatial.bind(call)
    local function hit(h,by)
        return handle(h) and handle(by) and call("ENTITY::HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY","h,h,b,b->b",h,by,true,true)==true
    end
    local function distance(x,y,z,p)
        if not x or not y or not z then return math.huge end
        return math.sqrt((x-p.x)^2+(y-p.y)^2+(z-p.z)^2)
    end
    local function clock(s)
        s=math.max(0,math.ceil(s))
        return string.format("%d:%02d",math.floor(s/60),s%60)
    end
    local function range(d)
        return if d>999 then string.format("%.1f km",d/1000) else tostring(math.floor(d)).." m"
    end
    local w,journal,people,storage
    local slot,loadNumber,detected,highWater=nil,0,nil,0
    local recovering
    local retry,wait=0,0
    local filters={"All","Gang","Civilian","Animal","Dead","Rivals"}
    local ui={choice=0,mail=1,filter=2,order=1,family=1,rank=1,person=1,open=false,tab=1,option=1,fam=1,feed=1,gamepad=false}
    ui.radio=radio
    local pointer=personnel.pointer.open(vise)
    local launcher=content.launcher(vise,log)
    ui.updates=components.options.updates(vise)
    local defaults=table.clone(ui)
    local layout=modules.mode.new(vise.storage)
    local blockGame,guardKeys=ControlPass(vise,log)
    local padInput=Controller(vise.input,cfg,call,log,vise.events)
    local operations,allSites,known={},{},{}
    local familyOrder={C.player,table.unpack(C.rivals)}
    for i,p in ipairs(C.sites) do if not p.retired then table.insert(allSites,i) end end
    local order,owners={},{}
    for n,id in ipairs(S.teams) do order[id]=n end
    local function groupSites()
        local selected=if ui.classic then operations[ui.ops] else ui.explore and ui.explore.selected
        local changed=not ui.sorted
        for _,i in ipairs(allSites) do
            local owner=w.bases[i].owner
            local visible=S.mapKnown(w,i) or nil
            if owners[i]~=owner or known[i]~=visible then
                changed=true
                owners[i],known[i]=owner,visible
            end
        end
        if changed then
            table.clear(operations)
            for _,i in ipairs(allSites) do
                if known[i] then table.insert(operations,i) end
            end
            table.sort(operations,function(a,b)
                local x,y=owners[a],owners[b]
                if x==y then return C.sites[a].label<C.sites[b].label end
                return (order[x] or 100)<(order[y] or 100)
            end)
            ui.ops=if selected then table.find(operations,selected) else nil
        end
        if ui.classic then ui.ops=math.clamp(ui.ops or 1,1,math.max(1,#operations)) end
        ui.sorted=true
    end
    GameKit.install({hooks={},busy=function() return ui.open end})
    local map=MapMarkers(vise,Nav,C,log,S,cfg)
    map.portrait=Display.classicPortrait
    local rt={marks=Nav.BlipTracker.new(),
        actors={}, dirtyAt=0, savedSeq=-1, lastCredit=-100, alertSeq=-1,
        infoAt=0, elapsed=0, attempts=0, checkAt=0}
    local initial=table.clone(rt)
    local function notify(title,body,seconds,shortcut,pay,offer,signal)
        -- A slot-local queue, never part of a saved campaign.
        local list=rt.notices or {}
        rt.notices=list
        local claim=if (title=="Takeover" or title=="Leader down") and w.claim and body:find("Takeover ",1,true) then w.claim else nil
        if claim then
            for _,n in ipairs(list) do
                if n.claim==claim then
                    n.body=body n.remaining=math.max(n.remaining,4) n.slide=nil
                    return
                end
            end
            if title=="Takeover" then title=C.sites[claim.site].label end
        end
        local event=if signal=="War" then w.war elseif signal=="Planned" then w.plan else nil
        table.insert(list,{title=title,body=body,claim=claim,shortcut=shortcut,pay=pay,offer=offer,signal=signal,event=event,remaining=(seconds or 6)+3})
    end
    local function advanceNotices(dt)
        local list=rt.notices
        if not list then return end
        for i=#list,1,-1 do
            local offer,event=list[i].offer,list[i].event
            if (list[i].claim and w.claim~=list[i].claim) or (offer and (offer~=w.job or offer.active)) or (event and event~=w.war and event~=w.plan) then table.remove(list,i) end
        end
        if not list[1] or ui.open or ui.talk then return end
        -- Only visible cards age. Stagger simultaneous expirations so each one
        -- gets a turn at the bottom. Keep the outgoing space for the slide.
        for i=1,math.min(#list,Display.noticeCount) do
            list[i].remaining-=dt
            list[i].arrival=math.min(1,(list[i].arrival or 0)+dt/.21)
        end
        local bottom=list[1]
        if bottom.remaining<=0 then
            bottom.slide=math.min(1,(bottom.slide or 0)+dt/.25)
            if bottom.slide>=1 then
                table.remove(list,1)
                if list[1] then list[1].remaining=math.max(list[1].remaining,1.25) end
            end
        end
    end
    -- VISE rewrites the shared file per key. Only defer secondary writes
    -- on routine saves. Explicit commits and slot transitions drain them.
    local function extra(part)
        local news=w.news
        if (not part or part==1) and news[1]~=rt.newsWritten then
            local worked,saved=pcall(storage.set,"worldNews",news)
            if worked and saved then rt.newsWritten=news[1]
            elseif not rt.newsError then log("News save deferred.") rt.newsError=true end
        end
        if part~=1 then journal:save(part) end
    end
    local function save(later)
        if rt.blocked or not w then return false end
        rt.extra=nil
        local ok,done=pcall(function()
            if not vault then return storage.set(cfg.saveKey,storage.snapshot(w,Mail.storage)) end
            return vault.atomic(function()
                if not storage.set(cfg.saveKey,storage.snapshot(w,Mail.snapshot)) then return false end
                if w.news[1]~=rt.newsWritten then
                    if not storage.set("worldNews",w.news) then return false end
                end
                return journal:save() and Extended.records.save(w) and Extended.archive.save(w)
            end)
        end)
        if not ok then storage.failed("serialization exception") end
        if ok and done==true then
            if rt.noSave then diag.note(7) end
        elseif not rt.noSave then diag.note(6) end
        rt.noSave=not (ok and done==true)
        rt.saveRetry=if rt.noSave then vise.perf.now_ms()+5000 else nil
        rt.dirtyAt=w.t+ (if rt.noSave then 5 else 15)
        if not rt.noSave then
            rt.savedSeq=w.seq
            if vault then
                Extended.records.saved(w,journal)
                Extended.archive.saved(w)
                rt.newsWritten=w.news[1]
            elseif later then rt.extra=1 rt.serial=w.serial else extra() end
        end
        return not rt.noSave
    end
    local function crewLabel()
        local name=personnel.crewName.clean(w.crewName)
        C.groups[CREW].label=if name=="" then "Your crew" else name
        S.crew.identity(w)
        if journal then journal.families=nil journal.search=nil end
        Display.useGroups(C.groups)
        if layout.api then layout.api.display.useGroups(C.groups) end
        if map.crewStyle then map.crewStyle() end
    end
    local function validateSource(value)
        Mail.restore(value)
        return S.valid(value)
    end
    local function loadCampaign(seed)
        diag.note(26)
        if vault and (journal.locked or journal.reportsUnavailable) then
            diag.note(27)
            rt.blocked="Unreadable People archive. Saves paused. Check vise.log."
            return false
        end
        local ok,value=pcall(storage.get,cfg.saveKey)
        local prepared,valid=pcall(function()
            if not ok or storage.readError or (value==nil and recovering==slot) then return false end
            if value~=nil and not validateSource(value) then return false end
            return storage.enter(value,S.valid)
        end)
        if not prepared or not valid then
            diag.note(27)
            rt.blocked="Cannot read this campaign. Check your Perpetuity backup."
            log(rt.blocked.." Story "..slot.." / campaign "..storage.owner..". No writes allowed.")
            return false
        end
        local candidate=value or S.new(seed+tonumber(slot:sub(5))*1009)
        if vault then
            local loaded,reason=pcall(Extended.records.bind,candidate,storage)
            if not loaded then
                rt.blocked="Cannot read archived news. Check your Perpetuity backup."
                log(rt.blocked.." "..tostring(reason))
                return false
            end
        end
        w=candidate
        Extended.archive.bind(w,storage)
        if type(w.features)~="table" then w.features=nil end
        if value then S.retireSites(w) end
        rt.takes=nil rt.arrivals=nil
        crewLabel()
        w.recordFrom=w.recordFrom or w.world
        journal:cleanSightings(w)
        S.bindNames(w,journal)
        S.updateNames(w)
        Extended.lineage.bind(w,S,C)
        Mail.init(w)
        local read,news=pcall(storage.get,"worldNews")
        if not read or (news~=nil and type(news)~="table") then
            rt.blocked="Cannot read campaign news. Check your Perpetuity backup."
            log(rt.blocked)
            return false
        end
        w.news=if value and read and type(news)=="table" then news elseif enabled(w,"news") then table.clone(w.feed) else {}
        storage.budget.ready=not journal.locked and not journal.reportsUnavailable
        Notices.reset(w,rt)
        if vise.story and vise.story.flow_refresh then pcall(vise.story.flow_refresh) end
        if w.job then
            if not w.job.hunt and S.live(w,w.job) then w.job.rank=S.rank(w,w.job.site) end
            S.brief(w,w.job)
        end
        S.resumeTarget(w)
        -- An older build started the clock on entering the streaming radius, even
        -- for empty operations. Give an unrecorded target one fair first contact.
        if w.job and not w.job.hunt and w.job.active and w.job.arrived and not w.job.contactClock
            and not journal.index[w.job.uid] and not S.discovered(w,w.job.site) then
            w.job.arrived=nil w.job.flags.fast=true
        end
        for _,list in ipairs({w.news,w.feed}) do
            for _,item in ipairs(list) do
                if item.who=="Nemesis" then item.who="Rival" end
                if item.text then item.text=item.text:gsub("nemesis","rival") end
                if item.text then item.text=item.text:gsub("Handover","Takeover"):gsub("handover","takeover") end
                if item.who=="GangBite" or item.who=="Relay" then
                    item.who=if tostring(item.text):find("BuckMe",1,true) then "Ledger" else "Contracts"
                end
            end
        end
        S.upgradeMembers(w,journal.index)
        components.options.load(w,padInput,C)
        ui.progress=storage
        ui.localize=function(language)
            ui.scroll=nil
            modules.locale.select(language,C)
            radio.language(language)
            if map.relabel then map.relabel() end
        end
        ui.localize(w.options.language)
        S.finishPayment(w)
        w.requestNo=math.max(w.requestNo or 0,highWater)
        highWater=w.requestNo
        rt.alertSeq=w.seq
        if w.event then w.event=nil end
        w.encounterAt=math.min(w.encounterAt,w.t+S.streetDelay(cfg.eventJitter))
        w.fire=math.min(w.fire,cfg.fireMax)
        if type(w.nextClash)=="number" then w.nextClash=math.min(w.nextClash,w.t+cfg.clashGap) end
        if recovering==slot then
            notify("Perpetuity restarted","Resumed your saved campaign.",4)
            diag.note(23)
            log("Restart complete / "..slot)
        elseif w.options.alerts then
            notify("Perpetuity loaded",padInput.openHint(),7)
        end
        recovering=nil
        log(slot.." / "..(if value then "resumed" else "new").." campaign / "..w.jobs.." jobs")
    end
    -- C++ results are delivered via the VISE bus. Process storage on the next script tick.
    local events=vise.events
    if events and events.on and events.emit then
        events.on("inperpetuity.slots.current",function(r)
            -- Even an empty or stale reply confirms an installed slot reader.
            -- Wait for its matching reply instead of starting a new campaign.
            tags.reader=true
            if not slot and not detected and type(r)=="table" and r.generation==loadNumber and loadNumber>0 and type(r.slot)=="string"
                and r.slot:match("^SARC%d%d%d%d$") then detected=r.slot end
        end)
        events.on("inperpetuity.bank.ready",function(msg)
            if type(msg)=="table" and msg.version==1 then rt.bankReady=true end
        end)
        rt.bankListener=events.on("inperpetuity.bank.result",function(r)
            if rt.awaiting and type(r)=="table" and r.id==rt.awaiting and not rt.answer then rt.answer=r end
        end)
    end
    local function finishPayment()
        rt.awaiting=nil rt.answer=nil
        S.finishPayment(w)
        save()
    end
    local function rollover(state)
        S.say(w,"Ledger",if state=="full" then "Checking is full. Earnings roll over to the next payday."
            else "BuckMe unavailable. Earnings roll over to the next payday.")
    end
    local function transfer()
        if rt.bankListener and not rt.bankReady and w.t>=(rt.pingAt or 0) then
            rt.pingAt=w.t+12
            pcall(events.emit,"inperpetuity.bank.ping",{version=1})
        end
        if rt.bankReady and not rt.loggedReady then
            log("Bank companion ready.")
            rt.loggedReady=true
        end
        if rt.awaiting then
            if rt.answer then
                local r=rt.answer
                local state=S.paymentResult(w,r)
                rt.awaiting=nil rt.answer=nil
                if state=="ignored" then finishPayment() return end
                if state=="paid" then
                    log("Bank request "..r.id.." confirmed +$"..r.amount..". Pending $"..w.pending)
                    rt.bankStatus=nil
                elseif state~="sent" and state~=rt.bankStatus then
                    rt.bankStatus=state
                    rollover(state)
                    log("Bank response: "..state..". Earnings retained.")
                end
                save()
            elseif w.t-rt.lastCredit>=15 or rt.hudTime>=rt.creditUntil then finishPayment() end
            return
        end
        if not cfg.bank or w.internalFunds==true or w.pending<=0 or w.transfer or rt.noSave or storage.deferred or rt.noClock or w.t<rt.lastCredit+12 or S.payable(w)<=0 then return end
        rt.lastCredit=w.t
        local quote=services.quote(vise,call,rt.me)
        if not quote and (not rt.bankReady or not rt.bankListener) then
            if not rt.noBridge then
                log("Bank companion unavailable. Earnings queued.")
                S.say(w,"Ledger","Waiting for the bank. Your earnings are queued.")
                rt.noBridge=true
            end
            return
        end
        local req,skipped=S.requestPayment(w,save,quote)
        if skipped then rollover(skipped) end
        if not req then return end
        highWater=req.id
        rt.awaiting=req.id rt.answer=nil rt.creditUntil=rt.hudTime+15000
        local function current()
            local gen,tag,why=tags.read()
            return not why and gen==loadNumber and loadNumber>0 and detected==slot and (not tag or tag==slot)
        end
        if not current() or storage.deferred then
            -- The intent is durable but neither bank route has been called.
            rt.awaiting=nil
            S.paymentResult(w,{id=req.id,status="unavailable",amount=0})
            save()
            return
        end
        if quote then
            local r=services.deposit(quote,req,call,current)
            rt.awaiting=nil
            local state=S.paymentResult(w,r)
            if state=="ignored" then finishPayment() return end
            if state~="sent" then
                log("BuckMe / "..req.id.." / "..state.." / $"..r.amount)
                if state~="paid" then rollover(state) end
            end
            save()
            return
        end
        log("Bank request "..req.id.." for $"..req.amount)
        local ok=pcall(events.emit,"inperpetuity.bank.request",req)
        if not ok then finishPayment() end
    end
    -- We only keep a single streamed location alive. Markers and actor handles
    -- belong to this session and are never read from an earlier game load.
    local clearRequests, endVisit, outside, search
    local context
    -- Close the story immediately but leave fallen cast members on the
    -- ground. No handles go in a save. Return them to normal world cleanup
    -- after the player moves on, without deleting whatever reused a handle.
    do
        local bodies,nextCheck={},0
        local function release(b)
            if exists(b.h) and b.h~=rt.me and dead(b.h)==true
                and call("ENTITY::GET_ENTITY_MODEL","h->u64",b.h)==b.model then b.dir:release(b.h) end
        end
        function rt.keepBody(dir,h)
            dir:untrack(h)
            local model=call("ENTITY::GET_ENTITY_MODEL","h->u64",h)
            local x,y,z=pos(h)
            if not model or not w or not rt.ready or distance(x,y,z,rt)>150 then dir:release(h) return end
            for _,b in ipairs(bodies) do if b.h==h and b.model==model then return end end
            if #bodies>=16 then release(table.remove(bodies,1)) end
            table.insert(bodies,{h=h,model=model,dir=dir,expires=w.t+90})
        end
        function rt.cleanupCast(dir,handOff)
            for _,h in ipairs(dir:peds()) do
                if exists(h) then
                    if dead(h)==true then rt.keepBody(dir,h)
                    elseif handOff then
                        local x,y,z=pos(h)
                        if z and distance(x,y,z,rt)<145 then dir:release(h) end
                    end
                end
            end
            dir:cleanup("delete")
        end
        function rt.releaseBodies(all)
            if not all and (#bodies==0 or w.t<nextCheck) then return end
            nextCheck=if all then 0 else w.t+.5
            for i=#bodies,1,-1 do
                local b=bodies[i]
                if not exists(b.h) or call("ENTITY::GET_ENTITY_MODEL","h->u64",b.h)~=b.model or dead(b.h)~=true then
                    table.remove(bodies,i)
                else
                    local x,y,z=pos(b.h)
                    if all or w.t>=b.expires or distance(x,y,z,rt)>150 then release(table.remove(bodies,i)) end
                end
            end
        end
        initial.keepBody,initial.cleanupCast,initial.releaseBodies=rt.keepBody,rt.cleanupCast,rt.releaseBodies
    end
    local function flush()
        if rt.scene then Home.clear(context(),rt.scene) end
        Transit.clear(rt)
        if rt.scene then Ownership.clear(context(),rt.scene) end
        if rt.visit then endVisit() end
        if search then search.clear() end
        map.clearLeader()
        rt.officer=nil rt.tags=nil rt.contact=nil rt.labelMode=nil
        rt.marks:cleanup()
        rt.dots=nil
        for _,actor in ipairs(rt.actors) do
            if actor.prior or actor.baseGroup or actor.uniform or actor.postBlock then outside.restore(actor.h,actor) end
        end
        if rt.scene and rt.scene.hold then
            for h,row in pairs(rt.scene.hold) do outside.restore(h,row) end
        end
        if rt.scene and rt.scene.kennel then outside.endKennel(rt.scene,rt) end
        if rt.scene and rt.scene.dogs then
            for h,row in pairs(rt.scene.dogs) do outside.restore(h,row) end
        end
        if rt.scene and rt.scene.escort then rt.scene.escort() end
        if rt.scene and rt.scene.guest then rt.cleanupCast(rt.scene.guest) end
        if rt.scene and rt.scene.wave then rt.cleanupCast(rt.scene.wave) end
        if outside.endDress then outside.endDress() end
        rt.scene=nil
        rt.actors={}
        rt.witnesses={}
        rt.failed=nil
        rt.focus=nil
    end
    -- Discard the editor and input lease on every exit, including routes,
    -- forced story interruptions, missing HUD callbacks and capture errors.
    local function releaseWall()
        pointer.close()
        if journal then journal.search=nil end
        ui.classic=nil ui.switchLayout=nil
        ui.canvas=nil ui.binding=nil ui.setting=nil ui.direct=nil ui.naming=nil
        ui.changed=true
        rt.blind=nil rt.releaseAt=nil
    end
    local function stop()
        diag.note(3)
        guide.clear() guide.menu(false)
        rt.offerTrip=nil
        S.runs.detach(rt,call)
        if studio then studio.close() end
        if layout.api and layout.api.display.release then layout.api.display.release(vise.ui) end
        releaseWall()
        rt.drawFault=nil rt.blind=nil rt.releaseAt=nil
        rt.wallHeld=nil rt.wallClock=nil
        services.silence(vise,rt)
        if S.guard then S.guard.clear() end
        rt.returnChecked,rt.guardFade=nil,nil
        rt.localNews=nil
        rt.raidLocals=nil
        padInput.listen(false)
        padInput.reset()
        rt.gpsSite=nil
        rt.gpsJob=nil
        rt.civilianSites=nil
        rt.street=nil rt.huntZone=nil rt.visitRetry=nil rt.serviceAfter=nil rt.calmAt=nil
        rt.trip=nil
        flush()
        if people then people.clear() end
        rt.releaseBodies(true)
        if w then w.event=nil end
        map.stop()
        ui.talk=nil
        ui.open=false
        ui.releasing=false
        ui.branch=nil
        rt.ready=false
        if clearRequests then clearRequests() end
    end
    local function nearest()
        local best,d=nil,math.huge
        -- A distant pin must not evict the residents at the player's feet.
        local focus=(w.claim and w.claim.site) or rt.pin or (w.job and not w.job.hunt and w.job.active and w.job.site)
        local marked
        if focus then
            local r=distance(rt.x,rt.y,rt.z,C.sites[focus])
            if r<=cfg.spawnRange then marked=r end
        end
        for i,p in ipairs(C.sites) do
            if p.retired then continue end
            local r=distance(rt.x,rt.y,rt.z,p)
            if r<d then d=r best=i end
        end
        if marked and d>cfg.radius then return focus,marked end
        return best,d
    end
    local out=buffer.create(16)
    local function closest(x,y,z,r,posts)
        buffer.fill(out,0,0)
        local all=posts==true
        if call("PED::GET_CLOSEST_PED","v3,f32,b,b,buf,b,b,b,b->b",x,y,z,r,true,true,out,all,all,all,all) then
            local h=buffer.readstring(out,0,16)
            if handle(h) and h~=rt.me and not duty.byHandle(rt,h) then return h end
        end
        return nil
    end
    services.population(rt,call,exists,closest,log)
    -- Native population only. The hook never calls natives. It observes the
    -- coordinates chosen by the game and can return one replacement model.
    local modelRole={}
    local function norm(id)
        return if type(id)=="string" then string.upper(id) else ""
    end
    for _,owner in ipairs(C.rivals) do
        for slot,id in ipairs(C.groups[owner].models) do
            -- Generic compound workers are not unaffiliated criminals merely
            -- because they share an outfit with a managed reinforcement.
            if owner=="Independent" and C.womanModel(id) then continue end
            modelRole[norm(id)]={owner=owner,slot=if owner=="Independent" or owner=="PTT" then 3 else math.min(3,slot)}
        end
    end
    -- Additional native members without director roles.
    for id,owner in pairs(C.members) do
        modelRole[norm(id)]={owner=owner,slot=3}
    end
    for _,id in ipairs({
    "0xE530E201D561E896", -- g_m_m_cmp_ccart_00  -- vise-validate: model-hash
    "0x708B2157705DF8BC", -- g_m_m_cmp_ccart_grd_00  -- vise-validate: model-hash
    "0x24EBDE8C8D81E063", -- g_m_m_cmp_chop_00  -- vise-validate: model-hash
    "0x0E84B9588F32D6CF", -- g_m_m_cmp_chop_grd_00  -- vise-validate: model-hash
    "0x932B9BE7DE2F92F8", -- g_m_m_cmp_cmush_00  -- vise-validate: model-hash
    "0xE3A6DDD7804AD39D", -- g_m_m_cmp_cmush_grd_00  -- vise-validate: model-hash
    "0xBEBFDB72998D5E23", -- g_m_m_cmp_drgkp_grd_00  -- vise-validate: model-hash
    "0xAC60C214EDB55AB7", -- g_m_m_cmp_ectsy_00  -- vise-validate: model-hash
    "0x604BDCAD272422B4", -- g_m_m_cmp_grlab_00  -- vise-validate: model-hash
    "0x8B26CEBE69D22564", -- g_m_m_cmp_indwg_00  -- vise-validate: model-hash
    "0x0C97856545CC05F1", -- g_m_m_cmp_indwg_grd_00  -- vise-validate: model-hash
    "0x7A0C70B1A3894E98", -- g_m_m_cmp_narbr_00  -- vise-validate: model-hash
    "0x68DB25F75050B20C", -- g_m_m_cmp_wpnex_00  -- vise-validate: model-hash
    "0x78887FE89F963AE0", -- g_m_m_cmp_wpnex_grd_00  -- vise-validate: model-hash
    "0xE018217AD4C1AF4F", -- g_m_m_fro_barbw_00  -- vise-validate: model-hash
    "0x412877577E3D366F", -- g_m_m_fro_cigar_00  -- vise-validate: model-hash
    "0xFB846FF0C0C37648", -- g_m_m_fro_exotc_00  -- vise-validate: model-hash
    "0x21976FDE3AD55F1D", -- g_m_m_fro_gasme_00  -- vise-validate: model-hash
    }) do modelRole[norm(id)]={owner="Independent",slot=3} end
    local observations={}
    local loaded,requested={},{}
    outside=components.localSpawns(C,loaded,call,exists,dead,pos,closest,norm,log)
    local filterToken
    local function localSite(x,y,owner)
        local match,dist=nil,cfg.radius^2
        for i,site in ipairs(C.sites) do
            if site.owner==owner and not site.retired then
                local d=(site.x-x)^2+(site.y-y)^2
                if d<dist then match,dist=i,d end
            end
        end
        return match
    end
    -- Only use recent civilian positions. These approximate buffers are from the VISE POI catalog.
    local restricted={
        {-4932,-2544,325},{-4473,-6928,500},{-7167,-6779,675}, -- Mill Station, Maroon Key, Mile Zero
        {-5174,1656,430},{-2775,-2902,200}, -- prison and corrections
        {-2180,-625,980},{-5906,-2420,425},{-7242,3421,400}, -- VCIA, Edwards and Wild Hog
        {-7557,1985,250},{1089,-50,250}, -- Coast Guard
    }
    local function excluded(x,y)
        for _,p in ipairs(restricted) do
            if (x-p[1])^2+(y-p[2])^2<p[3]^2 then return true end
        end
        return false
    end
    local function onSpawn(q)
        if not rt.ready or not w or q.source~="game_hook" or not q.x or not q.y or not q.z then return end
        local original=norm(q.original_model or q.model)
        if ((cfg.encounters and cfg.streetGroups and enabled(w,"street")) or (w.job and w.job.active)) and Ambient[original] and original==norm(q.model) then
            if not excluded(q.x,q.y) then
                local points=rt.civilianSites or {}
                if #points>=64 then table.remove(points,1) end
                table.insert(points,{x=q.x,y=q.y,z=q.z,t=w.t})
                rt.civilianSites=points
            end
            return
        end
        local spec=modelRole[original]
        if not spec or original~=norm(q.model) then return end
        local sites=enabled(w,"sites")
        local placed=sites and outside.locate(original,q.x,q.y,q.z)
        if placed and Extended.sandbox.empty(w,placed,rt.scene) then
            -- locate matched the complete model and authored XYZ of this exterior post.
            if C.sites[placed].owner==spec.owner then return "block" end
            return
        end
        if placed and C.sites[placed].owner==spec.owner and w.bases[placed].owner~=spec.owner then
            -- A street placement is never registered as a defender or target.
            return outside.swap(w,q,placed,spec)
        end
        local i=localSite(q.x,q.y,spec.owner)
        if not i then
            if cfg.encounters and enabled(w,"street") and not w.event and not rt.enc and not rt.street and w.t>=w.encounterAt and w.tension>=w.fire
                and not w.claim and not (w.job and w.job.active and not w.job.hunt) and services.clearOfHunt(rt,q.x,q.y) then
                local d=distance(rt.x,rt.y,rt.z,q)
                if d>25 and d<110 then
                    rt.street={x=q.x,y=q.y,z=q.z,owner=spec.owner,model=original,untilTime=w.t+6}
                end
            end
            return
        end
        if not sites then return end
        local b=w.bases[i]
        if Extended.sandbox.empty(w,i,rt.scene) then
            if outside.post(q,i,original) then return "block" end
            return
        end
        if b.vacantUntil or (spec.slot==1 and ((b.head.due and not b.tasks) or Transit.away(w,i))) then return "block" end
        if outside.independent and b.owner==CREW then
            if not (w.war and w.war.site==i and w.war.attacker==spec.owner) and outside.post(q,i,original) then return "block" end
            return
        end
        S.discover(w,i)
        local owner=b.owner
        local slot=spec.slot
        local replacement
        if owner~=spec.owner then
            local model=C.groups[owner].models[slot]
            -- Keep the observation when streaming lags. Only an authored post
            -- may claim the original model after a missed substitution.
            if outside.appearance then replacement=outside.appearance(owner,slot,q.x,q.y)
            if slot==1 and not b.head.originCrew then
                local appointed=C.womanModel(b.head.look)
                if appointed then appointed=S.crew.uniform(owner,appointed) end
                if appointed and loaded[appointed] and (table.find(C.groups[owner].models,appointed)
                    or table.find(C.groups[owner].outfits or {},appointed)) then
                    replacement=appointed
                end
            end
            elseif loaded[model] then replacement=model end
        end
        if #observations>=60 then table.remove(observations,1) end
        table.insert(observations,{x=q.x,y=q.y,z=q.z,i=i,uid=b.head.uid,owner=owner,
            role=if slot==1 then "officer" else "guard",
            model=norm(replacement or q.model),original=if owner~=spec.owner then original else nil,ends=w.t+12})
        return replacement
    end

    -- Only replay known ambient humans. A model is a visual choice, never
    -- an identity match for another pedestrian who happens to share it.
    local function original(p)
        -- Hiring clears the old rivalry look. The recruit keeps the same
        -- validated model as a bodyguard and as an assigned foreman.
        if p and p.originCrew then return S.crew.model(p,Ambient) end
        if p and C.womanModel(p.look) then return C.womanModel(p.look) end
        if p and p.look and C.members["0x"..p.look:sub(3)] then return "0x"..p.look:sub(3) end
        if p and p.recruited and Ambient[p.look] then return "0x"..p.look:sub(3) end
    end
    local function leadModel(b)
        if b.owner==CREW and not b.head.originCrew and (C.groups[CREW].uniform or 1)>1 then
            return S.crew.uniform(CREW,if C.isWoman(b.head) then C.women[CREW][1] else C.groups[CREW].models[1])
        end
        local civil=original(b.head)
        if civil then return civil end
        local models=C.groups[b.owner].models
        for _,id in ipairs(models) do if norm(id)==b.head.look then return id end end
        return models[1]
    end
    local function requestModels()
        if rt.requestAt and w.t<rt.requestAt then return end
        rt.requestAt=w.t+0.75
        local wanted={}
        local function women(owner)
            for _,id in ipairs(C.women[owner] or {}) do wanted[id]=true end
        end
        local function want(owner)
            for _,hash in ipairs(C.groups[owner].models) do wanted[hash]=true end
            if owner==CREW then for _,id in ipairs(C.groups[CREW].outfits or {}) do wanted[id]=true end end
        end
        local j=w.job
        if j and j.active and not j.hunt then
            local b=w.bases[j.site]
            local d=distance(rt.x,rt.y,rt.z,C.sites[j.site])
            if not b.vacantUntil and j.uid==b.head.uid and d<850 then
                local lead=leadModel(b)
                wanted[lead]=true
                if not requested[lead] then
                    call("STREAMING::REQUEST_MODEL","u64->",lead)
                    requested[lead]=true
                end
                if d<560 then
                    local models=C.groups[b.owner].models
                    women(b.owner)
                    wanted[models[2]]=true
                    if requested[models[2]] or d<300 then wanted[models[3]]=true end
                end
            end
        end
        for i,b in ipairs(w.bases) do
            if not enabled(w,"sites") then break end
            local origin=C.sites[i]
            if origin.retired or b.vacantUntil or b.owner=="Vacant" or Extended.sandbox.empty(w,i,rt.scene) then continue end
            local near=distance(rt.x,rt.y,rt.z,origin)
            if origin.owner~=b.owner and near<850 then
                -- Preload common sentries before a fast approach.
                women(b.owner)
                local models=C.groups[b.owner].models
                wanted[models[2]]=true wanted[models[3]]=true
                if b.owner==CREW then wanted[leadModel(b)]=true end
            end
            if near<560 then
                local lead=original(b.head)
                if lead then wanted[lead]=true end
                if b.vets and (b.owner==CREW or (j and j.active and j.site==i)) then
                    local known=original(S.line(w,i)[1])
                    if known then wanted[known]=true end
                end
                if origin.owner~=b.owner then want(b.owner) end
                if w.war and w.war.site==i then want(b.owner) want(w.war.attacker) end
            end
        end
        for id in pairs(requested) do
            if not wanted[id] then
                call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED","u64->",id)
                requested[id]=nil
                loaded[id]=nil
            end
        end
        for id in pairs(wanted) do
            if not requested[id] or loaded[id]==false then
                call("STREAMING::REQUEST_MODEL","u64->",id)
                requested[id]=true
            end
            loaded[id]=call("STREAMING::HAS_MODEL_LOADED","u64->b",id)==true
        end
    end
    clearRequests=function()
        outside.clear()
        for id in pairs(requested) do call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED","u64->",id) end
        table.clear(requested)
        table.clear(loaded)
        table.clear(observations)
        rt.street=nil
        rt.enc=nil
        rt.requestAt=nil
    end
    local function enableFilter()
        if filterToken or w.t<(rt.nextHook or 0) then return end
        rt.nextHook=w.t+15
        if vise.spawn and vise.spawn.on_ped then
            local ok,token=pcall(vise.spawn.on_ped,onSpawn)
            if ok and type(token)=="number" then filterToken=token log("Native population filter registered.") return end
        end
        if not rt.warnedSpawn then
            rt.warnedSpawn=true
            notify("VISE spawn bridge unavailable","Check VISE Core and Luau in this runner.",10)
        end
    end

    local function openSite(i)
        flush()
        local b=w.bases[i]
        local a=w.war and w.war.site==i and not Transit.moving(w) and w.war
        local guard=if not b.vacantUntil and b.vets then S.line(w,i)[1] else nil
        diag.note(18)
        rt.scene={i=i,uid=b.head.uid,owner=if b.vacantUntil then CREW else b.owner,handoff=b.vacantUntil,center=C.sites[i],battle=a and a.attacker or nil,
            original=not b.vacantUntil and original(b.head),guardModel=original(guard),returningGuard=guard,
            seen=false,aware=0,scan=0,probe=0,since=w.t,roster={},raiders=0}
    end

    local function register(s,h,owner,role,resident,confirmed)
        if not exists(h) or h==rt.me or duty.byHandle(rt,h) or s.roster[h] or dead(h)~=false then return end
        if resident and (people.namedResident(h) or (owner~=s.center.owner and not confirmed)) then return end
        if resident and owner==CREW and outside.independent then
            if confirmed and not s.handoff and s.owner==CREW then
                local row=outside.standby(s,h,rt.me)
                if row then people.site(s,row,false,false) end
            end
            return
        end
        if resident and owner==CREW and role=="officer" then
            -- A post on the perimeter or a generic replacement in a hired
            -- manager's slot must never silently inherit their identity.
            local x,y,z=pos(h)
            if s.handoff or w.bases[s.i].head.originCrew or not z or math.abs(z-s.center.z)>4
                or distance(x,y,z,s.center)>20 then role="guard" end
        end
        local row={h=h,owner=owner,role=role,resident=resident}
        row.postModel=norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",h))
        row.homePost=owner==CREW and s.owner==CREW and role~="raider"
        row.transferred=resident and confirmed and owner~=s.center.owner
        row.staff=row.transferred and role=="guard"
        s.roster[h]=row
        if not resident and owner==CREW and role=="officer" then
            local p=w.bases[s.i].head
            if p.originCrew then S.crew.dress(p,h,norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",h)),call,Ambient) end
        end
        local returning=not resident and ((role=="officer" and s.original) or (role=="guard" and s.guardModel))
            and Ambient[norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",h))]
        if returning or owner~=C.sites[s.i].owner then outside.affinity(row,h,rt.me,s.i,true,returning or confirmed,s.battle) end
        if role=="raider" then s.raiders+=1 end
        table.insert(rt.actors,row)
    end

    local function contracted(s)
        local j=w.job
        return j and j.active and j.site==s.i and j.uid==s.uid and s.owner~=CREW and not w.claim
    end
    local function guardDuty(s,waiting)
        if s.dogs then
            for h,row in pairs(s.dogs) do
                if exists(h) and dead(h)==false then outside.duty(row,rt.me,w.t,NPC,s.roster,s.dogs,rt) end
            end
        end
        if waiting then
            for _,p in ipairs(rt.actors) do
                if (p.transferred or p.owner==CREW) and not p.down and exists(p.h) and dead(p.h)==false then
                    outside.duty(p,rt.me,w.t,NPC,s.roster,s.dogs,rt)
                end
            end
        end
    end
    local function identify(s,waiting)
        if not s.checkedPosts then
            s.checkedPosts=true
            outside.posts(s,rt,modelRole,register,people.namedResident)
        end
        -- Keep a crowded approach from doing sixty world queries in a tick.
        local budget,scanned=6,false
        for index=#observations,1,-1 do
            local r=observations[index]
            if w.t>r.ends or w.bases[r.i].head.uid~=r.uid or w.bases[r.i].owner~=r.owner then
                table.remove(observations,index)
            elseif r.i==s.i and w.t>=(r.retry or 0) and budget>0 then
                budget-=1
                local h=closest(r.x,r.y,r.z,5,r.original~=nil)
                local model=if h and exists(h) then norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",h)) else nil
                if r.original and (not h or s.roster[h] or (model~=r.original and model~=r.model))
                    and not scanned and rt.candidates then
                    scanned=true
                    for _,other in ipairs(rt.candidates(r.x,r.y,r.z,2) or {}) do
                        if other==rt.me or s.roster[other] or duty.byHandle(rt,other) or not exists(other) then continue end
                        local id=norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",other))
                        if id==r.original or id==r.model then h=other model=id break end
                    end
                end
                if model and r.original and (model==r.original or model==r.model) then
                    local x,y,z=pos(h)
                    -- A loaded swap can still have the former gang's script.
                    -- Check the original post using the observed spawn model.
                    if s.bind and (model==r.original or call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)) then
                        s.bind(h,r.original,x,y,z)
                    elseif z and model~=r.original
                        and (x-r.x)^2+(y-r.y)^2+(z-r.z)^2<=1.5^2
                        and call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)==false
                        and call("PED::_IS_PED_A_COP","h->b",h)==false and call("PED::IS_PED_A_PLAYER","h->b",h)==false
                        and h~=rt.me and not duty.byHandle(rt,h) and not people.namedResident(h) then
                        register(s,h,r.owner,r.role,true,true)
                    end
                elseif model and model==r.model then
                    register(s,h,r.owner,r.role,true)
                end
                if h and s.roster[h] and (model==r.model or model==r.original) then
                    table.remove(observations,index)
                else
                    r.retry=w.t+.25+(index%6)*.08
                end
            end
        end
        -- Catch an operation already populated when the script was enabled.
        -- Probes only find existing actors. No NPC is created, moved or deleted.
        -- Offset repeat post discovery by one update if a defense scan
        -- is also due. Never delay first contact or existing staff checks.
        local due=s.postAt
        if s.probePosts and w.t>=(due or 0) then
            if due and w.t-due<.08 and s.coverScan and w.t>=s.coverScan and w.t-s.coverScan<.08
                and w.t>=(s.shiftPost or 0) then
                s.shiftPost=w.t+1
            else
                s.postAt=w.t+.22
                s.probePosts()
            end
            for h,row in pairs(s.hold or {}) do
                if outside.checkPost(s,row,rt.me,w.t,rt.guard,duty.at(rt,2)) then
                    people.site(s,row,false,hit(h,rt.me) or hit(h,rt.car))
                end
            end
        end
        if s.dogs or waiting then guardDuty(s,waiting) end
        -- A foreman can take several seconds to stream. Keep reconciling
        -- the scripted defenders at the gate throughout that interval.
        if waiting then return end
        -- During a raid, use the verified participant sweep instead of
        -- claiming a passerby on a uniform and proximity alone.
        if not s.battle and w.t>=(s.nextProbe or 0) then
            s.nextProbe=w.t+0.36
            local p=s.center
            local angle=s.probe*2.399963
            local r=(s.probe%5)*9
            s.probe+=1
            local h=closest(p.x+math.cos(angle)*r,p.y+math.sin(angle)*r,p.z,18)
            s.visitor=s.visitor or h
            if h and #rt.actors<18 and not s.roster[h] and exists(h) and s.owner==p.owner then
                local spec=modelRole[norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",h))]
                local x,y=pos(h)
                if spec and x and spec.owner==s.owner and localSite(x,y,spec.owner)==s.i then
                    register(s,h,s.owner,if spec.slot==1 then "officer" else "guard",true)
                end
            end
        end
        if s.handoff or rt.focus or w.claim or w.bases[s.i].head.due or Transit.away(w,s.i)
            or (s.battle and w.war and w.war.leaderDown) then return end
        local urgent=contracted(s)
        -- A queued creation can appear after the director times out. Check
        -- its requested spot before asking the game for another actor.
        local last=s.missing
        if s.owner==CREW and outside.independent and last and last.verify and not s.battle
            and w.t<last.untilTime and w.t>=(last.scanAt or 0) then
            last.scanAt=w.t+.25
            local found=last.verify(last.x,last.y,last.z,2.8)
            if #found==1 and last.before and not last.before[found[1]] then
                local h=found[1]
                register(s,h,s.owner,"officer")
                if s.roster[h] then
                    s.roster[h].onDuty=true
                    rt.deployment.accept(s,last,h)
                    log("Foreman confirmed after delay / "..s.center.label)
                end
            end
        elseif (urgent or (s.owner==CREW and not outside.independent)) and last then
            if s.owner==CREW and Ambient[last.model] then
                -- An ambient model can also be a customer already at this post.
                -- Reconcile one new, verified arrival before trying another.
                if last.before and w.t>=(last.scanAt or 0) then
                    last.scanAt=w.t+.25
                    local match
                    for _,h in ipairs(rt.candidates(last.x,last.y,last.z,2.8) or {}) do
                        if last.before[h] or h==rt.me or s.roster[h] or duty.byHandle(rt,h)
                            or not exists(h) or dead(h)~=false or norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",h))~=last.model
                            or call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)~=false
                            or call("PED::IS_PED_A_PLAYER","h->b",h)~=false or people.namedResident(h) then continue end
                        if match then match=nil last.before=nil break end
                        match=h
                    end
                    if match then
                        -- Borrow this actor for the visit. It never enters the
                        -- director's delete list on an inferred match alone.
                        register(s,match,s.owner,"officer")
                    end
                end
            else
                local h=closest(last.x,last.y,last.z,2.8)
                if exists(h) and norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",h))==last.model
                    and (s.owner~=CREW or (not people.namedResident(h)
                        and call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)==false)) then
                    register(s,h,s.owner,"officer")
                end
            end
        end
        -- A passing member on the edge of the block isn't the contract lead.
        -- A deliberate director placement (including a last-resort one) wins.
        local choice,best=nil,math.huge
        for _,a in ipairs(rt.actors) do
            if a.role~="raider" and not a.down and exists(a.h) then
                if s.original and not s.stock then
                    if a.role~="officer" then continue end
                    if a.resident and (not a.transferred or norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",a.h))~=norm(s.original)) then continue end
                end
                if not (s.original and not a.resident and a.role=="officer") then
                    local presented=C.womanModel(call("ENTITY::GET_ENTITY_MODEL","h->u64",a.h))
                    if (presented~=nil)~=C.isWoman(w.bases[s.i].head) then continue end
                end
                if urgent then
                    if not a.resident and a.role=="officer" then choice=a break end
                    local x,y,z=pos(a.h)
                    local d=distance(x,y,z,s.center)
                    if d<=12 and math.abs(z-s.center.z)<=4 and dead(a.h)==false
                        and call("PED::IS_PED_INCAPACITATED","h->b",a.h)~=true then
                        local score=d+(if a.role=="officer" then 0 else 2)
                        if score<best then choice=a best=score end
                    end
                    continue
                end
                if a.staff or a.arrived or (s.owner==CREW and (a.role~="officer"
                    or a.resident and (w.t-s.since<4 or call("PED::IS_PED_FLEEING","h->b",a.h)))) then continue end
                if a.role=="officer" then choice=a break end
                if not choice and w.t-s.since>=4 then choice=a end
            end
        end
        if choice then
            s.missing=nil s.retryAt=nil s.noSpace=nil s.loadFailed=nil
            choice.role="head"
            rt.focus=choice.h
            if urgent then
                local x,y,z=pos(choice.h)
                log(string.format("Contract position / %s / %.1f m from base / %s",s.center.label,
                    distance(x,y,z,s.center),if choice.resident then "resident" else "director"))
            end
            if s.owner~=CREW and w.job and w.job.active and w.job.site==s.i and w.options.alerts
                and (rt.alertJob~=w.job or w.t>=(rt.nextTargetAlert or 0)) then
                rt.alertJob=w.job rt.nextTargetAlert=w.t+45
                notify(if journal.rivalIds[s.uid] then "Rival nearby" else "Target nearby",S.rank(w,s.i).." "..S.displayName(w.job).."  /  "..C.groups[s.owner].label,4)
            end
        end
    end


    local function updateLeader()
        local s,h=rt.scene,rt.focus
        if rt.visit and rt.visit.hunt then
            map.clearLeader()
            local lead,x,y,z=search.lead(w)
            rt.officer=if lead then {h=lead,i=0,uid=w.job.uid,wx=x,wy=y,wz=z,owner="Civilian"} else nil
            return
        end
        if rt.visit and rt.visit.e.field and rt.visit.e==w.event then
            local e=rt.visit.e
            s={i=e.site,owner=e.owner,uid=e.uid}
            h=rt.visit.lead
        end
        rt.officer=nil
        if not s or not h or w.claim or s.owner==CREW or w.bases[s.i].head.uid~=s.uid
            or not exists(h) or dead(h)~=false then map.clearLeader() return end
        local x,y,z=pos(h)
        -- A live lead on the far edge can be just beyond the normal icon range.
        if not z or ((x-rt.x)^2+(y-rt.y)^2>cfg.leaveRange^2 and not
            (s.center and contracted(s) and distance(rt.x,rt.y,rt.z,s.center)<=cfg.spawnRange
                and distance(x,y,z,s.center)<=cfg.radius)) then map.clearLeader() return end
        map.leader(w,h,s.i,x,y,z)
        rt.officer={h=h,i=s.i,uid=s.uid,wx=x,wy=y,wz=z,owner=s.owner}
    end
    -- VISE has no separate pause-map display flag. These unlabelled entity
    -- dots only live during local gameplay. Never add a custom map category,
    -- route, or another dot under an existing leader or contract marker.
    local function radar(s)
        if s and (s.handoff or s.owner=="Vacant" or s.owner~=w.bases[s.i].owner
            or not S.mapKnown(w,s.i) or distance(rt.x,rt.y,rt.z,s.center)>cfg.spawnRange) then s=nil end
        if not s then
            if rt.dots then rt.marks:cleanup() rt.dots=nil end
            return
        end
        local dots=rt.dots or {}
        local home=s.owner==CREW
        local function mark(row,visitor)
            local h=row.h
            if not h or h==rt.me or row.down or row.unknown or row.owner==CREW
                or duty.byHandle(rt,h) or (s.hold and s.hold[h]) or map.hasActor(h) then return end
            if visitor then
                -- Only confirmed aggressors from the live raid's threat scan.
                if not home or not s.battle or s.roster[h] or not row.victim or w.t>row.untilTime then return end
            elseif home then
                if not s.battle or row.role~="raider" or row.owner~=s.battle then return end
            elseif row.role=="raider" or row.owner~=s.owner then return end
            local model=if visitor then row.model else row.postModel
            if not model or model=="" then return end
            local entry=dots[row]
            -- Reuse this visit's live checks. A pending wave can skip runSite.
            if not entry or row.checkedAt~=w.t then
                if not exists(h) or dead(h)~=false or norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",h))~=model then return end
            end
            local x,y,z=pos(h)
            if distance(x,y,z,s.center)>cfg.spawnRange or distance(x,y,z,rt)>cfg.spawnRange then return end
            if not entry then
                local id=rt.marks:add_entity_blip(h,{style=0x1857A152,color=Nav.COLORS.RED,scale=.72})
                if not id then return end
                entry={id=id}
                dots[row]=entry
            end
            entry.keep=true
        end
        for _,row in pairs(s.roster) do mark(row) end
        if home and s.intruders then for _,row in pairs(s.intruders) do mark(row,true) end end
        for row,entry in pairs(dots) do
            if entry.keep then entry.keep=nil
            else rt.marks:remove_blip(entry.id) dots[row]=nil end
        end
        rt.dots=if next(dots) then dots else nil
    end
    local raised=personnel.optics(call)
    local survey=content.sight(call,rt,closest,exists,dead,pos,GameKit,log)
    local function updateLabels(fresh)
        local v=rt.view
        if not v or not rt.ready or ui.open or ui.talk then
            if rt.optic then survey(people,nil) rt.optic=nil end
            rt.labelMode=nil
            return
        end
        rt.labelAt=rt.hudTime
        local o=w.options
        local focus=false
        if o.names~=1 then
            local flag=call("PLAYER::IS_SPECIAL_ABILITY_ACTIVE","h,i32->b",rt.me,0)
            local now=vise.perf.now_ms()
            if o.names==2 and now>=(rt.sampleAt or 0) then
                local meter=call("PLAYER::_GET_PLAYER_SPECIAL_ABILITY_METER","h,i32->f32",rt.me,0)
                if type(meter)=="number" and meter>=0 and meter<=101 then
                    if rt.meter and rt.meter>meter and rt.meterPed==rt.me and now-rt.sampleAt<350 then
                        rt.drain=now+260
                    end
                    rt.meter=meter rt.meterPed=rt.me
                end
                rt.sampleAt=now+75
            end
            focus=flag==true or flag==1 or (o.names==2 and now<(rt.drain or 0))
            if focus and not rt.ability then log("Focus labels / "..(if flag==true or flag==1 then "active" else "meter")) end
        end
        local lens,reach,fov,optic=false,nil,nil,nil
        if o.names~=1 then lens,reach,fov,optic=raised(rt.me,vise.perf.now_ms()) end
        if optic~=rt.optic or (lens and rt.opticPed~=rt.me) then
            fresh=true
            rt.optic,rt.opticPed=optic,rt.me
            survey(people,nil)
        end
        local retained=o.names==2 and not focus and not lens and next(people.identified)~=nil
        local mode=if o.names==3 or focus or lens or retained then (if enabled(w,"only") then 4 else o.who) else 0
        if mode~=rt.labelMode or focus~=rt.ability then fresh=true end
        rt.labelMode=mode rt.ability=focus
        if fresh then
            if mode~=0 then people.lens(lens,retained,reach) end
            local t=rt.officer
            local leader
            if t and mode~=0 and (not retained or people.identified[t.h]==t.uid) and people.closeEnough(t.wx,t.wy,t.wz) and (mode~=4 or (w.job and w.job.active and w.job.site==t.i))
                and exists(t.h) and call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",rt.me,t.h,true,false)==true then
                leader=table.clone(t)
                leader.job=w.job and w.job.active and w.job.site==t.i
                leader.focus=focus
                leader.name=if t.i==0 then w.job.name else S.displayName(w.bases[t.i].head)
                leader.info=if t.i==0 then search.detail() else C.groups[t.owner].label.." / "..S.rank(w,t.i)
                local state=people.injury(t.uid)
                if state then leader.info..=" / "..state
                elseif t.i~=0 and w.bases[t.i].head.hurtAt then leader.info..=" / Remembers you" end
                leader.disposition=people.disposition(t.h,t.uid,journal.rivalIds[t.uid])
            end
            local all=mode==1 or mode==2
            if focus and all and not lens then people.focusContact() end
            if lens then
                survey(people,w.t,reach,fov,leader,not all,o.sbOptics)
                if leader and (people.identified[leader.h]~=leader.uid or not people.subject(leader.h)) then leader=nil end
            end
            rt.tags=if all then people.tags(leader,mode==2,retained) elseif leader then {leader} else nil
            rt.contact=if all and not lens and not retained then people.contact() else nil
            if mode==2 and rt.contact and not C.groups[rt.contact.owner] then rt.contact=nil end
        end
        v.tags=rt.tags v.contact=rt.contact
        if rt.tags then
            for _,t in ipairs(rt.tags) do
                people.project(GameKit,t,fresh)
                if t.i==0 and t.job then search.identify(w,t,people) end
            end
        end
    end

    local function engage(a,target)
        local traveling=duty.member(rt,a)
        if traveling and (a.waiting or a.holdFire or a.needsAid or a.aidCheck) then return end
        if a.owner==CREW then
            local scene=rt.scene
            local peer=(scene and (scene.roster[target] or (scene.dogs and scene.dogs[target])
                or (scene.hold and scene.hold[target]))) or (rt.outside and rt.outside[target])
            if not target or target==rt.me or target==rt.car or duty.byHandle(rt,target)
                or (peer and peer.owner==CREW) then return end
            if a.station then
                if not outside.allow(a,rt.me,scene,target) then return end
                if not a.equipped then
                    a.equipped=true
                    local kit=NPC.LOADOUTS and NPC.LOADOUTS.POLICE_OFFICER
                    if kit and NPC.give_loadout then pcall(NPC.give_loadout,a.h,kit) end
                    call("PED::SET_PED_FLEE_ATTRIBUTES","h,i32,b->",a.h,0,false)
                end
            elseif a.postBlock then outside.ready(a) end
        end
        if a.owner==CREW and not traveling then a.defenseUntil=w.t+5 end
        if a.against==target then
            if w.t<(a.nextTask or 0) then return end
            if a.owner==CREW and call("PED::IS_PED_IN_COMBAT","h,h->b",a.h,target)==true
                and (traveling or call("PED::IS_PED_SHOOTING","h->b",a.h)==true
                    or call("PED::IS_PED_RELOADING","h->b",a.h)==true
                    or call("PED::IS_PED_IN_MELEE_COMBAT","h->b",a.h)==true
                    or call("PED::_IS_PED_TARGETTING_ENTITY","h,h,b->b",a.h,target,false)==true) then
                a.nextTask=w.t+2.75
                return
            end
        end
        if NPC.set_combat_target(a.h,target) then
            a.against=target
            a.nextTask=w.t+(if a.owner==CREW then 2.75 else 5)
        end
    end
    local function inCombat(h)
        return call("PED::IS_PED_IN_COMBAT","h,h->b",h,rt.me)==true
    end
    local function spots(h,limit)
        if inCombat(h) then return true,true end
        local x,y,z=pos(h)
        if not x or not z or math.abs(z-rt.z)>6 then return false end
        local dx,dy=rt.x-x,rt.y-y
        local d=math.sqrt(dx*dx+dy*dy)
        if d>limit then return false end
        local fx,fy=call("ENTITY::GET_ENTITY_FORWARD_VECTOR","h->v3",h)
        if d>2.25 and (not fx or fx*dx+fy*dy<0.62*d) then return false end
        return call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",h,rt.me,true,false)==true
    end
    local function responsible(h)
        if hit(h,rt.me) or hit(h,rt.car) then return true end
        local src=call("PED::GET_PED_SOURCE_OF_DEATH","h->h",h)
        return handle(src) and (src==rt.me or src==rt.car)
    end
    local function sample(s,exclude)
        -- Nearest-ped probes supplement full monitoring of the local cast.
        -- They cannot guarantee coverage of all traffic, especially outside the block.
        local harm=false
        local nearby=closest(rt.x,rt.y,rt.z,12)
        if nearby and nearby~=rt.focus and nearby~=exclude then rt.witnesses[nearby]=w.t end
        for n=0,3 do
            local angle=(s.scan+n*3)*math.pi/6
            local r=if s.scan%2==0 then 9 else 24
            local h=closest(s.center.x+math.sin(angle)*r,s.center.y+math.cos(angle)*r,s.center.z,13)
            if h and h~=rt.focus and h~=exclude and exists(h) then rt.witnesses[h]=w.t end
        end
        s.scan=(s.scan+1)%12
        for h,last in pairs(rt.witnesses) do
            if last+3<w.t or h==rt.focus or h==exclude or not exists(h) then rt.witnesses[h]=nil
            elseif hit(h,rt.me) or hit(h,rt.car) then harm=true end
        end
        return harm
    end
    -- Street events and temporary contract leads have independent cleanup.
    local function helpPressed()
        if not ui.open and not ui.talk and w.t<=(rt.helpUntil or -1) then rt.helpUntil=nil return true end
        return false
    end
    context=function(dt)
        return {call=call,exists=exists,dead=dead,pos=pos,engage=engage,inCombat=inCombat,hit=hit,NPC=NPC,
            parking=personnel.parking,journal=journal,
            w=w,rt=rt,log=log,vise=vise,dt=dt or .1,S=S,C=C,people=people,notify=notify,ui=ui,pressed=helpPressed}
    end
    local visitors=NPC.Director.new({auto_cleanup_on_unload=false})
    endVisit=function(reason)
        if not rt.visit then return end
        if rt.visit.hunt then
            local v=rt.visit.roaming
            search.clear() rt.witnesses={} rt.huntZone=nil
            rt.visit=v
            if not v then return end
        end
        local ended=rt.visit.e
        if ended.pendingDiscovery then
            log("Encounter left unseen / "..ended.kind.." / "..(reason or "cast lost"))
            rt.visitRetry=w.t+cfg.visitRetry
        end
        if rt.visit.e.field then
            local j=w.job
            if j and j.uid==rt.visit.e.person and rt.visit.announced then
                j.outing=nil
                if j.flags.public then j.flags.public=false end
                S.say(w,"Contracts","Sighting ended. Find "..S.displayName(j).." at "..C.sites[j.site].label..".")
            end
            map.clearLeader()
            rt.witnesses={}
        end
        map.encounter(w,nil)
        rt.helpUntil=nil
        people.outcomes()
        if ended.approached then log("Encounter ended / "..ended.kind.." / "..(reason or rt.visit.outcome or "left scene")) end
        if ended.approached and not ended.field then
            for _,a in ipairs(rt.visit.actors) do
                people.detach(a)
                if not rt.visit.drive and exists(a.h) and dead(a.h)==false and not a.prone and not inCombat(a.h)
                    and call("PED::IS_PED_INCAPACITATED","h->b",a.h)==false then
                    call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS","h,b->",a.h,false)
                    if ended.kind=="Funeral" or rt.visit.phase=="talking" then NPC.set_ambient_wander(a.h) end
                end
            end
        end
        if ended.approached and rt.visit.drive then rt.visit.drive.releaseOnly=true end
        Incident.clear(context(),rt.visit)
        rt.cleanupCast(visitors,ended.approached and not ended.field)
        rt.visit=nil
        w.event=nil
    end
    local function dry(p)
        local height=buffer.create(16)
        local wet=call("WATER::GET_WATER_HEIGHT_NO_WAVES","v3,buf->b",p.x,p.y,p.z+.5,height)
        return wet==false or (wet==true and buffer.readf32(height,0)<p.z-.1)
    end
    local function surface(x,y,z)
        local ground,normal=buffer.create(4),buffer.create(16)
        if call("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD","v3,buf,buf->b",x,y,z,ground,normal)
            and buffer.readf32(normal,8)>=.85 then return buffer.readf32(ground,0) end
    end
    local function walkable(x,y,z,site,source,allowInside)
        local p
        local crewPost=site and rt.scene and rt.scene.center==site and rt.scene.owner==CREW and not rt.scene.battle
        local raidPost=site and rt.scene and rt.scene.center==site and rt.scene.battle~=nil
        if source=="huntGround" then
            -- A venue is a map landmark, not an exact pedestrian position.
            -- Read loaded collision at street height. A second, local height
            -- reference is useful on sloping lots and landmarks over a road.
            -- Gino's garage can report only its lower slab, even from above.
            -- Skip that pocket for the whole party, not the surrounding lot.
            if excluded(x,y) or (x+963.1)^2+(y+1010.9)^2<12^2 then return nil,"restricted" end
            local floor=surface(x,y,z+2.1)
            local localZ=rt.z and math.abs(rt.z-z)
            if (not floor or math.abs(floor-z)>3.1) and localZ and localZ>1 and localZ<=12
                and (rt.x-x)^2+(rt.y-y)^2<150^2 then
                local other=surface(x,y,rt.z+1.65)
                if other and math.abs(other-rt.z)<2.5 then floor=other end
            end
            if not floor then return nil,"ground" end
            if not (math.abs(floor-z)<3.1 or (math.abs(floor-z)<=12 and localZ and math.abs(floor-rt.z)<2.5
                and (rt.x-x)^2+(rt.y-y)^2<150^2)) then return nil,"height" end
            for k=0,3 do
                local a=k*math.pi/2
                local side=surface(x+.72*math.cos(a),y+.72*math.sin(a),floor+1.9)
                if not side or not (math.abs(side-floor)<=.35) then return nil,"edge" end
            end
            p={x=x,y=y,z=floor,source=source}
        elseif source=="terrain" then
            -- Loaded collision is enough for the contract lead. A deck can
            -- have a flat, dry floor without any pedestrian routing at all.
            local floor=surface(x,y,z+2)
            if not floor or not (floor<=z+1.5) then return nil,"ground" end
            p={x=x,y=y,z=floor}
        elseif source=="mesh" then
            -- VISE 0.5 Pathfind::closest_navmesh_point returns a zero vector on failure.
            local a,b,c=call("PATH::_FIND_CLOSEST_NAVMESH_POINT","v3,f32,i32->v3",x,y,z,25,0)
            if not c or (a==0 and b==0 and c==0) then return nil,"mesh" end
            p={x=a,y=b,z=c}
        elseif source=="civilian" or source=="footpath" then
            local floor=surface(x,y,z+2)
            if not floor or not (math.abs(floor-z)<=1.5) then return nil,"ground" end
            p={x=x,y=y,z=floor}
        else
            local buf=buffer.create(16)
            -- PATH uses Z <= -200 to look up ground. Never use the sentinel as a spawn height.
            local probe=if source=="auto" then -201 else z
            if not call("PATH::GET_SAFE_COORD_FOR_PED","v3,b,buf,i32->b",x,y,probe,true,buf,0) then return nil,source or "path" end
            p={x=buffer.readf32(buf,0),y=buffer.readf32(buf,4),z=buffer.readf32(buf,8)}
        end
        if site then
            local d=distance(p.x,p.y,p.z,site)
            if not (distance(x,y,z,p)<=25 and d<=cfg.radius-10) then return nil,"bounds" end
            -- The map pin can be on a raised structure. Accept lower terrain only
            -- if the ground agrees with the proposed position. Never extend the roof limit.
            if not (p.z<=site.z+5 and p.z>=site.z-15) then return nil,"height" end
            if p.z<site.z-5 then
                local floor=surface(p.x,p.y,p.z+2)
                if not floor or not (math.abs(floor-p.z)<=1.5) then return nil,"ground" end
            end
            if d>40 then
                for _,op in ipairs(C.sites) do
                    if not op.retired and op~=site and distance(p.x,p.y,p.z,op)<d then return nil,"adjacent" end
                end
            end
            local job=w.job and w.job.active and C.sites[w.job.site]==site
            if distance(rt.x,rt.y,rt.z,p)<(if job or source=="terrain" and not crewPost then 4 else 12) then return nil,"player" end
            if not dry(p) then return nil,"water" end
            if call("PATH::IS_POINT_ON_ROAD","v3->b",p.x,p.y,p.z)~=false then return nil,"road" end
            if closest(p.x,p.y,p.z,3,crewPost or raidPost) or exists(call("VEHICLE::GET_CLOSEST_VEHICLE","v3,f32,u64,i32->h",p.x,p.y,p.z,3,0,0)) then return nil,"occupied" end
            if source=="terrain" then
                for k=0,3 do
                    local a=k*math.pi/2
                    local side=surface(x+.65*math.cos(a),y+.65*math.sin(a),p.z+2.1)
                    if not side or not (math.abs(side-p.z)<=.38) then return nil,"edge" end
                end
            end
            p.source=source or "path"
        elseif source~="huntGround" and (not (distance(x,y,z,p)<=(if source=="roam" then 10 else 3)) or excluded(p.x,p.y)) then return nil end
        local interior=call("INTERIOR::GET_INTERIOR_AT_COORDS","v3->i32",p.x,p.y,if source=="huntGround" then p.z+.85 else p.z)
        -- Diner and strip-mall volumes can extend over the entire street.
        -- Only override the volume when both collision queries say outdoors.
        -- The normal overhead, deck and landing checks still apply below.
        if (source=="huntGround" or raidPost) and type(interior)=="number" and interior>0
            and call("INTERIOR::IS_COLLISION_MARKED_OUTSIDE","v3->b",p.x,p.y,p.z+.85)==true
            and call("INTERIOR::GET_INTERIOR_FROM_COLLISION","v3->i32",p.x,p.y,p.z+.85)==0 then
            if raidPost then
                local floor=surface(p.x,p.y,p.z+1.5)
                if not floor or math.abs(floor-p.z)>.6 then return nil,"ground" end
            end
            interior=0
        end
        if interior~=0 and interior~=-1 then
            -- A crew post inside a building needs a verified route, the
            -- player's own loaded interior and a position on the same floor.
            if source=="huntGround" then
                -- An interior volume alone can be a locked shell. Only a
                -- contract in the player's actual, loaded room may use it.
                if not allowInside or type(interior)~="number" or interior<=0 or not rt.z or math.abs(rt.z-p.z)>1.8
                    or call("INTERIOR::GET_INTERIOR_FROM_ENTITY","h->i32",rt.me)~=interior
                    or call("INTERIOR::IS_INTERIOR_READY","i32->b",interior)~=true then return nil,"interior" end
                local a,b,c=call("PATH::_FIND_CLOSEST_NAVMESH_POINT","v3,f32,i32->v3",p.x,p.y,p.z,1,0)
                if not c or (a==0 and b==0 and c==0) or not ((a-p.x)^2+(b-p.y)^2<=.65^2 and math.abs(c-p.z)<=.4)
                    or call("INTERIOR::GET_INTERIOR_AT_COORDS","v3->i32",a,b,c+.85)~=interior then return nil,"interior" end
            elseif not (site and ((w.job and w.job.active and C.sites[w.job.site]==site)
                    or (crewPost and math.abs(rt.z-p.z)<=3 and call("INTERIOR::GET_INTERIOR_AT_COORDS","v3->i32",rt.x,rt.y,rt.z)==interior))
                and interior and interior>0 and distance(p.x,p.y,p.z,site)<=20
                and (not source or source=="mesh" or source=="auto")
                and call("INTERIOR::GET_INTERIOR_AT_COORDS","v3->i32",site.x,site.y,site.z)==interior
                and call("INTERIOR::IS_INTERIOR_READY","i32->b",interior)==true) then return nil,"interior" end
            p.interior=interior
        elseif source=="huntGround" then
            -- An unmarked garage slab can be flat and dry beneath the
            -- street. Only a verified interior may have a roof overhead.
            local top=surface(p.x,p.y,p.z+18)
            if not top or math.abs(top-p.z)>.6 then return nil,"covered" end
        end
        if not site then
            for _,op in ipairs(C.sites) do if not op.retired and distance(p.x,p.y,p.z,op)<cfg.radius+28 then return nil end end
        end
        return p
    end
    local function openSearch()
        rt.huntVehicles=rt.huntVehicles or Extended.huntVehicles({vise=vise,rt=rt,call=call,exists=exists,dead=dead,
            pos=pos,log=log,parking=personnel.parking,NPC=NPC})
        return content.search(S,rt,content.huntParty(C,NPC,rt,call,exists,dead,pos,walkable,log,function() return enabled(w,"tough") end,rt.huntVehicles),
            call,exists,dead,pos,hit,responsible,engage,spots,inCombat,sample)
    end
    search=openSearch()
    local raid,accompany,standDown,residents=content.raid(C,NPC,rt,walkable,register,exists,dead,log,call,components.deployment)
    -- Named VISE venue coordinates. These are probes, never unchecked spawn positions.
    local shacks={{-4488.2,-4440.7,2},{-4504.7,-4432.5,4.4},{-4509.9,-4430.2,4.3}}
    -- Most sites already have a cast. Give those actors first refusal. If an
    -- accepted job has no host, try close spots before the outer edge of the site.
    local function ensureTarget(s,dt)
        if s.handoff or Transit.away(w,s.i) then return end
        local job=contracted(s)
        local j=if job then w.job else w.bases[s.i].head
        -- Let resident replacements report for duty first. During GTA's own
        -- regroup period there may be no population callbacks at this site.
        local staffing=s.owner==CREW and not s.battle and not s.staffed and not rt.failed and w.t-s.since>=4
        local active=job or ((staffing or (s.owner~=CREW and s.original and not s.stock)) and not w.claim and not j.due
            and not (s.battle and w.war and w.war.leaderDown))
        if s.guest and s.guest:pending_count()>0 then
            if (not active and not (s.pendingCrew and s.battle)) or rt.focus then
                rt.cleanupCast(s.guest) s.guest=nil s.leadLoading=nil
                return
            end
            s.guest:tick(dt)
            return
        end
        if not active or rt.focus or rt.visit then return end
        local site=s.center
        if distance(rt.x,rt.y,rt.z,site)>cfg.spawnRange or w.t<(s.retryAt or 0) then return end
        -- Probe the actual pin first. Navigation can move a query up to 25 m,
        -- so compare the returned positions before accepting a distant one.
        local phase=s.probePhase or 1
        local p,best,rejected=nil,math.huge,s.rejected or {}
        local building=job and call("INTERIOR::GET_INTERIOR_AT_COORDS","v3->i32",site.x,site.y,site.z)
        local indoors=building and building>0 and call("INTERIOR::IS_INTERIOR_READY","i32->b",building)==true
            and (not staffing or call("INTERIOR::GET_INTERIOR_AT_COORDS","v3->i32",rt.x,rt.y,rt.z)==building)
        local function consider(q,why)
            if not q then rejected[why]=(rejected[why] or 0)+1 return false end
            local d=distance(q.x,q.y,q.z,site)
            if staffing and (d>32 or math.abs(q.z-site.z)>4 and d>20) then
                rejected.perimeter=(rejected.perimeter or 0)+1
                return false
            end
            d+=if indoors and q.interior~=building then 20 else 0
            if d<best then p,best=q,d end
            return best<=12
        end
        if job and phase==1 then s.search=(s.search or 0)+1 end
        if w.t>=(s.streamAt or 0) then
            call("STREAMING::REQUEST_COLLISION_AT_COORD","v3->",site.x,site.y,site.z)
            s.streamAt=w.t+2
        end
        local function route(k)
            local a=(s.search+k)*2.399963
            local r=if k<=6 then 7+(k-1)*4 elseif k<=10 then 32+(k-7)*5 else 7+(k-11)*8
            local mode=if k>10 then "mesh" elseif k%2==0 then "auto" else nil
            return consider(walkable(site.x+r*math.cos(a),site.y+r*math.sin(a),site.z,site,mode))
        end
        local function terrain(k)
            local a=((s.search-1)*8+k)*2.399963
            local r=if k==0 then 0 else 5+(k-1)*6
            return consider(walkable(site.x+r*math.cos(a),site.y+r*math.sin(a),site.z,site,"terrain"))
        end
        -- At most twelve locations per update. Every batch revalidates live
        -- conditions and queues a successful creation in this same tick.
        if not job then
            local pending
            p,pending=rt.deployment.pick(s,true,"officer",nil,w.t)
            if pending then return end
            if not p then s.retryAt=w.t+.6 return end
        elseif phase==1 then
            if not consider(walkable(site.x,site.y,site.z,site)) then
                if not indoors or not consider(walkable(site.x,site.y,site.z,site,"mesh")) then
                    for _,k in ipairs({1,2,11,3}) do if route(k) then break end end
                end
            end
            if best>12 and site.label=="Fishing Shacks" then
                for _,q in ipairs(shacks) do
                    if consider(walkable(q[1],q[2],q[3],site,"terrain")) then break end
                end
            end
            if best>12 then
                for k=0,2 do if terrain(k) then break end end
            end
        elseif phase==2 then
            for _,k in ipairs({12,4,5,13,6,14,7,8,15,9,10,16}) do if route(k) then break end end
        elseif phase==3 then
            -- Collision may have finished streaming since the first batch.
            -- Recheck the central platform before trying the perimeter.
            if site.label=="Fishing Shacks" then
                local q=shacks[2]
                consider(walkable(q[1],q[2],q[3],site,"terrain"))
            else terrain(0) end
            for k=3,7 do
                if p then break end
                terrain(k)
            end
            local points=rt.civilianSites or {}
            local budget=6
            for n=#points,1,-1 do
                if best<=12 then break end
                local q=points[n]
                if w.t-q.t>45 or distance(q.x,q.y,q.z,site)>cfg.radius-10 then continue end
                budget-=1
                if consider(walkable(q.x,q.y,q.z,site,"civilian")) or budget==0 then break end
            end
        end
        -- Record a footprint immediately, even when the player is moving.
        -- A previous footprint is only used after rechecking the ground.
        if not p and (phase==1 or phase==4) then
            local path=s.path or {}
            s.path=path
            for k=#path,1,-1 do
                local q=path[k]
                if w.t-q.t>35 then table.remove(path,k)
                elseif phase==4 and distance(rt.x,rt.y,rt.z,q)>=12 and consider(walkable(q.x,q.y,q.z,site,"footpath")) then break end
            end
            if not p and not rt.car and distance(rt.x,rt.y,rt.z,site)<=cfg.radius-10
                and (#path==0 or distance(rt.x,rt.y,rt.z,path[#path])>=4)
                and call("PED::IS_PED_ON_FOOT","h->b",rt.me)==true
                and call("ENTITY::IS_ENTITY_IN_AIR","h->b",rt.me)==false
                and call("ENTITY::IS_ENTITY_IN_WATER","h->b",rt.me)==false then
                local floor=surface(rt.x,rt.y,rt.z+1)
                if floor and math.abs(floor-rt.z)<=1.5 then
                    if #path>=8 then table.remove(path,1) end
                    table.insert(path,{t=w.t,x=rt.x,y=rt.y,z=floor})
                end
            end
        end
        if job and phase==4 and best>12 then terrain(8) end
        s.probePhase=nil s.rejected=nil
        if not p then
            s.noSpace=s.noSpace or w.t
            if phase<4 then s.probePhase=phase+1 s.rejected=rejected return end
            if staffing then s.retryAt=w.t+3 end
            if w.t>=(s.diagnosticAt or 0) then
                local causes={}
                for cause,n in pairs(rejected) do table.insert(causes,cause.."="..n) end
                table.sort(causes)
                log("No clear walking point yet / "..site.label.." / "..j.name.." / "..table.concat(causes," ")..
                    string.format(" / player z=%.1f pin=%.1f",rt.z,site.z))
                s.diagnosticAt=w.t+15
            end
            if job and not s.warned and w.t-s.noSpace>=2 and distance(rt.x,rt.y,rt.z,site)<=95 then
                s.warned=true
                if w.options.alerts then notify("Looking for dry ground","Trying nearby positions for "..S.displayName(j)..".",6) end
            end
            return
        end
        s.noSpace=nil s.retryAt=nil
        local head=w.bases[s.i].head
        local lead=if s.stock then (if C.isWoman(head) then C.women[s.owner][1] else C.groups[s.owner].models[1])
            else leadModel(w.bases[s.i])
        s.guest=s.guest or NPC.Director.new({auto_cleanup_on_unload=false})
        local generation,director=loadNumber,s.guest
        if staffing and (Ambient[norm(lead)] or rt.staffCandidates) and rt.candidates then
            local nearby=rt.candidates(p.x,p.y,p.z,6)
            if nearby then
                p.before={}
                for _,h in ipairs(nearby) do p.before[h]=true end
            end
        end
        s.leadLoading=true
        s.pendingCrew=staffing
        local verify=staffing and rt.staffCandidates and rt.staffCandidates(lead)
        s.guest:spawn_async({model=lead,x=p.x,y=p.y,z=p.z,heading=math.atan2(p.x-site.x,site.y-p.y),async_candidates=verify or rt.asyncCandidates,
            snap_ground=false,search_radius=2.8,behavior="none",block_non_temp_events=staffing,timeout_ms=if staffing then 5000 else 3500},function(h,err)
            s.leadLoading=nil
            s.pendingCrew=nil
            if generation~=loadNumber or rt.scene~=s or s.guest~=director or not w
                or w.bases[s.i].head.uid~=s.uid or w.bases[s.i].owner~=s.owner or w.bases[s.i].vacantUntil
                or (job and (w.job~=j or not contracted(s))) then
                if h and generation==loadNumber and exists(h) then director:release(h) end
                return
            end
            if not h or not exists(h) then
                rt.deployment.retry(s,p)
                s.loadFailed=true
                log((if staffing then "Foreman" else "Contract lead").." deferred / "..site.label.." / "..tostring(err))
                if s.original then s.stock=true end
                p.model=norm(lead)
                if not staffing or err=="spawned ped did not arrive before timeout" then s.missing=p end
                if staffing and s.missing==p then p.verify=verify p.untilTime=w.t+3 end
                s.retryAt=w.t+(if staffing then 3 else .5)
                if staffing and s.missing==p and Ambient[p.model] then
                    s.timeouts=(s.timeouts or 0)+1
                    if not p.before or s.timeouts>=2 then s.retryAt=math.huge end
                end
                return
            end
            register(s,h,s.owner,"officer")
            if s.roster[h] then rt.deployment.accept(s,p,h) end
            if staffing and s.roster[h] then s.roster[h].onDuty=true end
            if not staffing and not p.interior and p.source~="terrain" and p.source~="footpath" then
                NPC.set_ambient_wander(h,{x=p.x,y=p.y,z=p.z,radius=6,keep_blocking=false})
            end
            log((if job then "Contract lead" elseif staffing then "Foreman" else "Returning leader").." arrived / "..j.name.." / "..site.label.." / "..p.source)
        end)
        -- Queue creation in this same update when the model is already loaded.
        s.guest:tick(dt)
    end
    -- Only spend the existing encounter slot while the player is travelling.
    -- A street contract gets first use of the director as soon as it is in range.
    local function travelling(j)
        local q=rt.trip
        if not q or q.uid~=j.uid or w.t-q.t>4 then
            rt.trip={uid=j.uid,t=w.t,x=rt.x,y=rt.y,z=rt.z}
            return false
        end
        local d=distance(rt.x,rt.y,rt.z,q)
        return d>=10 and d<240
    end
    local function stageClear(p,ordinary)
        local d=distance(rt.x,rt.y,rt.z,p)
        if d<18 then return false end
        -- Long-range street casts still need an off-camera position.
        -- Fixed memorial locations and convoy arrivals retain their rules.
        if d>70 and not ordinary then return true end
        local x,y=GameKit.world_to_screen(p.x,p.y,p.z+1)
        return not (x and y and x>=0 and x<=1 and y>=0 and y<=1)
    end
    local function beginVisit(nearSite)
        if not cfg.encounters or not cfg.streetGroups or not enabled(w,"street") or w.claim or w.event or rt.street or rt.enc then return end
        local j=w.job and not w.job.hunt and w.job.active and w.job
        local home=j and distance(rt.x,rt.y,rt.z,C.sites[j.site])
        local field=j and j.outing and home<=1250
        local service,place
        if not j then
            service,place=S.memorial(w,nil,rt.x,rt.y)
            if service and not service.revealed and w.t<(rt.serviceAfter or 0) then service=nil end
        end
        if nearSite and field then return end
        if field then
            if w.t<(rt.tryStreet or 0) then return end
            rt.tryStreet=w.t+5
        else
            if j and (j.arrived or w.plan or home<=450 or not travelling(j)) then return end
            if (not service and (w.t<w.encounterAt or w.tension<w.fire)) or w.t<(rt.visitRetry or 0) or S.nearWar(w,rt.x,rt.y) then return end
            if not services.calm(w,rt,ui,call) then return end
            -- A failed placement must not suppress a passing native patrol.
            rt.visitRetry=w.t+cfg.visitRetry
        end
        if excluded(rt.x,rt.y) then return end
        local block=if not service and not field then Extended.streetContext.open(rt,w,call) else nil
        local origin
        local function clear(spot)
            if block and (not block.safe(spot) or (origin and
                (not block.link(origin,spot) or not walkable(spot.x,spot.y,spot.z)))) then return false end
            if closest(spot.x,spot.y,spot.z,3) then return false end
            if not field and not stageClear(spot,not service) then return false end
            if j and not field and distance(spot.x,spot.y,spot.z,C.sites[j.site])<=450 then return false end
            if not field and (S.nearWar(w,spot.x,spot.y) or not dry(spot)
                or call("PATH::IS_POINT_ON_ROAD","v3->b",spot.x,spot.y,spot.z)~=false
                or exists(call("VEHICLE::GET_CLOSEST_VEHICLE","v3,f32,u64,i32->h",spot.x,spot.y,spot.z,3,0,0))) then return false end
            if not field then
                for _,site in ipairs(C.sites) do
                    if not site.retired and distance(spot.x,spot.y,spot.z,site)<cfg.spawnRange+10 then return false end
                end
            end
            return true
        end
        local spots,plan
        if service then spots=Incident.ground(place,walkable,clear)
        else spots,plan=services.streetSpots(rt,w,field,nearSite,walkable,clear,S.outing,block) end
        local from=spots[1]
        if not from then return end
        origin=from
        local function nearby(ref,lo,hi)
            for n=2,#spots do
                local p=spots[n]
                local d=distance(ref.x,ref.y,ref.z,p)
                if not p.used and d>=lo and d<=hi and math.abs(p.z-ref.z)<4 and (not block or block.link(ref,p)) then
                    p.used=true
                    return p
                end
            end
        end
        local to=nearby(from,12,78)
        if not to and not field then to=nearby(from,3.5,12) or from end
        if not to or excluded((from.x+to.x)/2,(from.y+to.y)/2) then return end
        local commit
        if field then S.sighting(w,from.x,from.y,from.z)
        else
            -- Memorials have a real host. For a random cast, prefer the
            -- only gang actually present before choosing the lead or site.
            local owner=if service then nil else Incident.streetOwner(rt,people,closest)
            commit=S.event(w,from.x,from.y,from.z,owner,nil,false,true,false,true,true,service)
        end
        local e=w.event
        if not e then return end
        local v={rows={},actors={},e=e,goal=to,phase="gather",limit=w.t+20,plan=plan or S.outing(w),commit=commit,
            ordinary=not field and not service,block=block}
        if field then
            rt.witnesses={}
            v.observation={center=from,scan=0,aware=0}
        end
        rt.visit=v
        local g=C.groups[e.owner]
        local base=w.bases[e.site]
        local who=S.roster(w,e.site,e.person)
        if not who then endVisit() return end
        local lead=if who==base.head then g.models[1] else g.models[3]
        for _,id in ipairs(g.models) do if norm(id)==who.look then lead=id end end
        local function add(p,id,kind,other,civilian)
            if not p or closest(p.x,p.y,p.z,2.6) then return end
            for _,r in ipairs(v.rows) do if distance(p.x,p.y,p.z,r.p)<3.1 then return end end
            local named=if kind=="lead" and (e.kind~="Defection" or e.member) then who
                elseif e.quiet then S.roster(w,e.site,e.friend) else nil
            local owner=if other then e.rival else e.owner
            local model=named and original(named)
            local backup
            if named then
                if C.isWoman(named) then id=C.women[owner][1] end
                if model and model~=id then backup=id end
            elseif not civilian then
                if kind=="lead" then id=g.models[3] end
                model=C.pickWoman(owner,math.floor(e.ends*10)*37+e.person*13+#v.rows)
                if model then backup=id end
            end
            if not civilian and not named then model=S.crew.uniform(owner,model or id) end
            table.insert(v.rows,{p=p,model=model or id,backup=backup,kind=kind,
                other=other,returnee=named and model~=nil})
        end
        add(from,lead,"lead",false)
        local function ready()
            if #v.rows==0 or v.rows[1].kind~="lead" then endVisit() return end
            if (field or e.kind=="Funeral") and S.rank(w,e.site)=="Boss" then
                -- Place a real escort before exposing the boss, even if a
                -- ground probe or the asynchronous ped request fails.
                if #v.rows<2 then endVisit() return end
                v.guarded=true
                table.insert(v.rows,table.remove(v.rows,1))
            end
        end
        if not field and Incident.cast(context(),v,from,lead,g,add,walkable,clear) then
            ready()
            return
        end
        local route=e.kind=="Walk" or e.kind=="Patrol" or e.kind=="Meeting"
        for k=2,e.party do
            local other=e.rival and k>math.ceil(e.party/2)
            local contact=route and k==2
            local p=if other then to else from
            local id=(if other then C.groups[e.rival] else g).models[2+k%2]
            local place=if contact or (other and not v.otherLead) then to else nearby(p,3,22)
            if e.quiet then
                place=place or to
                local friend=S.roster(w,e.site,e.friend)
                if friend then
                    for _,model in ipairs(g.models) do if norm(model)==friend.look then id=model end end
                end
            end
            if other then v.otherLead=true end
            add(place,id,if contact then "contact" else "walker",other==true)
        end
        ready()
    end

    local idleTasks={0xA98783F1,0x68AA60CB,0x68299154,0xC62144F0,0xF7356024}
    local function linger(v)
        v.phase="talking"
        if v.e.field or (not v.e.quiet and (v.e.kind=="Hangout" or v.e.kind=="Tip")) then
            v.leaveAt=math.min(v.e.ends-9,w.t+v.plan.stay)
        end
        for k,a in ipairs(v.actors) do
            if exists(a.h) and not dead(a.h) and not inCombat(a.h) then
                local choice=(v.plan.idle+k)%#idleTasks+1
                if k%3==0 or not NPC.set_scenario(a.h,idleTasks[choice],{duration_ms=v.plan.stay*1000}) then
                    NPC.set_ambient_wander(a.h,{x=a.p.x,y=a.p.y,z=a.p.z,radius=4})
                end
            end
        end
    end
    local function walk(v)
        if v.e.scout and S.tactics.current(w,v.e) then
            local site=C.sites[v.e.scout]
            v.phase="watching"
            for _,a in ipairs(v.actors) do
                if exists(a.h) and dead(a.h)==false and not inCombat(a.h) then
                    call("TASK::TASK_TURN_PED_TO_FACE_COORD","h,v3,i32->",a.h,site.x,site.y,site.z,14000)
                end
            end
            return
        end
        if v.e.rival then
            v.phase="skirmish"
            for _,a in ipairs(v.actors) do
                for _,b in ipairs(v.actors) do
                    if a.other~=b.other and exists(a.h) and exists(b.h) then engage(a,b.h) break end
                end
            end
            return
        end
        if not exists(v.contact) then
            if v.e.kind=="Hangout" or v.e.kind=="Tip" or v.e.quiet then linger(v)
            else
                v.phase="passing"
                for _,a in ipairs(v.actors) do if exists(a.h) then NPC.set_ambient_wander(a.h) end end
            end
            return
        end
        v.phase="walking"
        for _,a in ipairs(v.actors) do
            if a.kind~="contact" and exists(a.h) then
                call("TASK::TASK_GO_TO_ENTITY","h,h,i32,f32,f32->",a.h,v.contact,67000,if a.kind=="lead" then 1.7 else 3.6,1.15)
            end
        end
    end

    local function trackStreetOfficer(v,dt)
        local e=v.e
        if not v.lead then return end
        if not exists(v.lead) then endVisit() return end
        local observer=v.observation
        local x,y,z=pos(v.lead)
        if z then observer.center={x=x,y=y,z=z} end
        local harm,seen=false,false
        for _,a in ipairs(v.actors) do
            if exists(a.h) then
                people.street(e,a,a.h==v.lead)
                if a.h~=v.lead and (hit(a.h,rt.me) or hit(a.h,rt.car)) then harm=true end
                if not dead(a.h) then
                    if inCombat(a.h) then observer.seen=true
                    elseif spots(a.h,17) then seen=true end
                end
            end
        end
        observer.aware=math.clamp(observer.aware+(if seen then dt else -dt*2),0,2)
        observer.seen=observer.seen or observer.aware>=.65
        if w.job.flags.clean and table.find(w.job.bonuses,"clean") and sample(observer,v.lead) then harm=true end
        local level=call("PLAYER::GET_PLAYER_WANTED_LEVEL","h->i32",rt.me)
        w.job.contactClock=true
        S.contracts.contact(w.job,rt.guard~=nil)
        S.observe(w,e.site,observer.seen,harm,level~=nil and level>0)
        if dead(v.lead) then
            if responsible(v.lead) then
                if S.streetPayment(w,e) then
                    log("Public contract completed. Site retained, successor appointed.")
                    rt.pin=nil
                end
            else S.successor(w,e.site,e.person) end
            endVisit()
            return
        end
        if not v.announced then
            v.announced=true
            w.job.outing=nil
            S.say(w,"Contracts",S.displayName(w.job).." is out nearby. Hit here for pay only or wait for the base to take turf.")
        end
    end
    local function audible(h,near,limit)
        return near<=limit and not rt.car and not ui.open and not ui.talk and not inCombat(h)
            and call("PED::IS_PED_SHOOTING","h->b",rt.me)~=true
            and call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",rt.me,h,true,false)==true
    end
    local function meeting(e,v,h,peer,x,y,z,near,ready)
        if v.heard or e.kind~="Meeting" or not e.approached then return end
        local clear=ready and exists(peer) and dead(peer)==false and audible(h,near,12) and not inCombat(peer)
        if clear then
            local bx,by,bz=pos(peer)
            clear=bz and distance(bx,by,bz,{x=x,y=y,z=z})<=9
        end
        local site,line,tip=S.listen(w,e,v,clear)
        if not site then return end
        if not rt.pin and not (w.job and w.job.active) then
            rt.pin=site
            rt.leadPin=if tip then {site=site,uid=w.bases[site].head.uid} else nil
            line..=" Location pinned."
        end
        if tip then people.memory.lead(S.roster(w,e.site,e.person),site,false) end
        S.say(w,"Overheard",line,site)
    end
    local function reunion(v,x,y,z,near)
        local e=v.e
        local a,b=v.actors[1],v.actors[2]
        local person=a.identity
        if not person or v.settled or v.broken then return end
        local friend=b and b.identity and exists(b.h) and dead(b.h)==false and b.identity
        local memory=people.memory
        if a.lastState=="Wounded" or inCombat(a.h) or (b and (b.lastState=="Wounded" or b.lastState=="Dead" or (friend and inCombat(b.h)))) then
            v.broken=true
            if v.card then v.card.remaining=0 end
            return
        end
        -- Update this reunion's instructions in place, leaving other alerts alone.
        local function cue(title,body)
            if not w.options.alerts then return end
            local card=v.card
            if card and table.find(rt.notices or {},card) then
                card.title=title card.body=body card.remaining=9 card.slide=nil
            else
                notify(title,body,6)
                v.card=rt.notices[#rt.notices]
            end
        end
        if not v.announced then
            v.announced=true
            cue(if person.tier then "Rival reunion" else "Familiar face",S.displayName(person).." is nearby. Approach within 8 m in clear view for a chance at peace.")
        end
        if not v.noticed and near<=24 and (if near<=8 then
            call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",a.h,rt.me,true,false)==true else spots(a.h,24)) then
            v.noticed=w.t
            e.ends=math.max(e.ends,w.t+120)
            person.metAt=w.t
            people.reunion(a)
            if friend then
                local fx,fy,fz=pos(b.h)
                if distance(fx,fy,fz,{x=x,y=y,z=z})<=24 and call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",rt.me,b.h,true,false)==true then
                    memory.pair(person,friend)
                    v.friend=friend
                    people.reunion(b)
                end
            end
            if w.options.alerts then services.recognize(vise,rt,person,S.displayName(person),memory.status(person.uid),v.friend) end
            cue(S.displayName(person).." noticed you",if memory.status(person.uid)=="Ally" and S.sought(w,e) then "Stay in sight on foot within 8 m for 3 seconds for a lead."
                elseif memory.status(person.uid) then "Walk away peacefully. Get more than 32 m apart."
                else "Walk away peacefully. Get more than 32 m apart for a truce.")
            if person.trait=="Cautious" and not memory.status(person.uid) then
                NPC.set_flee_from_player(a.h,rt.me)
            end
        end
        if v.noticed and not v.heard and w.seek and memory.status(person.uid)=="Ally" then
            local site,tip=S.listen(w,e,v,audible(a.h,near,8))
            if site then
                local name=S.displayName(person)
                memory.lead(person,site,true)
                S.news(w,name,tip,site,S.context(person),{person=person})
                cue(name,tip)
                rt.dirtyAt=w.t
            end
        else v.listening=nil end
        if v.noticed and friend and friend==v.friend and friend.trait=="Loyal" and not v.backed and near<=10 and not inCombat(b.h) then
            v.backed=true
            call("TASK::TASK_GO_TO_ENTITY","h,h,i32,f32,f32->",b.h,a.h,6000,1.6,1.35)
            memory.backed(person,friend)
        end
        if not v.noticed or near<=32 then return end
        v.settled=true
        local allied=memory.peace(person,v.heard)
        local name=S.displayName(person)
        local line=name..(if v.friend then " and "..S.displayName(v.friend).." were" else " was").." seen away from "..C.sites[e.site].label.."."
        S.news(w,"Reunion",line,e.site,S.context(person),{person=person,reunion=true,friend=v.friend})
        if allied then cue("Alliance",name.." is now your ally in "..C.groups[e.owner].label..".")
        elseif memory.status(person.uid)=="Truce" then cue("Truce",name.." let you walk away in peace.") end
        v.outcome=if allied then "alliance" elseif memory.status(person.uid)=="Truce" then "truce" else "parted peacefully"
    end
    local nearbyKinds={Patrol="Patrol",Walk="On the move",Hangout="Gathering",Skirmish="Shootout",DriveBy="Drive-by"}
    local function passing()
        return rt.car and (call("ENTITY::GET_ENTITY_SPEED","h->f32",rt.car) or 0)>8
    end
    local function approach(e,h,v)
        if e.approached or e.field or not exists(h) or dead(h)~=false then return end
        local x,y,z=pos(h)
        if not z then return end
        local d=distance(x,y,z,rt)
        if (d>24 or passing() or (d>8 and call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",rt.me,h,true,false)==false)) and not hit(h,rt.me) and not hit(rt.me,h) then
            if not (e.memorial and e.memorial.revealed) then map.encounter(w,h,x,y,z) end
            return
        end
        map.encounter(w,nil)
        e.approached=true
        S.arrive(w,e)
        log("Encounter discovered / "..e.kind.." / "..e.owner)
        if e.kind=="Funeral" then rt.serviceAfter=w.t+120 end
        if v then
            v.discovered=w.t
            if v.leaveAt then v.leaveAt=math.max(v.leaveAt,w.t+45) end
        end
        if v and v.phase=="waiting" then walk(v) end
        if v and w.options.alerts and nearbyKinds[e.kind] then
            local family=C.groups[e.owner].label
            notify(nearbyKinds[e.kind],if e.rival then family.." vs "..C.groups[e.rival].label else family.." nearby",6)
        end
        if v and v.phase=="scene" then
            Incident.approach(context(),v)
        elseif v and not e.quiet then
            local group=if #v.actors==1 then "alone" elseif #v.actors==2 then "with one other" else "with "..(#v.actors-1).." others"
            S.news(w,e.kind,S.displayName({uid=e.person,name=e.name}).." of "..C.groups[e.owner].label.." was spotted "..group..".",e.site)
        elseif not v and e.kind=="Reprisal" then NPC.set_combat_target(h,rt.me) end
    end
    local function tickVisit(dt)
        local v=rt.visit
        local e=v.e
        if e~=w.event then endVisit(if w.t>=e.ends then "expired" else "campaign changed") return end
        visitors:tick(dt)
        if e.field then
            trackStreetOfficer(v,dt)
            if rt.visit~=v then return end
        end
        if e.job and (not w.job or w.job.hunt or distance(rt.x,rt.y,rt.z,C.sites[w.job.site])<=(if w.job.outing then 1250 else 450)) then
            endVisit() return
        end
        if w.t>=e.ends then endVisit("expired") return end
        local limit=if e.field then 180 elseif v.commit and not (v.drive and v.drive.waiting) then 115 else 240
        local range=distance(rt.x,rt.y,rt.z,e)
        if e.approached and not e.field and exists(v.lead) then
            local x,y,z=pos(v.lead)
            if z then range=distance(x,y,z,rt) end
        end
        if range>limit then endVisit("out of range") return end
        if v.phase=="gather" then
            if w.t>v.limit then endVisit() return end
            if visitors:pending_count()>0 then return end
            local row=table.remove(v.rows,1)
            if v.guarded and row and row.kind=="lead" then
                local escort=false
                for _,a in ipairs(v.actors) do
                    if exists(a.h) and dead(a.h)==false then escort=true break end
                end
                if not escort then endVisit() return end
            elseif v.commit and (not row or (not v.guarded and row.kind~="lead")) and (not exists(v.lead) or dead(v.lead)~=false) then
                endVisit() return
            end
            if row then
                local p=row.p
                if not e.field and not stageClear(p,v.ordinary) then
                    table.insert(v.rows,1,row)
                    return
                end
                if closest(p.x,p.y,p.z,2.8) then return end
                local generation=loadNumber
                visitors:spawn_async({model=row.model,x=p.x,y=p.y,z=p.z,visible=not row.hidden,heading=row.face or math.atan2(p.x-v.goal.x,v.goal.y-p.y),async_candidates=rt.asyncCandidates,
                    snap_ground=true,search_radius=2.8,behavior="none",timeout_ms=3500},function(h)
                    if generation~=loadNumber or rt.visit~=v or not w or w.event~=e or w.t>=e.ends then
                        if h and generation==loadNumber and exists(h) then visitors:release(h) end
                        return
                    end
                    if not h or not exists(h) then
                        if row.backup and rt.visit==v then
                            row.model=row.backup row.backup=nil
                            table.insert(v.rows,1,row)
                        end
                        return
                    end
                    if not e.field then
                        local x,y,z=pos(h)
                        local actual={x=x,y=y,z=z}
                        if v.block and (not z or not v.block.safe(actual) or not dry(actual)
                            or distance(x,y,z,p)>3.5 or not v.block.link(p,actual)) then
                            visitors:delete(h)
                            return
                        end
                        if not z or not stageClear(actual,v.ordinary) then
                            visitors:delete(h)
                            table.insert(v.rows,1,row)
                            return
                        end
                    end
                    if row.returnee then
                        row.owner=e.owner
                        outside.affinity(row,h,rt.me,e.site,true,true)
                    end
                    row.h=h
                    table.insert(v.actors,if row.kind=="lead" then 1 else #v.actors+1,row)
                    if row.kind=="contact" then v.contact=h
                    elseif row.kind=="lead" then v.lead=h end
                    if v.ordinary and row.kind=="contact" and (e.kind=="Meeting" or e.kind=="Walk" or e.kind=="Patrol") then
                        NPC.set_scenario(h,"stand_cellphone",{duration_ms=95000,keep_blocking=true})
                    else
                        call("TASK::TASK_STAND_STILL","h,i32->",h,if row.kind=="contact" then 95000 else 20000)
                    end
                end)
                if e.field and row.kind=="lead" then visitors:tick(dt) end
                return
            end
            if not exists(v.lead) then endVisit() return end
            if v.commit then
                if not services.calm(w,rt,ui,call) then endVisit() return end
                local stage=Incident.prepare(context(dt),v)
                if stage=="pending" then
                    if v.drive and v.drive.waiting then
                        v.limit=w.t+12
                        map.encounter(w,v.drive.target,v.drive.x,v.drive.y,v.drive.z)
                    end
                    return
                elseif stage~="ready" then endVisit() return end
                local x,y,z=pos(v.lead)
                if not z or distance(x,y,z,rt)>115 or not services.clearOfHunt(rt,x,y)
                    or call("PED::IS_PED_INCAPACITATED","h->b",v.lead)==true then endVisit() return end
                -- Keep a good lead if the contact or opposing side failed
                -- to arrive, without advertising a nonexistent meeting.
                local paired=e.kind=="Meeting" and exists(v.contact) and dead(v.contact)==false
                if e.rival then
                    for _,a in ipairs(v.actors) do
                        if a.other and exists(a.h) and dead(a.h)==false then paired=true break end
                    end
                end
                if (e.kind=="Meeting" or e.rival) and not paired then
                    e.kind="Hangout" e.rival=nil v.contact=nil
                end
                v.commit(v.actors) v.commit=nil
                diag.note(19)
                log(string.format("Encounter ready / %s / %s / %s / %d people / %.1f, %.1f, %.1f",e.kind,e.owner,e.name,#v.actors,x,y,z))
            end
            if e.kind=="Skirmish" and not e.field then
                v.phase="waiting"
                for _,a in ipairs(v.actors) do
                    if exists(a.h) and not inCombat(a.h) then
                        NPC.set_scenario(a.h,if a.other then "stand_armscrossed_gangvibe" else "stand_generic_gangvibe",
                            {duration_ms=155000,keep_blocking=true})
                    end
                end
            elseif not Incident.start(context(dt),v) then walk(v) end
        end
        if not exists(v.lead) then endVisit() return end
        approach(e,if v.drive then v.drive.target else v.lead,v)
        if not e.field then for _,a in ipairs(v.actors) do people.street(e,a,a.kind=="lead") end end
        local x,y,z=pos(v.lead)
        if not x then return end
        local near=distance(x,y,z,rt)
        local finished
        if v.phase=="scene" and not v.outcome then finished=Incident.tick(context(dt),v,near) end
        local b=w.bases[e.site]
        if dead(v.lead) then
            if e.scout and S.tactics.stopped(w,S,C,e) then rt.dirtyAt=w.t end
            if b.head.uid==e.person then S.successor(w,e.site,e.person)
            else S.replace(w,e.site,e.person) end
            endVisit("lead died")
            return
        end
        if not e.field and e.approached and Incident.progress(context(dt),v,near) then endVisit(v.outcome) return end
        if v.phase=="scene" then
            if finished and not v.outcome then endVisit("scene ended") end
            return
        end
        if v.contact and (not exists(v.contact) or dead(v.contact)) then
            if e.field then v.contact=nil else endVisit() return end
        end
        if e.quiet then
            if S.nearWar(w,x,y) then endVisit() return end
            if e.approached then reunion(v,x,y,z,near) end
        end
        if e.kind=="Reprisal" and e.approached and near<24 and not v.confronted then
            v.confronted=true
            for _,a in ipairs(v.actors) do if a.kind~="contact" and exists(a.h) and not dead(a.h) then engage(a,rt.me) end end
        end
        if distance(x,y,z,v.goal)<5 and not inCombat(v.lead) then
            if v.phase=="walking" then linger(v) end
            if v.phase=="talking" and e.kind=="Patrol" and not e.field and not v.briefed
                and v.contact and exists(v.contact) and dead(v.contact)==false then
                Transit.patrol(context(dt),v,near)
            end
        end
        if e.kind=="Meeting" and not v.heard then
            meeting(e,v,v.lead,v.contact,x,y,z,near,v.phase=="talking")
            if v.heard then v.leaveAt=w.t+25 end
        end
        if (e.field or e.approached) and v.leaveAt and w.t>=v.leaveAt and not inCombat(v.lead) then
            v.leaveAt=nil
            if e.kind=="Meeting" and v.heard then S.say(w,"Wire",C.groups[e.owner].label.." finished the meeting.",e.site,nil,nil,{meeting=e.name}) end
            for _,a in ipairs(v.actors) do if exists(a.h) and not dead(a.h) and not inCombat(a.h) then NPC.set_ambient_wander(a.h) end end
            if e.field then e.ends=math.min(e.ends,w.t+15)
            else v.outcome=if v.heard then "meeting overheard" else "dispersed" end
        end
    end


    local function street()
        if rt.enc then
            local event=w.event
            local e=rt.enc
            if event then
                approach(event,e.h)
                people.street(event,e,true)
                if e.peer then
                    e.contact=e.contact or {h=e.peer}
                    people.street(event,e.contact,false)
                end
            end
            if not event or not exists(e.h) or dead(e.h) then
                if event and exists(e.h) and dead(e.h) then
                    local b=w.bases[event.site]
                    if event.person==b.head.uid then S.successor(w,event.site,b.head.uid)
                    else S.replace(w,event.site,event.person) end
                end
                map.encounter(w,nil)
                people.detach(e) people.detach(e.contact)
                rt.enc=nil
                w.event=nil
                return
            end
            local x,y,z=pos(e.h)
            if not x then return end
            local d=distance(x,y,z,{x=rt.x,y=rt.y,z=rt.z})
            meeting(event,e,e.h,e.peer,x,y,z,d,true)
            if event.approached and d<100 and (inCombat(e.h) or (ui.talk and ui.talk.h==e.h)) then event.ends=math.max(event.ends,w.t+45) end
            if d>240 then w.event=nil end
            return
        end
        local r=rt.street
        if not r then return end
        if w.t>r.untilTime or rt.scene or S.nearWar(w,rt.x,rt.y) or w.claim or (w.job and w.job.active and not w.job.hunt) then rt.street=nil return end
        local h=closest(r.x,r.y,r.z,6)
        if not h or not exists(h) or dead(h)~=false or norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",h))~=r.model then return end
        rt.street=nil
        if inCombat(h) or not services.calm(w,rt,ui,call) or call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)==true
            or call("PED::IS_PED_INCAPACITATED","h->b",h)==true then return end
        local peer=nil
        local x,y,z=pos(h)
        if not z or people.familiar(h,r.model) or people.namedResident(h,r.model) or h==rt.me
            or call("PED::IS_PED_A_PLAYER","h->b",h)==true or distance(x,y,z,rt)<=25 or distance(x,y,z,rt)>115 or not services.clearOfHunt(rt,x,y) then return end
        local block=Extended.streetContext.open(rt,w,call)
        local origin={x=x,y=y,z=z}
        if not block.safe(origin) or not dry(origin) or not walkable(x,y,z)
            or call("PED::IS_PED_IN_ANY_VEHICLE","h,b,b,b->b",h,false,false,false)==true then return end
        for n=1,6 do
            local angle=n*math.pi/3
            local candidate=closest(x+math.cos(angle)*3,y+math.sin(angle)*3,z,4)
            if candidate and candidate~=h and candidate~=rt.me and exists(candidate) and not dead(candidate) and not inCombat(candidate) then
                local model=norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",candidate))
                local other=modelRole[model]
                if other and other.owner==r.owner and not people.familiar(candidate,model) and not people.namedResident(candidate,model)
                    and call("PED::IS_PED_A_PLAYER","h->b",candidate)~=true
                    and call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",candidate)~=true then
                    local px,py,pz=pos(candidate)
                    local point={x=px,y=py,z=pz}
                    if pz and block.safe(point) and block.link(origin,point) and dry(point)
                        and call("PED::IS_PED_IN_ANY_VEHICLE","h,b,b,b->b",candidate,false,false,false)~=true then peer=candidate break end
                end
            end
        end
        S.event(w,x,y,z,r.owner,r.model,peer~=nil,false,false,false,true)
        if w.event then
            rt.enc={h=h,peer=peer,model=r.model}
            approach(w.event,h)
        end
    end

    -- Freeze IDs when the named leader falls. Promotions, passersby and raid parties
    -- never add a new requirement. A missing handle alone is not evidence of death.
    local function checkGuard(p,g)
        if g.dead then return end
        if p.lastState=="Wounded" then g.personal=true end
        if p.killed then g.dead=true g.down=nil g.credit=p.killCredit==true
        elseif not p.down and not p.unknown and cfg.countIncapacitated then
            local down=people.downed(p.h,p)
            if down==true and not g.look then g.look=norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",p.h)) end
            if type(down)=="boolean" then g.down=down if down then g.credit=p.knockCredit==true end end
        end
    end
    local function claimSite(s,vacant)
        local guards,seen={},{}
        local credited=false
        for _,p in ipairs(rt.actors) do
            local uid=p.identity and p.identity.uid
            if uid and not seen[uid] and uid~=s.uid and p.role~="raider" and p.owner==s.owner then
                local g={uid=uid,unnamed=p.unnamed}
                checkGuard(p,g)
                if vacant and not g.dead and not g.down then return end
                if g.dead and g.credit or g.down and p.knockCredit then credited=true end
                table.insert(guards,g)
                seen[uid]=true
            end
        end
        if vacant and not credited then return end
        if S.takedown(w,s.i,s.uid,guards,outside.progress(s.i) or nil) then
            if s.battle then standDown(s) end
            s.where=nil s.surveyAt=nil
        end
    end
    local function runSite(s,dt,leaving)
        Ownership.tick(context(dt),s)
        local i=s.i
        local b=w.bases[i]
        local a=w.war and w.war.site==i and not Transit.moving(w) and w.war
        local hostile=s.owner~=CREW
        local watching=w.job and w.job.active and w.job.site==i
        if a and not leaving then
            content.assault.discover(w,s,rt,call,exists,dead,pos,closest,people.raidOwner,register,cfg.radius,CREW)
        end
        local seen,harm,provoked=false,false,false
        local lostHead,playerKill=false,false
        local front,raider=nil,nil
        local defenders,attackers,resting,foesDown=0,0,0,0
        local headReady=false
        if not hostile and rt.focus then s.staffed=true end
        local staffing=not hostile and not s.handoff and w.t-s.since>=4
        local detail=not a and (staffing or (watching and contracted(s))) and distance(rt.x,rt.y,rt.z,s.center)<=cfg.spawnRange
        local assignment=if staffing then b else w.job
        if detail and rt.focus and not rt.visit and s.escorted~=assignment then
            s.escorted=assignment
            s.guest=s.guest or NPC.Director.new({auto_cleanup_on_unload=false})
            s.escort=accompany(w,s,rt.focus,staffing)
        end
        if s.escort then s.escort(dt,detail) end
        if (not a or s.owner==CREW) and not w.claim and not leaving and (#rt.actors>0 or rt.guard or s.dogs or next(rt.outside or {})) then
            people.defend(s,s.visitor,engage)
        end
        s.visitor=nil
        local rangeOfSight=if b.head.trait=="Cautious" then 22 elseif b.head.trait=="Hotheaded" then 17 else 14
        if hostile and S.onWatch(w,i) then rangeOfSight+=4 end
        for _,p in ipairs(rt.actors) do
            if p.down then continue end
            local valid=handle(p.h) and call("ENTITY::DOES_ENTITY_EXIST","h->b",p.h)
            -- A missed read isn't a despawn. Keep the actor eligible for a
            -- fresh identity check before trusting the next damage result.
            if type(valid)~="boolean" then p.unknown=true p.verifyAt=nil continue end
            local killed=if valid then dead(p.h) else nil
            if valid and p.postModel and p.postModel~="" and (killed or w.t>=(p.verifyAt or 0)) then
                p.verifyAt=w.t+.5
                local model=norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",p.h))
                p.unreadable=model==""
                valid=p.unreadable or model==p.postModel
            end
            if not valid then
                p.down=true
                if p.role=="head" and not w.claim then
                    if hostile then notify("Contact lost","No kill confirmed. Leave and return to retry.") end
                    rt.focus=nil
                    rt.failed=true
                end
                continue
            end
            p.unknown=p.unreadable or killed==nil
            if p.unknown then continue end
            p.checkedAt=w.t
            local mine=hit(p.h,rt.me) or hit(p.h,rt.car)
            if p.onDuty and not p.station and not p.equipped and killed==false and p.owner==CREW and not p.resident then
                -- Only the director's unarmed staffing spawns use this flag.
                p.equipped=true
                local preset=NPC.LOADOUTS and NPC.LOADOUTS.POLICE_OFFICER
                if preset and NPC.give_loadout then pcall(NPC.give_loadout,p.h,preset) end
                call("PED::SET_PED_FLEE_ATTRIBUTES","h,i32,b->",p.h,0,false)
                call("PED::SET_PED_COMBAT_ABILITY","h,i32->",p.h,2)
            end
            if (p.transferred or p.owner==CREW) and killed==false then outside.duty(p,rt.me,w.t,NPC,s.roster,s.dogs,rt) end
            local intruder=p.intruder
            p.intruder=nil
            if p.onDuty and not p.station and not killed and (a or mine or intruder or call("ENTITY::HAS_ENTITY_BEEN_DAMAGED_BY_ANY_PED","h->b",p.h)) then
                p.onDuty=nil
                if p.raidOrders then p.postBlock=true
                else call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS","h,b->",p.h,false) end
            end
            if intruder and killed==false then engage(p,intruder) end
            if killed then mine=mine or responsible(p.h) end
            people.site(s,p,killed,mine)
            if killed==false and p.owner==CREW and not p.issued then
                S.crew.upgrades.field(w,C,S.crew,s,p,rt.me,call)
            end
            if hostile and p.owner==s.owner and p.role~="raider" then
                if mine and (p.hitAt==w.t or killed) and not s.alarm then
                    S.warnPosts(w,i) s.alarm=true
                end
            end
            if mine then
                -- A damage flag can outlive the fight. People timestamps
                -- a fresh hit only when it can be attributed to the player.
                if hostile and (killed or p.hitAt==w.t) then s.combatUntil=w.t+4 end
                if a then a.involved=true end
                if p.role~="head" then harm=true end
                provoked=true
            end
            if killed then
                p.down=true p.killed=true
                if hostile and p.owner==s.owner and p.role~="head" and p.role~="raider" and mine then
                    local x,y,z=pos(p.h)
                    local killer=call("PED::GET_PED_SOURCE_OF_DEATH","h->h",p.h)
                    p.killCredit=distance(x,y,z,s.center)<=cfg.radius and
                        (not handle(killer) or killer==rt.me or killer==rt.car)
                end
                if p.onDefeat then p.onDefeat() end
                if p.role=="head" then
                    lostHead=true
                    playerKill=mine
                end
                if a then
                    if p.role=="raider" then a.defeated+=1 else a.lost+=1 end
                    rt.dirtyAt=math.min(rt.dirtyAt,w.t+1)
                end
            elseif people.downed(p.h,p,true) then
                if p.role~="raider" then resting+=1 else foesDown+=1 end
                if mine and not p.knockCredit then
                    local x,y,z=pos(p.h)
                    p.knockCredit=distance(x,y,z,s.center)<=cfg.radius
                end
            elseif p.role=="raider" then
                raider=p attackers+=1
            else
                if p.role=="head" then headReady=true end
                front=p defenders+=1
                if hostile and not a then
                    local visible,combat=spots(p.h,rangeOfSight)
                    if combat then s.seen=true s.combatUntil=w.t+4 end
                    if visible then seen=true end
                end
            end
        end
        local cl=w.claim
        if cl and cl.site==i and cl.guards then
            if content.assault.reconcile(s,rt.actors,cl,w,S,checkGuard) then
                s.surveyAt=nil
                rt.dirtyAt=math.min(rt.dirtyAt,w.t+1)
                if w.options.alerts then notify("Takeover",S.progress(cl,w),3) end
            end
        end
        if not leaving and (a or hostile) then
            content.assault.survey(w,s,rt,call,pos,cl and cl.site==i and cl,cfg)
        end
        if w.clean and w.clean.site==i and (harm or sample(s)) then
            S.observe(w,i,false,true,false)
        end
        if a then
            if lostHead then a.leaderDown=true end
            a.absent=not headReady
            -- Remember the player's takedown while both sides finish the fight.
            if lostHead and playerKill and hostile and enabled(w,"claims") then a.playerClaim=true end
            if leaving then
                residents(s,a,true)
                if a.playerClaim and enabled(w,"claims") then claimSite(s) end
                return
            end
            -- Keep the largest confirmed defense for this visit. Streaming a
            -- resident out cannot count as clearing their post. A replacement
            -- can fill the gap without increasing the number still required.
            s.defenseSize=math.max(s.defenseSize or 0,a.lost+defenders+resting)
            local sampled=#rt.actors
            raid(w,s,a,dt,defenders)
            content.assault.advance(w,s,rt,call,pos,engage)
            if front and raider then s.engaged=true end
            -- The clock settles off-site disputes only. A gap between waves
            -- or the delay while the next defender streams in is not a win.
            s.unseen=a.lost+defenders+resting<s.defenseSize
            s.resting=resting
            local result=content.assault.result(a,s,front,raider,resting,foesDown,cfg.countIncapacitated,
                #rt.actors~=sampled or (s.wave and s.wave:pending_count()>0))
            if result~=nil then
                if a.playerClaim and enabled(w,"claims") then claimSite(s)
                else
                    local outcome=S.resolve(w,result)
                    if outcome=="held" and not w.war and s.owner==CREW then
                        content.assault.remember(s,a,w.bases[s.i],CREW,exists,dead,people.memory.defended)
                    end
                end
            end
            if not w.war then
                log("Raid ended / "..s.center.label.." / "..attackers.." vs "..defenders.." standing / "..resting.." down / head "..(if a.leaderDown then "dead" elseif headReady then "present" else "unavailable"))
                rt.dirtyAt=w.t
            end
            return
        end
        if hostile then
            s.aware=math.clamp(s.aware+(if seen then dt else -dt*2),0,2)
            s.seen=s.seen or s.aware>=0.65
            if s.seen or provoked then s.alert=true end
            if watching then
                if w.job.flags.clean and table.find(w.job.bonuses,"clean") and sample(s) then harm=true end
                local level=call("PLAYER::GET_PLAYER_WANTED_LEVEL","h->i32",rt.me)
                local present=rt.focus~=nil and distance(rt.x,rt.y,rt.z,s.center)<=95
                if present then
                    w.job.contactClock=true
                    S.contracts.contact(w.job,rt.guard~=nil)
                end
                S.observe(w,i,s.seen,harm,level~=nil and level>0,not present)
                if not lostHead and not leaving then
                    S.contracts.survey(w,s,w.job,rt,rt.focus,call,pos,ui.open or ui.talk)
                end
            end
        end
        if lostHead then
            if hostile and playerKill and enabled(w,"claims") then claimSite(s)
            else S.successor(w,i,b.head.uid) end
        elseif hostile and not cl and enabled(w,"claims") and b.head.due and S.vacantPost(w,i)
            and s.uid==b.head.uid and not s.battle and not s.handoff and not s.pendingPost
            and defenders==0 and (resting==0 or cfg.countIncapacitated) and #rt.actors>0
            and distance(rt.x,rt.y,rt.z,s.center)<=cfg.radius then
            -- A streaming gap or a vanished handle cannot count as a kill.
            for _,p in ipairs(rt.actors) do
                if p.owner==s.owner and p.role~="raider" and (p.unknown or p.down and not p.killed or not p.identity) then return end
            end
            claimSite(s,true)
        elseif not leaving and not ui.open and not ui.talk then
            content.activity(w,s,rt,NPC,call,exists,dead)
        end
    end


    local function action(accept)
        if ui.tab==1 then
            if not w.job or ui.mail~=1 or not S.live(w,w.job) then return end
            if accept then
                if not w.job.active then
                    if not S.accept(w) then return end
                    rt.requestAt=nil
                    if w.options.autoRoute~=false then rt.autoRoute=w.job end
                    if not w.job.hunt then rt.pin=nil end
                    ui.pane="actions" ui.choice=0 ui.cancel=nil
                    return
                elseif not (w.claim and w.claim.site==w.job.site) then
                    -- Resolve after streaming and map updates, never against yesterday's handle.
                    rt.gpsJob=w.job
                    return
                end
                rt.pin=nil
                ui.open=false
            elseif w.job.active and (not ui.cancel or ui.wallTime>=ui.cancel) then
                ui.cancel=ui.wallTime+4
            else
                S.pass(w)
                ui.cancel=nil ui.pane=nil ui.choice=0
            end
        elseif ui.tab==7 then
            components.options.apply(ui,w,S,cfg,map,save,padInput,rt)
        end
    end
    -- Open a section only on a deliberate selection. Retain the cursor and
    -- lightweight choices, never build or draw inactive sections.
    local function section(c,id)
        local s=c.states[id]
        if s then return s end
        s=table.clone(defaults)
        s.open=true s.canvas=c s.tab=if id==0 then 1 else id
        s.pointer=if id==0 then c.pointer else personnel.pointer.new(false)
        s.pointer.free=true s.tabs=id==0 s.slide=1 s.filterSlide=1
        s.gamepad=ui.gamepad s.wallTime=ui.wallTime or 0 s.angle=.38 s.changed=true
        s.fam=nil s.owner=CREW s.ops=1
        s.progress=ui.progress s.localize=ui.localize
        s.filter,s.order,s.family,s.rank=ui.filter,ui.order,ui.family,ui.rank
        if id==3 then
            modules.crewWall.open(s,w,S,C,journal,Team,components,personnel.crewName,cfg,people)
        elseif id==4 then
            s.explore=personnel.paintMap.open(0,components.siteView,rt)
            s.explore.away=true
        elseif id==7 then
            s.category=1 s.features=1 s.option=2
        end
        c.states[id]=s
        return s
    end
    local function startWall()
        ui=section(personnel.pointer.canvas(),0)
        ui.wallTime=0
    end
    local function switchSection(c,id)
        local s=section(c,id)
        if ui==c.states[7] then personnel.wallOptions.cancel(ui) end
        if ui.explore then
            ui.explore.away=true ui.explore.family=nil
            ui.explore.restX,ui.explore.restY=nil,nil
        end
        if ui.pointer then ui.pointer.hover=nil end
        personnel.pointer.select(c,id)
        s.gamepad,s.wallTime,s.changed=ui.gamepad,ui.wallTime,true
        if id==0 then s.aimed=c.focus~=nil s.tab=c.focus or 1 end
        ui=s
        padInput.gate()
    end
    -- Keep transitions in the existing input lease. Only transient presentation
    -- state is rebuilt, never the campaign or its gameplay services.
    function layout.start(swap)
        local previous=ui
        local tab=swap and not previous.tabs and previous.tab
        if layout.read() then
            if not layout.api then
                layout.api=modules.gameplay.classic(personnel,components,content,Display)
                layout.api.display.useGroups(C.groups)
            end
            pointer.close()
            ui=table.clone(defaults)
            ui.progress,ui.localize,ui.gamepad=previous.progress,previous.localize,previous.gamepad
            layout.api.input.open(ui)
            if tab then layout.api.input.select(ui,tab,w,S,C,journal) end
        else
            startWall()
            if tab then
                -- Classic has keyboard/pad focus. A parked cursor in the
                -- middle of the screen must not pick an unrelated row.
                ui.canvas.pointer.free=false
                switchSection(ui.canvas,tab)
                if tab==7 then ui.category=2 ui.features=nil ui.option=23 ui.atTab=nil end
            end
        end
        ui.filter,ui.order,ui.family,ui.rank=previous.filter,previous.order,previous.family,previous.rank
        if swap then ui.wallTime=previous.wallTime end
        if tab then ui.person,ui.feed,ui.mail=previous.person,previous.feed,previous.mail end
        padInput.gate()
    end
    local function wallInput(dt,pressed)
        local c=ui.canvas
        local localPointer=ui.pointer
        local p=c.pointer
        ui.pointer=p
        local dx,dy,enter,back=pointer.sample(ui,padInput,dt,pressed)
        ui.pointer=localPointer
        if p.mouseMoved and not rt.mouseSeen then
            rt.mouseSeen=true log("Wall cursor / mouse movement received")
        end
        if p.stickMoved and not rt.stickSeen then
            rt.stickSeen=true log("Wall cursor / left stick movement received")
        end
        local id,changed
        id,changed,dx,dy=personnel.pointer.navigate(c,dt,dx,dy,personnel.yard.move)
        ui.changed=ui.changed or changed
        if not c.active then
            ui.aimed=c.focus~=nil ui.tab=c.focus or 1
            if back then ui.open=false padInput.gate()
            elseif enter and p.hover=="layout" then ui.switchLayout=true
            elseif enter and c.focus then switchSection(c,c.focus) end
            return
        end
        local q=ui.pointer
        if c.back and enter and p.free then
            switchSection(c,0)
            return
        end
        if p.drag and id~=6 and c.dragOwner~=3 and c.dragOwner~=4 and c.dragOwner~=5 and c.dragOwner~=7 then return end
        if ui.tab==5 and ui.findCol and q.click and not q.hover then ui.findCol=nil end
        if enter and q.free and (not q.hover and not ui.explore) then enter=false end
        if ui.explore and ui.explore.away and not q.free and not ui.explore.family and not ui.explore.selected then
            personnel.paintMap.move(ui.explore,{free=true,x=q.x,y=q.y},0,0,0,ui.wallTime,0,components.siteView,C.sites,known,owners,familyOrder)
        end
        return dx,dy,enter,back
    end
    local function controls(dt,toggle,phone,chord)
        local input=vise.input
        local function pressed(k,b)
            local alias=if k=="UP" then "W" elseif k=="DOWN" then "S" elseif k=="LEFT" then "A" elseif k=="RIGHT" then "D" else nil
            if k and (input.just_pressed(k) or (alias and input.just_pressed(alias) and (alias~="A" or not padInput.pressed("A")))) then ui.gamepad=false ui.changed=true return true end
            if b and padInput.pressed(b) then ui.gamepad=true ui.changed=true return true end
            return false
        end
        if ui.talk then
            local t=ui.talk
            if t.house then
                if toggle or Home.input(context(dt),t,personnel.pointer,pointer,padInput,pressed,dt,outside,personnel.crewName,save) then
                    ui.talk=nil ui.changed=true padInput.gate()
                end
                return
            end
            if not people.validTalk(t) or toggle then
                ui.talk=nil ui.changed=true padInput.gate()
                return
            end
            people.refresh(t)
            local dy,enter,back=personnel.pointer.interview(pointer,t,ui,padInput,dt,pressed)
            if back then
                if t.sub then t.sub=nil else ui.talk=nil end
                ui.changed=true padInput.gate()
                return
            end
            if enter then
                if t.items[t.row].leave then ui.talk=nil
                elseif not t.sub and t.items[t.row].mercy then
                    if not people.canSpare(t) then t.confirmMercy=nil
                    elseif not t.confirmMercy or w.t>t.confirmMercy then t.confirmMercy=w.t+5
                    elseif S.spare(w,t.uid) then
                        people.spared(t)
                        ui.talk=nil ui.changed=true
                        rt.pin=nil rt.gpsJob=nil
                        save()
                    end
                else
                    local site=people.reply(t,ui.gamepad)
                    if site and not S.informed(w,site) then rt.pin=site rt.leadPin=nil end
                    if not t.sub then save() end
                end
                padInput.gate()
            else
                if dy~=0 then ui.changed=true end
                if dy~=0 or (t.confirmMercy and w.t>t.confirmMercy) then t.confirmMercy=nil end
                if t.sub then t.sub=math.clamp(t.sub+dy,1,#t.approaches) else t.row=math.clamp(t.row+dy,1,#t.items) end
            end
            return
        end
        if chord or toggle or phone then
            if phone then launcher.claim() end
            rt.pendingAsk=nil
            ui.gamepad=not not chord ui.changed=true
            padInput.reset()
            padInput.gate()
            ui.open=not ui.open
            log("Menu toggle / "..(if phone then "phone" elseif ui.gamepad then "pad" else padInput.keyName).." / "..tostring(ui.open))
            ui.tab=1 ui.aimed=false
            if ui.open then Notices.menu(vise,w,rt) ui.option=1 ui.person=1 ui.feed=1 end
            if ui.open then layout.start(false) end
            rt.answerCard=nil
            return
        end
        if not ui.open then
            if w.event and w.event.approached and not rt.car and (pressed("H") or padInput.help()) then
                rt.helpUntil=w.t+.25
            end
            if rt.homeHint and not rt.homeHint.expires and rt.homeHint.key and not rt.ask and not rt.car and not (w.event and w.event.approached) then
                local pad=padInput.help()
                if pad or pressed("H") then
                    local t=Home.open(context(dt),outside,rt.homeHint)
                    if t then
                        ui.talk=t ui.gamepad=pad ui.changed=true
                        padInput.reset() padInput.gate()
                    end
                    return
                end
            end
            local lure=rt.lure and search.canLure(w)
            if not lure and not enabled(w,"questions") then return end
            local pad=padInput.question()
            local tap=pad or pressed(cfg.intelKey)
            if tap and lure then
                rt.pendingAsk=nil
                if search.lure(w) then rt.lure=nil rt.ask=nil end
                return
            end
            local retry=if tap then nil else rt.pendingAsk
            if retry and (w.t>retry.untilTime or vise.perf.now_ms()>retry.expires or pressed("BACKSPACE","B")) then
                rt.pendingAsk=nil return
            end
            if tap or (retry and w.t>=retry.at) then
                local t,reason,waiting=people.question(retry)
                rt.pendingAsk=nil
                -- Preserve one early press while this exact rival settles.
                -- No input capture or campaign entry until validation succeeds.
                if waiting then
                    local q=retry or waiting
                    if not retry then q.pad=pad q.untilTime=w.t+4 q.expires=vise.perf.now_ms()+4500 end
                    q.at=w.t+.12 rt.pendingAsk=q
                end
                if retry then
                    if not t then return end
                    pad=retry.pad
                end
                -- Repeated attempts update one hint. Clear stale failures on success.
                local prior
                for i,n in ipairs(rt.notices or {}) do
                    if n.title=="Questioning" then
                        if t then table.remove(rt.notices,i) else prior=n end
                        break
                    end
                end
                if t then
                    ui.talk=t ui.gamepad=pad ui.changed=true padInput.reset() padInput.gate()
                else
                    if prior then
                        prior.body=reason prior.remaining=5 prior.slide=nil
                    else notify("Questioning",reason,2) end
                    log("Questioning: "..reason)
                end
            end
            return
        end
        if layout.shortcut(input,padInput,ui) then ui.switchLayout=true return end
        if ui.classic then
            return layout.api.input.controls(ui,w,S,C,rt,journal,padInput,dt,pressed,{
                input=input,cfg=cfg,save=save,action=action,crewLabel=crewLabel,search=search,
                flush=flush,outside=outside,map=map,operations=operations,groupSites=groupSites,filters=filters,known=known})
        end
        local dx,dy,enter,back=wallInput(dt,pressed)
        if dx==nil then return end
        local p=ui.pointer
        if ui.crewWall then
            if (dx~=0 or dy~=0) and not ui.crewWall.capture then personnel.pointer.snap(p,dx,dy) end
            if enter or back then padInput.gate() end
            if not modules.crewWall.input(ui,w,S,C,journal,rt,dx,dy,enter,back,save,crewLabel,dt) then personnel.pointer.out(ui.canvas) end
            return
        end
        if ui.raidOrder then
            if dx~=0 or dy~=0 then personnel.pointer.snap(p,dx,dy) end
            if back or enter and p.hover=="raid:cancel" then ui.raidOrder=nil padInput.gate()
            elseif enter and (not p.free or p.hover=="raid:send") then components.orders.commit(ui,w,S,C,rt,save) padInput.gate() end
            return
        end
        if back then
            padInput.gate()
            if ui.features then personnel.pointer.out(ui.canvas)
            elseif ui.memoryAt then ui.memoryAt=nil
            elseif ui.setting then personnel.wallOptions.cancel(ui) ui.canvas.slider=nil
            elseif ui.restartConfirm then ui.restartConfirm=nil
            elseif ui.newsLink and not ui.inspect then
                ui.feed=table.find(rt.stories,ui.newsLink) or ui.feed
                ui.newsLink=nil
            elseif ui.returnStory and not ui.inspect then
                ui.feed=table.find(rt.stories,ui.returnStory) or ui.feed
                ui.returnStory=nil
            elseif ui.team and not ui.tabs then
                if not components.funds.back(ui.team) and not Team.back(ui.team) then
                    if ui.team.operation then ui.team=nil ui.siteAction=4 else personnel.pointer.out(ui.canvas) end
                end
            elseif ui.legend then
                ui.legend=nil
            elseif ui.explore then
                if ui.timeline then ui.timeline=nil
                elseif ui.explore.selected then
                    ui.explore.selected=nil ui.siteAction=nil ui.routeWarning=nil
                    personnel.paintMap.sync(ui.explore,ui.pointer,familyOrder)
                else personnel.pointer.out(ui.canvas) end
            elseif ui.inspect then
                local frames=ui.inspect.report and ui.inspect.report.frames
                if not ui.selectHit and frames and #frames>1 then ui.selectHit=true ui.zoom=1
                else ui.inspect=nil ui.selectHit=nil end
            elseif ui.record then ui.record=nil ui.peekAt=nil
            elseif ui.pick then ui.pick=nil ui.wheelMoved=nil ui.filterStep=0 ui.filterSlide=1
            elseif ui.filterCursor then
                ui.filterStep=0 ui.filterCursor=nil ui.filterSlide=1
            elseif ui.findCol then ui.findCol=nil ui.filterStep=0
            elseif ui.cancel and ui.cancel>ui.wallTime then ui.cancel=nil ui.choice=0
            elseif ui.confirm~=nil and ui.untilTime>w.t then ui.confirm=nil ui.secondary=false
            elseif not ui.tabs then personnel.pointer.out(ui.canvas)
            else ui.open=false end
            return
        end
        if ui.explore then
            local cam,p=ui.explore,ui.pointer
            local layer,geo=personnel.paintMap,components.siteView
            -- Free pointers used to rebuild the complete atlas every tick,
            -- even when parked. Keep all zoom, edge-pan, hover, dwell and
            -- popup processing live. The world refresh still checks sites.
            local parked=p and p.free and not p.moved and not p.drag and not p.grip and not p.click
                and not enter and dx==0 and dy==0 and (p.zoom or 0)==0
                and not cam.selected and not cam.popup and not ui.team and not ui.timeline and not ui.routeWarning
                and layer.settled(cam,p,ui.wallTime or 0)
            if parked and not ui.changed and p.x==cam.restX and p.y==cam.restY then return end
            cam.restX,cam.restY=nil,nil
            groupSites()
            local hit=p and p.free and p.hover or ""
            local over=tonumber(hit:match("^site:(%d+)$"))
            local click=p and p.click
            local step=p and p.zoom or 0
            if not p then
                step=padInput.mapZoom(dt)
                if step==0 and (pressed("PLUS") or pressed("ADD")) then step=1
                elseif step==0 and (pressed("MINUS") or pressed("SUBTRACT")) then step=-1 end
            end
            if not p and dx==0 and dy==0 and not enter then
                dx,dy=padInput.move(dt,false,false)
                if dx~=0 or dy~=0 then ui.gamepad=true end
            end
            if step~=0 or dx~=0 or dy~=0 or enter or (p and p.free) then ui.changed=true end
            if enter then padInput.gate() end
            if p and p.drag and ui.canvas and ui.canvas.dragOwner==4 then
                cam.selected,cam.popup,ui.routeWarning,ui.siteAction=nil,nil,nil,nil
                layer.move(cam,p,0,0,0,ui.wallTime or 0,dt,geo,C.sites,known,owners,familyOrder)
                return
            end
            local site=cam.selected
            if site and (not known[site] or w.bases[site].owner~=cam.owner) then
                cam.selected=nil ui.team=nil ui.timeline=nil ui.siteAction=nil ui.routeWarning=nil
                return
            end
            if ui.team then
                local row=tonumber(hit:match("^post:(%d+)$"))
                if row and row~=ui.team.at then
                    dy=row-ui.team.at
                    enter=false
                elseif click and hit~="post:apply" and not row then return end
                if Team.input(ui.team,w,S,C,journal,0,dy,enter) then
                    save()
                    ui.team=nil ui.siteAction=4
                    if p and not p.free then p.focus="site:4" end
                elseif p and not p.free then
                    p.focus=if ui.team.confirm then "post:apply" else "post:"..ui.team.at
                end
                return
            end
            if p and p.free and cam.popup then
                local q=cam.popup
                local hold
                hold,over=layer.over(q,p)
                if not known[q.id] or w.bases[q.id].owner~=q.owner then
                    cam.popup=nil
                    return
                end
                if hold and ui.timeline and step~=0 then
                    ui.past=math.clamp((ui.past or 0)+(if step>0 then -1 else 1),0,ui.older or 0)
                    return
                elseif step~=0 or layer.otherPin(q,p,dt) or not hold and (p.x-q.px)^2+(p.y-q.py)^2>22^2 then
                    site=nil cam.popup=nil cam.selected=nil ui.siteAction=nil ui.timeline=nil ui.routeWarning=nil
                elseif hold then
                    if not enter or not over then return end
                    site=q.id cam.selected=site cam.owner=q.owner ui.siteAction=over
                    ui.ops=table.find(operations,site)
                elseif site then return end
            end
            if ui.timeline then
                if enter and (over==3 or over==4) then
                    ui.past=math.clamp((ui.past or 0)+(if over==3 then 6 else -6),0,ui.older or 0)
                elseif dy~=0 and not over then ui.past=math.clamp((ui.past or 0)+dy,0,ui.older or 0)
                elseif enter and over==2 then ui.timeline=nil ui.siteAction=2
                elseif enter and (not click or over==1) then rt.gpsSite=site end
                return
            end
            if site and not (p and p.free and not over and (cam.family or hit:match("^family:") or (click and hit:match("^pin:")))) then
                local b=w.bases[site]
                if over then ui.siteAction=over
                elseif dy~=0 then
                    ui.siteAction=math.clamp(ui.siteAction+dy,1,if b.owner=="Vacant" then 3 else 4)
                    if p then p.focus="site:"..ui.siteAction end
                    ui.routeWarning=nil
                elseif dx<0 or step~=0 or (click and not over) then
                    cam.selected=nil ui.siteAction=nil ui.routeWarning=nil
                    if not click then layer.sync(cam,p,familyOrder) end
                    if step==0 then return end
                end
                if enter and ui.siteAction then
                    if ui.siteAction==1 then rt.gpsSite=site
                    elseif ui.siteAction==2 then
                        ui.timeline=true ui.past=0
                        if p and not p.free then p.focus="site:1" end
                    elseif ui.siteAction==3 then
                        if b.owner~="Vacant" and not b.head.due and not S.located(w,site) then
                            w.seek=if w.seek==b.head.uid then nil else b.head.uid
                            save()
                        else
                            rt.pin=if rt.pin==site then nil else site
                            rt.leadPin=if rt.pin and S.informed(w,site) then {site=site,uid=b.head.uid} else nil
                        end
                    elseif ui.siteAction==4 then
                        if b.owner==CREW then
                            ui.team=Team.forSite(w,S,C,journal,site)
                            if p and not p.free then p.focus="post:1" end
                        else
                            ui.raidOrder=components.orders.quote(w,S,C,site)
                            if p and not p.free then p.focus="raid:send" end
                        end
                    end
                end
                if cam.selected then return end
            end
            cam.selected=nil ui.siteAction=nil ui.routeWarning=nil
            layer.move(cam,p,dx,dy,step,ui.wallTime or 0,dt,geo,C.sites,known,owners,familyOrder)
            if parked then cam.restX,cam.restY=p.x,p.y end
            if enter then
                if cam.family then
                    local family=cam.family
                    local crew=section(ui.canvas,3)
                    modules.crewWall.focus(crew,family,nil)
                    switchSection(ui.canvas,3)
                    return
                end
                local i=layer.target(cam,geo,C.sites,known)
                if i then
                    ui.ops=table.find(operations,i)
                    cam.selected=i cam.owner=w.bases[i].owner
                    ui.siteAction=1
                    if p and not p.free then p.focus="site:1" end
                end
            end
            return
        end
        if enter then padInput.gate() end
        if ui.tab==1 or ui.tab==6 then dx,dy,enter=modules.paperWall.input(ui,w,rt,dx,dy,enter) end
        if ui.tab==7 and not ui.legend then dx,dy,enter=personnel.wallOptions.input(ui,dx,dy,enter) end
        if ui.features then
            if dy~=0 then
                ui.features=components.features.move(ui.features,dy)
                ui.featureError=nil
            elseif enter then
                local sites=enabled(w,"sites")
                local ok,reason=components.features.change(w,ui.features,cfg,save,CREW)
                ui.featureError=reason
                if not ok then return end
                if not enabled(w,"questions") then rt.pendingAsk=nil rt.ask=nil end
                if not enabled(w,"street") then
                    -- Let each director release its own cast. A combined visit
                    -- can also contain the live hunt, which must keep its handles.
                    rt.street=nil w.event=nil
                    map.encounter(w,nil)
                end
                if sites~=enabled(w,"sites") then
                    if rt.scene then flush() end
                    outside.clear() rt.requestAt=nil
                    rt.pin=nil rt.leadPin=nil
                    map.resetSites()
                end
                rt.labelMode=nil rt.tags=nil rt.contact=nil
                rt.notices=nil
            end
            return
        end
        if ui.legend then
            if enter then ui.legend=nil padInput.gate() end
            return
        end
        if ui.tab==1 and not ui.tabs then
            local count=Mail.rows(w)
            local live=w.job and (w.job.active or enabled(w,"contracts")) and ui.mail==1 and S.live(w,w.job)
            -- Responses and live mission actions belong to this exact sheet.
            if dy~=0 then
                local selected=math.clamp(ui.mail+dy,1,math.max(1,count))
                if selected~=ui.mail then
                    ui.mail=selected ui.flipAt=ui.wallTime ui.flipDir=dy ui.scroll=nil
                    ui.pane=nil ui.choice=0 ui.cancel=nil
                end
            elseif enter and live then
                if ui.choice==1 and w.job.active and w.job.hunt then
                    local ok,reason=search.retry(w)
                    ui.retryJob=w.job ui.retryUntil=ui.wallTime+8
                    ui.retryNote=if ok then "Checking the ground for a new spot." else reason or "Waiting for a safe spot."
                else action(ui.choice==0) end
            end
            return
        end
        if ui.tab==7 then
            components.options.input(ui,dy,dx,enter,padInput,C,action)
        elseif ui.tab==5 or ui.newsLink then
            if ui.newsLink then return end
            local hot=if p.free then p.hover or "" else ""
            local target=tonumber(hot:match("^person:(%d+)$"))
            local field,dir=hot:match("^filter:(%d+):([+-])$")
            local first=p.peopleFirst
            if enter and not ui.findCol and (hot=="memories" or hot=="vehicles" or (not p.free and not ui.onFilter))
                and rt.view and (rt.view.contactCount or 0)>0 then
                local cars=hot=="vehicles" or not rt.view.hasNotes
                ui.memoryAt=if ui.memoryAt and (not p.free or cars==rt.view.motorLog) then nil else 0
                ui.motorLog=cars
                ui.changed=true
                return
            elseif ui.memoryAt and dx~=0 and rt.view and rt.view.hasCars and rt.view.hasNotes then
                ui.motorLog=not rt.view.motorLog ui.memoryAt=0 ui.changed=true
                return
            elseif ui.memoryAt and (dy~=0 or enter and (hot=="older" or hot=="newer")) then
                local move=if dy~=0 then dy elseif hot=="older" then 4 else -4
                ui.memoryAt=math.clamp(ui.memoryAt+move,0,math.max(0,(rt.view and rt.view.contactCount or 0)-4))
                ui.changed=true
                return
            elseif enter and hot=="filters" then ui.memoryAt=nil end
            if enter and hot=="people:scroll" then
                local list=rt.view and rt.view.list
                if list and list.thumb and math.abs(p.y-list.y-list.thumb-list.size*.5)>list.size*.5 then
                    first=personnel.pointer.scrollPeople(list,p.y)
                end
            end
            if first and ui.total and ui.total>0 then
                local offset=ui.person-(ui.first or 1)
                ui.person=math.clamp(first+offset,1,ui.total)
                ui.first=first ui.onFilter=nil ui.changed=true
            elseif target and (not ui.findCol or enter) then
                ui.person=target ui.onFilter=nil
                if enter then ui.findCol=nil end
            elseif (enter and hot=="filters") or (not p.free and ui.onFilter and enter) then
                ui.findCol=if ui.findCol then nil else 0
                ui.onFilter=nil
            elseif ui.findCol then
                local q=journal:filters(C,S.teams,ui)
                if field and enter then ui.findCol=tonumber(field) dx=if dir=="+" then 1 else -1
                elseif dy~=0 then
                    ui.findCol+=dy
                    if ui.findCol<0 then ui.onFilter=true ui.findCol=nil
                    elseif ui.findCol>(if q.enabled then 3 else 1) then ui.findCol=nil end
                elseif enter and not p.free then ui.findCol=nil end
                if dx~=0 then
                    if ui.findCol==0 then
                        ui.filterCursor=(ui.filter-1+dx)%#filters+1
                        local spec=journal:preview(ui)
                        ui.filter,ui.order,ui.family,ui.rank=spec.filter,spec.order,spec.family,spec.rank
                        ui.filterCursor=nil
                    else
                        q=journal:filters(C,S.teams,ui)
                        ui[q.field]=(ui[q.field]-1+dx)%q.size+1
                    end
                    ui.person=1 ui.first=1
                end
            else
                if ui.onFilter then
                    if dy>0 then ui.onFilter=nil end
                elseif dy<0 and ui.person<=1 then ui.onFilter=true
                elseif dy~=0 then ui.person=math.clamp(ui.person+dy,1,math.max(1,ui.total or 0)) end
            end
        elseif ui.tab==6 then
            local news=rt.view
            if dx~=0 and news and news.linkedStory and news.earlier then
                ui.newsAction=dx>0
                return
            end
            if enter and news and news.linkedStory and (not news.earlier or ui.newsAction) then
                local story=news.linkedStory
                if rt.stories[ui.feed]==story and journal:lookup(story.actor) then ui.newsLink=story end
                return
            end
            if enter and rt.stories then
                local link=S.city.related(rt.stories,ui.feed)
                if link then
                    ui.returnStory=ui.returnStory or rt.stories[ui.feed]
                    ui.feed=link ui.newsAction=nil
                end
            elseif dy~=0 then
                ui.returnStory=nil ui.newsAction=nil
                ui.newsFromEnd=dy==-1 and ui.feed>1
            end
            ui.feed=math.clamp(ui.feed+dy,1,math.max(1,ui.total or 0))
        end
    end

    local menuKeys={cfg.key,cfg.intelKey,"ENTER","BACKSPACE","DELETE","SPACE","UP","DOWN","LEFT","RIGHT","W","A","S","D","LMB","RMB","Q","E",9,"F2"}
    local menuButtons={"A","B","X","Y","LB","RB","RS","DPAD_DOWN","DPAD_UP","DPAD_LEFT","DPAD_RIGHT"}
    -- Only the buttons held on the closing frame can keep the release guard
    -- alive. Starting a different gameplay action must not extend capture.
    local function closingKeys(previous)
        local keys=if type(previous)=="table" then previous else {}
        if previous~=keys then
            menuKeys[1]=padInput.key
            for _,k in ipairs(menuKeys) do if vise.input.is_down(k) then keys[k]=1 end end
            for _,b in ipairs(menuButtons) do if padInput.down(b) then keys[b]=2 end end
        else
            for k,kind in pairs(keys) do
                if not (if kind==1 then vise.input.is_down(k) else padInput.down(k)) then keys[k]=nil end
            end
        end
        return if next(keys) then keys else false
    end
    local function handleInput(dt,gameTick)
        local previousTalk=ui.talk
        local wasOpen=ui.open or ui.talk~=nil
        if guide.restore() then
            if previousTalk and not previousTalk.house then people.talking(nil) end
            ui.open=false ui.talk=nil ui.releasing=false rt.offerTrip=nil
            releaseWall() padInput.listen(false) padInput.reset()
            guide.clear() guide.menu(false)
            return wasOpen
        end
        -- Input can be available even if VISE skips the DX12 overlay.
        -- A hidden menu must not keep steering or movement captured.
        local now=rt.hudTime
        if wasOpen and (rt.drawFault or not rt.hudSeen or now-rt.hudSeen>400) then
            rt.blind=rt.blind or now
            if rt.drawFault or now-rt.blind>=1500 then
                -- Discard only the failed wall. The next opener creates a
                -- fresh canvas without touching the campaign or the bank.
                if rt.drawFault and ui.open then layout.recover() end
                ui.open=false ui.talk=nil ui.releasing=false ui.naming=nil ui.canvas=nil
                if previousTalk then people.talking(nil) end
                releaseWall() padInput.listen(false) padInput.reset()
                if rt.drawFault then
                    log("Menu reset / HUD draw failed / "..rt.drawFault)
                    if vise.subtitle and vise.subtitle.show then
                        pcall(vise.subtitle.show,modules.locale.text("Perpetuity menu reset. Press "..padInput.keyName.." to reopen."),3500)
                    end
                else
                    diag.note(24)
                    log("Menu closed / no HUD callback. Waiting for VISE rendering to resume.")
                    if vise.subtitle and vise.subtitle.show then
                        pcall(vise.subtitle.show,modules.locale.text("Perpetuity released controls. Waiting for the overlay. Retry with "..padInput.keyName.."."),4000)
                    end
                end
                rt.blind=nil rt.drawFault=nil rt.releaseAt=nil
                return true
            end
        else rt.blind=nil end
        ui.changed=false
        padInput.sample(wasOpen or ui.releasing==true or type(ui.releasing)=="table",rt.car,dt,rt.ask)
        if ui.open and ui.binding then
            local key=padInput.capture(ui.binding)
            if key~=nil then
                if key==false then personnel.wallOptions.cancel(ui)
                else ui.setting.menuKey=key action(true) end
                guardKeys(true,dt) blockGame(ui.canvas and gameTick)
                return true
            end
        end
        local toggle=not (ui.open and ui.binding) and padInput.keyPressed()
        local chord=not wasOpen and padInput.open(dt)
        local phone=rt.phoneLaunch and not wasOpen and not services.interruption(vise,call)
        if ui.releasing then
            rt.releaseAt=rt.releaseAt or now
            ui.releasing=closingKeys(ui.releasing)
            if toggle or phone or chord or now-rt.releaseAt>=1500 then
                if ui.releasing and not toggle and not phone and not chord then log("Menu reset / release timeout") end
                ui.releasing=false padInput.reset()
            end
        end
        if not ui.releasing then
            rt.releaseAt=nil
            controls(math.clamp(dt,0,.5),toggle,phone,chord)
        end
        if ui.open and ui.switchLayout then
            ui.switchLayout=nil
            layout.swap()
            layout.start(true)
        end
        if ui.open and ui.canvas and ui.canvas.out then switchSection(ui.canvas,0) end
        if previousTalk~=ui.talk and not (ui.talk and ui.talk.house) and not (previousTalk and previousTalk.house) then people.talking(ui.talk) end
        if not wasOpen and (ui.open or ui.talk) then
            padInput.sample(true)
            padInput.gate()
        end
        if not ui.open and not ui.talk and (wasOpen or ui.canvas) then releaseWall() end
        local capturing=ui.open or ui.talk or wasOpen or ui.releasing
        guardKeys(capturing,dt)
        if capturing then
            blockGame(ui.open and ui.canvas and gameTick)
            if wasOpen and not ui.open and not ui.talk then ui.releasing=closingKeys() end
        end
        return ui.changed or (ui.open and not ui.tabs and ui.tab==7 and ui.updates.refresh())
    end

    local function timeLeft(deadline)
        local m=math.max(0,math.ceil((deadline-w.world)/60))
        if m<60 then return m.." min in game" end
        if m>=1440 then return string.format("%dd %02dh in game",math.floor(m/1440),math.floor(m/60)%24) end
        return string.format("%dh %02dm in game",math.floor(m/60),m%60)
    end
    local function buildRegion()
        local v={open=ui.open,tab=ui.tab,kicker="",title="",lines={},foot="",hint="",toast=nil}
        if rt.blocked then v.toast={title="Perpetuity paused",body=rt.blocked} return v end
        if not w or not rt.ready then return v end
        local j,a,cl=w.job,w.war,w.claim
        local labels=ui.setting or w.options
        v.opacity=labels.opacity/100
        v.nameSize,v.nameHeight=labels.nameSize,labels.nameHeight
        if rt.answerCard and (ui.wallTime or 0)<rt.answerCard.untilTime then v.answer=rt.answerCard end
        local pad=ui.gamepad
        v.buttons=if pad then padInput.labels() else nil
        local yes=if pad then v.buttons.accept else "Enter"
        v.tabs=ui.tabs v.secondarySelected=ui.secondary
        v.pointer=if ui.open then ui.pointer else nil
        v.wall=true v.aimed=ui.aimed v.wallTime=ui.wallTime or 0
        if ui.open and not ui.tabs and (ui.tab==4 or ui.tab==3 or ui.team) and rt.x and rt.y then
            v.mapPlayer={x=rt.x,y=rt.y} v.fog=rt.fog
        end
        v.previous=ui.previous v.slide=ui.slide
        v.pad=pad
        if ui.talk then v.talk=ui.talk v.pointer=ui.talk.pointer v.tabs=false return v end
        v.back=if ui.fam then "Owners" elseif ui.tabs then "Close" else "Wall"
        if (ui.cancel and ui.cancel>v.wallTime) or (ui.confirm~=nil and ui.untilTime>w.t) then v.back="Cancel" end
        local function dist(i) return range(distance(rt.x,rt.y,rt.z,C.sites[i])) end
        local function bonus(job,k)
            if k=="clean" and job.flags.clean and w.clean and w.clean.uid==job.uid then
                return "Pending   /   +$"..job.reward.." on clean exit"
            end
            if k=="clean" and job.flags.clean and not job.hunt and job==j and not (w.event and w.event.field and w.event.person==job.uid) then
                return "+$"..job.reward.."  Harm nobody else until exit"
            end
            return (if job.flags[k] then "+$"..job.reward.."  " else "Lost   /   ")..S.titles[k]
        end
        if rt.noSave then v.toast={title="Save "..(storage.failure or "failed"),body="Payments paused. Retrying in 5s. Check disk space and vise.log."}
        elseif storage.deferred then v.toast={title="History save delayed",body="Payments paused. Retrying. Check disk space and vise.log."}
        elseif rt.notices and rt.notices[1] then v.notices=rt.notices end
        v.topMessages=w.options.topMessages
        if not v.open then
            local scene=rt.scene
            if scene and w.options.diagnostics then v.diagnostic=scene.info
            elseif scene and w.options.alerts then
                v.siteCard=components.siteView.card(w,rt,C,S,cfg,distance(rt.x,rt.y,rt.z,scene.center),timeLeft)
            end
            if (w.plan or a) and v.notices then
                for _,n in ipairs(v.notices) do
                    if w.plan and n.event==w.plan then n.pay=S.raidTime(w).."  /  "..S.raidWait(w,true)
                    elseif a and n.event==a and w.bases[a.site].owner==CREW then
                        n.shortcut=if scene and scene.i==a.site then "Defense in progress"
                            else clock(a.ends-w.t).." left   /   "..dist(a.site).."   /   Map for GPS"
                    end
                end
            end
            v.tags=rt.tags v.contact=rt.contact
            v.specialHealth=rt.specialHealth
            v.ask,v.askVerb=rt.ask,rt.askVerb
            if not v.ask and not rt.homeHint then v.follow=search.follow() end
            v.homeHint=not rt.ask and rt.homeHint
            if v.homeHint and v.homeHint.expires then
                local g=v.homeHint
                g.u,g.v=GameKit.world_to_screen(g.x,g.y,g.z)
            end
            return v
        end
        v.broker=cfg.broker
        if ui.tab==1 and not ui.tabs and w.echoPending and (ui.classic or ui.canvas and ui.canvas.active and ui.canvas.focus==1) then
            for i=1,Mail.rows(w) do
                local key,closed=Mail.thread(w,i)
                if key==97 and closed then
                    ui.mail=i ui.scroll=nil ui.cancel=nil rt.gpsJob=nil
                    ui.pane=nil
                    break
                end
            end
            w.echoPending=nil rt.dirtyAt=w.t
        end
        local clash=a or w.plan
        v.crewLabel=C.groups[CREW].label
        v.held=0
        for _,b in ipairs(w.bases) do if b.owner==CREW then v.held+=1 end end
        if clash and S.mapKnown(w,clash.site) and (v.tab~=1 or ui.tabs) then
            v.conflict={site=clash.site,place=C.sites[clash.site].label,kind=if a then "War" else "Planned",
                attacker=C.groups[clash.attacker].label,defender=C.groups[w.bases[clash.site].owner].label,
                short=not a and S.raidWait(w,true),wait=not a and S.raidWait(w),
                overtime=a and w.t>=a.ends,
                time=if not a then S.raidTime(w) elseif w.t>=a.ends then "Live" else clock(a.ends-w.t)}
            if a and rt.scene and rt.scene.i==a.site and rt.scene.battle==a.attacker then
                v.conflict.attackers,v.conflict.defenders=components.siteView.raidCounts(a,rt.scene,rt.actors)
            end
        end
        if rt.noSave or storage.deferred then v.alert="Save failed. Retrying. Check vise.log before leaving." end
        if ui.tabs and not ui.classic then v.crewLabel=C.groups[CREW].label return v end
        if ui.classic and (v.tab==4 or v.tab==3 or ui.fam or ui.raidOrder) then return v end
        if v.tab==1 then
            local paused=not enabled(w,"contracts") and not (j and j.active)
            v.total=Mail.rows(w)
            ui.mail=math.clamp(ui.mail,1,math.max(1,v.total))
            -- The wall presents one physical letter. Only Classic renders
            -- the surrounding archive rows alongside the selected job.
            local single=ui.canvas and not ui.classic
            v.first=if single then ui.mail else math.clamp(ui.mail-2,1,math.max(1,v.total-4))
            v.selected=ui.mail-v.first+1
            v.inbox={}
            local job
            for i=v.first,math.min(v.total,v.first+(if single then 0 else 4)) do
                local key,closed=Mail.thread(w,i)
                local chapter=math.ceil(key/2)
                local row={num=string.format("%02d",chapter)}
                if key>100 then
                    row.num="--" row.name="Earlier correspondence" row.status="Archive"
                elseif closed then
                    local site,amount,n,street,name=Mail.details(w,chapter)
                    row.hunt=S.hunts.archive(site)
                    row.site=if row.hunt then nil else site row.name=name row.status="Completed"
                    if i==ui.mail then
                        v.amount=amount v.count=n v.street=street
                        v.closing=Mail.read(key+1)
                        v.aside=(w.dogNotes or ""):match("~"..chapter.."|([^~]+)")
                        if w.clean and w.clean.chapter==chapter then
                            v.pending="Pending   /   +$"..w.clean.reward.." on clean exit"
                        elseif n and (chapter<=30 or chapter==50) then
                            v.assessment=Mail.assessment(chapter,tonumber(n))
                        end
                        if w.reply and w.reply.chapter==chapter and w.reply.bonuses then job=w.reply end
                    end
                else
                    local r=j or w.retired
                    row.hunt=r and r.hunt
                    row.site=r and not row.hunt and r.site row.name=r and S.displayName(r)
                    row.status=if paused then "Paused" elseif j then (if j.active then "Active" else "Offer") else (r and r.status or "Pending")
                    if i==ui.mail then job=j v.aside=r and r.aside end
                end
                row.name=row.name or "Contract "..row.num
                if row.hunt then row.place=row.hunt.label elseif row.site then row.place=C.sites[row.site].label end
                if i==ui.mail then
                    v.row=row v.opening=Mail.read(key)
                    if row.hunt then
                        local disabled=not enabled(w,"routines")
                        v.enclosure=S.hunts.brief(row.hunt,chapter,disabled or search.onFoot(row.hunt),disabled)
                    end
                    v.subject=if key>100 then "Earlier correspondence" else "Contract "..row.num.."    /    "..row.status
                end
                table.insert(v.inbox,row)
            end
            if job then
                local h=job.hunt
                local p=h or C.sites[job.site]
                local dest,kind=map.destination(w)
                local moving=job==j and kind=="Target" and dest and dest.id
                v.contract={owner=job.owner,name=(if job==j and not h then (j.rank or S.rank(w,j.site)).." " else "")..S.displayName(job),
                    group=if h then (if h.guards==0 then "Alone" elseif h.guards==1 then "1 guard" else h.guards.." guards") else C.groups[job.owner].label,site=if moving then (if dest.handle then "Live target" elseif dest.approximate then p.label else "Last known") else (p.storefront or p.label),
                    distance=if moving then range(distance(rt.x,rt.y,rt.z,dest)) elseif h then range(distance(rt.x,rt.y,rt.z,h)) else dist(job.site),
                    base="$"..(job.fee or job.base),total="$"..(job.amount or S.value(job,true)),
                    extras={bonus(job,job.bonuses[1]),bonus(job,job.bonuses[2])}}
                if job==j and not paused then
                    local head=if h then j else w.bases[j.site].head
                    local r=S.contracts.read(head)
                    v.contract.tier=S.targetTier(j,head)
                    if journal.rivalIds[j.uid] then v.subject..="    /    Rival" end
                    if r then v.contract.memory=r.tag.."   /   "..r.cue end
                    v.primary=if not j.active then "Accept" elseif not kind then "Close" elseif moving then "GPS target" elseif h then "GPS area" else "GPS site"
                    v.secondary=if ui.cancel and ui.cancel>v.wallTime then "Confirm abandon" elseif j.active then "Abandon" else "Decline"
                    v.jobHint=if not j.active then "No deadline. Decline to defer for two game hours." elseif h then S.contracts.hint(w,j) elseif moving then "On foot   /   Pay only"
                        elseif rt.focus and rt.scene and rt.scene.i==j.site then "Nearby   /   Use Focus"
                        elseif rt.scene and rt.scene.i==j.site and rt.scene.noSpace then "Checking nearby ground"
                        elseif rt.scene and rt.scene.i==j.site and rt.scene.guest then "Locating target"
                        elseif j.outing then "Watch for a sighting" else "Active contract"
                    if j.active and not moving and not (rt.scene and rt.scene.i==j.site and rt.scene.noSpace) then
                        v.jobHint=S.contracts.hint(w,j) or v.jobHint
                    end
                    if h and j.active and w.options.easy and not h.found then
                        v.jobHint="Use Focus, binoculars, a DSLR or a rifle scope."
                    end
                    if h and j.active then
                        v.retrySpawn=true
                        if w.options.guidance then v.jobHint=guide.step(w,rt) or v.jobHint end
                        if w.options.searchTips~=false and h.found then
                            v.jobHint=S.hunts.returnHint(h,rt,dest and dest.handle) or v.jobHint
                        end
                        if ui.retryJob==j and ui.retryUntil>v.wallTime then
                            v.answer=nil
                            v.jobHint=if search.lead(w) then (if h.found then j.name.." is in the area." else S.hunts.reminder) else ui.retryNote
                        elseif (ui.pane=="actions" or (ui.classic and not ui.pane)) and ui.choice==1 then
                            v.jobHint=if not search.near(w) then "Approach the search area to retry." elseif search.lead(w) then "The target is already here."
                                else "Try another spot nearby. Your contract and bonuses stay intact."
                        end
                    end
                end
            end
            if paused then
                v.nextJob="Contracts paused"
                v.jobHint="Enable Hitman contracts in Options > Gameplay."
            elseif w.offerWorld and w.world<w.offerWorld then
                v.nextJob="Next offer   /   "..timeLeft(w.offerWorld)
                if w.retired and w.retired.status=="Passed" and w.retired.uid then v.jobHint="John Dog will check back." end
            end
            if v.row and v.row.place then
                v.place=v.row.place
            end
            if not ui.scroll then ui.scroll={at=if v.closing then 999 else 0,last=0} end
            v.scroll=ui.scroll
            v.pane=if ui.tabs then "" else ui.pane or (if v.primary then "actions" elseif v.total>0 then "list" else "tools")
            v.choice=ui.choice v.flipAt=ui.flipAt v.flipDir=ui.flipDir
            v.empty=if paused then v.jobHint elseif not cfg.hunts and w.options.discovered then "Visit a gang operation to discover contract sites." else "Waiting for the next offer."
            v.record=w.jobs.." completed    /    Reputation "..w.rep
            v.ledger=if w.internalFunds then "Perpetuity  $"..w.pending.." held   /   Crew > Funds" else "BuckMe  $"..w.pending.." pending   /   "..(if rt.noClock then "Waiting for clock" else S.payTime(w))
            v.credit="$"..w.banked.." paid"
            if w.options.receipts and w.receipt then v.credit..="   /   Last credit  +$"..w.receipt.amount end
            return v
        elseif v.tab==5 or ui.newsLink then
            if ui.inspect then
                if ui.peekAt then
                    if not (vise.input.is_down("ENTER") or padInput.down("A")) then ui.peekAt=nil
                    elseif (ui.wallTime or 0)-ui.peekAt>.24 then
                        local frame=modules.liveView.find(context(),GameKit,ui.inspect.uid)
                        if frame then frame.show=true frame.name=ui.inspect.name v.live=frame end
                    end
                end
                v.inspect=ui.inspect v.zoom=ui.zoom v.back=if ui.newsLink or ui.record then "Record" else "People" v.frame=ui.frame v.selectHit=ui.selectHit
                local r=ui.inspect.report
                if r and r.frames and #r.frames>1 then
                    if not ui.selectHit then v.back="Hit history" end
                    v.primary=if ui.selectHit then "Inspect hit" else nil
                else v.primary="Done" end
                return v
            end
            local rows,total,loading
            if ui.record then
                v.record=true v.memo=ui.memo or 0 v.back="People"
                rows={table.clone(ui.record)}
                v.people=rows v.selected=1 v.first=1 v.total=1
            elseif ui.newsLink then
                local row=not journal.locked and journal:lookup(ui.newsLink.actor)
                v.linkedHeadline=ui.newsLink.headline or ui.newsLink.place or ui.newsLink.who
                v.linkedBody=ui.newsLink.copy or ui.newsLink.text
                v.back="News"
                if not row then v.people={} return v end
                rows={row}
                v.people=rows v.selected=1 v.first=1 v.total=1
            else
            local q=journal:preview(ui)
            v.find=journal:filters(C,S.teams,q)
            v.list=personnel.pointer.peopleList(v.find)
            local count=if ui.classic then 6 else v.list.count
            local first=math.clamp(ui.first or 1,math.max(1,q.person-count+1),math.max(1,q.person))
            rows,total,loading=journal:find(C,S.teams,q,first,count)
            v.find.loading=loading
            v.find.teams=S.teams v.allPeople=journal.total or 0 v.locked=journal.locked
            if not loading then
                q.person=math.min(q.person,math.max(1,total))
                local origin=math.clamp(first,1,math.max(1,total-count+1))
                if origin~=first then first=origin rows=journal:find(C,S.teams,q,first,count) end
                personnel.pointer.peopleRange(v.list,first,total)
                v.list.drag=ui.canvas and ui.canvas.dragOwner==5
            end
            ui.first=first v.onFilter=ui.onFilter
            if not ui.classic and not ui.tabs and not ui.pointer.free then ui.pointer.focus=if ui.onFilter then "filters" elseif ui.findCol then "filter:"..ui.findCol..":+" else "person:"..q.person end
            if q==ui and not loading then ui.total=total end
            v.first=first v.total=total
            v.people=rows v.filter=q.filter v.selected=q.person-first+1
            v.filterStep=ui.filterStep v.filterSlide=ui.filterSlide
            v.nav="Person" v.foot=if journal.locked then "Journal unavailable" elseif loading then "Sorting..." elseif total==0 then "No encounters" else "Person   "..q.person.." / "..total
            end
            for _,p in ipairs(rows) do
                -- Only decorate the decoded page. Crew records can outlive
                -- their entry in the recent relationship history.
                local hire=p.owner==CREW and S.crew.find(w,p.uid)
                if p.role=="Contract target" then p.life=S.hunts.life(p.name) end
                p.name=S.displayName(hire or p)
                p.report=Figure.details(journal:detail(p.uid),Figure.subject(p))
                if not p.report and people.poses[p.uid] then p.report={pose=people.poses[p.uid]} end
                p.waiting=people.injury(p.uid)
                p.sighting=rt.localNews and rt.localNews.notes(p.uid)
                p.where=if C.sites[p.site] then (if S.mapKnown(w,p.site) then C.sites[p.site].label else "Location unknown")
                    elseif p.sighting and p.status=="Seen" then p.sighting.where else "Street"
                p.group=if C.groups[p.owner] then C.groups[p.owner].label else p.owner
                p.age=if w.t-p.t<60 then "Just now" else math.floor((w.t-p.t)/60).." min ago"
            end
            local p=rows[v.selected]
            if p then
                -- Anatomy is a derived view of one recorded pose. Never
                -- write estimates into the report or the actor's health.
                local subject=Figure.subject(p)
                p.report=components.injuries(p.report,subject)
                local track=p.report and p.report.track
                if p.uid~=ui.pathUid or track~=ui.pathTrack then
                    if p.uid~=ui.pathUid then ui.memoryAt=nil ui.motorLog=nil end
                    ui.pathUid,ui.pathTrack=p.uid,track
                    ui.angle=Figure.openAngle(p.report,subject)
                end
                local recruit=p.owner==CREW and S.crew.find(w,p.uid)
                v.memory=people.memory.view(p.uid,recruit)
                if Extended.archive then
                    v.vehicle=Extended.archive.fleet(w,p.uid)
                    if p.status~="Dead" and not (p.report and p.report.outcome=="Dead") and p.owner~="Animal" then
                        v.circumstances=Extended.circumstances.summary(w,p.uid)
                    end
                    local offset
                    v.memories,v.contactCount,offset=Extended.archive.contacts(w,p.uid,ui.memoryAt or 0,4)
                    v.hasNotes=(v.contactCount or 0)>0
                    v.motorLog=false
                    if v.vehicle then
                        local vehicles,total,start=Extended.vehicles.history(w,p.uid,ui.memoryAt or 0,4)
                        v.hasCars=total>0
                        if v.hasCars and (not v.hasNotes or ui.memoryAt and ui.motorLog) then
                            v.memories,v.contactCount,offset=vehicles,total,start
                            v.motorLog=true
                        end
                    end
                    if ui.memoryAt and (v.contactCount or 0)>0 then
                        v.memoryAt=offset or 0
                        v.eventAges={}
                        for i,item in ipairs(v.memories) do
                            v.eventAges[i]=if item.at<0 then "Earlier" else S.city.age(w.world-item.at)
                        end
                    end
                end
                local lead=Extended.life.note(w,p.uid)
                if lead then v.memory=v.memory or {} v.memory.lead=lead end
                if v.memory and recruit then v.memory.trust=recruit.trust end
                if (ui.classic or ui.canvas and ui.canvas.active and ui.canvas.focus==5) and not loading and not ui.tabs and p.owner~="Animal" and not ui.filterCursor and not ui.findCol and not ui.inspect then
                    v.live=modules.liveView.find(context(),GameKit,p.uid)
                    if v.live then
                        v.live.name=p.name
                        v.live.show=false
                    end
                end
                if studio and (ui.classic or ui.canvas and ui.canvas.active and ui.canvas.focus==5) and not loading and p.owner~="Animal" and not ui.tabs and storage then
                    local ok,d=pcall(appearance,storage.owner,loadNumber,p.uid)
                    if vault then d=Extended.records.portrait(w,loadNumber,p.uid,ok and d) ok=d~=nil end
                    if ok and type(d)=="table" then v.likeness=d v.studio=studio end
                end
                local old=C.groups[(recruit and recruit.originCrew) or (v.memory and v.memory.priorCrew)]
                if old then v.formerGang=old.label end
            end
            if p and (p.owner~="Animal" or Figure.supports(Figure.subject(p)) or (p.report and p.report.pose)) then
                local frames=p.report and p.report.frames
                v.primary=if frames and #frames>1 then "Hit history" else "Inspect"
                v.nav=v.foot
            end
            if ui.record then
                if ui.peekAt then
                    if not (vise.input.is_down("ENTER") or padInput.down("A")) then ui.peekAt=nil
                    elseif v.live and (ui.wallTime or 0)-ui.peekAt>.24 then v.live.show=true end
                end
                v.nav=nil return v
            end
            if ui.newsLink then v.nav=nil return v end
            v.primary=if p and not loading then "Record" else nil
            if ui.findCol then v.nav="Sort & filter" v.primary="Done" end
        elseif v.tab==7 then
            if ui.legend then
                groupSites() v.legend=S.city.overview(w,known)
                v.tabs=false v.back="Options" v.primary="Done"
                return v
            end
            components.options.view(v,w,S,cfg,ui,slot,allSites,padInput,C)
            if not ui.tabs and not ui.classic then personnel.wallOptions.view(ui,v) end
        elseif v.tab==4 then
            groupSites()
            local layer,geo=personnel.paintMap,components.siteView
            local cam=ui.explore
            local atlas=S.city.overview(w,known)
            v.known=known v.sites=C.sites v.atlas=atlas
            if w.seek then
                for i,b in ipairs(w.bases) do
                    if known[i] and b.head.uid==w.seek and not b.head.due and not S.located(w,i) then v.seeking=i break end
                end
            end
            if not cam then return v end
            v.explore=cam
            cam.popup=nil
            v.back="Wall" v.nav="Move"
            local site=cam.selected
            if site and (not known[site] or w.bases[site].owner~=cam.owner) then
                site=nil cam.selected=nil ui.team=nil ui.timeline=nil ui.siteAction=nil ui.routeWarning=nil ui.raidOrder=nil
            end
            site=site or layer.target(cam,geo,C.sites,known)
            local owner=cam.family or (site and atlas.owners[site])
            atlas.selectedOwner=owner
            if owner and owner~="Vacant" then
                v.familyTip={id=owner}
                S.bank.summary(w,v.familyTip,if owner==CREW then S.crew.budget(w) else nil)
                v.familyTip.siteCount=atlas.counts[owner]
            end
            if cam.family then v.primary="Crew" end
            if not site then return v end
            local b=w.bases[site]
            local r=components.siteView.operation(w,C,S,map,rt,site,dist,timeLeft)
            v.mapSite=r
            if cl and cl.site==site then
                local p=C.sites[site]
                local away=math.max(0,math.ceil(cfg.exitRange-distance(rt.x,rt.y,rt.z,p)))
                v.progress=S.progress(cl,w)
                v.exit=if cl.tasks then "Finish site objectives ("..cl.tasks..")" else "Move "..away.." m farther away"
            end
            if ui.raidOrder then
                components.orders.view(v,ui.raidOrder,w,S,C,rt,dist)
                return v
            end
            if ui.team then
                Team.view(v,ui.team,w,S,C,journal)
                return v
            end
            v.back="Map" v.nav="Action" v.warning=ui.routeWarning
            if ui.timeline then
                if Extended.archive then
                    v.timeline,v.totalPosts,ui.past=Extended.archive.site(w,site,C,S.city.timeline,ui.past)
                    ui.older=math.max(0,v.totalPosts-6)
                else v.timeline=S.city.timeline(w,site) end
                for _,entry in ipairs(v.timeline) do
                    local hidden=entry.uid~=0 and entry.uid==b.head.uid and not S.located(w,site)
                    entry.name=if hidden then "Officer unidentified" else S.displayName(entry)
                    entry.age=S.city.age(w.world-entry.at)
                end
                v.primary="GPS site"
                v.mapCommands={"GPS site","Back"}
                if ui.older and ui.older>0 then
                    v.mapCommands[3]="Older   "..(ui.past+1).."–"..(ui.past+#v.timeline).." / "..v.totalPosts
                    v.mapCommands[4]="Newer"
                end
                if layer.popup(v,cam,geo,ui.canvas,personnel.pointer) then
                    local _,over=layer.over(v.popup,ui.pointer)
                    v.siteAction=if ui.pointer.free then over else 1
                end
                return v
            end
            local tracking
            if b.owner~="Vacant" and not b.head.due and not S.located(w,site) then
                tracking=if w.seek==b.head.uid then "Stop looking" else "Seek lead"
            else tracking=if rt.pin==site then "Clear pin" else "Pin site" end
            v.mapCommands={"GPS site","Site history",tracking,
                if b.owner==CREW then "Assign Crew" elseif b.owner~="Vacant" then "Order raid" else nil}
            local popup=layer.popup(v,cam,geo,ui.canvas,personnel.pointer)
            if popup and ui.pointer and ui.pointer.free then
                local _,over=layer.over(popup,ui.pointer)
                v.siteAction=over
                v.primary=v.mapCommands[over] or "Actions"
                return v
            end
            if not cam.selected then v.primary="Actions" return v end
            ui.siteAction=math.clamp(ui.siteAction or 1,1,#v.mapCommands)
            v.siteAction=ui.siteAction v.primary=v.mapCommands[ui.siteAction]
        elseif v.tab==3 then
            if modules.crewWall.view(v,ui,w,S,C,journal,rt) then return v end
            if ui.naming then
                v.naming=ui.naming v.back="Cancel" v.primary="Select"
                return v
            end
            Team.view(v,ui.team,w,S,C,journal)
            if v.team.tab==5 then components.funds.view(v,ui.team,w,S,C,rt) end
            if v.team.site then v.team.distance=dist(v.team.site) end
            if ui.tabs then v.back="Close"
            elseif ui.team.cursor then
                v.back=if ui.team.tab==6 and ui.team.cursor==6 then "Wall" else "Cancel"
                v.primary=if ui.team.cursor==Team.naming then "Edit name" else "Open"
            end
        else
            v.nav="Story"
            if rt.newest~=w.news[1] or not rt.stories then
                local held=rt.stories and ui.feed>1 and rt.stories[ui.feed]
                rt.stories=S.stories(w) rt.newest=w.news[1]
                if held then ui.feed=table.find(rt.stories,held) or ui.feed end
            end
            local list=rt.stories
            if vault then Extended.records.more(w,S,list,ui.feed) end
            ui.feed=math.clamp(ui.feed,1,math.max(1,#list))
            local first=math.clamp(ui.feed-2,1,math.max(1,#list-5))
            v.first=first v.total=#list ui.total=#list
            v.news={}
            v.history=ui.feed-first+1
            local story=list[ui.feed]
            if not ui.newsScroll or ui.newsScroll.story~=story then
                ui.newsScroll={story=story,line=if ui.newsFromEnd then math.huge else 0}
            end
            ui.newsFromEnd=nil
            v.newsScroll=ui.newsScroll
            if not ui.tabs and story and not story.localReport and type(story.actor)=="number"
                and not journal.locked and journal.index[story.actor] then
                v.linkedStory=story
            end
            local link=S.city.related(list,ui.feed)
            if link then
                local earlier=list[link]
                v.earlier=earlier.headline or earlier.place or earlier.who
                v.primary="Earlier report"
            end
            if v.linkedStory then
                v.newsAction=not v.earlier or ui.newsAction
                if v.newsAction then v.primary="View person" end
            end
            if ui.returnStory then v.back="Return" end
            for i=first,math.min(#list,first+5) do
                local e=list[i]
                local age=S.city.age(if e.world then w.world-e.world else w.t-(e.time or w.t))
                local battle=e.who=="Raid underway" or e.who=="Dispute" or e.who=="Defend your turf" or e.who=="Raid"
                table.insert(v.news,{age=age,who=e.who,body=e.copy or e.text,signal=if battle then "War" else nil,
                    headline=e.headline or e.place or e.who,context=e.context,place=e.place,topic=S.topic(e)})
            end
            v.foot=if #list==0 then "No activity" else "Recent activity    "..ui.feed.." / "..#list
        end
        return v
    end


    local function buildView()
        if ui.open and ui.classic and rt.ready and w and not rt.blocked and not ui.talk then
            local v=layout.api.model(ui,w,S,C,rt,journal,padInput,{
                buildRegion=buildRegion,CREW=CREW,cfg=cfg,distance=distance,range=range,
                timeLeft=timeLeft,people=people,map=map,groupSites=groupSites,operations=operations,
                owners=owners,known=known,clock=clock,storage=storage,slot=slot,search=search,allSites=allSites,enabled=enabled})
            return layout.decorate(v,ui,padInput)
        end
        local c=ui.open and ui.canvas
        if not c or not rt.ready or rt.blocked then return buildRegion() end
        local current=if c.active then c.focus else 0
        local v=buildRegion()
        if current~=0 then c.views[current]=v end
        modules.paperWall.view(v,ui,w,rt)
        if current~=0 then personnel.pointer.commit(c,current) end
        local frame=table.clone(v)
        frame.canvas=c frame.pointer=c.pointer
        return layout.decorate(frame,ui,padInput)
    end

    local function siteClocks(id)
        local function remaining(at)
            if not w.lastCalendar or type(at)~="number" then return "?" end
            if at<=0 then return "none" end
            if at<=w.lastCalendar then return "elapsed" end
            local m=math.ceil((at-w.lastCalendar)/60)
            return string.format("%dh %02dm",math.floor(m/60),m%60)
        end
        return "Recovery "..remaining(call("MISC::_GET_RECOVERY_TIME_OF_COMPOUND","u32->i32",id))..
            "   /   Reset "..remaining(call("MISC::_GET_RESET_TIME_OF_COMPOUND","u32->i32",id))
    end
    local function stream(dt)
        local i,d=nearest()
        if not enabled(w,"sites") then d=math.huge
        elseif d<=math.min(75,cfg.radius) and not S.discovered(w,i) then S.discover(w,i) end
        -- Recheck before leaving and again on a return visit. A pending site
        -- does not hold up other contracts or share state across save slots.
        local k=if w.claim then w.claim.site else i
        local base=w.bases[k]
        local leaving=w.claim and distance(rt.x,rt.y,rt.z,C.sites[k])>=cfg.exitRange
        if (w.claim or (base.tasks and d<=cfg.leaveRange)) and (leaving or w.t>=(rt.taskAt or 0)) then
            rt.taskAt=w.t+.75
            local tasks=outside.progress(k)
            local compound=C.sites[k].compound
            rt.regroupAt=if base.tasks and compound and call("MISC::_IS_STATE_FLAG_OF_COMPOUND_SET","u32,i32->b",compound,10)==true then k else nil
            if tasks~=nil then
                if w.claim then w.claim.tasks=tasks or nil
                elseif tasks then base.tasks=tasks
                else S.change(w,k,CREW,base.head.uid,"Takeover") end
            end
        end
        if w.claim then
            local ix=w.claim.site
            local p=C.sites[ix]
            -- Apply observations before crossing the boundary, even on a large movement.
            if leaving then
                if rt.scene and rt.scene.i==ix then runSite(rt.scene,dt) end
                if S.secure(w,ix,dt,distance(rt.x,rt.y,rt.z,p)) then
                    flush()
                    if rt.pin==ix then rt.pin=nil end
                end
            end
        end
        local s=rt.scene
        -- A quiet home keeps its props. Yield immediately to a raid or a contract.
        if s and s.quiet and (not Extended.sandbox.empty(w,s.i) or search.near(w)) then
            flush()
            s=nil
        end
        if s and s.i then
            local b=w.bases[s.i]
            local a=w.war and w.war.site==s.i and not Transit.moving(w) and w.war.attacker or nil
            local far=distance(rt.x,rt.y,rt.z,s.center)>cfg.leaveRange
            local switch=not (a and not far) and i~=s.i and d<=cfg.spawnRange and not w.claim and not s.alert
                and (i==rt.pin or (w.job and w.job.active and w.job.site==i)
                    or d+28<distance(rt.x,rt.y,rt.z,s.center))
            -- Starting a raid must not discard the residents already on this block.
            if s.handoff and not b.vacantUntil and b.owner==CREW then
                s.handoff=nil s.uid=b.head.uid s.since=w.t s.original=original(b.head)
                s.line=nil s.stock=nil
                s.returningGuard=if b.vets then S.line(w,s.i)[1] else nil
                s.guardModel=original(s.returningGuard)
            end
            if a and not s.battle and b.head.uid==s.uid then
                s.battle=a
                s.raidStart=w.t
                if s.escort then s.escort() s.escort=nil end
            end
            if not a and s.battle==b.owner and s.wave and not far and not switch then
                local occupy=standDown(s,b.owner)
                openSite(s.i)
                s=rt.scene
                occupy(s)
            end
            if not a and s.battle and not far and not switch and b.owner==s.owner
                and (b.head.uid==s.uid or b.head.due) then
                standDown(s)
                if b.head.due then s.uid=b.head.uid rt.focus=nil end
                if s.owner==CREW then
                    -- A raid may have ended before a foreman ever appeared.
                    -- Keep actual losses, injuries and filled posts intact.
                    s.escorted=b
                    if not rt.focus and not s.staffed and not b.head.due and not rt.failed then s.since=w.t end
                end
            end
            if b.vacantUntil~=s.handoff or (not b.vacantUntil and b.owner~=s.owner)
                or b.head.uid~=s.uid or a~=s.battle or far or switch then
                if a and a==s.battle and b.head.uid==s.uid then runSite(s,dt,true) end
                if not b.vacantUntil and w.job and w.job.active and w.job.site==s.i and s.alert then
                    S.fail(w,s.i,"Contact lost. Contract closed.")
                end
                flush()
            end
        end
        if rt.scene and rt.scene.quiet then return end
        local empty=not rt.scene and Extended.sandbox.empty(w,i)
        local hunt
        local visit=rt.visit
        if visit and visit.hunt then visit=visit.roaming end
        rt.huntZone=nil
        -- A pursuit can pass through the edge of an operation.
        -- Entry, an active war and a claim still take precedence.
        local passingHunt=rt.visit and rt.visit.hunt and (rt.visit.seated or rt.visit.alert)
            and d>cfg.radius and not w.claim and not (w.war and w.war.site==i)
        if not rt.scene and (empty or d>cfg.spawnRange or passingHunt) and search.near(w) then
            search.tick(w,people,dt,ui.open or ui.talk)
            hunt=rt.visit
            rt.visit=visit
            rt.huntZone=hunt and hunt.center
            -- No new street cast while searching for a contract. An existing
            -- encounter can finish on the outskirts until it conflicts.
            rt.street=nil
            if not visit and not rt.enc then rt.visit=hunt return end
            if not rt.huntZone or not hunt.ready or hunt.alert or hunt.ended or not services.clearOfHunt(rt,rt.x,rt.y)
                or (w.event and not services.clearOfHunt(rt,w.event.x,w.event.y))
                or (visit and not services.clearOfHunt(rt,visit.goal.x,visit.goal.y)) then
                if visit then endVisit("contract area") end
                map.encounter(w,nil)
                rt.enc=nil rt.street=nil w.event=nil rt.visit=hunt
                return
            end
        else
            if rt.visit and rt.visit.hunt then rt.witnesses={} end
            search.clear()
            rt.visit=visit
        end
        -- Keep the fringe of an operation from deleting a nearby street scene.
        -- A live battle, contract or entry into the site itself takes precedence.
        if not rt.scene and w.event and not w.event.field and d<=cfg.spawnRange
            and d>(if w.event.approached then cfg.radius else cfg.spawnRange-45) and not w.claim and not (w.war and w.war.site==i)
            and not (w.job and w.job.active and w.job.site==i) then
            if rt.visit then tickVisit(dt) elseif rt.enc then street() end
            if w.event then return end
        end
        if rt.visit and d<=cfg.spawnRange then
            if not rt.visit.commit then tickVisit(dt) end
            if rt.visit then endVisit("operation") end
        end
        if rt.scouts or rt.trackingRaid or Transit.moving(w) then
            local clearArea=cfg.encounters and cfg.streetGroups and enabled(w,"sites") and not hunt
                and not rt.scene and d>cfg.leaveRange and not rt.visit and not rt.enc and not w.event
                and not w.claim and not (w.job and w.job.active) and not rt.street
            rt.trackingRaid=Transit.moving(w)
            if Transit.watch(context(dt),map,walkable,stageClear,closest,clearArea,services.calm,dry) then return end
        end
        if not rt.scene and d<=cfg.spawnRange then
            if empty then
                rt.street=nil
                if hunt then rt.visit=services.combine(hunt,rt.visit)
                elseif w.bases[i].owner==CREW and not w.bases[i].vacantUntil then
                    openSite(i)
                    rt.scene.quiet=true
                end
                return
            end
            if w.job and w.job.active and w.job.site==i and not w.job.scouted then w.job.outing=nil end
            map.encounter(w,nil)
            rt.enc=nil rt.street=nil
            w.event=nil
            openSite(i)
            if rt.scene.battle then residents(rt.scene,w.war,false,cfg.radius) end
        end
        if rt.scene then
            if rt.scene.guest and rt.scene.guest:pending_count()>0 then
                ensureTarget(rt.scene,dt)
                if rt.scene.guest and rt.scene.guest:pending_count()>0 then
                    identify(rt.scene,true)
                    if rt.scene.owner==CREW and not rt.scene.battle and not w.claim then
                        people.defend(rt.scene,rt.scene.visitor,engage)
                        for _,p in ipairs(rt.actors) do
                            if p.intruder and not p.down and exists(p.h) and dead(p.h)==false then
                                engage(p,p.intruder)
                                p.intruder=nil
                            end
                        end
                    end
                    return
                end
                identify(rt.scene)
            else
                identify(rt.scene)
                ensureTarget(rt.scene,dt)
            end
            runSite(rt.scene,dt)
            if w.options.diagnostics then outside.inspect(w,rt,map,siteClocks) end
        else
            -- Keep the approach to a known service clear of new random casts.
            -- An undiscovered patrol can yield its slot. Never interrupt a conversation.
            local service,place
            if cfg.encounters and cfg.streetGroups and w.losses and not (w.job and w.job.active and not w.job.hunt) then
                service,place=S.memorial(w,nil,rt.x,rt.y,nil,285)
                if service and not service.revealed and w.t<(rt.serviceAfter or 0) then service=nil end
            end
            local close=service and distance(rt.x,rt.y,rt.z,place)<=110
            if close and w.event and w.event.pendingDiscovery and not w.event.memorial and not ui.talk then
                if rt.visit then endVisit("family gathering") end
                rt.enc=nil w.event=nil rt.visitRetry=nil
                map.encounter(w,nil)
            end
            local reserved=close or (service and service.revealed)
            if reserved then rt.street=nil end
            if not rt.visit and (rt.enc or not reserved) then street() end
            if not rt.visit and d>cfg.spawnRange and (close or not reserved) then beginVisit(d<=260) end
            if rt.visit then tickVisit(dt) end
            if hunt then rt.visit=services.combine(hunt,rt.visit) end
        end
    end

    local function clearSession()
        -- Drop the previous index before the next Story slot starts paging.
        S.releaseNames()
        if journal and journal.ordered then pcall(journal.storage.order,"Clear") end
        local listener=rt.bankListener
        rt=table.clone(initial)
        services.population(rt,call,exists,closest,log)
        rt.marks=Nav.BlipTracker.new()
        rt.actors={} rt.bankListener=listener
        -- Both directors close over the runtime that owns the active cast.
        search=openSearch()
        raid,accompany,standDown,residents=content.raid(C,NPC,rt,walkable,register,exists,dead,log,call,components.deployment)
        ui=table.clone(defaults) rt.fog=nil known={} table.clear(operations)
        w,journal,people=nil,nil,nil
        S.guard=nil S.displayName=nil S.trusted=nil
        S.onPromotion=nil S.onRecruit=nil S.stillHere=nil S.onDisplaced=nil S.defer=nil
        S.won=nil S.retireRival=nil S.survived=nil S.resent=nil S.peaceful=nil S.context=nil
        S.warning=nil S.companion=nil S.trackRival=nil S.hired=nil S.onCrew=nil S.hostile=nil
        S.rivalRead=nil S.contractChoice=nil S.grievanceAt=nil rt.alertJob=nil
    end
    -- Prefer an established VISE tag. An installed legacy bridge may identify
    -- an untagged SARC. Without it, allocate a separate namespace in VISE.
    local function bindSlot(dt)
        local gen,tag,why=tags.read()
        if rt.blocked and gen==0 then return false end
        if gen~=loadNumber or rt.finishSave then
            if slot then
                if rt.finishSave then
                    rt.finishSave-=dt
                    if rt.finishSave>0 then return false end
                end
                if w and rt.answer and not rt.blocked then
                    S.paymentResult(w,rt.answer)
                    rt.answer=nil rt.awaiting=nil
                end
                if w and not rt.blocked and (not save() or storage.deferred) then
                    -- Never load a stale second copy of this campaign while a
                    -- failed write or an uncommitted payment is in memory.
                    if not rt.stopped then stop() rt.stopped=true end
                    rt.finishSave=5
                    rt.waiting="Saving "..storage.owner.." failed. Retrying before switching. Check vise.log."
                    return false
                end
                if not rt.stopped then stop() end
                clearSession()
                storage=nil
            end
            slot,detected,loadNumber,retry,wait=nil,nil,gen,0,0
            rt.waiting=nil
        end
        if why then rt.waiting=why return false end
        if slot then return true end
        if tag then detected=tag end
        retry-=dt
        if gen>0 and retry<=0 and not detected then
            retry=1
            if events and events.emit then pcall(events.emit,"inperpetuity.slots.query",{generation=gen}) end
            if not detected and not tags.reader and wait>=1 and tags.supported() then
                detected,rt.waiting=tags.create(gen,nil)
            end
        end
        if not detected then
            wait+=dt
            if gen>0 and wait>4 and not rt.waiting then
                rt.waiting="Waiting for a Story tag. Check your VISE version and storage."
                log(rt.waiting)
            end
            return false
        end
        slot=detected
        -- A physical SARC slot must never be stamped into a Story save.
        -- Save As and autosaves inherit blobs even when the slot changes.
        rt.waiting=nil
        storage=Progress.open(vise,slot,cfg.saveKey,log,validateSource)
        if storage and slot:match("^SAVE") and tags.supported() then
            storage.split=function() return tags.create(gen,slot) end
        end
        rt.compatibility=function() return guide.check(rt,storage,slot,loadNumber) end
        if not storage then rt.blocked="Cannot read campaign links. Check your Perpetuity backup." end
        return true
    end
    -- Keep the slot binding and event subscriptions. Recreate the directors
    -- and discard their old references before reading the last committed state.
    local function restart()
        if not rt.blocked then
            if rt.awaiting then
                ui.restartError="Waiting for a bank reply. Try again when the payment settles."
                return false
            end
            if not save() or journal.dirty or journal.reportsDirty or (w.news[1] and rt.newsWritten~=w.news[1]) then
                ui.restartError="Could not finish saving. The mod is still running."
                return false
            end
            stop()
        end
        recovering=slot
        clearSession()
        ui.releasing=true
        return true
    end
    -- The wall can issue routing commands even while the simulation is held.
    local function routes(phase)
        map.shipment(w,rt.runGPS and not rt.gpsSite and not rt.gpsJob,rt)
        rt.runGPS=nil
        local siteRequest=components.siteView.requestedSite(rt.gpsSite,ui,w,S,operations)
        local req=rt.gpsSite
        if type(req)=="table" and req.crew and ui.open and ui.tab==3 and not ui.tabs
            and w.bases[req.id] and w.bases[req.id].owner==req.owner and S.mapKnown(w,req.id) then
            local t=ui.classic and ui.team
            local row=t and t.tab==3 and not t.cursor and not t.manage and t.rows[t.at]
            if (row and row.id==req.id and req.owner==CREW) or (ui.crewWall and ui.crewWall.gps==req.id) then
                siteRequest=req.id
            end
        end
        rt.gpsSite=nil
        if siteRequest then
            local ok,msg=map.siteGPS(w,siteRequest)
            if ok then
                if not w.options.sites then rt.pin=siteRequest rt.leadPin=nil end
                ui.open=false ui.releasing=true releaseWall()
                if w.options.alerts then notify("GPS requested",C.sites[siteRequest].label,4) end
            else ui.routeWarning=msg end
        end
        local lead,tx,ty,tz=search.lead(w)
        if phase>=3 or ui.open then map.update(w,rt.pin,rt.x,rt.y,lead,tx,ty,tz,not ui.open and padInput.down("DPAD_DOWN")) end
        local busy=ui.open or ui.talk or ui.releasing or rt.homeUse or w.war or w.claim
            or rt.scene and rt.scene.combatUntil and rt.scene.combatUntil>w.t
        if map.offer(w,w.options.offerPins~=false and enabled(w,"contracts"),rt.x,rt.y,busy) then
            if not busy and call("PED::IS_PED_IN_COMBAT","h,h->b",rt.me,string.rep("\0",16))~=true
                and call("PED::IS_PED_SHOOTING","h->b",rt.me)~=true then
                ui.open=true ui.changed=true ui.tabs=false ui.tab=1 ui.mail=1 ui.choice=0
                ui.wallTime=ui.wallTime or 0
                layout.start(true)
            end
        end
        for index,owner in ipairs(C.rivals) do
            local memorial,place=S.memorial(w,owner,nil,nil,true)
            map.memorial(w,memorial,place,index)
        end
        local request=rt.gpsJob
        rt.gpsJob=nil
        if request and not (ui.open and ui.tab==1 and ui.mail==1 and not ui.tabs and ui.choice==0) then request=nil end
        local routed,why=map.navigate(w,request)
        if rt.autoRoute then
            if request or siteRequest or w.options.autoRoute==false or w.job~=rt.autoRoute
                or map.automatic(w,rt.autoRoute)~=nil then rt.autoRoute=nil end
        end
        if request then
            if routed then
                ui.open=false ui.releasing=true ui.cancel=nil rt.answerCard=nil releaseWall()
                local _,kind=map.destination(w)
                local p=C.sites[request.site]
                if w.options.alerts then
                    notify("GPS requested",if kind=="Search" then "Search near "..request.hunt.label elseif kind=="Target" then S.displayName(request).."   /   Target"
                        else p.label..(if p.storefront then "   /   "..p.storefront else ""),4)
                end
            else
                rt.answerCard={title="GPS",body=why or "Select the contract icon on the map.",untilTime=(ui.wallTime or 0)+6}
            end
        end
        rt.marks:tick()
    end
    local function update(dt)
        errors.camera=nil
        errors.clock=rt.tick or 0
        if vault then
            local ready,message=vault.step()
            if not ready then
                rt.waiting=message
                if vault.fault and not rt.blocked then
                    rt.blocked=message
                    if ui.open then stop() end
                end
                return
            end
        end
        if not vise.native.available() then services.waitFor(rt,log,"VISE natives unavailable") return end
        if not bindSlot(dt) then services.waitFor(rt,log,"story slot pending") return end
        if storage and storage.budget.scan and not rt.blocked then storage.budget.scan() end
        if journal and journal.ordered and not rt.blocked and not (journal.search and journal.search.stream) then
            journal.ordered=nil
            journal.storage.order("Clear")
        end
        if journal and journal.loading and not rt.blocked then journal:loadNext() return end
        if rt.extra and not rt.blocked then
            local part=rt.extra
            rt.extra=if part<3 then part+1 else nil
            -- Never persist a new person ahead of the campaign's UID counter.
            if rt.serial==w.serial then extra(part) end
        end
        if w and not rt.blocked and rt.ready then radio.sync(rt) end
        if w and rt.ready and not rt.blocked and not rt.saveNotice and storage.budget.rolling then
            rt.saveNotice=true
            notify("Keeping recent history","Older entries are rotating to keep saving. See Options > Compatibility.",8)
        elseif w and rt.ready and not rt.blocked and not rt.saveNotice and storage.budget.used>=983040 then
            rt.saveNotice=true
            notify("Save space is tight","Older history will rotate as needed. Back up scripts/.data before linking saves.",8)
        end
        -- Check before any repeated-timer return, even if the map has frozen the world clock.
        local hidden=call("MISC::_GET_PAUSE_STATE_FLAGS","->b")==true
            or call("GRAPHICS::_IS_ANIMPOSTFX_STACKHASH_PLAYING","u32->b",0xF4089660)==true
        if hidden then
            radar(nil)
            rt.marks:tick()
            services.waitFor(rt,log,"pause or map screen")
            if not rt.hidden then
                padInput.listen(false) padInput.reset()
                if vault and rt.ready and w and not rt.blocked then save() end
                if rt.ready and w then map.refreshTimers(w,rt.pin) end
            end
            rt.hidden=true rt.labelMode=nil
            return
        end
        local tick=call("MISC::GET_GAME_TIMER","->i32")
        local resumed=rt.hidden
        rt.hidden=false
        if resumed then rt.tick=nil end
        -- VISE may run many callbacks between two GTA frames. Detect a
        -- suspended script from the last unpaused callback, even on a repeat.
        if vise.perf and vise.perf.now_ms then rt.hudTime=vise.perf.now_ms() end
        local menuDt=content.pauseWall.elapsed(rt,rt.hudTime,dt)
        if ui.open then dt=menuDt end
        -- Menu input and control suppression must run even when the game timer repeats.
        if ui.open and ui.tab==5 and rt.view and rt.view.people and rt.view.people[rt.view.selected] then ui.angle=((ui.angle or .38)+math.min(dt,.1)*.32)%(2*math.pi) end
        if ui.open then
            ui.wallTime=(ui.wallTime or 0)+math.min(dt,.15)
            if rt.view then
                rt.view.wallTime=ui.wallTime
                local c=rt.view.canvas
                if c and c.active and c.views[c.focus] then c.views[c.focus].wallTime=ui.wallTime end
            end
        end
        if ui.open and ui.slide and ui.slide<1 then
            ui.slide=math.min(1,ui.slide+dt/.16)
            if rt.view then rt.view.slide=ui.slide end
        end
        if ui.open and ui.filterSlide and ui.filterSlide<1 then
            ui.filterSlide=math.min(1,ui.filterSlide+dt/.16)
            if rt.view then rt.view.filterSlide=ui.filterSlide end
        end
        if rt.blocked then
            if rt.canResume then
                local keyboard=padInput.keyPressed()
                if not keyboard then padInput.sample(false,rt.car,dt) end
                if keyboard or padInput.open(dt) or rt.phoneLaunch then
                    blockGame()
                    restart()
                end
            end
            return
        end
        -- The wall can hold both clocks. Finish an already submitted
        -- request and allow a failed save to recover while Funds is open.
        -- Do not start a new bank transaction from the menu.
        local refreshed=false
        if ui.open and w and rt.ready then
            if rt.awaiting and (rt.answer or rt.hudTime>=rt.creditUntil) then
                transfer()
                refreshed=true
            elseif rt.saveRetry and rt.hudTime>=rt.saveRetry then
                save(true)
                refreshed=true
            end
        end
        if w and rt.ready and (handleInput(dt,tick) or refreshed or (ui.open and ui.tab==5 and journal and journal.search and not journal.search.done)) then
            if ui.restart then
                ui.restart=nil
                if restart() then return end
            end
            rt.view=buildView()
            if not ui.open then modules.paperWall.view(rt.view,ui,w,rt) end
            if w.seq~=rt.savedSeq and not rt.noSave then save() end
        end
        if ui.open then radar(nil) rt.marks:tick() end
        if tick~=nil then
            local prev=rt.tick
            rt.tick=tick
            errors.clock=tick
            if prev and tick==prev then
                -- Even the same GTA frame can have multiple VISE callbacks.
                -- Keep controls live. Reproject a frozen clock for a moving camera.
                local gap=rt.labelAt and rt.hudTime-rt.labelAt
                if not gap or gap<0 or gap>=4 or ui.open or ui.talk or not rt.labelMode then updateLabels(false) end
                return
            end
            if prev then dt=math.clamp((tick-prev)/1000,0,0.5) end
        end
        if w and rt.ready and not ui.open then advanceNotices(math.clamp(dt,0,.25)) end
        rt.elapsed+=math.clamp(dt,0,0.5)
        local me=call("PLAYER::PLAYER_PED_ID","->h")
        if not exists(me) then
            -- Loading and hospital transitions can run ticks without a player.
            -- Never charge that time to a pending dispute on the first playable frame.
            rt.elapsed=0 services.waitFor(rt,log,"player unavailable")
            if rt.ready then stop() end
            return
        end
        local now=vise.perf.now_ms
        local hitAt=now()
        if rt.ready and people and me==rt.me and not ui.open and not ui.talk then people.sampleTarget() end
        local hitMs=now()-hitAt
        if rt.elapsed<0.1 then
            updateLabels(false)
            local cost=now()-hitAt
            if cost>=6 and w and w.t>=(rt.frameLogAt or 0) then
                rt.frameLogAt=w.t+3
                log(string.format("Combat frame ms / target %.1f / labels %.1f",hitMs,cost-hitMs))
            end
            return
        end
        local delta=rt.elapsed
        rt.elapsed=0
        if dead(me)==true then
            services.waitFor(rt,log,"player dead")
            if w and rt.ready then
                local i=(w.claim and w.claim.site) or (rt.scene and rt.scene.i)
                if w.job and w.job.active and w.options.autoRoute~=false then rt.autoRoute=w.job end
                local victor=people.defeat(me)
                S.runs.death(w,rt,save)
                if rt.scene and rt.scene.battle and w.war and i==w.war.site then runSite(rt.scene,delta,true) end
                if i and w.bases[i].owner~=CREW and not w.bases[i].vacantUntil then S.fail(w,i,"Job lost. Stand by.",victor) end
                w.encounterAt=math.max(w.encounterAt,w.t+cfg.respawnQuiet)
                w.event=nil
                save()
                stop()
            end
            return
        end
        local reason=services.interruption(vise,call)
        if duty.fade(rt,reason,delta) and not ui.open and not ui.talk then return end
        if reason then
            services.waitFor(rt,log,reason)
            if rt.ready then stop() end
            return
        end
        local x,y,z=pos(me)
        if not z or x~=x or y~=y or z~=z or math.abs(x)+math.abs(y)<0.1 then services.waitFor(rt,log,"player position unavailable") return end
        if not services.settled(rt,call,me,delta,cfg.startupSeconds,log) then return end
        if not journal then journal=Journal.new(storage,log,true) return end
        -- The VISE work allowance resets between callbacks. Keep unpacking,
        -- contact reconciliation and the first world scan on separate ticks.
        if not w then
            loadCampaign((tick or 0)+math.floor(x*41+y*119))
            return
        end
        if not people then
            people=People(C,S,w,journal,rt,call,exists,dead,pos,hit,closest,modelRole,norm,cfg.leaveRange,NPC)
            S.guard=personnel.bodyguard(C,S,w,rt,call,exists,dead,pos,NPC,people,notify,log,closest,Ambient)
            save(true)
            return
        end
        if rt.me and rt.me~=me and not (S.guard and S.guard.rebind and S.guard.rebind(me)) then stop() end
        rt.me,rt.x,rt.y,rt.z=me,x,y,z
        if not ui.open or (not ui.tabs and (ui.tab==4 or ui.tab==3)) then
            rt.fog=personnel.paintMap.survey(rt.fog,call,components.siteView,rt,ui.open,ui.open and not ui.classic)
        end
        if not rt.ready then radio.start() radio.sync(rt) end
        rt.ready=true
        -- Continue checking for death, missions and slot changes above. Running
        -- world logic with zero dt still triggers arrivals and instant events.
        local held,resume=content.pauseWall.hold(rt,w,ui.open,call)
        if held then
            if S.guard and S.guard.polling() then S.guard.tick(delta) end
            map.bodyguard(w,rt.guard,pos)
            map.bodyguard(w,duty.at(rt,2),pos,2)
            search.pending(w,delta)
            if rt.awaiting and rt.answer then transfer() end
            routes(3)
            if w.t>=rt.dirtyAt or (not rt.noSave and w.seq~=rt.savedSeq) then save(true) end
            rt.view=buildView()
            if not ui.open then modules.paperWall.view(rt.view,ui,w,rt) end
            updateLabels(false)
            return
        end
        if resume then delta=0 end
        rt.releaseBodies(false)
        if vise.story then rt.testPopulation(w.t) end
        rt.namedResident=people.namedResident
        local sites=enabled(w,"sites")
        if sites then outside.prepare(rt,w.t) end
        -- Keep the population bridge and model requests off the first site tick.
        if cfg.startupSeconds>0 and not rt.prepared then
            enableFilter()
            requestModels()
            rt.prepared=true
            return
        end
        local car=call("PED::GET_VEHICLE_PED_IS_USING","h,b->h",me,false)
        rt.car=if exists(car) then car else nil
        local pre=now()
        if enabled(w,"street") then Incident.pace(w,rt,delta,cfg) end
        if S.guard then
            if not ui.open and not ui.talk then duty.resume(w,rt,S,notify,call,people.deferGuard) end
            S.guard.tick(delta)
        end
        for slot=1,2 do
            local a=duty.at(rt,slot)
            if a and a.h~=rt.me then S.crew.muffle(w,a,call,exists,dead,notify) end
            map.bodyguard(w,a,pos,slot)
        end
        local escorted=now()
        if rt.driveCleanup then Incident.sweep(context(delta)) end
        if rt.huntVehicles then rt.huntVehicles.sweep(delta) end
        if rt.ownershipCleanup then Ownership.sweep(context(delta)) end
        if rt.propCleanup then Home.sweep(context(delta)) end
        if rt.convoyFront or rt.convoyRear then Transit.sweep(context(delta)) end
        local cal=call("CLOCK::_GET_SECONDS_SINCE_BASE_YEAR","->i32")
        local hour=call("CLOCK::GET_CLOCK_HOURS","->i32")
        rt.noClock=type(cal)~="number"
        -- The site remembers a sighting until departure. The encounter
        -- clock only needs to know whether a fight is still active.
        local fighting=rt.scene and (rt.scene.battle or w.t<(rt.scene.combatUntil or 0))
        if fighting then rt.calmAt=w.t+4 end
        -- Keep the final departure sample live. stream() still has the
        -- defenders' handles this tick and records casualties before flush.
        -- The next update can resolve the remote raid from those losses.
        local liveRaid=w.war and rt.scene and rt.scene.i==w.war.site
        if w.war and not liveRaid and not w.claim and distance(x,y,z,C.sites[w.war.site])<=cfg.spawnRange then
            -- The player can arrive on the very tick the remote timer expires.
            local nearestSite=nearest()
            liveRaid=nearestSite==w.war.site and (not rt.scene or not rt.scene.battle)
        end
        local previousJob=w.job
        local before=w.dogSent
        S.update(w,delta,x,y,cal or false,fighting,hour and (hour>=21 or hour<5),liveRaid)
        S.runs.tick(w,delta,rt,call,save,not ui.open and not ui.talk and not ui.releasing)
        -- Leave the game compound dormant while the population index is still probing.
        if sites and not (outside.independent or (vise.story and not rt.asyncCandidates)) and not rt.noClock then outside.reopen(w,S,rt,cal,cfg.leaveRange) end
        if not rt.localNews then rt.localNews=content.localNews(S,w,rt,call) end
        if enabled(w,"news") then rt.localNews.sample(cal) end
        enableFilter()
        local job=w.job
        local t0=now and now()
        local hadLead=rt.focus
        requestModels()
        local t1=now and now()
        if sites then outside.update(w,rt,NPC,people.namedResident) end
        local streamAt=now()
        stream(delta)
        local streamMs=now()-streamAt
        if sites and rt.scene and not rt.scene.quiet and not ui.open and not ui.talk then outside.kennel(w,rt,NPC,delta) end
        if sites and rt.scene and rt.scene.owner==CREW then Home.update(context(delta),rt.scene) end
        if not ui.open and not ui.talk and not ui.releasing and not rt.homeUse then outside.welcome(w,rt) end
        if not w.event or w.event.field or w.event.approached then map.encounter(w,nil) end
        local t2=now and now()
        local scene=rt.scene
        if job and not job.hunt and job.active and scene and scene.i==job.site and not rt.focus and scene.guest and scene.guest:pending_count()>0 then
            scene.queuedAt=scene.queuedAt or t2
        end
        if ui.open and ui.tab==1 and not ui.tabs then
            if w.job~=previousJob then ui.choice=0 ui.cancel=nil end
            if w.dogSent~=before then
                if w.dogSent%2==1 and before>0 then
                    -- A new job moves the list. Keep the selected record under the reader.
                    ui.mail=math.min(Mail.rows(w),ui.mail+1)
                elseif ui.mail==1 then
                    ui.pane=nil ui.flipAt=ui.wallTime
                    ui.scroll=nil
                end
            elseif previousJob and not w.job and ui.pane=="actions" then ui.pane=nil ui.choice=0 end
        end
        local phase=rt.bootPhase or (if cfg.startupSeconds>0 then 1 else 3)
        rt.bootPhase=math.min(phase+1,3)
        local scanAt=now()
        if phase>=2 then people.scan(raised(rt.me,scanAt)) end
        local scanMs=now()-scanAt
        if rt.guard then people.protect(rt.scene,engage,rt.scene and rt.scene.watchVisitor) end
        rt.askVerb=not ui.open and not ui.talk and enabled(w,"questions") and people.hint()
        rt.lure=not rt.askVerb and not ui.open and not ui.talk and not rt.pendingAsk and search.canLure(w)
        if rt.lure then rt.askVerb="Lure target away" end
        rt.ask=rt.askVerb and cfg.intelKey
        local t3=now and now()
        updateLeader()
        rt.specialHealth=if ui.open or ui.talk then nil else S.tactics.health(w,S,rt,call,exists,dead,pos)
        if rt.leadPin then
            local pin=rt.leadPin
            if rt.pin~=pin.site then rt.leadPin=nil
            elseif not S.informed(w,pin.site) or w.bases[pin.site].head.uid~=pin.uid then
                rt.pin=nil rt.leadPin=nil
            end
        end
        routes(phase)
        radar(if ui.open then nil else rt.scene)
        local t4=now and now()
        if rt.alertSeq~=w.seq and w.feed[1] then
            local added=math.min(#w.feed,w.seq-rt.alertSeq)
            rt.alertSeq=w.seq
            -- The simulation feed is newest first. A single tick may generate
            -- a letter, a succession and a deposit, all separately readable.
            for i=added,1,-1 do
                local e=w.feed[i]
                if not w.options.alerts and e.who~="Ledger" then continue end
                if rt.quiet and (e.who=="Wire" or e.who=="DriveBy" or e.who=="Patrol") and not e.signal then continue end
                if e.letter=="offer" then
                    local j=w.job
                    if not j or j.active then continue end
                    local pay="$"..j.fee.." base   /   Up to $"..(j.reward*#j.bonuses).." in bonuses"
                    notify("New message from "..cfg.broker,if j.hunt then j.name.."   /   "..j.hunt.label else j.rank.." "..S.displayName(j).."   /   "..C.sites[j.site].label,12,padInput.opener(),pay,j)
                elseif e.letter=="reply" then
                    notify("New message from "..cfg.broker,e.text,6,padInput.opener())
                elseif e.signal=="War" and w.war then
                    local site=w.war.site
                    local owner=w.bases[site].owner
                    notify(if owner==CREW then "Defend your turf" else "Turf war",C.sites[site].label,if owner==CREW then 15 else 8,nil,
                        C.groups[w.war.attacker].label.."  vs  "..C.groups[owner].label,nil,"War")
                elseif e.signal=="Planned" and w.plan then
                    notify("Raid tip  /  "..e.who,C.groups[w.plan.attacker].label.." are moving on "..C.sites[w.plan.site].label,8,nil,nil,nil,"Planned")
                else
                    notify(if e.who=="Vacant" then "Handoff" else e.who,e.text,6)
                end
                if e.settlement then notify("Contract summary",e.settlement,7) end
            end
        end
        guide.tick(w,rt,ui)
        Notices.tick(vise,w,rt,ui,notify)
        transfer()
        local savedMs=0
        if w.t>=rt.dirtyAt or (not rt.noSave and w.seq~=rt.savedSeq) then
            local start=now()
            save(true)
            savedMs=now()-start
        end
        rt.view=buildView()
        if not ui.open then modules.paperWall.view(rt.view,ui,w,rt) end
        local labelAt=now()
        updateLabels(true)
        if not rt.started then
            rt.started=true
            diag.note(2)
            log("Free roam active / "..slot.." / "..journal.total.." people / "..padInput.opener())
            if vise.input and vise.input.pad_backend then
                local ok,backend=pcall(vise.input.pad_backend)
                if ok then log("VISE controller / "..tostring(backend)) end
            end
        end
        if now then
            local t5=now()
            local arrival=job and not job.hunt and job.active and scene and scene.i==job.site and rt.focus and rt.focus~=hadLead
            local total=t5-rt.hudTime
            if arrival or (total>=6 and w.t>=(rt.profileAt or 0)) then
                rt.profileAt=w.t+3
                local queue=if arrival and scene.queuedAt then string.format(" / queue to detection %.1f",t2-scene.queuedAt) else ""
                -- Subtimes in parentheses are included in each phase's total.
                log(string.format("World %s ms / total %.1f / pre %.1f (target %.1f escort %.1f) / models %.1f / scene %.1f (stream %.1f) / people %.1f (scan %.1f) / map %.1f / UI and save %.1f (autosave %.1f labels %.1f)%s",
                    if arrival then "arrival" else "slow update",total,t0-rt.hudTime,hitMs,escorted-pre,t1-t0,t2-t1,streamMs,t3-t2,scanMs,t4-t3,t5-t4,savedMs,t5-labelAt,queue))
            end
        end
    end

    vise.on_tick(function(dt)
        local now=vise.perf.now_ms
        local t=now()
        if rt.hudRestart then
            diag.note(24)
            log("HUD drawing resumed / handler "..rt.hudRestart)
            rt.hudRestart=nil
        end
        rt.phoneLaunch=launcher.poll(t,(rt.ready and rt.started) or rt.canResume)
        spatial.open()
        local ok,reason=xpcall(update,diag.gameFault,dt)
        spatial.clear()
        if ok then pcall(diag.observe,rt,ui,w,t) end
        guide.menu(ok and rt.ready and (ui.open or ui.talk))
        launcher.finish(ok and rt.ready and not rt.hidden and ui.open)
        if studio then
            local v=rt.view
            local p=ok and rt.ready and not rt.hidden and not rt.blocked and not rt.waiting
                and ui.open and (ui.tab==5 or ui.newsLink) and not ui.inspect and v and v.likeness
                and v.people and v.people[v.selected]
            if p and storage and slot and rt.hudSeen and t-rt.hudSeen<=400 then
                studio.tick(t,storage.owner,loadNumber,p.uid,v.likeness)
            else studio.close() end
        end
        local cost=now()-t
        rt.worstTick=math.max(cost,rt.worstTick or 0)
        if cost>=20 and t>=(rt.hitchAfter or 0) then
            rt.hitchAfter=t+1500
            diag.note(9)
            log(string.format("Slow tick %.1f ms / %s",cost,if not w then "load" elseif not rt.ready then "campaign" elseif rt.bootPhase==nil then "population" elseif rt.bootPhase==2 then "site" else "world"))
        end
        if not ok then
            if rt.blocked then
                if rt.canResume then log(reason) end
                rt.canResume=nil
                rt.blocked="Restart the game to resume. See vise.log for details."
                return
            end
            log(reason)
            local active=w~=nil and slot~=nil and rt.ready
            rt.blocked="Restart the game to resume. See vise.log for details."
            rt.ready=false ui.open=false ui.talk=nil
            rt.stopped=pcall(stop)
            if active and rt.stopped then
                rt.canResume=true
                rt.blocked="Press "..padInput.keyName.." or R3 + D-pad Down to restart from the last mod save."
            end
        end
    end)
    local function renderHud()
        -- Rendering may continue after the frontend suspends all game ticks.
        if rt.hidden or (rt.hudTime and vise.perf.now_ms()-rt.hudTime>160) then return end
        if rt.waiting then Display.draw(vise.ui,{toast={title="Perpetuity",body=rt.waiting}})
        elseif rt.blocked then Display.draw(vise.ui,buildView())
        elseif rt.ready and rt.view then
            if ui.open or ui.talk then
                if rt.drawFault then return end
                local draw=if rt.view.classic and ui.open then layout.api.display.draw else Display.draw
                local ok,why=xpcall(draw,diag.drawFault,vise.ui,rt.view,ui.angle)
                if not ok then rt.drawFault=tostring(why) return end
            else Display.draw(vise.ui,rt.view,ui.angle) end
            rt.hudSeen=rt.hudTime
        end
    end
    -- VISE permanently removes a handler after a VM budget fault and only
    -- accepts registrations at startup. Reserves run before the active one.
    -- A missing draw between two actual HUD dispatches signals retirement.
    -- A paused or absent overlay cannot consume a reserve.
    modules.paperWall.ink=Ink.bind(vise.ui,function() return Display.prepareInk(rt.view) end)
    local owner,serial=1,0
    -- Leave capacity for the runner's ui_kit_draw hook and the ink jobs.
    for slot=4,1,-1 do
        local seen=-1
        vise.ui.on_hud(function()
            if slot~=owner then
                if slot~=owner+1 then return end
                if seen~=serial then seen=serial return end
                owner=slot
                rt.hudRestart=slot
                if ui.open or ui.talk then
                    rt.drawFault=rt.drawFault or "VISE retired HUD callback"
                end
            end
            serial+=1
            renderHud()
        end)
    end
    vise.on_unload(function(reason)
        diag.note(25)
        guide.menu(false) guide.clear()
        launcher.unload()
        if modules.paperWall.ink then modules.paperWall.ink.release() end
        radar(nil) rt.marks:tick()
        if studio then studio.close() end
        if layout.api and layout.api.display.release then layout.api.display.release(vise.ui) end
        pointer.close()
        if personnel.pointer.release then personnel.pointer.release(vise.ui) end
        -- Native events can be deferred outside the game tick. Never
        -- start a transaction from the unloading script.
        if not vault and w and not rt.blocked and journal and (rt.noSave or rt.extra or journal.dirty or journal.reportsDirty or w.news[1]~=rt.newsWritten) then save() end
        if reason~="shutdown" and not rt.stopped then
            stop()
            if rt.propCleanup then Home.shutdown(context()) end
        end
    end)
    log("Loading __PERPETUITY_VERSION__. Waiting for free roam.")
end
return launch


