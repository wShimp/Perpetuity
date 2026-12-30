local E=require("../src/encounters")
local C=require("../src/catalog")
local cfg=require("../src/config")
local S=require("../src/sim")(C,cfg)
-- The same campaign draw must use exactly four times its previous
-- interval, with the same actor, type, duration, tension and RNG state.
do
    local old=table.clone(cfg)
    old.streetIntervalScale=1
    local base=require("../src/sim")(C,old)
    local function sample(sim,seed)
        local game=sim.new(seed)
        game.t=game.encounterAt
        local commit=assert(sim.event(game,0,0,0,nil,nil,false,true,false,true,true))
        commit()
        return game
    end
    for k=1,70 do assert(S.streetDelay(k)==4*(200+k)) end
    for seed=1,96 do
        local was,now=sample(base,seed),sample(S,seed)
        assert(was.t==120 and now.t==480)
        assert(now.encounterAt-now.t==4*(was.encounterAt-was.t))
        assert(now.event.kind==was.event.kind and now.event.site==was.event.site and now.event.person==was.event.person)
        assert(now.rng==was.rng and now.event.threshold==was.event.threshold and now.event.ends-now.t==was.event.ends-was.t)
        now.t+=12
        S.arrive(now,now.event)
        assert(now.encounterAt-now.t==4*(was.encounterAt-was.t),"approach must not multiply an already scaled delay")
    end
    local members={}
    local rt={x=0,y=0,z=0,candidates=function(...) return members end}
    local people={transient={},streetMember=function(h) return h end}
    assert(not E.streetOwner(rt,people))
    members={"PTT","PTT"}
    assert(E.streetOwner(rt,people)=="PTT")
    members={"PTT","Kolt"}
    assert(not E.streetOwner(rt,people))
    print("PASS single local gang, mixed and empty fallback, exact 4x spacing across 96 paired casts and all 70 jitter rolls")
end
-- Movement delays fresh street offers only. No tension roll or raid changes.
do
    local game=S.new(981)
    local rt={x=10,y=10,z=0}
    local function tick()
        E.pace(game,rt,.125,cfg)
        game.t+=.125
    end
    game.t=game.encounterAt game.tension=97
    local war={site=17,attacker=C.player,ends=500}
    game.war=war
    local seed=game.rng
    E.pace(game,rt,.125,{encounters=true})
    assert(game.encounterAt==S.streetDelay() and not rt.travelSample,"old settings should leave pacing unchanged")
    tick()
    assert(game.encounterAt==game.t+30)
    for _=1,240 do rt.x+=1 tick() end
    assert(game.encounterAt==game.t,"jogging restarts travel grace")
    rt.car=42 tick()
    rt.car=nil rt.street={} tick()
    assert(not rt.street and game.encounterAt==game.t+30)
    rt.x+=750 tick()
    assert(game.encounterAt==game.t+30)
    for _=1,20 do rt.z+=4 tick() end
    assert(game.encounterAt==game.t+30)
    local active={approached=true}
    game.event=active game.encounterAt=999 rt.z-=80 tick()
    assert(game.event==active and game.encounterAt==999)
    assert(game.rng==seed and game.tension==97 and game.war==war and war.ends==500)
end
local Mail=require("../src/mail")
local places=require("../src/memorials")
local w=S.new(645)
w.job=nil w.options={alerts=true} w.news={}
local b=w.bases[1]
local boss=b.head
local function expect(kind,roll,old,rival)
    local e={kind=if rival then "Skirmish" else "Meeting",site=1,owner=b.owner,rival=rival}
    local p={grudge=2,hurtAt=10,tier=if kind=="Ambush" then 1 else nil}
    E.choose(w,e,p,old,function(_,n) return if n<=3 then 2 else roll end,S)
    assert(e.kind==kind,kind.." rolled "..tostring(e.kind))
end
expect("DriveBy",1,false,true)
expect("Ambush",50,true)
expect("Wounded",1,true)
expect("Extortion",15)
expect("Deal",28)
expect("Execution",34)
expect("Defection",45)
expect("Informant",54)
do
    local state={t=500,families={[b.owner]={funds=1000}}}
    local person={uid=57,trait="Cautious",hurtAt=200,grudge=1}
    local function first() return 1 end
    local keep,peace=E.returnVisit(state,person,nil,nil,first)
    assert(keep and peace)
    E.commit(state,{kind="Reunion",person=57})
    for _=1,3 do
        assert(not select(2,E.returnVisit(state,person,nil,nil,first)))
        E.commit(state,{kind="Meeting"})
    end
    assert(not E.returnVisit(state,person,"Truce",nil,first))
    state.t+=1200
    assert(E.returnVisit(state,person,"Truce",nil,first))
    local counts={}
    for roll=1,12 do
        local chosen,quiet=E.returnVisit(state,person,nil,nil,function(_,n) return if n==100 then 1 else roll end)
        assert(chosen and quiet==(roll==1))
    end
    for index=1,3 do
        local e={owner=b.owner,party=1}
        E.choose(state,e,person,true,function(_,n) return if n==100 then 50 else index end,{})
        assert(not counts[e.kind])
        counts[e.kind]=true
        if e.kind=="DriveBy" then assert(e.personal and not e.rival and e.party==2) end
    end
    assert(counts.DriveBy and counts.Ambush and counts.Reprisal)
    state.families[b.owner].funds=279
    local e={owner=b.owner}
    E.choose(state,e,person,true,function(_,n) return n end,{})
    assert(e.kind=="Ambush" and not e.personal)
end
local former=S.identity(w,b.owner)
S.news(w,"Death",former.name.." died.",1,nil,{person=former})
S.loss(w,former,b.owner,1)
S.loss(w,former,b.owner,1)
assert(#w.losses==1)
assert(not S.memorial(w,b.owner))
w.t+=100 w.world+=3800
local loss,spot,site=S.memorial(w,b.owner)
assert(site==1 and loss.uid==former.uid and spot==places[b.owner])
local function service(world,p,q,dx)
    return S.event(world,p.x+(dx or 0),p.y,p.z,nil,nil,false,true,false,true,true,q)
end
for seed=1,64 do
    w.rng=seed
    assert(service(w,spot,nil) and w.event.kind~="Funeral" and not w.event.memorial)
    w.event=nil
end
-- A real raid takes priority, but a new one must not displace a funeral.
local enemy=if b.owner=="M7" then "S4S" else "M7"
assert(not S.memorial(w,enemy))
w.plan={attacker=enemy,site=1,uid=boss.uid,at=w.world+10800}
w.rng=100
local i,_,key=S.question(w,boss,b.owner,"Officer","orders",100,{})
assert(i==1 and key=="tip" and not loss.revealed)
w.plan=nil w.rng=100
local record={}
local chance,why=S.questionChance(w,boss,b.owner,"Officer","orders",100,record)
assert(chance>0 and not why and not loss.revealed and not next(record) and w.rng==100)
assert(not E.memorial(w,nil,nil,nil,true))
local _,_,refusal=S.question(w,boss,b.owner,"Officer","orders",0,{})
assert(refusal=="orders" and not loss.revealed and not w.plan)
local pin,answer,result=S.question(w,boss,b.owner,"Officer","orders",100,record)
assert(not pin and result=="memorial" and loss.revealed and not w.plan and not w.event)
for _,v in ipairs({answer,record.answer}) do
    assert(v:find(loss.name,1,true) and v:find(spot.label,1,true))
end
assert(S.answers(record)[1]==-1 and E.memorial(w,nil,nil,nil,true)==loss)
local function copy(v)
    if type(v)~="table" then return v end
    local out={}
    for k,item in pairs(v) do out[k]=copy(item) end
    return out
end
local restored=copy(Mail.storage(w))
Mail.restore(restored) Mail.init(restored)
assert(S.valid(restored))
local saved,where=E.memorial(restored,b.owner,nil,nil,true)
assert(saved~=loss and saved.uid==loss.uid and where==spot)
-- Subsequent deaths from the same raid cannot erase a discovered wake.
for n=1,8 do S.loss(restored,{uid=n+940,name="Other"},enemy,0) restored.t+=65 end
assert(E.memorial(restored,b.owner,nil,nil,true)==saved and #restored.losses<=5)
assert(not E.memorial(restored,b.owner,where.x+200,where.y))
assert(E.memorial(restored,b.owner,where.x+200,where.y,true,285)==saved)
assert(not service(restored,where,loss),"accepted a stale loss handle")
local cancelled=assert(service(w,spot,loss))
w.event=nil cancelled()
assert(S.memorial(w,b.owner)==loss and loss.revealed)
local ready=assert(service(w,spot,loss))
ready()
local e=w.event
assert(e.kind=="Funeral" and e.party==3 and e.memorial==loss and e.person==boss.uid and #w.losses==1)
S.arrive(w,e)
assert(#w.losses==0 and w.lastVisit=="Funeral")
w.event=nil
S.news(w,"Funeral","Mourners gathered.",1,"Attended by "..boss.name,{person=loss})
assert(w.news[1].headline:find(former.name,1,true) and w.news[1].context:find("death was reported",1,true))

-- A downed contact being questioned and active combat both postpone cleanup.
local talking,combat={h=42},false
local c={w={t=500},ui={talk=talking},exists=function()return true end,
    dead=function()return false end,inCombat=function()return combat end}
local v={e={ends=505},actors={{h=42}},outcome="interrupted",resolvedAt=20}
assert(not E.progress(c,v,2) and v.e.ends>=545)
c.ui.talk=nil combat=true c.w.t=540
assert(not E.progress(c,v,95) and v.e.ends>=585)
combat=false c.w.t=550
assert(not E.progress(c,v,5))
c.w.t=640
assert(not E.progress(c,v,5))
assert(E.progress(c,v,70))
v={phase="skirmish",e={ends=700},actors={{h=42},{h=43,other=true}}}
assert(not E.progress(c,v,4) and not v.outcome)
c.dead=function(h)return h==43 end
assert(not E.progress(c,v,4) and v.outcome=="rivals defeated")
print("PASS speaking, combat, aftermath and skirmish outcomes")
local labels={}
for _,id in ipairs(C.rivals) do
    local m=S.new(645)
    m.job=nil
    local place=assert(places[id],id)
    assert(place.label~="" and not labels[place.label])
    labels[place.label]=true
    for _,p in ipairs(C.sites) do
        if not p.retired then
            assert((p.x-place.x)^2+(p.y-place.y)^2>(cfg.spawnRange+10)^2,place.label.." overlaps "..p.label)
        end
    end
    local who=S.identity(m,id)
    S.loss(m,who,id,0)
    m.t+=59 assert(not S.memorial(m,id))
    m.t+=1
    local q,p,k=E.memorial(m,id,place.x+110,place.y)
    assert(q and q.uid==who.uid and p==place and m.bases[k].owner==id,id)
    assert(not E.memorial(m,id,p.x+111,p.y))
    local function ground(x,y,z) return {x=x,y=y,z=z} end
    local function clear() return true end
    assert(#E.ground(place,ground,clear)==1)
    assert(#E.ground(place,function() return ground(p.x,p.y,p.z+8) end,clear)==0)
    assert(not service(m,p,q,21) and not m.event)
    local stage=assert(service(m,p,q,19))
    assert(m.event.kind=="Funeral" and m.event.owner==id and m.event.site==k and m.event.person~=who.uid)
    m.event=nil stage()
    for _,base in ipairs(m.bases) do if base.owner==id then base.head.fallen=true end end
    assert(not S.memorial(m,id),"no living host")
    m.bases[k].head.fallen=nil
    m.t=q.at+3600 assert(S.memorial(m,id)==q)
    m.t+=1 assert(not S.memorial(m,id))
end
print("PASS family funerals, fixed sites, ground limits, questioning, raid priority, persistence and arrival")
-- The marker must not consume the meeting, cooldown or any news before the visitor commits.
local function open()
    return S.event(w,0,0,0,nil,nil,false,true,false,true,true)
end
local before,seq,top=w.encounterAt,w.seq,w.news[1]
local pending=assert(open())
w.event=nil pending()
assert(w.encounterAt==before and w.seq==seq and top==w.news[1])
local commit=assert(open())
w.event.kind="Meeting"
commit()
local nextAt=w.encounterAt
assert(nextAt-w.t>=804 and nextAt-w.t<=1080,"ignored markers must respect the full random street interval")
commit()
assert(w.encounterAt==nextAt and nextAt>w.t and w.seq==seq and w.news[1]==top)
S.arrive(w,w.event)
assert(w.seq==seq+1 and w.feed[1].who=="Meeting")
w.event=nil
local v=S.identity(w,b.owner)
v.wins=5
S.contact(w,1,v)
local x,y=C.sites[1].x,C.sites[1].y
local function attempt(ax)
    w.nextIntrigue=w.world w.rng=3
    return S.intrigue(w,ax,y)
end
assert(not attempt(x))
w.plan={site=1} assert(not attempt(x+1000)) w.plan=nil
w.job={site=1} assert(not attempt(x+1000)) w.job=nil
assert(attempt(x+1000)==1 and b.head==v and b.vets[1]==boss)
assert(w.news[1].who=="Betrayal" and w.news[1].actor==v.uid and w.news[1].context:find(boss.name,1,true))
assert(not S.intrigue(w,x+1000,y))
assert(#S.stories(w)>0)
print("PASS street rolls, linked memorial, cancelled reservation, approach, protected sites and offscreen succession")
