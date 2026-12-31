-- Use release code at the real S.change / S.successor boundaries and test
-- both F3 branches against the same archive, including loss of the last site.
local package=require("../release/Perpetuity/scripts/InPerpetuity")
local Systems,C,cfg=table.unpack(package)
local E=require("../release/Perpetuity/scripts/lib/inperpetuity_extended")
local content=require("../release/Perpetuity/scripts/lib/inperpetuity_content")
local personnel=require("../release/Perpetuity/scripts/lib/inperpetuity_crew")
local parts=require("../release/Perpetuity/scripts/lib/inperpetuity_people")
local classic=personnel.modules.gameplay.classic(personnel,parts,content,package[5])
local L,A,Codec=E.lineage,E.archive,E.vault
local S=Systems(C,cfg)
local w=S.new(56)
S.crew.identity(w)
local pages,pending={},{}
local db={slot="SARC0004",native=true}
function db.get(k) if pages[k] then return Codec.decode(pages[k]) end end
function db.set(k,v)
    if db.refuse==k then return false end
    pending[k]=Codec.encode(v)
    return true
end
local function reload()
    assert(A.save(w))
    for k,v in pairs(pending) do pages[k]=v end
    pending={}
    A.saved(w)
    w=Codec.decode(Codec.encode(w))
    A.bind(w,db)
    L.bind(w,S,C)
end
A.bind(w,db)
L.bind(w,S,C)
local crew=C.player
local function history(id,at)
    return A.page(w,"family",id,at or 0,4)
end
local function latest(id)
    local a,n=history(id)
    return a[1],n
end
local who=w.bases[1].owner
assert(latest(crew).kind=="start" and latest(crew).count==0)
assert(latest(who).count==#S.land(w,who))
local i=1
local function transfer(id,how)
    w.world+=60
    assert(S.change(w,i,id,w.bases[i].head.uid,how or "Dispute"))
    assert(latest(id).count==#S.land(w,id))
    assert(latest(crew).count==#S.land(w,crew))
end
transfer(crew)
assert(latest(crew).kind=="first" and latest(who).kind=="lost")
transfer(who,"Street")
assert(latest(crew).kind=="out")
transfer(crew)
assert(latest(crew).kind=="return")
S.successor(w,i,w.bases[i].head.uid)
assert(latest(crew).kind=="vacancy")
for n=1,42 do
    w.world+=240
    w.bases[i].head=S.identity(w,crew)
    S.city.track(w,i)
    S.city.track(w,i)
end
local a,n=latest(crew)
assert(n==47 and a.kind=="head" and a.gain==2 and a.loss==1 and a.peak==1)
db.refuse="archive.family.Crew"
assert(not A.save(w) and not next(pages))
pending={} db.refuse=nil
reload()
local after,count=latest(crew)
assert(count==n and after.name==a.name)
local first=history(crew,9999)
assert(first[1].kind=="return" and first[4].kind=="start")
local prior=w.bases[2].owner
local secret="Secret tester"
w.bases[2].head=S.identity(w,prior)
w.bases[2].head.name=secret S.city.track(w,2)
local records={index={},introductions=function() return {} end,lookup=function() end,detail=function() end}
local function latestDetail()
    return L.view(w,S,C,records,prior,{at=0}).rows[1].text
end
assert(latestDetail()=="Undiscovered site",latestDetail())
w.bases[2].tipUid=w.bases[2].head.uid
assert(latestDetail():find(secret,1,true) and latestDetail():find(C.sites[2].label,1,true))
local time=w.world
for k=1,23 do
    A.append(w,"vehicle","family.Crew",{at=time,kind="hit",id="41",text="Baller #41 / trip "..k})
end
reload()
local rng=w.rng
local Wall=content.crewWall
local ui,rt={tab=3,pointer={},wallTime=0},{ready=true}
local hits,labels
local function nop() end
local function render()
    hits={} labels={}
    local v={pointer=ui.pointer,wallTime=ui.wallTime,hit=function(id,x,y,s,h)
        assert(x>=0 and x+s<=1440 and y>=0 and y+h<=900,id)
        hits[id]=true
    end}
    rt.view=v
    assert(Wall.view(v,ui,w,S,C,records,rt))
    local function label(s) labels[s]=true end
    assert(Wall.draw(v,nop,nop,nop,label,function(size) return size end,label,
        function(s,f) return #s*f*.45 end,nop,{},nop))
    return v.teamWall.record
end
local function use(key,delta)
    ui.pointer.hover="cw:"..key
    ui.pointer.zoom=delta or 0
    if not delta then assert(hits[ui.pointer.hover],key) end
    Wall.input(ui,w,S,C,records,rt,0,0,not delta,false,error,nop,.05)
    return render()
end
Wall.open(ui,w,S,C,records,content.team,parts,personnel.crewName,cfg)
render()
assert(use("history").total==47)
assert(use("earlier").at==4 and use("later").at==0)
assert(use("fleet").cars and labels["Baller #41 / trip 23"])
assert(use("",-1).at==1)
assert(use("fleet").at==0)
assert(not use("history"))
use("gang"..prior)
assert(use("history").title==C.groups[prior].label)
assert(not use("roster") and ui.crewWall.rosterVisible)
print("PASS real transfers, last site, comeback, vacancy, archive retry, reload, fog and Crew pointer controls")
ui={open=true,tab=4,fam=table.find(S.teams,crew),ops=1,owner=crew,tabs=false}
local deps={CREW=crew,cfg=cfg,operations={},groupSites=nop,buildRegion=function() return {open=true,tab=4} end}
local pad={gate=nop,pressed=nop,down=nop,move=function() return 0,0 end}
local function press(key)
    classic.input.controls(ui,w,S,C,rt,records,pad,.05,function(k,p) return key==k or key==p end,deps)
    if ui.chronicle then
        rt.view=classic.model(ui,w,S,C,rt,records,pad,deps)
        return rt.view.tree.record
    end
end
assert(press("SPACE").total==47)
assert(press("DOWN").at==1)
assert(press("LEFT").cars)
classic.display.useGroups(C.groups)
labels={}
classic.display.draw({viewport_size=function() return 1280,720 end,
    load_font=function(_,n) return n end,measure_text=function(s,n) return #s*n*.46,n end,
    draw_rect=nop,draw_line=nop,draw_text=function(_,_,s) labels[s]=true end},rt.view,0)
assert(labels["Fleet history"] and labels["Baller #41 / trip 23"])
assert(press("RIGHT").total==47)
assert(not press("BACKSPACE") and ui.fam)
assert(press("X").total==47 and not press("A") and ui.fam)
assert(w.rng==rng)
print("PASS Classic selection and drawing, fleet toggle, scroll, back and no random changes")
-- A real takeover first removes the former owner, then hands the keys to
-- Crew. The new boss is recorded only when the promotion actually lands.
do
    pages={} pending={}
    w=S.new(983)
    S.crew.identity(w)
    A.bind(w,db) L.bind(w,S,C)
    local posts=S.command(w,who)
    local first,second=posts[1],posts[2]
    assert(first and second)
    assert(S.change(w,first,crew,w.bases[first].head.uid,"Takeover"))
    local b=w.bases[second]
    assert(w.bases[first].vacantUntil and b.head.rankAt and latest(crew).count==0)
    assert(latest(who).kind=="lost" and latest(who).count==#posts-1)
    reload()
    w.world=math.max(w.bases[first].vacantUntil,w.bases[second].head.rankAt)
    S.update(w,0,0,0,false,true)
    assert(latest(crew).kind=="first" and latest(crew).count==1)
    assert(latest(who).kind=="boss" and latest(who).uid==w.bases[second].head.uid)
    local _,n=latest(who)
    S.update(w,0,0,0,false,true)
    assert(select(2,latest(who))==n)
    print("PASS takeover handoff, succession and promotion after reload")
end
do
    for n=1,200 do
        assert(A.append(w,"pocket",n,{at=w.world,text="Wages",cash=19}))
    end
    reload()
    for n=1,200 do assert(A.page(w,"pocket",n,0,1)[1].cash==19) end
    local key="archive.pocket.84"
    local old=pages[key]
    pages[key]=Codec.encode({id=0,rows={{at=2,cash=-1,text="Corrupted"}}})
    A.bind(w,db)
    assert(not E.circumstances.summary(w,84))
    assert(not A.save(w) and not next(pending))
    pages[key]=old
    print("PASS high turnover and protection against overwriting a damaged wallet")
end
-- Reconcile the timeline against the authoritative world after a succession
-- of changes, including save boundaries that split archive pages.
do
    pages={} pending={}
    w=S.new(9271)
    A.bind(w,db) L.bind(w,S,C)
    local active,peak,base={}, {}, {}
    for k,b in ipairs(C.sites) do if not b.retired then table.insert(active,k) end end
    for _,id in ipairs(S.teams) do
        base[id]=#S.land(w,id)
        peak[id]=base[id]
    end
    local total=0
    for step=1,600 do
        local k=active[1+(step*11)%#active]
        local b=w.bases[k]
        local id=S.teams[1+step%#S.teams]
        if b.owner==id then id=S.teams[1+(step+1)%#S.teams] end
        w.world+=3600
        assert(S.change(w,k,id,b.head.uid,if id==crew then "Dispute" else "Street"))
        total+=1
        peak[id]=math.max(peak[id],#S.land(w,id))
        if step%31==0 then reload() end
        for _,team in ipairs(S.teams) do
            local row=latest(team)
            assert(row.count==#S.land(w,team) and row.peak==peak[team])
            assert(base[team]+row.gain-row.loss==row.count)
        end
    end
    reload()
    local events=0
    for _,team in ipairs(S.teams) do
        local top,n=latest(team)
        events+=n-1
        assert(top.gain+top.loss+1==n)
        local tail=history(team,n)
        assert(tail[#tail].kind=="start" and tail[#tail].count==base[team])
    end
    assert(events==total*2)
    print("PASS 600 transfers, 1200 paired entries, 20 reloads and all-time highs")
end
