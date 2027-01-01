-- Both front ends, one campaign. Only the actor lifecycle is simulated here.
local Systems,C,cfg=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
local Team=require("../src/team")
local Wall=require("../src/crewwall")
local Pointer=require("../src/wallpointer")
local S=Systems(C,cfg)
local M=S.crew
local w=S.new(534)
M.identity(w)
local journal={index={}}
function journal:introductions() return {} end
function journal:lookup() end
local function hire()
    local q=S.identity(w,"Civilian")
    assert(M.hire(w,{uid=q.uid,owner="Civilian",name=q.name,status="Met",role="Local",site=0}))
    return (M.find(w,q.uid))
end
local a,b,c=hire(),hire(),hire()
local crew=w.families[C.player]
crew.funds=10000
local g,actors,ids={},{},{}
S.guard=g
function g.ids() return table.clone(ids) end
function g.count() return #ids end
function g.active(id)
    if not id then return ids[1] end
    if actors[id] then return id end
end
function g.actor(id) return actors[id] end
function g.pending(id) return actors[id].pending end
function g.condition(id) return actors[id].state end
function g.window(id) return actors[id].glass end
function g.request(p,aid)
    local id=p.uid
    if aid then
        assert(actors[id].state=="down")
        actors[id].state="treating"
    elseif actors[id] then
        assert(not actors[id].state)
        table.remove(ids,table.find(ids,id))
        actors[id]=nil
    else
        assert(#ids<2)
        actors[id]={identity=p}
        table.insert(ids,id)
    end
    return true
end
function g.command(id,key)
    local x=actors[id]
    assert(not x.state and not x.pending)
    if key=="window" then assert(x.ride and x.glass~=nil) x.glass=not x.glass
    elseif key=="hold" then x.holdFire=not x.holdFire
    elseif key=="defensive" then x.defensive=not x.defensive
    elseif key=="wait" or key=="follow" then x.waiting=key=="wait"
    else error(key) end
    return true
end
local saving=true
local function save() return saving end
local function nop() end
local ui,rt={tab=3,pointer={},wallTime=0},{}
Wall.open(ui,w,S,C,journal,Team,{funds=require("../src/funds"),orders=require("../src/orders")},require("../src/crewname"),cfg)
local t=ui.crewWall
local hits,drawn
local function paint()
    hits,drawn={},{}
    local v={pointer=ui.pointer,wallTime=ui.wallTime,hit=function(id,x,y,width,height)
        assert(x>=0 and x+width<=1440 and y>=0 and y+height<=900,id)
        hits[id]={id=id,x=x+width/2,y=y+height/2,width=width,height=height}
    end}
    assert(Wall.view(v,ui,w,S,C,journal,rt))
    assert(Wall.draw(v,nop,nop,nop,function(s) drawn[s]=true end,function(n) return n end,nop,function(s,f) return #s*f*.5 end,nop,{},nop))
end
local function click(id)
    local key="cw:"..id
    assert(hits[key],key)
    ui.pointer.hover=key
    assert(Wall.input(ui,w,S,C,journal,rt,0,0,true,false,save,nop,.016))
    paint()
end
local function reachable(start)
    local p={hits={}}
    for _,h in pairs(hits) do table.insert(p.hits,h) end
    local q,seen={start},{[start]=true}
    for _,key in ipairs(q) do
        local h=assert(hits[key],key)
        for _,dir in ipairs({{-1,0},{1,0},{0,-1},{0,1}}) do
            p.x,p.y,p.hover=h.x,h.y,h.id
            if Pointer.snap(p,dir[1],dir[2]) and not seen[p.hover] then
                seen[p.hover]=true
                table.insert(q,p.hover)
            end
        end
    end
    for id in pairs(hits) do assert(seen[id],"No D-pad path from "..start.." to "..id) end
end
paint()
click("hire"..a.uid)
assert(t.pick[1].uid==a.uid)
click("person"..a.uid)
click("guard")
assert(#t.pick==0,"newly deployed guard remained queued for a site")
local x=actors[a.uid]
x.state="down"
paint()
assert(drawn["First aid"])
click("person"..b.uid)
click("guard")
local y=assert(actors[b.uid])
assert(x.state=="down" and not hits["cw:order5"] and t.guards==2)
reachable("cw:order1")
click("person"..c.uid)
assert(not hits["cw:guard"] and drawn["Two bodyguards on duty"])
click("hire"..b.uid)
assert(t.person==b.uid and #t.pick==0)
assert(hits["cw:order3"].height>=56)
click("order1") assert(y.waiting and drawn["Follow"])
click("order1") assert(not y.waiting)
click("order2") click("order3") assert(y.holdFire and y.defensive and not x.holdFire)
saving=false
click("order4") assert(not b.guardReturn)
saving=true
click("order4") assert(b.guardReturn and b.guardStance==3 and not a.guardReturn)
y.ride={car=4,seat=1}
y.glass=false
paint()
reachable("cw:order1")
local rows=t.orderRows
for i=1,50 do paint() assert(rows==t.orderRows) end
y.ride.seat=2
click("order5") assert(not y.glass and t.msg=="Passenger seat changed.")
click("order5") assert(y.glass and drawn["Raise window"])
click("order5") assert(not y.glass)
click("hire"..a.uid)
x.state=nil
click("guard") assert(actors[a.uid]==x and t.msg=="Their condition changed.")
x.state="down" paint()
click("guard") assert(x.state=="treating" and not hits["cw:guard"])

local u=Team.open(w,S,C,journal,2)
local function classic(delta,enter)
    if delta or enter then Team.input(u,w,S,C,journal,0,delta or 0,enter,save,nop) end
    local v={}
    Team.view(v,u,w,S,C,journal)
    return v
end
local function pick(id)
    for n,r in ipairs(u.rows) do
        if r.id==id then
            while u.at~=n do classic(if n>u.at then 1 else -1) end
            return classic()
        end
    end
    error("Absent roster item "..id)
end
assert(classic().team.guards==2)
assert(pick(a.uid).primary==nil)
assert(pick(b.uid).primary=="Orders")
assert(classic(0,true).primary=="Wait")
assert(u.orders and #u.rows==6)
classic(0,true) assert(y.waiting)
classic(0,true) assert(not y.waiting)
pick(-2) classic(0,true) assert(not y.holdFire)
pick(-3) classic(0,true) assert(not y.defensive)
pick(-4) classic(0,true) assert(not b.guardReturn)
pick(-5) classic(0,true) assert(y.glass)
assert(Team.back(u)) classic()
pick(c.uid) assert(classic(0,true).primary==nil)
classic(0,true) assert(g.count()==2 and not actors[c.uid])
assert(Team.back(u))
x.state="down"
classic()
assert(pick(a.uid).primary=="First aid")
classic(0,true) assert(x.state=="treating")
x.state=nil
assert(classic().primary=="Orders")
classic(0,true) pick(-6) classic(0,true)
assert(g.count()==1 and g.active()==b.uid and not u.orders)
assert(pick(b.uid).primary=="Orders")
classic(0,true) pick(-2) classic(0,true) assert(y.holdFire)
assert(Team.back(u)) classic()
pick(a.uid) classic(0,true)
assert(u.rows[u.at].duty)
classic(0,true) assert(g.active(a.uid)==a.uid)
actors[a.uid].pending=true
assert(classic().primary=="Cancel call")
classic(0,true) assert(not actors[a.uid] and g.active()==b.uid)

-- Price revalidation, cancelled and failed purchases, owned accessories.
paint()
click("person"..c.uid)
click("arm2") click("arm2")
local funds=crew.funds
assert(c.arm==2 and hits["cw:suppressor"].width>700)
reachable("cw:suppressor")
click("suppressor") assert(t.confirm and crew.funds==funds)
crew.funds-=1
click("suppressor") assert(not c.silencers and not t.confirm)
crew.funds=funds paint()
saving=false
click("suppressor") click("suppressor") assert(not c.silencers and crew.funds==funds)
saving=true
click("suppressor") click("suppressor")
assert(crew.funds==funds-250 and M.suppressorQuote(w,c).selected)
click("suppressor") assert(not M.suppressorQuote(w,c).selected and crew.funds==funds-250)
classic()
pick(c.uid) classic(0,true)
assert(pick(-4).primary=="Fit suppressor")
classic(0,true) assert(M.suppressorQuote(w,c).selected and crew.funds==funds-250)
assert(Team.back(u)) classic()
pick(a.uid) classic(0,true)
pick(-3)
Team.input(u,w,S,C,journal,1,0,false,save,nop)
classic(0,true) classic(0,true) assert(a.arm==2)
funds=crew.funds
assert(pick(-4).primary=="Buy $250")
assert(classic(0,true).primary=="Confirm")
classic(-1) assert(not u.confirm)
pick(-4) classic(0,true) classic(0,true)
assert(M.suppressorQuote(w,a).selected and crew.funds==funds-250)
print("PASS two guard menus, controller paths, first aid, orders, seat change, duty save and suppressor checkout")

-- Drive the bundled Classic controller and renderer, including the Mark
-- shortcut that must never queue a deployed hire for a new assignment.
local personnel=require("../release/Perpetuity/scripts/lib/inperpetuity_crew")
local content=require("../release/Perpetuity/scripts/lib/inperpetuity_content")
local components=require("../release/Perpetuity/scripts/lib/inperpetuity_people")
local Display=require("../release/Perpetuity/scripts/InPerpetuity")[5]
local K=personnel.modules.gameplay.classic(personnel,components,content,Display)
local L=personnel.modules.locale
local function no() return false end
local button
local pad={pressed=no,down=no,gate=nop,move=function()
    return 0,if button=="DPAD_DOWN" then 1 elseif button=="DPAD_UP" then -1 else 0
end}
rt.ready=true
local deps={save=save,buildRegion=function()return {tab=3,open=true,buttons={accept="A",back="B",tabs="LB / RB"}} end}
local frame,labels
local renderer={viewport_size=function()return 1280,720 end,
    load_font=function(_,n)return n end,measure_text=function(s,n)return utf8.len(s)*n*.5,n end,
    draw_rect=nop,draw_line=nop,draw_text=function(_,_,s) labels[s]=true end}
local function page(key)
    button=key
    if button then
        K.input.controls(frame,w,S,C,rt,journal,pad,.016,function(k,p) return k==button or p==button end,deps)
    end
    local model=K.model(frame,w,S,C,rt,journal,pad,deps)
    labels={}
    K.display.draw(renderer,model,0)
    return model
end
local function check(key)
    assert(labels[L.text(key)],"Missing or clipped "..L.code.." "..key)
end
b.name="Alexandra Marie-Christine Villanueva"
assert(g.request(a))
for _,lang in ipairs({"en","fr","es"}) do
    L.select(lang,C)
    frame={}
    K.input.open(frame)
    K.input.select(frame,3,w,S,C,journal)
    local start=page()
    assert(start.team.deployed and start.team.guards==2 and start.team.title==b.name)
    check("Orders") check("Bodyguard")
    page("X") assert(not frame.team.pick)
    local orders=page("A")
    assert(orders.team.orders and orders.team.title==b.name)
    for _,s in ipairs({"Wait","Hold fire","Defensive only","Rejoin after load","Raise window","Dismiss bodyguard"}) do
        check(s) assert(lang=="en" or L.text(s)~=s,s)
    end
    page("A") check("Follow") assert(y.waiting)
    page("ENTER") check("Wait") assert(not y.waiting)
    page("DPAD_DOWN") assert(frame.team.at==2) check("Turn off")
    page("A") check("Turn on") assert(not y.holdFire)
    page("ENTER") assert(y.holdFire)
    page("B") check("Orders")
    assert(frame.team.rows[frame.team.at].id==b.uid)
    page("DPAD_DOWN") page("X")
    assert(frame.team.pick[1]==c.uid)
    page("DPAD_UP")
    assert(page("A").team.orders,"marking another hire blocked an active guard's orders")
    page("B") page("B")
    assert(not frame.team.pick)
    page("DPAD_UP") page("X") assert(not frame.team.pick)
    if frame.team.at~=1 then error("D-pad skipped first guard") end
    assert(page("A").team.title==a.name and frame.team.orders)
    check("Passenger window") check("Car seat required")
    click("hire"..b.uid)
    for _,item in ipairs(t.orderRows) do
        if not item.disabled then assert(drawn[item.label]) end
    end
end
L.select("en",C)
print("PASS bundled Classic keyboard and D-pad controls, mark safety and localized order labels")
