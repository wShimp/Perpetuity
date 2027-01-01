local duty=(Extended and Extended.duty) or require("./duty")
-- A two-car advance party, streamed only near the estimated raid route.
-- All handles, seats, road probes and pending requests live on the visit.
-- The campaign retains commitment, confirmed losses and a travelling boss UID.
local loadModule=require
local history=if Extended then Extended.vehicles else loadModule("./vehicles")
local V={}
local zero=string.rep("\0",16)
local keys={"convoyFront","convoyRear"}
local models={
    "0xBF0A70C52349C98F", -- vise-validate: model-hash (four-door sedan)
    "0xAC66DA55BED1EB5F", -- vise-validate: model-hash (Baller)
}
local needed={"PED::SET_PED_INTO_VEHICLE","TASK::_TASK_VEHICLE_DRIVE_TO_COORD_2",
    "TASK::TASK_LEAVE_ANY_VEHICLE","VEHICLE::SET_VEHICLE_ENGINE_ON",
    "MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD","PATH::IS_POINT_ON_ROAD",
    "PED::IS_PED_IN_ANY_VEHICLE","VEHICLE::GET_VEHICLE_MODEL_NUMBER_OF_SEATS"}
local height,normal=buffer.create(4),buffer.create(16)
local function road(c,d,x,y,z)
    buffer.writef32(normal,8,0)
    if c.call("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD","v3,buf,buf->b",x,y,z+3,height,normal)~=true then return end
    local h=buffer.readf32(height,0)
    if math.abs(h-z)>2.1 or buffer.readf32(normal,8)<.93
        or c.call("PATH::IS_POINT_ON_ROAD","v3->b",x,y,h)~=true then return end
    local p={x=x,y=y,z=h}
    if d.dry(p) then return p end
end
local function gap(a,b)
    return (a.x-b.x)^2+(a.y-b.y)^2
end
local function clear(c,d,p)
    return p and gap(p,c.rt)<104^2 and d.stage(p)
        and c.call("INTERIOR::GET_INTERIOR_AT_COORDS","v3->i32",p.x,p.y,p.z+1)==0
        and c.call("VEHICLE::GET_CLOSEST_VEHICLE","v3,f32,u64,i32->h",p.x,p.y,p.z,8,0,0)==zero
        and not d.closest(p.x,p.y,p.z,4)
end
-- Look for a continuous lane past the player. Probe each wheel footprint
-- and both gaps. The parking service repeats the occupancy check at queue time.
local function route(c,v,d)
    local n=d.probe
    d.probe+=1
    local k=n%11
    local offset=math.floor(n/11)
    local a=d.angle+(if k%2==1 then 1 else -1)*math.ceil(k/2)*.265
    local u,b=math.cos(a),math.sin(a)
    local side=({3,-3,9,-9,16,-16})[offset+1]
    local back=if offset<2 then 47 else 73
    local x,y=c.rt.x-u*back-b*side,c.rt.y-b*back+u*side
    if (x-v.x)^2+(y-v.y)^2>140^2 then return end
    local lead=road(c,d,x,y,c.rt.z)
    if not clear(c,d,lead) then return end
    local rear=road(c,d,x-14*u,y-14*b,lead.z)
    if not clear(c,d,rear) or not road(c,d,x-7*u,y-7*b,lead.z) then return end
    for _,p in ipairs({lead,rear}) do
        for _,s in ipairs({-1.2,1.2}) do
            for _,t in ipairs({-2.6,2.6}) do
                local q=road(c,d,p.x+u*t-b*s,p.y+b*t+u*s,p.z)
                if not q or math.abs(q.z-p.z)>.45 then return end
            end
        end
    end
    local finish=lead
    for i=1,6 do
        finish=road(c,d,x+u*i*8,y+b*i*8,finish.z)
        if not finish then return end
    end
    if gap(finish,d.target)>=gap(lead,d.target) then return end
    d.u,d.b,d.finish=u,b,finish
    d.cars={}
    for j,p in ipairs({lead,rear}) do
        d.cars[j]={start=p,age=0,heading=math.atan2(-u,b),model=history.model(c.w,v.attack.attacker,j,models),crew={}}
    end
end

local function same(c,h,id)
    if not h or h==c.rt.me or duty.byHandle(c.rt,h) or not c.exists(h) then return false end
    local model=c.call("ENTITY::GET_ENTITY_MODEL","h->u64",h)
    return type(model)=="string" and model:upper()==id:upper()
end
local function seat(c,r,i)
    return c.call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",r.car,i)
end
-- Never issue a driving order with the player, an unverified driver, or
-- any extra passenger aboard. A hijacked car is released, never deleted.
local function ours(c,r)
    if r.car==c.rt.car or not same(c,r.car,r.model) or c.dead(r.car)~=false then return false end
    for i=-1,2 do
        local h=seat(c,r,i)
        local p=r.crew[i+2]
        if h~=zero and (not p or p.h~=h or not same(c,h,p.model)) then return false end
    end
    return true
end
local function ready(c,p)
    return same(c,p.h,p.model) and c.dead(p.h)==false
        and c.call("PED::IS_PED_INCAPACITATED","h->b",p.h)==false
end
-- A boss can ride in the second car when the convoy actually departs
-- their operation. Never redirect a leader from another branch. Reuse the
-- same roll after streaming failures without consuming the campaign RNG.
local function principal(c,a)
    local w,S,C=c.w,c.S,c.C
    local i=a.origin
    local b=w.bases[i]
    if not c.people or not S.rank or not b or a.attacker==C.player or a.attacker=="Independent"
        or b.owner~=a.attacker or b.tasks or b.vacantUntil or C.sites[i].retired or i==a.site
        or w.claim or w.event or (w.job and (w.job.active or w.job.site==i)) then return end
    local p=b.head
    if not p or not p.uid or p.uid<=0 or p.due or p.rankAt or p.fallen or p.recruited
        or S.rank(w,i)~="Boss" or (S.stillHere and S.stillHere(p.uid))
        or (p.uid+math.floor(a.departed*10)+a.site)%4~=0 then return end
    local target=w.bases[a.site]
    if not target or target.owner==a.attacker or target.head.uid~=a.uid or target.vacantUntil or target.tasks then return end
    local row=c.journal and c.journal:lookup(p.uid)
    if row and row.status=="Dead" then return end
    local pool=C.groups[b.owner].models
    local model=pool[1]
    if p.look then
        if type(p.look)~="string" then return end
        model=nil
        for _,id in ipairs(pool) do if id:upper()==p.look:upper() then model=id break end end
    elseif p.female then return end
    if model then return p,model end
end
local function onDuty(c,v)
    local a=v.attack
    local b=c.w.bases[a.origin]
    return c.w.war==a and b and b.owner==a.attacker and b.head==v.boss.identity
        and not b.vacantUntil and not b.tasks and not b.head.due and not b.head.fallen
        and not (c.w.claim and c.w.claim.site==a.origin) and c.S.rank(c.w,a.origin)=="Boss"
end
local function recruit(c,v,d)
    local ix=#v.actors
    local car=d.cars[1+math.floor(ix/2)]
    local p=car.start
    local side=if ix%2==0 then -2.5 else 2.5
    local x,y=p.x-side*d.b,p.y+side*d.u
    if not d.stage({x=x,y=y,z=p.z}) or d.closest(x,y,p.z,1.8) then d.failed=true return end
    local model=c.C.groups[v.attack.attacker].models[2+ix%2]
    local boss
    if ix==3 then
        local who,look=principal(c,v.attack)
        if who then boss=who model=look end
    end
    if not model then d.failed=true return end
    v.dir:spawn_async({model=model,x=x,y=y,z=p.z,heading=car.heading,behavior="none",
        block_non_temp_events=true,visible=false,snap_ground=true,search_radius=1.8,
        async_candidates=c.rt.asyncCandidates,timeout_ms=2500},function(h)
        if not h then d.failed=true return end
        for _,other in ipairs(v.actors) do if other.h==h then d.failed=true return end end
        if c.rt.scouts~=v or c.w.war~=v.attack or not same(c,h,model)
            or c.call("PED::IS_PED_A_PLAYER","h->b",h)~=false then
            v.dir:untrack(h) d.failed=true return
        end
        local actor={h=h,model=model,car=car,seat=ix%2-1}
        local u,b,z=c.pos(h)
        if not z or (u-x)^2+(b-y)^2>2^2 or math.abs(z-p.z)>2 or not ready(c,actor)
            or not d.stage({x=u,y=b,z=z}) then d.failed=true return end
        if boss then
            if c.people.namedResident(h,model:upper()) then v.dir:untrack(h) d.failed=true return end
            d.principal=boss
            v.reserved=actor
        end
        table.insert(v.actors,actor)
        table.insert(car.crew,actor)
    end)
end
local function drive(c,r,q,speed)
    c.call("TASK::_TASK_VEHICLE_DRIVE_TO_COORD_2","h,v3,f32,i32,i32,f32,f32->",
        r.car,q.x,q.y,q.z,speed,0,0x104083,5,8)
end
local function visible(c,p)
    c.call("ENTITY::SET_ENTITY_VISIBLE","h,b->",p.h,true)
    c.call("ENTITY::SET_ENTITY_ALPHA","h,i32,b->",p.h,255,false)
end
local function setup(c,v,d)
    local t=c.w.t
    if d.failed or t-v.started>13 or v.attack.arrival-t<6 or gap(c.rt,v)>165^2 then return "foot" end
    if not d.cars then
        for _=1,3 do
            route(c,v,d)
            if d.cars then break end
            if d.probe>=66 then return "foot" end
        end
        return
    end
    -- Commit both cars and all four seats together. A partial cast never
    -- spends the interception or enters the casualty count.
    for _,r in ipairs(d.cars) do
        if not r.car then
            r.age+=c.dt
            if not d.stage(r.start) then return "foot" end
            local state=c.parking.prepare(c,r)
            if state=="failed" then return "foot" end
            return
        end
        if not d.boarded and (not d.stage(r.start) or not c.parking.still(c,r)) then return "foot" end
    end
    if v.dir:pending_count()>0 then return end
    if #v.actors<4 then recruit(c,v,d) return end
    for _,p in ipairs(v.actors) do if not ready(c,p) then return "foot" end end
    if d.principal then
        local p,id=principal(c,v.attack)
        if p~=d.principal or id~=v.reserved.model then return "foot" end
    end
    if not d.boarded then
        for _,p in ipairs(v.actors) do
            if c.call("PED::IS_PED_IN_ANY_VEHICLE","h,b,b,b->b",p.h,true,false,false)~=false then return "foot" end
            local kit=c.NPC.LOADOUTS and c.NPC.LOADOUTS.POLICE_OFFICER
            if kit and c.NPC.give_loadout then pcall(c.NPC.give_loadout,p.h,kit) end
            c.call("PED::SET_PED_FLEE_ATTRIBUTES","h,i32,b->",p.h,0,false)
            c.call("PED::SET_PED_INTO_VEHICLE","h,h,i32->",p.h,p.car.car,p.seat)
        end
        d.boarded=t
        return
    end
    if t-d.boarded>1.5 then return "foot" end
    for _,r in ipairs(d.cars) do
        if not ours(c,r) then return "foot" end
        for _,p in ipairs(r.crew) do if seat(c,r,p.seat)~=p.h then return end end
    end
    if d.principal then
        local p=v.reserved
        local a=v.attack
        p.identity,p.owner,p.post,p.branch=d.principal,a.attacker,"Boss",a.origin
        v.boss,v.reserved=p,nil
        a.bossUid=p.identity.uid
        d.encounter={site=a.origin,owner=a.attacker,person=a.bossUid,pendingDiscovery=true}
    end
    for _,p in ipairs(v.actors) do visible(c,p) end
    for index,r in ipairs(d.cars) do
        c.call("VEHICLE::SET_VEHICLE_ENGINE_ON","h,b,b,b->",r.car,true,true,false)
        r.speed=if index==1 then 12 else 11.5
        r.progress=t r.last=r.start
        drive(c,r,d.finish,r.speed)
        history.convoy(c,v,d,index,r)
    end
    d.active=true
    v.attack.scouted=true
    c.rt.dirtyAt=math.min(c.rt.dirtyAt or math.huge,t+1)
    local words=c.rt.words
    c.notify(words[7],c.C.groups[v.attack.attacker].label..words[9]..(d.destination or d.target.label).."."..(d.recognition or ""),5)
end

-- Keep the waypoint ahead of the front car. Curves are checked a short
-- segment at a time. A dead end means stopping, never jumping to another road.
local turns={0,.18,-.18,.37,-.37,.59,-.59}
local function extend(c,d)
    local p=d.finish
    local heading=math.atan2(d.b,d.u)
    local dx,dy=d.target.x-p.x,d.target.y-p.y
    local steer=math.clamp(math.atan2(d.u*dy-d.b*dx,d.u*dx+d.b*dy),-.12,.12)
    for _=1,2 do
        d.turn=(d.turn or 0)+1
        if d.turn>#turns then d.stop=true return end
        local a=heading+turns[d.turn]+steer
        local u,b=math.cos(a),math.sin(a)
        local q=p
        for j=1,5 do
            q=road(c,d,p.x+u*j*8,p.y+b*j*8,q.z)
            if not q then break end
        end
        if q and gap(q,d.target)<gap(p,d.target) then
            d.u,d.b,d.finish,d.turn=u,b,q,nil
            for _,r in ipairs(d.cars) do
                if not r.out and not r.lost then drive(c,r,q,r.speed) end
            end
            return
        end
    end
end
local function casualties(c,v,d)
    for _,p in ipairs(v.actors) do
        -- An incapacitated passenger costs one raider. A later death can
        -- still trigger succession, never a second deduction.
        local boss=p==v.boss
        if p.done and not boss then continue end
        if not same(c,p.h,p.model) then
            v.dir:untrack(p.h) p.done=true
            if boss then v.boss=nil end
            continue
        end
        local dead=c.dead(p.h)
        if boss and not onDuty(c,v) then continue end
        if boss and type(dead)=="boolean" then
            d.encounter.approached=not dead and c.call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",c.rt.me,p.h,true,false)==true
            c.people.street(d.encounter,p,true)
            if d.encounter.approached then history.passenger(c,p) end
            if dead then
                c.S.successor(c.w,v.attack.origin,p.identity.uid)
                c.rt.dirtyAt=c.w.t
                v.reserved=p
                v.boss=nil
            end
        end
        if p.done then continue end
        if dead==false and c.call("PED::IS_PED_INCAPACITATED","h->b",p.h)==true then
            p.downAt=p.downAt or c.w.t
        else p.downAt=nil end
        if dead==true or (p.downAt and c.w.t-p.downAt>=1.25) then
            p.done=true
            v.attack.defeated+=1
            c.rt.dirtyAt=math.min(c.rt.dirtyAt or math.huge,c.w.t+1)
            c.notify("Interception",c.rt.words[8]..(d.destination or d.target.label)..".",4)
        end
    end
end
local function dismount(c,d,r)
    if not r.pos then return end
    local speed=c.call("ENTITY::GET_ENTITY_SPEED","h->f32",r.car)
    if type(speed)~="number" then return end
    if speed>2 then
        if not r.braking and not r.crew[1].done and seat(c,r,-1)==r.crew[1].h then
            r.braking=true
            local q=road(c,d,r.pos.x+d.u*8,r.pos.y+d.b*8,r.pos.z)
            if q then drive(c,r,q,1.5) end
        end
        return
    end
    for _,p in ipairs(r.crew) do
        if not p.done and not p.downAt and seat(c,r,p.seat)==p.h and c.w.t>=(p.exitAt or 0) then
            c.call("TASK::TASK_LEAVE_ANY_VEHICLE","h,i32,i32->",p.h,0,0)
            p.exitAt=c.w.t+4
        end
    end
end
local function active(c,v,d,map)
    local r,t=c.rt,c.w.t
    if v.boss and not onDuty(c,v) then return "done" end
    casualties(c,v,d)
    local live,near
    for _,p in ipairs(v.actors) do
        if p.done then continue end
        local x,y,z=c.pos(p.h)
        if z then
            if not live then map.approach(c.w,x,y,z) live=true end
            local dist=(x-r.x)^2+(y-r.y)^2+(z-r.z)^2
            if dist<180^2 then near=true end
            if c.hit(p.h,r.me) or (r.car and c.hit(p.h,r.car)) or
                (dist<27^2 and c.w.bases[v.attack.site].owner==c.C.player
                    and c.call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",p.h,r.me,true,false)==true) then
                d.engaged=true
            end
        end
    end
    if not live or not near then return "done" end
    local front
    for _,car in ipairs(d.cars) do
        if car.lost then continue end
        if not ours(c,car) then
            history.lost(c,car,c.w)
            car.lost=true car.releaseOnly=true car.pos=nil
            continue
        end
        local x,y,z=c.pos(car.car)
        if not z then return "done" end
        car.pos={x=x,y=y,z=z}
        if c.hit(car.car,r.me) or (r.car and c.hit(car.car,r.car)) then d.engaged=true history.hit(c.w,car) end
        if gap(car.pos,car.last)>2^2 then car.progress=t car.last=car.pos end
        if t-car.progress>5 or car.crew[1].done or seat(c,car,-1)~=car.crew[1].h then car.out=true end
        if not car.out then front=front or car end
    end
    if front and not d.stop and not d.engaged and gap(front.pos,d.finish)<21^2 then extend(c,d) end
    for _,car in ipairs(d.cars) do
        if car.lost then continue end
        if d.engaged or d.stop or car.out then
            car.out=true
            dismount(c,d,car)
        end
    end
    for _,p in ipairs(v.actors) do
        if p.done or p.downAt or not ready(c,p)
            or c.call("PED::IS_PED_IN_ANY_VEHICLE","h,b,b,b->b",p.h,true,false,false)~=false then continue end
        if not p.out then
            p.out=true
            c.call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS","h,b->",p.h,false)
            if not d.engaged then
                c.NPC.set_ambient_wander(p.h,{x=d.finish.x,y=d.finish.y,z=d.finish.z,radius=12})
            end
        end
        if d.engaged and not p.fighting and c.dead(r.me)==false then
            p.fighting=true
            c.NPC.set_combat_target(p.h,r.me)
        end
    end
end

function V.start(c,v,stage,closest,dry)
    local a,r=v.attack,c.rt
    if not c.parking or not r.asyncCandidates or not dry or not c.S.enabled(c.w,"drive")
        or a.arrival-c.w.t<17 or a.defeated>0 or r.driveCleanup or r.ownershipCleanup
        or r.convoyFront or r.convoyRear or not c.parking.available(c,needed) then return end
    local q=c.C.sites[a.site]
    return {target=q,stage=stage,closest=closest,dry=dry,angle=math.atan2(q.y-v.y,q.x-v.x),probe=0,context=c}
end
function V.tick(c,v,map,x,y,z)
    local d=v.convoy
    d.context=c
    v.dir:tick(c.dt)
    if d.active then return active(c,v,d,map) end
    map.approach(c.w,x,y,z)
    return setup(c,v,d)
end
function V.clear(v)
    local d=v.convoy
    local c=d.context
    if d.active and c.w.war==v.attack then casualties(c,v,d) end
    for _,p in ipairs(v.actors) do
        if not same(c,p.h,p.model) then v.dir:untrack(p.h) end
    end
    for _,r in ipairs(d.cars or {}) do
        if not r.lost then history.lost(c,r,c.w) end
        if r.car and (d.active or not ours(c,r)) then r.releaseOnly=true end
    end
    c.rt.cleanupCast(v.dir)
    for j,r in ipairs(d.cars or {}) do c.parking.clear(c,r,keys[j]) end
end
function V.sweep(c)
    for _,key in ipairs(keys) do
        local car=c.rt[key]
        if car then
            if car.car and car.car==c.rt.car then car.releaseOnly=true end
            c.parking.sweep(c,key)
        end
    end
end
return V
