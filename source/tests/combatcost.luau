-- Live claim, multi-raider obstruction and a rotating 24-person crowd.
-- Count bridge crossings rather than substituting mock wall time for game time.
local A=require("../src/assault")
local mode=...
local w={t=0}
local s={i=3,owner="M7",center={x=0,y=0,z=0},roster={},battle="Crew",engaged=true}
local rt={actors={},x=0,y=0,z=0,me="me"}
local cl={guards={}}
local function add(id,x,y,z,role)
    local p={h=string.format("%016d",id),identity={uid=id},x=x,y=y,z=z,role=role,owner=if role=="raider" then "Crew" else s.owner}
    table.insert(rt.actors,p) s.roster[p.h]=p
    if p.owner==s.owner then table.insert(cl.guards,{uid=id}) end
    return p
end
local head=add(1,30,0,0,"head")
local other=add(2,33,8,0,"guard")
for i=1,8 do add(2+i,1,0,0,"raider") end
local function pos(h)
    local a=s.roster[h]
    if a then return a.x,a.y,a.z end
    return 12,0,0
end
local doors,doorPos,interiors,pools,items,moves,peak=0,0,0,0,0,0,0
local blocked,room=true,12
local function call(name,sig,h,d,t,gap)
    if name=="VISE::_DOOR_FIND_NEAREST" then doors+=1 return "0x1111111111111111" end
    if name=="VISE::_DOOR_GET_POS" then doorPos+=1 return true,30,0,0 end
    if name=="VISE::_POOL_SNAPSHOT" then pools+=1 return 300 end
    if name=="VISE::_POOL_SNAPSHOT_AT" then items+=1 return rt.me end
    if name=="INTERIOR::GET_INTERIOR_FROM_ENTITY" then interiors+=1 return room end
    if name=="ENTITY::GET_ENTITY_MODEL" then return "M" end
    if name=="ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY" then return not blocked end
    if name=="TASK::TASK_GO_TO_ENTITY" then
        assert(s.roster[h].role=="raider" and s.roster[d].owner==s.owner)
        if room>0 then assert(t==7000 and gap==1.25,"do not stop outside an interior") end
        moves+=1
    end
    return false
end
local function no() return false end
local function yes() return true end
local function none() end
local cfg={countIncapacitated=true}
local index={}
for i=1,24 do index[i]=string.format("%016d",100+i) end
local examined={}
local expanded=0
rt.candidates=function(x,y,z,r,start,limit)
    if start==nil then expanded+=#index return index end
    local result={}
    for i=1,limit do result[i]=index[(start+i-1)%#index+1] end
    expanded+=limit
    return result,(start+limit)%#index,#index
end
rt.asyncCandidates=rt.candidates
local function visit(h) examined[h]=true return nil end
local function visible(name,sig,h,...)
    if name=="PED::IS_PED_HUMAN" then return true end
    return call(name,sig,h,...)
end
for i=0,599 do
    w.t=i/60
    local before=doors
    A.survey(w,s,rt,call,pos,cl,cfg)
    A.advance(w,s,rt,call,pos,none)
    A.discover(w,s,rt,visible,yes,no,pos,nil,visit,none,62)
    peak=math.max(peak,doors-before)
end
assert(s.where=="Defender E 30 m / inside" and moves>=8 and not s.unconfirmed)
for _,h in ipairs(index) do assert(examined[h],"missed nearby candidate") end
print("10 s / 600 ticks, eight blocked raiders and two defenders", "door scans",doors,"peak/tick",peak,"door positions",doorPos,"interior reads",interiors,"pool snapshots",pools,"pool entries",items,"candidates expanded",expanded,"pursuits",moves)
if mode~="baseline" then
    assert(doors==0 and doorPos==0 and interiors<=20,"unbounded landmark queries")
    assert(pools==3 and items==30,"recovery sweep exceeded the sparse backstop budget")
    assert(expanded<=27*16,"crowd page was fully expanded")
end
room=0
w.t+=1
A.survey(w,s,rt,call,pos,cl,cfg)
if mode~="baseline" then assert(s.where=="Defender E 30 m") end
local inside=interiors
head.z=-4 w.t+=1
A.survey(w,s,rt,call,pos,cl,cfg)
assert(s.where=="Defender E 30 m / below")
head.z=4 w.t+=1
A.survey(w,s,rt,call,pos,cl,cfg)
assert(s.where=="Defender E 30 m / above")
if mode~="baseline" then assert(interiors==inside,"known floor does not need a native") end
head.unknown=true other.unknown=true w.t+=if mode=="baseline" then 1 else .05
A.survey(w,s,rt,call,pos,cl,cfg)
assert(s.unconfirmed==2 and s.where:find("Last seen"))
-- Unavailable or overloaded population index still gets bounded recovery.
rt.candidates=function()return nil end
local prior=pools
w.t+=3
A.discover(w,s,rt,visible,yes,no,pos,nil,visit,none,62)
assert(pools==prior+1)
w.t+=.45
A.discover(w,s,rt,visible,yes,no,pos,nil,visit,none,62)
assert(pools==prior+1)
print("PASS defender hints, repeated pursuit, local discovery, fallback and cooldown")

-- A positive local lookup is not proof that everyone was returned.
-- This post is around a corner. Only the wider recovery sweep sees it.
local hidden=string.rep("h",16)
local g={owner="M7",h=hidden,role="guard",identity={uid=99}}
local lone={i=s.i,owner=g.owner,engaged=true,unseen=true,roster={},center=s.center}
local sparse={actors={},x=0,y=0,z=0,me=rt.me,candidates=function()return {},0,0 end}
local function missing(name,sig,...)
    if name=="VISE::_POOL_SNAPSHOT" then return 1 end
    if name=="VISE::_POOL_SNAPSHOT_AT" then return hidden end
    return visible(name,sig,...)
end
local function found(_,h,owner)
    assert(h==hidden and owner=="M7")
    sparse.actors[1]=g lone.roster[h]=g
end
local function lookup(h) assert(h==hidden) return "M7" end
local function west(h) assert(h==hidden) return -11,0,0 end
w.t+=3
A.discover(w,lone,sparse,missing,yes,no,west,nil,lookup,found,62)
A.survey(w,lone,sparse,missing,west,nil,cfg)
assert(lone.where=="Defender W 11 m" and #sparse.actors==1)
local frozen={guards={{uid=99}}}
w.t+=1
A.survey(w,lone,sparse,missing,none,frozen,cfg)
assert(lone.unconfirmed==1 and lone.where=="Last seen W 11 m")
-- Do not promote a different survivor to the last missing UID.
g.down=true
sparse.actors[2]={owner=g.owner,h="someone else",role="guard",identity={uid=222}}
w.t+=1
A.survey(w,lone,sparse,missing,none,frozen,cfg)
assert(lone.unconfirmed==1 and lone.where=="Last seen W 11 m")
local again={owner=g.owner,h="verified",role="guard",identity=g.identity}
sparse.actors[3]=again
w.t+=1
A.survey(w,lone,sparse,missing,function(h) assert(h==again.h) return 0,14,5 end,frozen,cfg)
assert(not lone.unconfirmed and lone.where=="Defender N 14 m / above")
print("PASS incomplete local index, verified final defender, signal loss and precise reacquisition")

-- A partial population index may only return the guard we already know.
-- Unregistered defenders are still discoverable with two prone posts around.
local known={owner=g.owner,h="known",role="guard",identity={uid=7}}
for _,kind in ipairs({"empty","partial","unsupported"}) do
    local world={t=0}
    local scene={i=s.i,owner=g.owner,engaged=true,roster={known=known},center=s.center}
    local residents={known,{role="guard",prone=true},{role="guard",prone=true}}
    local state={actors=residents,x=0,y=0,z=0,me=rt.me,candidates=function()
        if kind=="empty" then return {},0,0 elseif kind=="partial" then return {"known"},0,1 end
        return nil
    end}
    local seen=0
    local function accept(_,h)
        assert(h==hidden)
        seen+=1
        scene.roster[h]=g table.insert(residents,g)
    end
    for j=1,10 do
        A.discover(world,scene,state,missing,yes,no,west,function() return "known" end,lookup,accept,62)
        world.t+=.4
    end
    assert(seen==1,"failed to discover unregistered defender in "..kind.." crowd")
end
-- In groups of 21 the old stride visited the same eight center slots forever.
-- Disable the snapshot API entirely so the center sweep must reach slot 21.
for _,paged in ipairs({true,false}) do
    local world={t=0}
    local scene={i=s.i,owner=g.owner,engaged=true,roster={known=known},center=s.center}
    local pool=table.create(21,"known")
    pool[21]=hidden
    local state={actors={known},x=-50,y=0,z=0,me=rt.me,candidates=function(x,y,_,_,off,n)
        if x~=0 or y~=0 then return {},0,0 end
        if not paged then return pool end
        local rows={}
        for j=1,n do rows[j]=pool[(off+j-1)%21+1] end
        return rows,(off+n)%21,21
    end}
    local function pop(name,sig,...)
        if name=="VISE::_POOL_SNAPSHOT" then return nil end
        return visible(name,sig,...)
    end
    local function accept(_,h)
        scene.roster[h]=g table.insert(state.actors,g)
    end
    for j=1,11 do
        A.discover(world,scene,state,pop,yes,no,west,nil,lookup,accept,62)
        world.t+=.4
    end
    assert(scene.roster[hidden]==g,"center page starved slot 21")
end
print("PASS incomplete index, prone posts, hidden slot 21 with and without paging")
