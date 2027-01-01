-- Use the packaged director with deterministic terrain. Deliberately block
-- every candidate, then allow only the last approach and check the cursor.
local P=require("../release/Perpetuity/scripts/lib/inperpetuity_people")
local C=require("../src/catalog")
local function yes() return true end
local function no() return false end
local function nop() end
local function coords(name,_,h)
    assert(name=="ENTITY::GET_ENTITY_COORDS")
    return h.x,h.y,h.z
end
do
    local center=C.sites[38]
    local rt={actors={{h=center,role="guard"}},x=-20000,y=10000}
    local calls,accept,goal=0,nil,nil
    local function ground(x,y,z)
        calls+=1
        if calls==accept then return {x=x,y=y,z=z} end
        if goal and (x-goal.x)^2+(y-goal.y)^2<.001 then
            return {x=x+3.8,y=y,z=z}
        end
    end
    local D=P.deployment(rt,ground,coords,yes)
    local function run(home,kind,max,lead)
        calls=0
        local s={i=38,center=center}
        local k=D.plan(s)[home].next
        local p,more
        for tick=1,8 do
            local n=calls
            p,more=D.pick(s,home,kind,lead,tick)
            assert(calls-n<=4 and D.plan(s)[home].next==k,"probe burst or unconfirmed lane rotation")
            if not more then break end
            assert(not p and n+4==calls and not s.exterior and not s.entryBlocked)
            local before=calls
            local extra,pending=D.pick(s,true,"kennel",nil,tick)
            assert(not extra and pending and before==calls,"kennel exceeded shared site budget")
        end
        assert(not more and calls==max,"lost or repeated a candidate")
        return p,s
    end
    assert(not run(false,nil,24))
    assert(not run(true,"kennel",18))
    assert(not run(true,"escort",12,center))
    local _,block=run(true,"officer",18)
    assert(block.exterior,"exterior unlocked too late")
    -- Interleaved officer and attack searches retain separate progress.
    local interleaved={i=38,center=center}
    calls=0
    local nextLeader,nextWave=true,true
    for tick=1,11 do
        local n=calls
        if tick%2==1 and nextLeader then
            _,nextLeader=D.pick(interleaved,true,"officer",nil,tick)
        end
        if nextWave then _,nextWave=D.pick(interleaved,false,nil,nil,tick) end
        assert(calls-n<=4)
    end
    assert(calls==42 and not nextLeader and not nextWave and interleaved.searchLanes==2,"lost search progress")
    accept=24
    local p,s=run(false,nil,24)
    assert(p and not p.home)
    D.accept(s,p,41)
    assert(D.plan(s)[false].next==p.lane%3+1)
    -- A navmesh snap can rescue an initially occupied anchor. Keep it
    -- available once all clear approaches have been exhausted.
    local lane=D.plan(s)[false][D.plan(s)[false].next]
    goal=lane accept=nil calls=0
    s={i=38,center=center,positions={{x=lane.x,y=lane.y,home=false}}}
    local found
    for i=1,15 do
        local n=calls
        local spot,more=D.pick(s,false,nil,nil,i)
        assert(calls-n<=4)
        if spot then found=spot break end
        assert(more,"snap fallback missing")
    end
    assert(found and math.abs(found.x-lane.x-3.8)<.001)
    print("PASS shared four-probe cap, blocked searches, late success, safe fallback and lane rotation")
end

-- Multiple pending post swaps can share a tick. GET_CLOSEST_PED ignores
-- the scripted posts here, and the first one's occupant never appears.
do
    local model=C.groups.Crew.models[3]
    local group,nearest,batches,issued={},0,0,{}
    local function native(name,_,h,b)
        if name=="ENTITY::GET_ENTITY_MODEL" then return model end
        if name=="ENTITY::IS_ENTITY_A_MISSION_ENTITY" or name=="PED::IS_PED_A_PLAYER" or name=="PED::_IS_PED_A_COP" then return false end
        if name=="PED::GET_PED_RELATIONSHIP_GROUP_HASH" then return if h=="P" then 777 else group[h] end
        if name=="PED::SET_PED_RELATIONSHIP_GROUP_HASH" then group[h]=b end
    end
    local w={t=0,bases={[4]={owner=C.player}}}
    local rt={me="P",x=0,y=0,z=0,actors={}}
    local function closest() nearest+=1 end
    rt.candidates=function(x)
        batches+=1
        issued[x]=true
        return if x==40 then {x} else {}
    end
    local L=P.localSpawns(C,{[model]=true},native,yes,no,function(h) return h,20,0 end,closest,string.upper,nop)
    for x=10,40,10 do
        group[x]=0x35ABD691
        assert(L.swap(w,{x=x,y=20,z=0},4,{owner="S4S",slot=3})==model)
    end
    for i=1,60 do
        local before=batches
        w.t=i/60
        L.update(w,rt)
        assert(batches-before<=1)
        if i==8 then
            assert(issued[10] and issued[20] and issued[30] and issued[40] and group[40]==777,"hidden post starved")
        end
    end
    assert(nearest<=90 and batches<=40 and rt.outside[40].owner==C.player)
    print("PASS four simultaneous exterior requests / nearest, entity batches in 60 ticks",nearest,batches)
end

-- Original-faction placement binding only admits explicitly scripted
-- workers. A crowd of identical passerby observations gets a single check.
do
    local workers=require("../src/workers")
    local roles={}
    for _,owner in ipairs(C.rivals) do
        for _,id in ipairs(C.groups[owner].models) do roles[id:upper()]={owner=owner} end
    end
    for id,owner in pairs(C.members) do roles[id:upper()]={owner=owner} end
    local n,positions,models,wasted=0,0,0,0
    local function nearest() n+=1 return "R" end
    local function read(name)
        if name=="ENTITY::GET_ENTITY_MODEL" then models+=1 return "0XFF" end
    end
    local function point() positions+=1 return 40000,40000,0 end
    local L=P.localSpawns(C,{},read,yes,no,point,nearest,string.upper,nop)
    local rt={actors={},x=0,y=0,z=0,me="P"}
    local samples=0
    for i,site in ipairs(C.sites) do
        if site.retired then continue end
        local s={i=i,owner=site.owner,center=site,roster={}}
        rt.scene=s
        L.posts(s,rt,roles,nop,no)
        local hasWorkers=workers[i] and next(workers[i])
        for tick=1,2 do
            local start=n
            s.postAt=tick
            if s.probePosts then s.probePosts() end
            if not hasWorkers then wasted+=n-start end
            if n>start then samples+=1 end
        end
    end
    assert(samples>0 and wasted==0 and models==samples and positions==samples,"duplicate or unused worker probes")
    print("PASS original posts / nearest, positions, models, unused",n,positions,models,wasted)
end
