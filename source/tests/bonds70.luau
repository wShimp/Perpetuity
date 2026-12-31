-- Offline. A native-shaped in-memory store exercises both sides of a restart.
local campaign=require("../src/sim")
local C=require("../src/catalog")
local config=require("../src/config")
local connections=require("../src/connections")
local A=require("../src/archive")
local B=require("../src/bonds")
local function session()
    local S=campaign(C,table.clone(config))
    local w=S.new(611)
    w.t=100 w.world=1000
    local pages={}
    local storage={native=true,slot="test",get=function(k) return pages[k] end,
        set=function(k,v) pages[k]=v return true end}
    A.bind(w,storage)
    local m=connections(C,S,w)
    local b=w.bases[1]
    local p,q=S.newMember(w,b.owner),S.newMember(w,b.owner)
    S.contact(w,1,p) S.contact(w,1,q)
    local i
    for k,x in ipairs(w.bases) do
        if x.owner~=b.owner and x.owner~=C.player and w.families[x.owner] and not C.sites[k].retired then i=k break end
    end
    assert(i)
    return S,w,m,p,q,b.owner,i,storage
end
local function reload(S,w,storage)
    assert(A.save(w))
    A.saved(w)
    w.links=nil -- simulate both sides displaced from the 96 recent contacts
    A.bind(w,storage)
    return connections(C,S,w)
end
do
    local S,w,m,p,q,id,i,storage=session()
    local killer=w.bases[i].head
    local row={h=7,postModel="MODEL",owner=w.bases[i].owner,identity=killer}
    local rt={me=1,car=2,scene={roster={[7]=row}}}
    local source,driver,model=7,1,"MODEL"
    local function call(key)
        if key=="PED::GET_PED_SOURCE_OF_DEATH" then return source end
        if key=="VEHICLE::GET_PED_IN_VEHICLE_SEAT" then return driver end
        if key=="ENTITY::GET_ENTITY_MODEL" then return model end
        return key=="ENTITY::IS_ENTITY_A_PED" or key=="PED::IS_PED_HUMAN"
    end
    local function cause()
        return B.source(w,rt,{},6,q.uid,call,function() return true end,tostring)
    end
    local mine,who=cause()
    assert(not mine and who.uid==killer.uid and not who.h and who.owner==row.owner)
    model="REUSED"
    assert(not select(2,cause()))
    model="MODEL"
    rt.scene.hold={[7]=true}
    assert(not select(2,cause()))
    rt.scene.hold=nil
    for _,k in ipairs({6,0,99,string.rep("\0",16)}) do
        source=k
        local player,actor=cause()
        assert(not player and not actor)
    end
    source=1 assert(cause())
    source=2 assert(cause())
    driver=5 assert(not cause(),"passenger blamed for driver's kill")

    assert(m.pair(p,q))
    m=reload(S,w,storage)
    local impostor=S.newMember(w,id)
    impostor.name=q.name
    assert(not m.pair(p,impostor))
    m.death(impostor,true,1)
    assert(not B.recall(w,p.uid))
    m.death(q,false,1,who)
    assert(not S.grievanceAt(p.uid) and not S.hostile(p.uid))
    local profile=m.view(p.uid)
    assert((profile.turn or profile.first):find(killer.name,1,true))
    assert(S.context(q):find(killer.name,1,true))
    assert(S.context(p):find(killer.name,1,true))
    assert(A.contacts(w,p.uid,0,1)[1].text:find(killer.name,1,true))
    m.death(q,true,1)
    local _,count=A.page(w,"bond",p.uid,0,5)
    assert(count==2,"duplicate death")
    m=reload(S,w,storage)
    local r=B.recall(w,p.uid)
    assert(r and r.uid==q.uid and r.killer==killer.uid and not r.player)
    assert(B.greeting(r):find(q.name,1,true))
    assert(not m.pair(impostor,q),"dead friend paired again")
    assert(m.pair(p,impostor) and B.recall(w,p.uid).killer==killer.uid)
    assert(S.findLead(w,id,p.uid,r)==i)
    local rel=if id<r.owner then id.."/"..r.owner else r.owner.."/"..id
    w.relations[rel]=20
    assert(S.findLead(w,id,p.uid,r)~=i,"friendly family targeted")
    w.relations[rel]=nil
    w.life={pact=r.owner}
    assert(S.findLead(w,id,p.uid,r)~=i,"no-raid partner highlighted")
    w.life=nil
    assert(not S.located(w,i),"preview gave away the site")
    local base=w.bases[i]
    local old=base.head
    base.head={uid=999,name=killer.name}
    assert(S.findLead(w,id,p.uid,r)~=i,"successor inherited responsibility")
    base.head=old
    w.seek=888
    assert(S.findLead(w,id,p.uid,r)~=i,"explicit search replaced")
    w.seek=nil
    w.features={sites=false}
    assert(S.findLead(w,id,p.uid,r)~=i)
    w.features={questions=false}
    assert(S.questionChance(w,p,id,"Member","locate",100,{},r)==0)
    w.features=nil
    local record={}
    local odds,_,_,site=S.questionChance(w,p,id,"Member","locate",100,record,r)
    assert(odds>0 and site==i and not S.located(w,i))
    w.rng=100 -- 48271 * 100 modulo 100 gives a roll of 1
    local lead,tip=S.question(w,p,id,"Member","locate",100,record,r)
    assert(lead==i and tip:find(q.name,1,true) and S.informed(w,i))
    assert(S.questionChance(w,p,id,"Member","locate",100,record,r)==0)
    base.tipUid=nil m.peace(killer)
    assert(S.findLead(w,id,p.uid,r)~=i,"broke officer truce")
    print("PASS confirmed source, roster turnover, archive restart, named interview, guarded map lead")
end
for _,kind in ipairs({"player","unknown","truce","ally","crew","relief","self"}) do
    local S,w,m,p,q,id=session()
    assert(m.pair(p,q))
    if kind=="truce" or kind=="ally" then m.peace(p) end
    if kind=="ally" then p.grudge=0 m.peace(p) end
    if kind=="crew" then w.crew={p} S.hired(p) end
    if kind=="relief" then w.bases[1].owner=C.player w.bases[1].head=p end
    local killer=if kind=="self" then {uid=q.uid,name=q.name,owner=id} else nil
    m.death(q,kind~="unknown" and kind~="self",1,killer)
    if kind=="player" then
        assert(S.grievanceAt(p.uid)==w.t and S.rivalRead(p.uid).tag=="Revenge")
        m.peace(p)
    elseif kind=="unknown" or kind=="self" then assert(not B.recall(w,p.uid))
    elseif kind=="truce" then assert(S.peaceful(p.uid)=="Truce")
    elseif kind=="ally" then assert(S.peaceful(p.uid)=="Ally") end
    assert(not S.grievanceAt(p.uid) and not S.hostile(p.uid),kind)
end
print("PASS player, unknown, suicide, active truce, alliance and crew")
do
    local S,w,m,p,q,id,i=session()
    A.bind(w,{})
    local b=w.bases[i]
    m.pair(p,q)
    m.death(q,false,1,{uid=b.head.uid,name=b.head.name,owner=b.owner})
    local r=B.recall(w,p.uid)
    assert(r and not r.killer and B.greeting(r):find(b.head.name,1,true))
    assert(S.findLead(w,id,p.uid,r)~=i)
    print("PASS legacy contact remembers names without guessing a map marker")
end
do
    local S,w,m,p,q,id=session()
    local function actor(h,v)
        return {h=h,identity=v,owner=id,role="guard",lastState="Seen"}
    end
    local a,b=actor(1,p),actor(2,q)
    local s={i=1,roster={a,b}}
    local range=15
    local function see(v)
        B.post(C,S,w,s,v,m,function(h) return h*range,0,0 end,function() return false end)
    end
    see(a) see(b)
    assert(not s.linked)
    range=4
    s.battle=true see(a) see(b)
    s.battle=nil a.staff=true see(a)
    assert(not s.linked)
    a.staff=nil see(a)
    assert(s.linked and m.view(q.uid).bond:find(p.name,1,true))
    print("PASS only nearby returning roster members on quiet duty form a new friendship")
end
do
    local S,w,m,p,q,id,i,storage=session()
    assert(m.pair(p,q))
    for _=1,52 do assert(m.pair(S.newMember(w,id),S.newMember(w,id))) end
    assert(#w.links==96 and not m.view(p.uid),"hot record was not displaced")
    S.stillHere=function() return false end
    assert(S.companion(1,p)==q.uid)
    m.death(q,true,1)
    assert(S.grievanceAt(p.uid)==w.t and #w.links==96)
    assert(not B.partner(w,p.uid))
    m=reload(S,w,storage)
    assert(B.recall(w,p.uid).uid==q.uid)
    assert(not S.hostile(p.uid),"history alone reintroduced hostility")
    local _,another=session()
    assert(not B.recall(another,p.uid),"campaign cross-talk")
    print("PASS 106 real contacts, quiet reunion, player attribution and campaign isolation")
end
for _,mine in ipairs({true,false}) do
    local S,w,m,p,q,id=session()
    m.pair(p,q)
    p.grudge=0
    m.aid(p,"rescue",id)
    assert(w.life.favors[1]==p.uid)
    m.death(q,mine,1)
    w.world+=3*86400
    if mine then
        assert(not w.life.favors and not S.warning(id,C.player,1))
        m.aid(p,"aid",id)
        assert(not w.life.favors,"reopened a canceled favor")
    else
        assert(S.warning(id,C.player,1)==p.name and not S.warning(id,C.player,1))
    end
end
print("PASS personal grievance cancels a pending favor, unrelated casualty preserves it once")
do
    -- Exercise the bundled People path, including the native source-of-death
    -- boundary, a real serialized campaign, and the released map-tip function.
    local systems,world,cfg,_,_,Mail=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
    local X=require("../release/Perpetuity/scripts/lib/inperpetuity_extended")
    local people=require("../release/Perpetuity/scripts/lib/inperpetuity_people").people
    local V=require("../src/vault")
    local db={native=true,slot="sandbox",data={}}
    function db.get(k) if db.data[k] then return V.decode(db.data[k]) end end
    function db.set(k,v) db.data[k]=V.encode(v) return true end
    local S=systems(world,cfg)
    local w=S.new(611)
    X.archive.bind(w,db)
    local id=w.bases[1].owner
    local i
    for n,b in ipairs(w.bases) do
        if b.owner~=id and b.owner~=world.player and w.families[b.owner] and not world.sites[n].retired then i=n break end
    end
    local function no() return false end
    local function yes() return true end
    local function pos(h) return 25+h,1,1 end
    local journal={index={},record=yes,detail=function() return {} end}
    local s={i=1,roster={}}
    local rt={scene=s,lightReports=true,me=7,x=0,y=0,z=0}
    local function call(key)
        if key=="PED::GET_PED_SOURCE_OF_DEATH" then return 3 end
        if key=="ENTITY::GET_ENTITY_MODEL" then return "MODEL" end
        if key=="ENTITY::IS_ENTITY_A_PED" or key=="PED::IS_PED_HUMAN" then return true end
    end
    local P=people(world,S,w,journal,rt,call,yes,no,pos,no,no,{},string.upper,40)
    for n=1,2 do
        local p=S.newMember(w,id)
        S.contact(w,1,p)
        s.roster[n]={h=n,owner=id,role="guard",identity=p,postModel="MODEL"}
        P.site(s,s.roster[n],false,false)
    end
    local victim=s.roster[1].identity
    local survivor=s.roster[2].identity
    local rival=w.bases[i]
    assert(s.linked and P.memory.view(survivor.uid).bond)
    s.roster[3]={h=3,owner=rival.owner,identity=rival.head,postModel="MODEL",role="raider"}
    P.site(s,s.roster[1],true,false)
    assert(X.archive.save(w))
    X.archive.saved(w)
    w=V.decode(V.encode(Mail.storage(w)))
    Mail.restore(w)
    X.archive.bind(w,db)
    rt.scene=nil
    P=people(world,S,w,journal,rt,call,yes,no,pos,no,no,{},string.upper,40)
    local r=X.bonds.recall(w,survivor.uid)
    assert(r and r.uid==victim.uid and r.killer==rival.head.uid and not S.grievanceAt(survivor.uid))
    assert(X.archive.contacts(w,survivor.uid,0,1)[1].text:find(rival.head.name,1,true))
    w.rng=100
    local site,body=S.question(w,survivor,id,"Member","locate",100,{},r)
    assert(site==i and body:find(victim.name,1,true) and S.informed(w,i))
    print("PASS bundled People, native kill source, campaign codec, relationship history and earned map intel")
end
