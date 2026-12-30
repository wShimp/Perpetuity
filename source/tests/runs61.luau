-- Drives both Crew layouts, the real calendar-independent payment balance,
-- and navigation without touching any installed game or storage.
local Systems,C,cfg,_,Display,Mail=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
local personnel=require("../release/Perpetuity/scripts/lib/inperpetuity_crew")
local content=require("../release/Perpetuity/scripts/lib/inperpetuity_content")
local components=require("../release/Perpetuity/scripts/lib/inperpetuity_people")
local S=Systems(C,cfg)
local R=S.runs
local function noop() end
local function yes() return true end
local function no() return false end
local function clone(t)
    if type(t)~="table" then return t end
    local v={}
    for k,a in pairs(t) do v[k]=clone(a) end
    return v
end
local function find(label)
    for i,s in ipairs(C.sites) do if s.label==label then return i end end
    error(label)
end
local producer,rival=find("Weed Grow"),find("Saber Shipping Yard")
local function setup(seed)
    local w=S.new(seed) w.news={} w.options={alerts=true}
    S.crew.identity(w) Mail.init(w)
    assert(S.change(w,producer,C.player,w.bases[producer].head.uid,"Dispute"))
    local b=w.bases[producer]
    b.vacantUntil=nil b.tasks=nil
    local rt={ready=true,me="person",car="vehicle",x=1,y=1,z=2}
    return w,rt
end
local function at(rt,s) rt.x,rt.y,rt.z=s.x,s.y,s.z end
local wanted,dead,speed,driver=0,false,0,"person"
local function call(name,sig,id)
    if name=="ENTITY::DOES_ENTITY_EXIST" then return true end
    if name=="ENTITY::GET_ENTITY_MODEL" then return "truck" end
    if name=="ENTITY::GET_ENTITY_SPEED" then return speed end
    if name=="ENTITY::IS_ENTITY_DEAD" then return dead end
    if name=="VEHICLE::GET_PED_IN_VEHICLE_SEAT" then return driver end
    if name=="PLAYER::GET_PLAYER_WANTED_LEVEL" then return wanted end
end
local function step(w,rt,n,save)
    for i=1,n or 9 do
        w.t+=.25
        R.tick(w,.25,rt,call,save or yes,true)
    end
end
local function produce(w,rt)
    local seed=w.rng
    R.tick(w,600,rt,call,yes,true)
    assert(w.rng==seed and w.runs.stock.weed==4)
end
for _,internal in ipairs({false,true}) do
    local w,rt=setup(28)
    w.internalFunds=internal
    produce(w,rt)
    local t={}
    local quote=R.panel(w,t,rt)
    assert(#quote.rows==5)
    assert(R.choose(w,t,rt,2,yes))
    assert(quote.rows[2].value~=R.panel(w,t,rt).rows[2].value)
    assert(not R.choose(w,t,rt,3,no))
    assert(not w.runs.active)
    assert(R.choose(w,t,rt,3,yes))
    local pay=w.runs.active.pay
    assert(R.destination(w)==C.sites[producer])
    at(rt,C.sites[producer])
    speed=18 step(w,rt) speed=0
    driver="someone else" step(w,rt) driver=rt.me
    wanted=2 step(w,rt) wanted=0
    step(w,rt,9,no)
    assert(w.runs.active.stage=="collect" and w.runs.stock.weed>=4)
    step(w,rt)
    assert(w.runs.active.stage=="deliver" and w.runs.stock.weed<1)
    local snapshot=clone(Mail.storage(w))
    Mail.restore(snapshot)
    assert(S.valid(snapshot))
    w=snapshot
    R.detach(rt)
    w.bases[producer].owner="M7"
    step(w,rt)
    at(rt,R.destination(w))
    step(w,rt,9,no)
    assert(w.pending==0 and w.runs.active and w.runs.done==0)
    step(w,rt)
    assert(w.pending==pay and not w.runs.active and w.runs.done==1)
    local snapshot2=clone(Mail.storage(w))
    Mail.restore(snapshot2)
    step(snapshot2,rt,40)
    assert(snapshot2.pending==pay and snapshot2.runs.done==1 and snapshot2.internalFunds==internal)
end
print("PASS delivery pickup conditions, storage, refused saves, ownership change, both ledgers and single settlement")
do
    local w,rt=setup(336)
    produce(w,rt)
    assert(R.choose(w,{},rt,3,yes))
    w.bases[producer].owner="M7"
    step(w,rt)
    assert(not w.runs.active and w.runs.stock.weed==0 and not R.destination(w))
    local w,rt=setup(97)
    produce(w,rt)
    assert(R.choose(w,{},rt,3,yes))
    at(rt,C.sites[producer]) step(w,rt)
    dead=true step(w,rt) dead=false
    assert(w.pending==0 and not w.runs.active and w.runs.last:find("destroyed"))
    local w,rt=setup(98)
    produce(w,rt)
    assert(R.choose(w,{},rt,3,yes))
    at(rt,C.sites[producer]) step(w,rt)
    R.death(w,rt,yes)
    assert(w.pending==0 and not w.runs.active and w.runs.last:find("down"))
end
print("PASS source lost before pickup, player down and destroyed car")
for _,lost in ipairs({true,false}) do
    local w,rt=setup(88)
    w.crew={{uid=2001,name="Sam Flood",originCrew="M7",trait="Bold",trust=1}}
    produce(w,rt)
    S.guard={active=function() return 2001 end}
    assert(not R.choose(w,{},rt,4,yes))
    S.guard=nil
    local before=w.runs.seed
    assert(not R.choose(w,{},rt,4,no))
    assert(w.runs.seed==before and w.runs.stock.weed==4)
    assert(R.choose(w,{},rt,4,yes))
    local c=w.runs.courier
    c.lost=lost
    assert(c and c.uid==2001 and w.runs.stock.weed==0 and R.busy(w,2001))
    assert(not S.crew.assign(w,2001,producer) and not S.crew.release(w,2001))
    local duration=c.left
    for _,key in ipairs({"only","sites","income","runs"}) do
        w.features={[key]=key=="only"}
        R.tick(w,1000,rt,call,yes,true)
        assert(c.left==duration and w.runs.stock.weed==0)
    end
    w.features=nil
    R.tick(w,1000,rt,call,yes,false)
    assert(c.left==duration)
    R.tick(w,duration,rt,call,no,true)
    assert(w.runs.courier and w.pending==0)
    step(w,rt)
    assert(not w.runs.courier and w.pending==(if lost then 0 else c.pay))
    assert(not R.busy(w,2001) and S.crew.find(w,2001)==w.crew[1])
end
print("PASS dispatch, crew UID locks, feature holds, lost cargo, saved success and failed write")
do
    local w,rt=setup(56)
    produce(w,rt)
    R.tick(w,700,rt,call,yes,true)
    assert(not w.runs.tip)
    S.discover(w,rival)
    R.tick(w,1201,rt,call,yes,true)
    assert(w.runs.tip and w.runs.tip.source==C.sites[rival].compound)
    assert(R.choose(w,{},rt,5,yes))
    at(rt,C.sites[rival])
    rt.car=nil
    local owner=w.bases[rival].owner
    rt.scene={i=rival,owner=owner}
    rt.actors={}
    step(w,rt)
    rt.actors={{owner=owner,unknown=true,killed=true,identity={uid=1}}}
    step(w,rt)
    assert(w.runs.active.stage=="take")
    rt.actors[1].unknown=nil
    step(w,rt)
    assert(w.runs.active.stage=="deliver" and not w.runs.tip)
    local pay=w.runs.active.pay
    rt.car="truck" step(w,rt)
    at(rt,R.destination(w))
    step(w,rt)
    assert(w.pending==pay and not w.runs.active)
end
print("PASS known rival operations, genuine defender requirement, on-foot recovery and resale")
do
    local w,rt=setup(112)
    produce(w,rt)
    local records={index={},introductions=function()return {} end}
    local W=content.crewWall
    local p=personnel.pointer.new(false)
    local ui={open=true,tab=3,pointer=p,wallTime=0}
    W.open(ui,w,S,C,records,content.team,components,personnel.crewName,cfg)
    local function click(id)
        p.hover="cw:"..id
        assert(W.input(ui,w,S,C,records,rt,0,0,true,false,yes,noop,.02))
    end
    local function render()
        local v={pointer=p,wallTime=0}
        personnel.pointer.register(v)
        assert(W.view(v,ui,w,S,C,records,rt))
        local labels={}
        assert(W.draw(v,noop,noop,noop,function(s) labels[s]=true end,function(n) return n end,
            noop,function(s,f)return #s*f*.46 end,yes,{},noop))
        return labels
    end
    assert(render().Runs)
    click("runs")
    assert(render()["Drive myself"])
    click("run3")
    assert(render()["Cancel run"] and w.runs.active.stage=="collect")
    click("run2")
    assert(not w.runs.active)
    local classic=personnel.modules.gameplay.classic(personnel,components,content,Display)
    local input=classic.input
    ui={}
    input.open(ui)
    input.select(ui,3,w,S,C,records)
    local pad={pressed=no,down=no,gate=noop,move=function() return 0,0 end}
    local deps={save=yes,buildRegion=function()return {tab=3,open=true} end}
    local function key(s)
        input.controls(ui,w,S,C,rt,records,pad,.02,function(k)return k==s end,deps)
    end
    key("LEFT")
    assert(ui.team.cursor==8)
    key("ENTER")
    local function page()
        local v=classic.model(ui,w,S,C,rt,records,pad,deps)
        local labels={}
        classic.display.draw({viewport_size=function()return 1280,720 end,
            load_font=function(_,n)return n end,measure_text=function(s,n)return #s*n*.46,n end,
            draw_rect=noop,draw_line=noop,draw_text=function(_,_,s)labels[s]=true end},v,0)
        assert(labels.Runs)
        return labels
    end
    assert(page()["Drive myself"])
    key("DOWN") key("DOWN") key("ENTER")
    assert(w.runs.active and page()["Cancel run"])
    key("DOWN") key("ENTER")
    assert(not w.runs.active)
    key("BACKSPACE") key("RIGHT") key("ENTER")
    assert(ui.team.tab==1)
end
print("PASS Crew runs on Experimental and Classic, including navigation, start and cancellation")
do
    local w,rt=setup(191)
    produce(w,rt)
    assert(R.choose(w,{},rt,3,yes))
    local active,requests,overwritten,live=true,0,0,0
    local function native(name)
        if name=="MAP::IS_WAYPOINT_ACTIVE" then return active end
        if name=="PATH::GET_GPS_BLIP_ROUTE_FOUND" then return false end
        if name=="MAP::DOES_BLIP_EXIST" then return true end
        if name=="MAP::_PLAYER_ADD_ROUTE_TO_BLIP" then requests+=1 end
    end
    local tracker={add_coord_blip=function() live+=1 return 77 end,
        remove_blip=function() live-=1 end,clear_waypoint=function() overwritten+=1 end,cleanup=noop}
    local map=content.mapMarkers({native={call=native}},
        {BlipTracker={new=function() return tracker end},COLORS={YELLOW=123}},C,noop,S,cfg)
    map.shipment(w,true)
    assert(live==1 and requests==0 and overwritten==0)
    active=false
    map.shipment(w,true)
    assert(requests==1 and live==1)
    w.features={runs=false}
    map.shipment(w)
    assert(live==0)
    w.features=nil
    map.shipment(w)
    assert(live==1)
    w.bases[producer].owner="M7"
    map.shipment(w)
    assert(live==0 and overwritten==0)
end
print("PASS delivery marker lifecycle and user waypoint priority")

local locale=require("../lib/inperpetuity_world").locale
for _,lang in ipairs({"fr","es"}) do
    locale.select(lang,C)
    for _,label in ipairs({"Runs","Drug runs","Buyer","Send crew","Drive myself","Tougher targets",
        "Target routines","Clear guidance","Message position","Route on acceptance","Job offers on map","Compatibility"}) do
        assert(locale.text(label)~=label,lang.." "..label)
    end
end
locale.select("en",C)
print("PASS Crew delivery and Gameplay preferences in French and Spanish")
do
    local w,rt=setup(134)
    produce(w,rt)
    assert(R.choose(w,{},rt,3,yes))
    at(rt,C.sites[producer]) step(w,rt)
    local buyer=R.destination(w)
    rt.car="van" at(rt,buyer) step(w,rt)
    assert(select(2,R.destination(w,rt))=="Recover" and w.pending==0)
    at(rt,C.sites[producer]) step(w,rt)
    assert(not rt.runRecovery)
    at(rt,buyer) step(w,rt)
    assert(w.pending>0 and w.runs.done==1)
    w.runs.stock.weed=4
    local discounted=R.panel(w,{},rt).rows[3].value
    w.runs.sold=nil w.runs.buyer=nil
    assert(discounted~=R.panel(w,{},rt).rows[3].value)
end
print("PASS cargo recovery, transfer before handoff and post-sale demand drop")
