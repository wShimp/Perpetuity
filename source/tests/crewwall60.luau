-- Crew wall. Exercise the live simulation behind a synthetic campaign.
local Systems,C,cfg=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
local Wall=require("../src/crewwall")
local Team=require("../src/team")
local keyboard=require("../src/crewname")
local Pointer=require("../src/wallpointer")
local parts={funds=require("../src/funds"),orders=require("../src/orders")}
local S=Systems(C,cfg)
local M=S.crew
local w=S.new(534)
M.identity(w)
local fresh={}
for i=1,12 do
    local p=S.identity(w,"Civilian")
    fresh[i]={uid=p.uid,owner="Civilian",name="Test "..i,status="Met",role="Local",site=0}
end
local records={index={}}
function records:introductions() return fresh end
function records:lookup(id)
    for _,r in ipairs(fresh) do if r.uid==id then return r end end
end
local ui={tab=3,pointer={},wallTime=0}
local rt={}
local calls=0
local function save() calls+=1 return true end
local guard
local down=false
S.guard={active=function() return guard end,condition=function() return if down then "down" else nil end,
    request=function(p,aid)
        if aid then assert(guard==p.uid and down) down=false return true end
        guard=if guard==p.uid then nil else p.uid
        return true
    end}
local view,hits,drawn
local function nop() end
-- Every visible action must be reachable from the current focus with only
-- four directions. Use the production snap rules and exact painted centers.
local function reachable(start)
    if not hits[start] then start="cw:roster" end
    if not hits[start] then return end -- The name keyboard has its own controls.
    local p={hits={}}
    for _,h in pairs(hits) do table.insert(p.hits,h) end
    local queue,seen={start},{[start]=true}
    local head=1
    while queue[head] do
        local h=hits[queue[head]]
        head+=1
        for _,direction in ipairs({{-1,0},{1,0},{0,1},{0,-1}}) do
            p.x,p.y,p.hover=h.x,h.y,h.id
            if Pointer.snap(p,direction[1],direction[2]) and not seen[p.hover] then
                seen[p.hover]=true
                table.insert(queue,p.hover)
            end
        end
    end
    for id in pairs(hits) do assert(seen[id],"No directional path from "..start.." to "..id) end
end
local function render()
    ui.wallTime+=.1
    local rng=w.rng
    hits={} drawn={}
    view={pointer=ui.pointer,wallTime=ui.wallTime,hit=function(id,x,y,width,height)
        assert(x>=0 and x+width<=1440 and y>=0 and y+height<=900,"hit outside wall "..id)
        hits[id]={id=id,x=x+width/2,y=y+height/2}
    end}
    assert(Wall.view(view,ui,w,S,C,records,rt))
    -- Present a settled frame after the camera crosses between charts.
    view.wallTime+=.25
    assert(Wall.draw(view,nop,nop,nop,function(s) drawn[s]=true end,function(n) return n end,nop,function(s,f) return #s*f*.5 end,nop,{},nop))
    assert(w.rng==rng)
    if not ui.crewWall.name then reachable(ui.pointer.focus) end
    return view.teamWall
end
local function input(id,zoom,back)
    ui.pointer.hover=if id then "cw:"..id else nil
    if id then assert(hits[ui.pointer.hover],"Control missing "..id) end
    ui.pointer.zoom=zoom
    local ok=Wall.input(ui,w,S,C,records,rt,0,0,id~=nil and not zoom,back,save,nop,.05)
    ui.pointer.zoom=nil
    render()
    return ok
end
Wall.open(ui,w,S,C,records,Team,parts,keyboard,cfg)
local t=ui.crewWall
assert(#render().t.land==0 and not input(nil,-1) and calls==0)
local function own(i) assert(S.change(w,i,C.player,w.bases[i].head.uid,"Dispute")) end
own(1) own(2) own(3) render()
assert(#t.land==3 and hits["cw:site1"] and hits["cw:site2"] and hits["cw:site3"])
-- Hover on a site, cross the bare brick, then set its GPS from the
-- floating text. Neither hovering nor rolling the wheel selects a site.
local function hover(id,x,y)
    local p=ui.pointer
    p.free=true p.x=x p.y=y p.hover=id
    Wall.input(ui,w,S,C,records,rt,0,0,false,false,save,nop,.016)
    render()
    assert(p.x==x and p.y==y and not t.detail)
end
local at=hits["cw:site1"]
hover(at.id,at.x,at.y)
local target=assert(hits["cw:gps"])
assert(t.tip.site==1 and calls==0)
hover(nil,at.x+(if at.x<target.x then 11 else -11),at.y)
assert(hits["cw:gps"] and t.tip.site==1)
hover(target.id,target.x,target.y)
input("gps")
assert(rt.gpsSite.id==1 and calls==0)
hover(nil,60,340)
assert(not t.tip and not hits["cw:gps"])
ui.pointer={}
local a,b=fresh[1].uid,fresh[2].uid
input("recruit"..a) input("recruit"..b)
assert(#t.pick==2 and not w.signingFees and calls==0)
input("site1",1)
assert(not t.review and t.rosterZoom>1 and not w.signingFees,"zoom must not sign, select or start review")
input(nil,-1)
input("site1")
assert(t.review.uid==a and not w.signingFees)
w.plan={site=1}
input("post")
assert(not M.find(w,a) and not w.signingFees and calls==0)
w.plan=nil
input("site1") input("post")
assert(w.bases[1].head.uid==a and w.signingFees==50 and #t.pick==1 and calls==1)
assert(t.pop.uid==a and t.pop.site==1 and t.rosterVisible and hits["cw:site2"])
input("site2") input("post")
assert(w.bases[2].head.uid==b and w.signingFees==100 and #t.pick==0 and calls==2)
assert(M.budget(w).wages==16 and M.budget(w).count==2)
input("site1") input("move") input("site3") input("post")
assert(w.bases[3].head.uid==a and w.bases[1].head.uid~=a and M.budget(w).count==2)
input("site3") input("recall") input("recall")
assert(select(2,M.find(w,a))==0)
input("home") assert(w.hq==3)
input("gps") assert(rt.gpsSite.id==3 and rt.gpsSite.crew)
input("out")
input("person"..a) input("guard") assert(guard==a)
down=true render() input("guard") assert(guard==a and not down)
input("guard") assert(not guard)
input("look2") assert(M.find(w,a).style==2)
input("arm2") assert(not M.find(w,a).arm)
input("arm2") assert(M.find(w,a).arm==2)
input("style") input("style1_2") input("style2_2") input("style3_2") input("style4_2")
assert(w.crewColor==2 and w.crewMark==2 and w.crewLook==2 and w.crewDress==2)
input("name") input("key2_1") input("key6_5") assert(w.crewName=="Q")
input("funds")
w.pending=500
input("fund1") input("cash") input("cash")
assert(w.pending==400)
input("fund2") input("cash") input("cash")
assert(w.pending==500)
input("fund3") input("cash") assert(w.internalFunds)
input("fund3") input("cash") assert(not w.internalFunds)
do
    local original=w.pending
    local reserves=w.families.Crew.funds
    local prior=calls
    w.pending=8893221
    w.families.Crew.funds=S.bank.cap
    input("fund1")
    assert(view.teamWall.cash.denied and view.teamWall.cash.message=="Crew reserves are full.")
    assert(drawn.Unavailable and not hits["cw:cash"] and ui.pointer.focus=="cw:fund1")
    for _,fault in ipairs({"noSave","awaiting"}) do
        rt[fault]=true
        for i=1,3 do
            input("fund"..i)
            local c=view.teamWall.cash
            assert(c.denied and c.blocked and c.message and not hits["cw:cash"] and drawn.Unavailable)
            assert(c.pending==8893221 and c.reserves==S.bank.cap and calls==prior)
        end
        rt[fault]=nil
        render()
        assert(not view.teamWall.cash.denied and hits["cw:cash"])
    end
    w.families.Crew.funds=S.bank.cap-2222
    input("fund1")
    assert(view.teamWall.cash.limit==2222 and drawn["Review transfer"] and drawn["$8,893,221"])
    input("more") input("fund1") input("fund1")
    assert(view.teamWall.cash.confirm and view.teamWall.cash.delta==250 and drawn.Confirm and calls==prior)
    input("cash")
    assert(w.pending==8892971 and w.families.Crew.funds==S.bank.cap-1972 and calls==prior+1)
    assert(view.teamWall.cash.success)
    ui.wallTime+=8
    assert(not render().cash.success,"Receipts must expire with the simulation held")
    input("fund2") input("more") input("cash") input("cash")
    assert(w.pending==8893221 and w.families.Crew.funds==S.bank.cap-2222)
    input("fund3") input("fund3")
    assert(not w.internalFunds and view.teamWall.cash.review and calls==prior+2)
    input("cash") assert(w.internalFunds)
    input("fund3") input("cash") assert(not w.internalFunds and calls==prior+4)
    w.pending,w.families.Crew.funds=original,reserves
    print("PASS Funds / full reserves, visible bank and save locks, late unlock, large balances, deliberate confirmations")
end
input("gear") local money=w.families.Crew.funds
input("arm2") assert(w.families.Crew.funds==money)
local id=w.bases[4].owner
Wall.focus(ui,id,4) render()
assert(not hits["cw:officer4"] and not drawn[C.sites[4].label])
S.discover(w,4)
Wall.focus(ui,id,4) render()
input("officer4") input("seek") assert(w.seek==w.bases[4].head.uid)
input("gps") assert(rt.gpsSite.id==4 and rt.gpsSite.owner==id)
input("raid") assert(t.order.i==4 and not w.war)
input(nil,nil,true) assert(not t.order and not w.war)
input("out") input("recruits") input("next") input("prev")
input("out")
for i,s in ipairs(C.sites) do if i>3 and not s.retired then own(i) end end
render()
assert(#t.land==C.siteCount)
-- Dense former staff, promoted defenders and ordinary contacts are real
-- people. The eighth contact still has a name on the expanded chart.
for k=1,8 do
    local member=S.newMember(w,C.player)
    member.name="Mara Cruz "..k
    member.tier=if k<=3 then k else nil
    S.contact(w,1,member)
end
render()
assert(#w.bases[1].vets==8)
-- Run both local and outer camera routing through the actual wall input.
do
    local camera=Pointer.canvas()
    camera.x,camera.y=Pointer.regions[3].x,Pointer.regions[3].y
    camera.z,camera.goal=1,1
    ui.pointer=Pointer.new(false)
    camera.states[3]=ui Pointer.select(camera,3)
    local p=camera.pointer
    p.x,p.y=Pointer.screen(camera,3,646,325)
    local function tick(step,drag)
        p.zoom=step or 0 p.drag=drag~=nil p.dragX=drag or 0 p.dragY=0
        local id=Pointer.navigate(camera,.016,0,0,nop)
        assert(id==3)
        Wall.input(ui,w,S,C,records,rt,0,0,false,false,save,nop,.016)
        render()
    end
    local function anchor() return t.cx+(ui.pointer.x-718)/(804*t.rosterZoom) end
    tick()
    local before=anchor()
    tick(.5) assert(t.rosterZoom==1)
    tick(.5)
    assert(t.rosterZoom>1 and math.abs(before-anchor())<.00001 and camera.z==1)
    local cx=t.cx
    p.x+=18 tick(nil,18)
    assert(t.cx<cx and camera.x==Pointer.regions[3].x)
    local dragged=t.cx
    p.x,p.y=Pointer.screen(camera,3,1115,333)
    tick()
    assert(t.cx>dragged and not t.peek)
    tick(-1)
    assert(t.rosterZoom==1 and camera.z==1)
    tick(-1)
    assert(camera.z==1 and t.rosterZoom==1)
    ui.pointer={}
end
for i,s in ipairs(C.sites) do
    if not s.retired then
        local key="site"..i
        local x,y=hits["cw:"..key].x,hits["cw:"..key].y
        ui.pointer.x,ui.pointer.y=x,y
        while t.rosterZoom<t.rosterMax do input(nil,1) end
        assert(t.rosterZoom>1 and not view.teamWall.own)
        -- After an anchored zoom on the outermost sites, drag that branch
        -- into the center of the open chart without affecting the cursor.
        ui.pointer.free=true
        local branch=t.branches[i]
        ui.pointer.dragX=(t.cx-branch.x)*804*t.rosterZoom
        ui.pointer.dragY=(t.cy-branch.y)*438*t.rosterZoom
        input(nil)
        ui.pointer.free=nil
        ui.pointer.dragX,ui.pointer.dragY=nil,nil
        assert(ui.pointer.x==x and ui.pointer.y==y)
        ui.pointer.x,ui.pointer.y=nil,nil
        assert(drawn[C.sites[i].label] and drawn[w.bases[i].head.name])
        if i==1 then
            for _,member in ipairs(w.bases[i].vets) do assert(drawn[member.name],member.name) end
            assert(drawn["Veteran squad leader"] and drawn["Squad leader"] and drawn["Senior member"] and drawn.Member)
        end
        input(key)
        assert(view.teamWall.own==i and hits["cw:gps"] and hits["cw:home"])
        while t.rosterZoom>1 do input(nil,-1) end
    end
end
print("PASS Crew wall, queued hires, stale quote, real payroll, reassignment, recall, guard, gear, style, keyboard, transfers, rivals, GPS, all charts")
-- The press that chooses an upgrade can never also spend. Check the real
-- hit list and every directional path for all three tracks and confirmation.
do
    input("funds")
    w.pending=8893221
    local f=w.families.Crew
    f.funds=25000
    local before=calls
    input("fund1") input("max")
    assert(view.teamWall.cash.delta==975000 and calls==before)
    input("cash") input("cash")
    assert(f.funds==1000000 and w.pending==7918221 and calls==before+1)
    input("gear")
    for i=1,3 do assert(hits["cw:upgrade"..i]) end
    input("upgrade1")
    assert(t.confirm and hits["cw:buy"] and f.funds==1000000)
    input(nil,nil,true)
    assert(not hits["cw:buy"] and calls==before+1)
    input("upgrade2") input("upgrade3")
    assert(t.confirm.n==3)
    f.funds-=1
    input("buy")
    assert(not w.crewSlots and calls==before+1)
    f.funds+=1
    input("upgrade3") input("buy")
    assert(not hits["cw:buy"] and M.capacity(w)==20 and f.funds==985000)
    for i=1,4 do
        input("upgrade1") input("buy")
        assert(w.crewGear==i and not hits["cw:buy"])
    end
    assert(not hits["cw:upgrade1"] and not hits["cw:arm4"] and drawn.Included)
    for i=1,3 do input("upgrade2") input("buy") end
    assert(calls==before+9 and f.funds==155000 and not hits["cw:upgrade2"])
    input("upgrade3") input("buy")
    input("upgrade3")
    assert(not hits["cw:buy"] and t.msg:find("Short by"))
    input("funds") input("fund1") input("max") input("cash") input("cash")
    input("gear") input("upgrade3") input("buy")
    assert(not hits["cw:upgrade3"] and M.capacity(w)==40 and f.funds==800000)
    assert(calls==before+12)
    print("PASS Crew Max transfer, three manual upgrade tracks, directed navigation, cancel, stale funds and maxed controls")
end
