-- Synthetic, independent campaigns. Exercise the packaged protection code
-- with separate handles per pedestrian, vehicle, passenger and civilian.
local Systems,C,cfg=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
local Lib=require("../release/Perpetuity/scripts/lib/inperpetuity_people")
local zero=string.rep("\0",16)
local function norm(id) return if type(id)=="string" then id:upper() else "" end
local function fixture()
    local S=Systems(C,cfg)
    local w=S.new(603)
    w.options={nameRange=25}
    local me,car,a,b,foe="player","car","escort A","escort B","visitor"
    local rows,near,orders,seats={}, {}, {},{}
    local calls={scans=0,positions=0,clears=0,direct=0}
    local function npc(h,model)
        rows[h]={label=h,model=model or "0X1122334455667788",x=3,hp=100}
        return rows[h]
    end
    local player=npc(me)
    local vehicle=npc(car)
    vehicle.vehicle=true
    local visitor=npc(foe)
    local function guard(h)
        local model="0X0102030405060708"
        npc(h,model)
        local p=S.identity(w,"Civilian")
        w.crew=w.crew or {}
        table.insert(w.crew,p)
        return {h=h,owner=C.player,identity=p,model=model,post="Bodyguard",crewSite=0}
    end
    local left,right=guard(a),guard(b)
    local rt={me=me,x=0,y=0,z=1,actors={},guard=left,guards={left,right},dirtyAt=math.huge,lightReports=true}
    rt.candidates=function()
        calls.scans+=1
        return near
    end
    S.guard={active=function(uid)
        for _,r in ipairs(rt.guards) do
            if not uid or uid==r.identity.uid then return r.identity.uid end
        end
    end}
    local function exists(h) return rows[h]~=nil and not rows[h].ambiguous end
    local function dead(h) return rows[h].dead==true end
    local function pos(h)
        calls.positions+=1
        local row=rows[h]
        if row then return row.x,0,1 end
    end
    local function hit(h,by) return by~=nil and rows[h].hurt==by end
    local function call(name,sig,h,t,...)
        calls.direct+=1
        local e=rows[h]
        if name=="ENTITY::DOES_ENTITY_EXIST" then
            if e and e.ambiguous then return nil end
            return exists(h)
        end
        if name=="ENTITY::GET_ENTITY_MODEL" then return if not e.unreadable then e.model else nil end
        if name=="ENTITY::GET_ENTITY_HEALTH" then return e.hp end
        if name=="ENTITY::GET_LAST_ENTITY_TO_DAMAGE_ENTITY" then return e.hurt end
        if name=="PED::IS_PED_HUMAN" and e.unclear then return nil end
        if name=="ENTITY::IS_ENTITY_A_PED" or name=="PED::IS_PED_HUMAN" then return not e.vehicle end
        if name=="ENTITY::IS_ENTITY_A_VEHICLE" then return e.vehicle==true end
        if name=="ENTITY::IS_ENTITY_AN_OBJECT" then return false end
        if name=="ENTITY::IS_ENTITY_A_MISSION_ENTITY" then return e.mission==true end
        if name=="ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY" then
            if e.onSight then e.onSight(e) end
            return not rows[t].hidden
        end
        if name=="PED::IS_PED_A_PLAYER" then return h==me end
        if name=="PED::_IS_PED_A_COP" then return e.cop==true end
        if name=="PED::GET_PED_RELATIONSHIP_GROUP_HASH" then return e.group end
        if name=="PED::IS_PED_INCAPACITATED" then return e.down==true end
        if name=="PED::GET_CURRENT_TARGET_FOR_PED" then return e.aim end
        if name=="PED::GET_MELEE_TARGET_FOR_PED" then return e.melee end
        if name=="PED::IS_PED_IN_MELEE_COMBAT" then return e.punching==true end
        if name=="PED::IS_PED_FLEEING" then return e.fleeing==true end
        if name=="PED::IS_PED_SHOOTING" then return e.firing==true end
        if name=="PED::IS_PED_IN_COMBAT" then return e.fighting==t end
        if name=="PED::_IS_PED_TARGETTING_ENTITY" then return e.pointing==t end
        if name=="PED::IS_PED_IN_ANY_VEHICLE" then return e.car~=nil end
        if name=="PED::IS_PED_SITTING_IN_VEHICLE" then return e.car==t end
        if name=="PED::IS_PED_BEING_JACKED" then return e.jacker~=nil end
        if name=="PED::GET_PEDS_JACKER" then return e.jacker end
        if name=="PED::IS_PED_JACKING" then return e.jacking~=nil end
        if name=="PED::GET_JACK_TARGET" then return e.jacking end
        if name=="PLAYER::GET_PLAYER_WANTED_LEVEL" then return player.stars or 0 end
        if name=="VEHICLE::GET_PED_IN_VEHICLE_SEAT" then
            assert(h==car and t>=0,"checked a driver or other vehicle")
            return seats[t] or zero
        end
        if name=="TASK::TASK_VEHICLE_SHOOT_AT_PED" then
            assert(sig=="h,h,f32->" and (h==a or h==b) and t==foe,"unsafe passenger order")
            table.insert(orders,{"passenger",h,t})
        elseif name=="TASK::CLEAR_PED_SECONDARY_TASK" or name=="TASK::CLEAR_PED_TASKS" then
            assert(h==a or h==b,"touched another actor's tasks")
            e.fleeing=false
            calls.clears+=1
        elseif name=="PED::_SET_ENABLE_BUDDY_MODE" then e.buddy=t
        elseif name:find("SET_VEHICLE_ENGINE") or name:find("AMMO") then error("changed vehicle or ammunition") end
    end
    local journal={index={},names={},lookup=function() end, detail=function() end}
    function journal:record(row) self.index[row.uid]=row return false end
    local models={ENEMY={owner="M7"}}
    w.relations["Crew/M7"]=-1
    local P=Lib.people(C,S,w,journal,rt,call,exists,dead,pos,hit,function() end,models,norm,45)
    local function engage(r,h)
        assert(not r.ride and not r.waiting and not r.holdFire,"issued invalid foot order")
        r.against,r.nextTask=h,w.t+2.75
        rows[r.h].fighting=h
        table.insert(orders,{"foot",r.h,h})
    end
    local function tick(dt,site)
        w.t+=dt or .3
        P.protect(site,engage)
    end
    local function seat(r,index)
        rt.car=car
        seats[index]=r.h
        rows[r.h].car=car
        r.ride={car=car,seat=index,aboard=true}
    end
    return {S=S,w=w,rt=rt,P=P,rows=rows,me=me,car=car,left=left,right=right,foe=foe,
        visitor=visitor,near=near,orders=orders,calls=calls,tick=tick,seat=seat,seats=seats,
        player=player,vehicle=vehicle,journal=journal,npc=npc}
end

do
    local f=fixture()
    local p=f.right.identity
    assert(f.S.stillHere(p.uid))
    f.left.needsAid=true
    f.P.sight(f.right.h,3,0,1)
    assert(f.journal.index[p.uid].role=="Bodyguard" and not f.P.transient[f.right.h])
    local labels=f.P.tags()
    assert(#labels==2 and labels[1].info:find("Needs aid") and not labels[2].info:find("Needs aid"))
    f.visitor.melee=f.left.h
    table.insert(f.near,f.foe)
    f.tick()
    assert(#f.orders==1 and f.orders[1][2]==f.right.h,"second guard failed to protect first")
end

do
    local f=fixture()
    f.visitor.model="ENEMY"
    f.right.defensive=true
    table.insert(f.near,f.foe)
    f.tick()
    assert(#f.orders==1 and f.orders[1][2]==f.left.h,"default or defensive stance changed")
    f.visitor.aim=f.me
    f.visitor.firing=true
    f.tick()
    assert(#f.orders==2 and f.orders[2][2]==f.right.h)
    f.visitor.aim=nil f.visitor.firing=false
    f.tick()
    assert(f.right.guardFight==nil and f.left.guardFight==f.foe,"defense outlived the attack")
end

do
    local f=fixture()
    for i=1,700 do
        local h="traffic"..i
        f.npc(h).vehicle=true
        table.insert(f.near,h)
    end
    f.left.holdFire=true f.right.waiting=true
    f.seat(f.left,0)
    f.player.hurt=f.foe
    for i=1,6 do f.tick() end
    assert(f.calls.positions==0 and f.calls.scans==0 and #f.orders==0,"searched traffic on Hold Fire")
    f.left.holdFire=nil
    f.tick()
    assert(f.calls.positions<=1 and f.calls.scans==1 and #f.orders==0,"unbounded traffic or replayed hit")
    f.player.jacker=f.foe f.visitor.jacking="bystander"
    f.tick()
    assert(#f.orders==0,"mismatched carjack")
    f.visitor.jacking=f.me
    f.tick()
    assert(#f.orders==1 and f.orders[1][1]=="passenger","missed confirmed carjack")
    f.left.holdFire=true f.tick()
    assert(not f.left.passengerTarget and f.calls.clears==1,"stale passenger order")
end

do
    local f=fixture()
    f.seat(f.left,0) f.seat(f.right,2)
    f.player.stars=1
    f.visitor.car="police car" f.visitor.x=-5.85
    table.insert(f.near,f.foe)
    f.tick()
    f.player.x+=.25 f.visitor.car=nil f.tick()
    assert(#f.orders==0,"civilian traffic or police passenger triggered return fire")
    f.visitor.cop=true f.visitor.aim=f.me f.visitor.pointing=f.me f.visitor.fighting=f.me
    f.tick()
    assert(#f.orders==0,"one star or police aim counted as an attack")
    f.visitor.firing=true f.seats[2]=nil
    f.tick()
    assert(#f.orders==1 and f.orders[1][2]==f.left.h,"fired from an unconfirmed seat")
    f.seats[2]=f.right.h f.tick()
    assert(#f.orders==2 and f.orders[2][2]==f.right.h,"missed genuine attack or spammed an order")
    f.visitor.firing=false f.tick()
    assert(f.calls.clears==2 and not f.left.passengerTarget and not f.right.intercept)
    f.left.ride=nil f.rows[f.left.h].car=nil f.rt.car=nil
    f.tick(1)
    assert(#f.orders==2,"followed a disengaged officer")
    f.visitor.firing=true f.tick()
    assert(#f.orders==3 and f.orders[3][1]=="foot")
    f.visitor.firing=false f.tick()
    assert(not f.left.guardFight and f.calls.clears==3,"kept fighting police")
end

for _,mode in ipairs({"same","stale","swapped","blocked","lost","ally","surrender"}) do
    local f=fixture()
    f.right.waiting=true f.left.defensive=true
    f.seat(f.left,0)
    f.tick()
    f.vehicle.hurt=f.foe f.vehicle.hp-=20 f.tick()
    assert(#f.orders==1 and f.orders[1][1]=="passenger")
    f.left.ride=nil f.rows[f.left.h].car=nil f.rt.car=nil
    if mode=="swapped" then f.visitor.model="OTHER"
    elseif mode=="blocked" then f.visitor.hidden=true
    elseif mode=="lost" then f.rows[f.foe]=nil
    elseif mode=="ally" then f.P.transient[f.foe]={owner=C.player,model=f.visitor.model}
    elseif mode=="surrender" then f.visitor.down=true end
    f.tick(if mode=="stale" then 4 else .3)
    assert(#f.orders==(if mode=="same" then 2 else 1),"dismount eligibility "..mode)
    if mode=="same" then
        assert(f.orders[2][1]=="foot")
        f.tick(4)
        assert(not f.left.guardFight,"remembered a threat forever")
    end
end

do
    local f=fixture()
    local p=f.S.identity(f.w,"Civilian")
    table.insert(f.w.crew,p)
    local row=f.npc("hire")
    local a={h="hire",owner=C.player,identity=p,model=row.model,post="Reserve",crewSite=0,t=-100}
    f.P.transient[a.h]=a
    row.x=41
    f.P.scan(false)
    assert(f.S.stillHere(p.uid) and f.P.recallReserve(p.uid)==a and not f.S.stillHere(p.uid,a))
    f.P.guard(a,false)
    assert(not f.P.transient[a.h])
    f.P.detach(a)
    assert(f.P.recallReserve(p.uid)==a)
    row.ambiguous=true
    assert(f.S.stillHere(p.uid),"a failed live check freed a reserve")
    row.ambiguous=nil
    row.mission=true
    assert(not f.P.recallReserve(p.uid) and f.S.stillHere(p.uid))
    row.mission=nil
    f.rows[a.h]=nil
    assert(not f.S.stillHere(p.uid),"a confirmed despawn blocked a fresh call")
end
local failures={}
local function expect(ok,why) if not ok then table.insert(failures,why) end end
for _,kind in ipairs({"pedestrian","vehicle"}) do
    local f=fixture()
    f.seat(f.left,0) f.seat(f.right,1)
    for i=1,700 do
        local h=kind..i
        f.npc(h).vehicle=kind=="vehicle"
        table.insert(f.near,h)
    end
    local max=0
    for _=1,125 do
        local before=f.calls.positions
        f.tick()
        max=math.max(max,f.calls.positions-before)
    end
    expect(f.calls.scans==125 and max<=7 and #f.orders==0,"ambient population budget "..kind)
    print("700 distinct "..kind.." handles, active pair, peak position queries per scan",max)
end

do
    local f=fixture()
    f.seat(f.left,0) f.seat(f.right,1)
    f.tick()
    f.vehicle.hurt=f.foe -- attributed contact, no loss or hostile intent
    f.tick()
    expect(#f.orders==0,"retaliated for contact without damage")
end

do
    local f=fixture()
    f.seat(f.left,0) f.right.holdFire=true
    f.npc("third")
    f.visitor.firing=true f.visitor.aim="third" f.visitor.fighting=f.me
    table.insert(f.near,f.foe)
    f.tick()
    expect(#f.orders==0,"a bystander was the actual target")
    f.visitor.aim=f.me f.tick()
    expect(#f.orders==1,"missed a directed shot")
    f.left.ride=nil f.rows[f.left.h].car=nil f.rt.car=nil
    f.visitor.aim="third" f.tick()
    expect(#f.orders==1,"remembered attack overrode a known change of target")
end

do
    local f=fixture()
    f.seat(f.left,0) f.seat(f.right,1)
    f.visitor.cop=true f.visitor.model="ENEMY" f.player.stars=1
    table.insert(f.near,f.foe)
    f.visitor.aim=f.me f.visitor.pointing=f.me
    f.tick()
    f.visitor.cop=false -- brief failed classification during dismount
    f.tick()
    expect(#f.orders==0,"a recently verified officer became a generic enemy")
end

do
    local f=fixture()
    f.visitor.model="ENEMY" f.visitor.aim=f.me f.visitor.pointing=f.me
    f.visitor.group=0x4FC29B0A
    table.insert(f.near,f.foe)
    f.tick()
    expect(#f.orders==0,"a security role became a generic enemy")
end

do
    local f=fixture()
    f.visitor.cop=true f.player.stars=1
    f.tick()
    f.player.hurt=f.foe -- contact alone, no injury or shots
    f.tick()
    expect(#f.orders==0,"officer contact was mistaken for a direct attack")
end

do
    local f=fixture()
    f.seat(f.left,0) f.right.waiting=true
    f.visitor.cop=true f.visitor.aim=f.me f.visitor.firing=true
    table.insert(f.near,f.foe)
    f.tick()
    f.visitor.firing=false
    f.left.ride=nil f.rows[f.left.h].car=nil f.rt.car=nil f.tick()
    expect(#f.orders==1 and not f.left.passengerTarget and not f.left.guardFight,"retaliation persisted after police disengaged")
end
do
    local f=fixture()
    f.visitor.cop=true f.visitor.aim=f.me f.player.stars=3
    f.tick()
    f.player.hurt=f.foe f.player.hp-=30
    f.tick()
    expect(#f.orders==2,"missed direct injury while officer's shot flag expired")
    f.tick()
    expect(#f.orders==2 and f.calls.clears==2 and not f.left.guardFight and not f.right.guardFight,
        "officer hit was replayed after disengagement")
end

do
    -- A dismount must forget a former attacker once it is confirmed unsafe.
    local f=fixture()
    f.seat(f.left,0) f.right.waiting=true f.left.defensive=true
    f.visitor.aim=f.me f.visitor.firing=true
    table.insert(f.near,f.foe)
    f.tick()
    f.visitor.cop=true f.visitor.firing=false f.tick()
    f.visitor.cop=false f.visitor.aim=nil
    expect(not f.left.intercept,"hand-off survived officer reclassification")
end

do
    local f=fixture()
    f.right.holdFire=true
    f.visitor.model="ENEMY"
    table.insert(f.near,f.foe)
    f.tick()
    f.visitor.model="NEUTRAL"
    f.rows[f.left.h].fleeing=true
    f.tick()
    expect(#f.orders==1,"panic recovery attacked a replaced actor")
end

do
    local f=fixture()
    f.seat(f.left,0) f.seat(f.right,1)
    for i=1,700 do
        local h="hidden"..i
        local n=f.npc(h)
        n.aim,n.firing,n.hidden=f.me,true,true
        table.insert(f.near,h)
    end
    local max,peak=0,0
    for i=1,120 do
        local before=f.calls.positions
        local direct=f.calls.direct
        f.tick()
        max=math.max(max,f.calls.positions-before)
        peak=math.max(peak,f.calls.direct-direct)
    end
    expect(max<=8 and #f.orders==0,"queried escorts repeatedly in a crowd or fired through a wall")
    print("700 obstructed threats, active pair, peak position and direct mock calls per scan",max,peak)
end
for _,mode in ipairs({"hurt","angry"}) do
    local f=fixture()
    if mode=="hurt" then f.left.playerHarm=true
    else f.S.hostile=function(uid) if uid==f.left.identity.uid then return "Hates you" end end end
    f.visitor.aim=f.me f.visitor.firing=true
    table.insert(f.near,f.foe)
    f.tick()
    expect(#f.orders==1 and f.orders[1][2]==f.right.h,"ordered an offended guard "..mode)
end
do
    local f=fixture()
    f.seat(f.left,0) f.right.holdFire=true
    f.tick()
    f.vehicle.hurt=f.foe f.vehicle.hp-=16
    f.tick()
    expect(#f.orders==1,"missed a fresh attributed car hit")
    f.tick(4)
    f.vehicle.hp-=3 -- collision, last source still the historical hit
    f.tick()
    expect(#f.orders==1,"old vehicle attacker blamed after unrelated damage")
end
for stars=0,5 do
    local f=fixture()
    f.player.stars=stars
    f.seat(f.left,0) f.seat(f.right,1)
    f.visitor.cop=true f.visitor.model="ENEMY" f.visitor.car="patrol"
    f.visitor.aim=f.me f.visitor.fighting=f.me f.visitor.pointing=f.me
    table.insert(f.near,f.foe)
    f.tick()
    f.visitor.car=nil f.tick()
    f.visitor.aim="civilian" f.visitor.firing=true f.tick()
    expect(#f.orders==0,"escalated a pursuit at "..stars.." stars")
    f.visitor.aim=f.right.h f.tick()
    expect(#f.orders==2,"ignored direct fire at the other passenger")
    f.left.waiting=true f.right.holdFire=true f.tick()
    expect(f.calls.clears==2 and not f.left.passengerTarget and not f.right.passengerTarget,"kept shooting after order")
end
-- stop() clears the guard team before the same campaign's People cache.
-- Synthetic transient occupants never cross into a second session.
for _,state in ipairs({"live","mission","unreadable","ambiguous","gone","changed","dead","released","other"}) do
    local f=fixture()
    local p=f.S.identity(f.w,"Civilian")
    table.insert(f.w.crew,p)
    local native=f.npc("reserve")
    local a={h="reserve",owner=C.player,identity=p,model=native.model,post="Reserve",crewSite=0,t=0}
    f.P.transient[a.h]=a
    f.P.guard(a,false)
    assert(not f.P.transient[a.h])
    if state=="mission" then native.mission=true
    elseif state=="gone" then f.rows[a.h]=nil
    elseif state=="changed" then native.model="0X0000000011111111"
    elseif state=="dead" then native.dead=true
    elseif state=="released" then table.remove(f.w.crew)
    elseif state=="other" then f.w.crew[#f.w.crew]=table.clone(p)
    else native[state]=true end
    f.P.detach(a)
    f.P.transient[f.foe]={h=f.foe,identity=f.S.identity(f.w,"Civilian"),owner="Civilian",model=f.visitor.model}
    f.P.clear()
    expect(not f.P.transient[f.foe],"retained unrelated traffic during stop")
    if state=="live" or state=="mission" or state=="ambiguous" or state=="unreadable" then
        expect(f.P.transient[a.h]==a and f.S.stillHere(p.uid),"lost a reserve during stop "..state)
        expect(f.P.deferGuard(p.uid)==true,"cleared a temporarily unavailable assignment "..state)
        if state~="live" then expect(not f.P.recallReserve(p.uid),"adopted a protected or unreadable actor "..state) end
        native.mission,native.ambiguous,native.unreadable=nil,nil,nil
        expect(f.P.recallReserve(p.uid)==a,"original reserve unavailable after stop "..state)
        local foreign=fixture()
        expect(not foreign.P.transient[a.h] and not foreign.S.stillHere(p.uid),"leaked a reserve into another campaign")
    else
        expect(not f.P.transient[a.h] and not f.S.stillHere(p.uid) and f.P.deferGuard(p.uid)==false,"retained stale reserve "..state)
    end
end
for _,mode in ipairs({"ambiguous","unclear","unreadable","model","gone"}) do
    local f=fixture()
    local p=f.S.identity(f.w,"Civilian")
    table.insert(f.w.crew,p)
    local native=f.npc("reserve")
    local a={h="reserve",owner=C.player,identity=p,model=native.model,post="Reserve",crewSite=0,t=0}
    f.P.transient[a.h]=a
    f.P.identified[a.h]=p.uid
    if mode=="gone" then f.rows[a.h]=nil
    elseif mode=="model" then native.model="0X0000000011111111"
    else native[mode]=true end
    local tags=f.P.tags(nil,false,mode=="unclear")
    for _,t in ipairs(tags or {}) do expect(t.uid~=p.uid,"showed an unverifiable label "..mode) end
    if mode=="gone" or mode=="model" then
        expect(not f.S.stillHere(p.uid),"stale tag prevented subsequent call "..mode)
    else
        expect(f.S.stillHere(p.uid) and not f.P.recallReserve(p.uid),"uncertain tag lost a reserve "..mode)
    end
end
do
    local f=fixture()
    local p=f.S.identity(f.w,"Civilian")
    table.insert(f.w.crew,p)
    local n=f.npc("hire")
    local a={h="hire",owner=C.player,identity=p,model=n.model,post="Reserve",crewSite=0}
    expect(f.P.deferGuard(p.uid)==false,"deferred without a pinned actor")
    f.P.transient[a.h]=a
    n.mission=true
    for _,field in ipairs({"down","nativeName","prone","injured","killed","needsAid","aidCheck"}) do
        a[field]=true
        expect(f.P.deferGuard(p.uid)==false,"deferred an unfit guard "..field)
        a[field]=nil
    end
    n.dead=true n.unreadable=true
    expect(f.P.deferGuard(p.uid)==false,"deferred a confirmed death")
    n.dead=false n.unreadable=false
    a.lastState="Dead"
    expect(f.P.deferGuard(p.uid)==false,"deferred a recorded death")
    a.lastState=nil a.crewSite=1
    expect(f.P.deferGuard(p.uid)==false,"deferred a manager")
    a.crewSite=0 p.fallen=true
    expect(f.P.deferGuard(p.uid)==false,"deferred a fallen reserve")
    p.fallen=nil f.S.hostile=function() return "Hates you" end
    expect(f.P.deferGuard(p.uid)==false,"deferred a grudge")
    f.S.hostile=function() end
    f.S.guard.active=function(uid) return uid end
    expect(f.P.deferGuard(p.uid)==false,"deferred a pending deployment")
end
do
    -- A cached location must never authorize an order to an invalid actor.
    local f=fixture()
    f.seat(f.left,0) f.seat(f.right,1)
    f.rows[f.left.h].onSight=function(n) n.model="0X0000000000000012" end
    f.rows[f.right.h].onSight=function(n) n.down=true end
    f.visitor.firing=true f.visitor.aim=f.me
    table.insert(f.near,f.foe)
    f.tick()
    expect(#f.orders==0,"issued an order after same-scan handle or health change")
end
-- Confirmed site actors, a separate 24-entry crowd and two active hires.
-- The first shooter takes priority. Cooldowns must not block an urgent
-- attack on the guarding hire, and police still get classified on cooldown.
do
    local f=fixture()
    local site={i=1,owner="M7",roster={}}
    for i=1,12 do
        local h="armed"..i
        local n=f.npc(h,"ENEMY")
        n.aim,n.firing=f.me,true
        local actor={h=h,owner="M7",model=n.model,identity=f.S.identity(f.w,"M7")}
        site.roster[h]=actor
        table.insert(f.rt.actors,actor)
    end
    local offset=0
    f.rt.candidates=function(_,_,_,_,first,limit)
        assert(first==offset and limit==6,"defense expanded a full nearby set")
        local page={}
        for i=1,limit do
            local h="crowd"..(offset+i)
            if not f.rows[h] then f.npc(h) end
            table.insert(page,h)
        end
        offset=(offset+limit)%24
        return page,offset,24
    end
    local peak=0
    for i=1,100 do
        local start=f.calls.direct
        f.tick(.25,site)
        peak=math.max(peak,f.calls.direct-start)
    end
    assert(#f.orders==20 and f.orders[1][3]=="armed1" and f.orders[2][3]=="armed1","lost cover under repeated fire")
    assert(peak<=275 and f.calls.direct<=22000,"repeated full dispatch on assigned threats")
    print("Two hires and 12 armed actors, peak and mean direct checks",peak,f.calls.direct/100)
    f.rows.armed2.aim=f.right.h
    f.tick(1,site) -- support delay elapsed, previous task still active
    assert(f.right.guardFight=="armed2" and f.left.guardFight=="armed1","ignored immediate threat to a guarding hire")
end
do
    local f=fixture()
    f.visitor.firing,f.visitor.aim=true,f.me
    local officer=f.npc("officer","ENEMY")
    officer.cop=true
    table.insert(f.near,f.foe)
    table.insert(f.near,"officer")
    f.tick()
    assert(#f.orders==2)
    officer.cop=false
    f.visitor.dead=true
    f.tick(3)
    assert(#f.orders==2,"lost officer classification under dispatch cooldown")
end
do
    local f=fixture()
    f.rows[f.left.h].x=21 f.rows[f.right.h].x=-21
    local visited={[0]={},[21]={},[-21]={}}
    f.rt.candidates=function(x,_,_,_,first,limit)
        local seen=visited[x]
        assert(seen and limit==6 and first~=nil)
        local page={}
        for i=1,6 do
            local index=1+(first+i-1)%24
            seen[index]=true
            local h=tostring(x).."/"..index
            if not f.rows[h] then f.npc(h).vehicle=true end
            table.insert(page,h)
        end
        return page,(first+limit)%24,24
    end
    for i=1,16 do f.tick() end
    for x,seen in pairs(visited) do
        for i=1,24 do assert(seen[i],"skipped threat sample at "..x.." / "..i) end
    end
end
assert(#failures==0,table.concat(failures," | "))
print("PASS dual escort labels, defense, orders, bounded traffic, verified carjack and police response, dismount memory and reserve reuse")
