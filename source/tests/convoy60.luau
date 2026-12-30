-- Synthetic VISE queue and population. Exercise the real drive-by parking
-- service, convoy director, travel clock and cancellation code together.
local T=require("../src/transit")
local parking=require("../src/driveby").parking
local zero=string.rep("\0",16)
local function id(n) return string.format("%016d",n) end
local function fixture()
    local C={player="Crew",sites={{x=0,y=0,z=1,label="Origin"},{x=1800,y=0,z=1,label="Destination"}},
        groups={M7={label="Rivals",models={"officer","driver","passenger"}}}}
    local a={site=2,ends=180,defeated=0,attacker="M7"}
    local w={war=a,bases={{owner="M7",head={}},{owner="Crew",head={}}},t=0}
    T.depart(C,w)
    w.t=40.5
    local r={me=id(1),x=900,y=0,z=1,words={[7]="Incoming",[8]="Loss at ",[9]=" attacking "},
        asyncCandidates=function() return {} end}
    local m={a=a,w=w,r=r,events=0,drives=0,exits=0,shots=0,released=0,deleted=0,models=0,
        sets=0,actors={},cars={},vis=0,queue={},entities={[r.me]=r},road=true,clear=true}
    local e,actors,cars=m.entities,m.actors,m.cars
    local c={C=C,w=w,rt=r,parking=parking,dt=.1,S={enabled=function(_,key) return key~="drive" or not m.disabled end},
        vise={native={resolve=function() return true end}}}
    m.c=c
    c.pos=function(h)
        local p=assert(e[h],"position used after disposal")
        if p.car then p=assert(e[p.car]) end
        return p.x,p.y,p.z
    end
    c.exists=function(h) return e[h]~=nil end
    c.dead=function(h) return e[h].dead==true end
    c.hit=function(h) return e[h].hit==true end
    c.notify=function(name) if name=="Interception" then m.events+=1 end end
    local function dir()
        local d={owned={}}
        function d:tick() end
        function d:pending_count() return 0 end
        function d:untrack(h) self.owned[h]=nil end
        function d:spawn_async(p,done)
            local h=id(#actors+10)
            table.insert(actors,h)
            e[h]=p self.owned[h]=true
            done(h)
        end
        return d
    end
    r.cleanupCast=function(d)
        for h in pairs(d.owned) do
            assert(h~=r.me and not e[h].reused)
            local p=e[h]
            if p.car then e[p.car].seats[p.seat]=nil end
            e[h]=nil
        end
    end
    c.NPC={Director={new=dir},set_ambient_wander=function() end,
        set_combat_target=function(h,to)
            assert(h~=r.me and to==r.me and not e[h].car and not e[h].reused)
            m.shots+=1
        end}
    c.call=function(n,s,h,x,y,z,a1,a2)
        local p=e[h]
        if n=="MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD" then
            buffer.writef32(z,0,1) buffer.writef32(a1,8,1) return true
        elseif n=="PATH::IS_POINT_ON_ROAD" then return m.road and math.abs(x)<6
        elseif n=="INTERIOR::GET_INTERIOR_AT_COORDS" then return 0
        elseif n=="VEHICLE::GET_CLOSEST_VEHICLE" then return if m.blocked and z>=7 then id(9) else zero
        elseif n=="PED::GET_CLOSEST_PED" then return false
        elseif n=="STREAMING::REQUEST_MODEL" then m.models+=1
        elseif n=="STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED" then m.models-=1
        elseif n=="STREAMING::HAS_MODEL_LOADED" then return true
        elseif n=="VEHICLE::GET_VEHICLE_MODEL_NUMBER_OF_SEATS" then return 4
        elseif n=="ITEMSETS::CREATE_ITEMSET" then m.sets+=1 return 18
        elseif n=="ENTITY::_GET_ENTITIES_NEAR_POINT" or n=="ITEMSETS::GET_ITEMSET_SIZE" then return #cars
        elseif n=="ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET" then return h+1
        elseif n=="MISC::_GET_VEHICLE_FROM_INDEXED_ITEM" then return cars[h]
        elseif n=="ITEMSETS::DESTROY_ITEMSET" then m.sets-=1
        elseif n=="VISE::_CREATE_VEHICLE" then
            if m.failRear and #cars==1 then return -1 end
            assert(s=="u64,v3,f32->i32" and m.sets==0)
            table.insert(m.queue,{model=h,x=x,y=y,z=z-.5,angle=a1,speed=0,seats={}})
            return 1
        elseif n=="ENTITY::GET_ENTITY_MODEL" then return p.model
        elseif n=="ENTITY::GET_ENTITY_HEADING" then return p.angle
        elseif n=="ENTITY::GET_ENTITY_SPEED" then return p.speed
        elseif n=="VEHICLE::GET_VEHICLE_MAX_NUMBER_OF_PASSENGERS" then return 3
        elseif n=="VEHICLE::GET_PED_IN_VEHICLE_SEAT" then return p.seats[x] or zero
        elseif n=="VEHICLE::IS_VEHICLE_SEAT_FREE" then return p.seats[x]==nil
        elseif n=="PED::IS_PED_A_PLAYER" then return h==r.me
        elseif n=="PED::IS_PED_INCAPACITATED" then return p.down==true
        elseif n=="PED::IS_PED_IN_ANY_VEHICLE" then return p.car~=nil
        elseif n=="PED::SET_PED_INTO_VEHICLE" then
            assert(h~=r.me and x~=r.car and not e[x].seats[y])
            if not m.noSeat then e[x].seats[y]=h p.car=x p.seat=y end
        elseif n=="ENTITY::SET_ENTITY_VISIBLE" then m.vis+=1
        elseif n=="TASK::_TASK_VEHICLE_DRIVE_TO_COORD_2" then
            assert(h~=r.car and p.seats[-1] and p.seats[0] and x>p.x)
            assert(s=="h,v3,f32,i32,i32,f32,f32->" and a1>0)
            m.drives+=1 p.speed=a1 p.destination=x
        elseif n=="ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY" then return true
        elseif n=="TASK::TASK_LEAVE_ANY_VEHICLE" then
            assert(p.car and p.car~=r.car and e[p.car].speed<=2)
            e[p.car].seats[p.seat]=nil p.x,p.y,p.z=c.pos(h) p.car=nil m.exits+=1
        elseif n=="ENTITY::DELETE_ENTITY" or n=="ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED" then
            local car=buffer.readstring(h,0,16)
            assert(e[car] and not e[car].released)
            if n=="ENTITY::DELETE_ENTITY" then
                assert(car~=r.car and not next(e[car].seats))
                m.deleted+=1
                table.remove(cars,table.find(cars,car)) e[car]=nil
            else e[car].released=true m.released+=1 end
        elseif n~="ENTITY::SET_ENTITY_AS_MISSION_ENTITY" and n~="PED::SET_PED_FLEE_ATTRIBUTES"
            and n~="ENTITY::SET_ENTITY_ALPHA" and n~="VEHICLE::SET_VEHICLE_ENGINE_ON"
            and n~="PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS" then error(n) end
    end
    local map={approach=function(_,x) m.pin=x end}
    local function yes() return true end
    function m.step()
        w.t+=c.dt
        if #m.queue>0 and not m.delay then
            local h=id(100+#cars)
            e[h]=table.remove(m.queue,1) table.insert(cars,h)
        end
        T.sweep(c)
        return T.watch(c,map,function(x,y,z) return {x=x,y=y,z=z} end,
            yes,function() end,m.clear,yes,yes)
    end
    function m.start()
        for _=1,35 do if a.scouted then break end m.step() end
        assert(a.scouted and #cars==2 and #actors==4 and m.vis==4 and m.drives==2)
        assert(e[cars[1]].x-e[cars[2]].x==14 and e[cars[1]].destination==e[cars[2]].destination)
    end
    function m.finish()
        m.clear=false
        for _=1,35 do m.step() end
        assert(m.models==0 and m.sets==0 and not r.scouts and not r.convoyFront and not r.convoyRear)
    end
    return m
end

do
    local m=fixture()
    m.start()
    for _,h in ipairs(m.cars) do m.entities[h].x+=32 end
    m.w.bases[2].owner="Kolt"
    m.step()
    assert(m.drives==4 and m.pin==m.entities[m.cars[1]].x)
    m.entities[m.cars[2]].hit=true
    m.step() m.step()
    assert(m.exits==4 and m.shots==4 and m.a.defeated==0)
    m.entities[m.actors[1]].down=true
    for _=1,5 do m.step() end
    assert(m.a.defeated==0)
    m.entities[m.actors[1]].down=false
    m.entities[m.actors[2]].down=true
    for _=1,15 do m.step() end
    assert(m.a.defeated==1)
    for _,h in ipairs(m.actors) do m.entities[h].dead=true end
    m.step() m.step()
    assert(m.events==4 and m.a.defeated==4 and not m.r.scouts and #m.actors==4)
    m.finish()
    assert(m.released==2 and m.deleted==0 and m.a.arrival==81 and m.a.ends==180)
end
print("PASS two queued cars, four seats, route extension, interception, dismount and once-only losses")

do
    local m=fixture()
    m.start()
    m.r.car=m.cars[1]
    local old=m.entities[m.actors[2]]
    old.model="other" old.reused=true
    m.step()
    -- A campaign can reload with the scouted flag but no live handles.
    m.w.war=table.clone(m.a)
    m.step() m.step()
    assert(not m.r.scouts and #m.actors==4 and #m.cars==2 and m.a.defeated==0)
    m.finish()
    assert(m.released==2 and m.deleted==0 and m.entities[m.r.car])
end
for _,issue in ipairs({"noSeat","failRear","disabled","blocked","road"}) do
    local m=fixture()
    m[issue]=issue~="road"
    for _=1,55 do m.step() end
    assert(m.drives==0 and m.a.defeated==0 and m.a.scouted and m.r.scouts and not m.r.scouts.convoy,issue)
    m.finish()
end
do
    local m=fixture()
    m.delay=true
    for _=1,5 do m.step() end
    assert(#m.queue==1)
    m.clear=false m.step()
    m.delay=false
    m.finish()
    assert(m.deleted==1 and not m.a.scouted)
end
print("PASS hijack safety, recycled ped, reload, unavailable road, blocked lane, partial setup, foot fallback and delayed car")

do
    local m=fixture()
    m.r.x=600
    for _=1,12 do m.step() end
    assert(not m.r.scouts and #m.cars==0 and #m.actors==0 and m.a.defeated==0)
    m.r.x=920
    m.start()
    m.w.t=m.a.arrival
    m.step()
    assert(not m.r.scouts and not T.moving(m.w) and m.released==2 and m.a.defeated==0)
end
do
    local C=require("../src/catalog")
    local i=2 -- Six attackers, three initial posts.
    local site=C.sites[i]
    local war={site=i,attacker="M7",defeated=4,lost=0,ends=240}
    local w={t=10,war=war,bases={[i]={head={}}}}
    local s={i=i,center=site,since=0,raiders=0,owner=site.owner,roster={}}
    local rt={actors={{role="head"},{role="guard"},{role="guard"}},focus=1,dirtyAt=1e6}
    local function fail() error("released an extra fighter before the wave clock") end
    local tick=require("../src/raid")(C,{Director={new=function() return {} end}},rt,fail,fail,fail,fail,function() end,fail)
    tick(w,s,war,.1,3)
    assert(war.wave==6 and war.released==3 and war.nextPush>w.t and s.priorLosses==4)
    w.t+=6
    tick(w,s,war,.1,3)
    assert(war.released==3 and war.defeated==4)
end
print("PASS remote route, timed arrival and prior losses exceeding the opening group")

-- Travel in the synthetic lane with an actual campaign boss. Keep the real
-- rank, gear model, injury reports, journal, funds, and succession machinery.
local Systems,World,cfg,_,_,Mail=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
local lib=require("../release/Perpetuity/scripts/lib/inperpetuity_people")
local Journal=require("../src/history")
local function escort()
    local m=fixture()
    local w,a,r,c=m.w,m.a,m.r,m.c
    local S=Systems(World,cfg)
    for k,value in pairs(S.new(126)) do w[k]=value end
    local i=S.command(w,a.attacker)[1]
    local target=S.command(w,"S4S")[1]
    local p=w.bases[i].head
    assert(S.rank(w,i)=="Boss" and i~=target)
    p.look=World.women.M7[1]:upper() p.female=true
    a.origin,a.site,a.uid=i,target,w.bases[target].head.uid
    a.departed=(-(p.uid+target)%4)/10
    a.arrival=a.departed+81 w.t=a.departed+40.5
    w.options={nameRange=60}
    c.C=table.clone(World) c.C.sites=table.clone(World.sites)
    c.C.sites[i]={x=0,y=0,z=1,label="Origin"}
    c.C.sites[target]={x=1800,y=0,z=1,label="Destination"}
    local j=Journal.new({get=function() end})
    S.bindNames(w,j)
    r.actors={} r.lightReports=true
    local function native(n,s,h,...)
        if n=="ENTITY::GET_ENTITY_MODEL" then return m.entities[h].model end
        if n=="ENTITY::IS_ENTITY_A_PED" or n=="PED::IS_PED_HUMAN" or n=="ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY" then return true end
        if n=="PED::IS_PED_INCAPACITATED" then return m.entities[h].down or false end
        if n=="PED::GET_PED_SOURCE_OF_DEATH" then return m.killer or r.me end
        return false
    end
    c.S,c.journal,c.people=S,j,lib.people(World,S,w,j,r,native,c.exists,c.dead,c.pos,c.hit,
        function() return m.actors[4] end,{},string.upper,150,{})
    m.boss,m.i=p,i
    return m
end
do
    local m=escort()
    local a,w,c,p=m.a,m.w,m.c,m.boss
    local S,j=c.S,c.journal
    local rng,serial=w.rng,w.serial
    m.start()
    assert(a.bossUid==p.uid and T.away(w,m.i) and S.stillHere(p.uid) and S.valid(w))
    local sites=require("../src/siteview")
    local info=sites.card(w,{scene={i=m.i,owner=a.attacker,center=World.sites[m.i]},actors={}},World,S,cfg,2,tostring)
    local map={kind=function() return "Operation" end,timing=function() end}
    local op=sites.operation(w,World,S,map,m.r,m.i,function() return 55 end,tostring)
    assert(info.status=="Leader in convoy" and op.status==info.status)
    assert(not j:lookup(p.uid) and w.rng==rng and w.serial==serial)
    local h=m.actors[4]
    local actor=m.r.scouts.boss
    assert(actor.h==h and actor.identity==p and actor.car.car==m.cars[2] and actor.seat==0)
    assert(m.entities[h].model:upper()==p.look)
    c.people.sight(h,c.pos(h))
    c.people.scan(false)
    assert(not c.people.transient[h] and w.serial==serial)
    local row=assert(j:lookup(p.uid))
    assert(row.name==p.name and row.role=="Boss" and row.site==m.i and row.status=="Seen")
    m.entities[m.cars[2]].x=m.r.x-15
    m.step()
    local tag=assert(c.people.tags(nil,false))[1]
    assert(tag.uid==p.uid and tag.name==p.name and tag.info:find("Boss"))
    local saved=Mail.storage(w)
    Mail.restore(saved)
    assert(T.away(saved,m.i) and S.valid(saved))
    saved.job={site=m.i,uid=p.uid,owner=a.attacker,name=p.name,active=true,outing=true}
    S.sighting(saved,0,0,0)
    assert(not saved.event)
    saved.t=saved.war.arrival
    assert(not T.away(saved,m.i))
    S.sighting(saved,0,0,0)
    assert(saved.event and saved.event.person==p.uid)
    local f=w.families[a.attacker]
    local balance,loss=f.funds,f.loss
    m.entities[h].down=true
    for _=1,15 do m.step() end
    assert(a.defeated==1 and w.bases[m.i].head==p and f.loss==loss)
    m.entities[h].dead=true
    m.step() m.step()
    c.people.sight(h,c.pos(h))
    assert(w.war==a and not T.away(w,m.i) and w.bases[m.i].head.due and S.valid(w))
    assert(a.defeated==1 and m.events==1 and f.funds==balance-120 and f.loss==loss+1)
    assert(j:lookup(p.uid).status=="Dead" and j:lookup(p.uid).role=="Boss" and not c.people.transient[h])
    m.finish()
    assert(a.defeated==1 and f.loss==loss+1)
end
print("PASS real boss, seat, likeness, sighting, one identity, travel across reload, incapacitation, one loss and succession")
do
    local m=escort()
    m.start()
    m.killer=m.actors[4]
    assert(m.c.people.defeat(m.r.me)==m.boss.uid and m.boss.wins==1 and m.w.bases[m.i].head==m.boss)
    m.finish()
end
for _,why in ipairs({"ordinary","pending","tasks","contract","busy","other","rank","vacancy","stale","occupied"}) do
    local m=escort()
    local a,w,p=m.a,m.w,m.boss
    if why=="ordinary" then a.departed+=.1
    elseif why=="pending" then p.rankAt=300 p.oldRank="Captain"
    elseif why=="tasks" then w.bases[m.i].tasks="1/2"
    elseif why=="contract" then w.job={uid=p.uid,site=m.i}
    elseif why=="busy" then m.c.S.stillHere=function() return true end
    elseif why=="other" then w.bases[m.i].owner="Kolt"
    elseif why=="rank" then m.c.S.rank=function() return "Captain" end
    elseif why=="vacancy" then p.due=300
    elseif why=="stale" then a.uid+=1
    else w.bases[m.i].vacantUntil=200 end
    m.start()
    assert(not m.r.scouts.boss and not a.bossUid and not T.away(w,m.i),why)
    assert(m.entities[m.actors[4]].model==World.groups.M7.models[3])
    m.finish()
end
do
    local m=escort()
    m.noSeat=true
    for _=1,52 do m.step() end
    assert(m.a.scouted and not m.a.bossUid and not m.c.journal:lookup(m.boss.uid))
    m.finish()
end
do
    local m=escort()
    m.start()
    local q=m.w.bases[m.i]
    q.head=m.c.S.identity(m.w,q.owner)
    local replacement=q.head
    m.entities[m.actors[4]].dead=true
    m.step()
    assert(not T.away(m.w,m.i) and q.head==replacement and not q.head.due and not m.c.journal:lookup(m.boss.uid))
    m.finish()
end
print("PASS ordinary convoy odds, obligations, missing or replaced officers, late seating failure and no false succession")
