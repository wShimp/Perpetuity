local duty=(Extended and Extended.duty) or require("./duty")
-- On-site activity uses only members already identified by the roster.
-- One parked car per visit, never a traffic car. All state dies with the site.
local loadModule=require
local parking=(DriveBy or loadModule("./driveby")).parking
local api={}
local zero=string.rep("\0",16)
local key="ownershipCleanup"
-- Four-seat models and standing scenarios from the VISE 1.0.2.1 catalogs.
-- The owner chooses the car and the two gestures at the end of a round.
local styles={
    Crew={"0xAC66DA55BED1EB5F","stand_checkmap","stand_drink"}, -- vise-validate: model-hash (Baller)
    S4S={"0x334A71C4C0F2E29E","stand_drink_gangvibe","stand_generic_gangvibe"}, -- vise-validate: model-hash (Primo)
    M7={"0x8DB3B5E206EACA67","stand_smoke_gangvibe","stand_armscrossed_gangvibe"}, -- vise-validate: model-hash (Emperor)
    Kingfishers={"0x109C27150483CB0F","stand_checkmap","stand_smoke"}, -- vise-validate: model-hash (Dorado)
    FinalChapter={"0x6CA96923A869BA29","stand_armscrossed_gangvibe_smoke","stand_drink"}, -- vise-validate: model-hash (Arcturus)
    Kolt={"0x98DF87F7F6F8963D","stand_tablet","stand_write_notebook"}, -- vise-validate: model-hash (Rebla GTS)
    Polilla={"0xF859BABFBA9680C7","stand_cellphone_gangvibe","stand_drink_gangvibe"}, -- vise-validate: model-hash (Intruder)
    PTT={"0xD955DFF62D34D472","stand_clipboard_inventory","stand_cellphone_gangvibe"}, -- vise-validate: model-hash (Impaler)
    Guardia={"0x2E0B7176D1978A5C","stand_inspect","stand_armscrossed"}, -- vise-validate: model-hash (Dubsta)
    Independent={"0x096412BE222F408B","stand_write_notebook","stand_smoke"}, -- vise-validate: model-hash (Feroci)
}

local height,normal=buffer.create(4),buffer.create(16)
local function floorAt(call,x,y,z)
    buffer.writef32(normal,8,0)
    if call("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD","v3,buf,buf->b",x,y,z+2,height,normal)~=true
        or buffer.readf32(normal,8)<.985 then return nil end
    local floor=buffer.readf32(height,0)
    if math.abs(floor-z)>2 or call("PATH::IS_POINT_ON_ROAD","v3->b",x,y,floor)~=false then return nil end
    return floor
end
-- Find level ground on the site side of a road. The box covers a full
-- vehicle at any heading, including headroom above the four wheel probes.
local function shoulder(c,s,d)
    local call,p=c.call,s.center
    local a,r=d.probe*math.pi/8,12+8*math.floor(d.probe/16)
    d.probe+=1
    local u,v=math.cos(a),math.sin(a)
    local x,y=p.x+r*u,p.y+r*v
    if call("PATH::IS_POINT_ON_ROAD","v3->b",x+6*u,y+6*v,p.z)~=true then return end
    local z=floorAt(call,x,y,p.z)
    if not z or (x-c.rt.x)^2+(y-c.rt.y)^2<17^2
        or call("INTERIOR::GET_INTERIOR_AT_COORDS","v3->i32",x,y,z+1)~=0 then return end
    local wet=call("WATER::GET_WATER_HEIGHT_NO_WAVES","v3,buf->b",x,y,z+.5,height)
    if wet~=false and not (wet==true and buffer.readf32(height,0)<z-.3) then return end
    for _,side in ipairs({-1.3,1.3}) do
        for _,along in ipairs({-2.8,2.8}) do
            local h=floorAt(call,x+u*side-v*along,y+v*side+u*along,z)
            if not h or math.abs(h-z)>.16 then return end
        end
    end
    local id=call("SHAPETEST::START_SHAPE_TEST_BOX","v3,v3,v3,i32,i32,h,i32->i32",
        x,y,z+1.4,6,6,2.2,0,0,0,2,511,zero,0)
    if type(id)=="number" and id>0 then
        d.box,d.at=id,d.age
        d.candidate,d.heading={x=x,y=y,z=z},a
    end
end
local hit,point,norm,entity=buffer.create(16),buffer.create(16),buffer.create(16),buffer.create(16)
local function checkBox(c,d)
    buffer.writei32(hit,0,1)
    local status=c.call("SHAPETEST::GET_SHAPE_TEST_RESULT","i32,buf,buf,buf,buf,b->u32",d.box,hit,point,norm,entity,false)
    if status==1 and d.age-d.at<.6 then return end
    d.box=nil
    if status==2 and buffer.readi32(hit,0)==0 then d.start=d.candidate end
end
local function stopCar(c,o,reason)
    local d=o.vehicle
    if not d then return end
    o.vehicle=nil
    if d.car and not parking.still(c,d) then d.releaseOnly=true end
    parking.clear(c,d,key)
    if reason then c.log("Parking skipped / "..o.owner.." / "..reason) end
end
local function park(c,s,o)
    local d=o.vehicle
    if not d then return end
    d.age+=c.dt
    if d.car then
        if d.age>=(d.check or 0) then
            d.check=d.age+.5
            if not parking.still(c,d) then stopCar(c,o) end
        end
        return
    end
    if d.age>12 then
        stopCar(c,o,"timeout")
        return
    end
    if d.box then checkBox(c,d) end
    if not d.start then
        if d.box then return end
        if d.probe>=48 then
            stopCar(c,o,"no clear shoulder")
            return
        end
        for _=1,2 do
            shoulder(c,s,d)
            if d.box or d.probe>=48 then break end
        end
        return
    end
    local status,why=parking.prepare(c,d)
    if status=="failed" then stopCar(c,o,why)
    elseif status=="ready" then
        d.check=d.age+1
        if c.S and c.S.bank then c.S.bank.vehicle(c.w,s.owner) end
        c.log("Parked / "..s.center.label.." / "..s.owner)
    end
end

local function calm(call,h)
    return call("PED::IS_PED_IN_COMBAT","h,h->b",h,zero)==false
        and call("PED::IS_PED_SHOOTING","h->b",h)==false
end
-- The original scripts keep their posts and routines. A converted guard,
-- hired companion, injured member, or actor with combat orders never moves.
local function eligible(c,s,a)
    local r,call,h=c.rt,c.call,a.h
    if a.owner~=s.owner or s.roster[h]~=a or not a.identity or (a.role~="head" and a.role~="guard")
        or (a.role=="head" and (r.focus~=h or a.identity.uid~=s.uid))
        or a.staff or a.transferred or a.reinforcement or a.down or a.killed or a.prone or a.calm
        or a.against or a.intruder or a.objective or a.warnedAt or a.postBlock
        or h==r.me or duty.byHandle(r,h) or not c.exists(h) or c.dead(h)~=false then return end
    local model=call("ENTITY::GET_ENTITY_MODEL","h->u64",h)
    if type(model)~="string" then return end
    if a.onDuty and not a.resident and s.guest then
        if not a.group or a.site~=s.i or model:upper()~=a.model
            or call("PED::GET_PED_RELATIONSHIP_GROUP_HASH","h->u32",h)~=a.group then return end
    else
        if s.owner==c.C.player or not (a.arrived and s.guest or
            (a.resident and call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)==false)) then return end
        local matched=false
        for _,id in ipairs(c.C.groups[s.owner].models) do
            if id:upper()==model:upper() then
                matched=true
                break
            end
        end
        if not matched then return end
    end
    local x,y,z=c.pos(h)
    if not z or (x-s.center.x)^2+(y-s.center.y)^2>38^2 or math.abs(z-s.center.z)>3
        or (x-r.x)^2+(y-r.y)^2<3^2 or (call("ENTITY::GET_ENTITY_SPEED","h->f32",h) or 1)>=.25
        or call("PED::IS_PED_A_PLAYER","h->b",h)~=false or call("PED::IS_PED_HUMAN","h->b",h)~=true
        or call("PED::_IS_PED_A_COP","h->b",h)~=false or call("PED::IS_PED_FLEEING","h->b",h)~=false
        or call("PED::IS_PED_INCAPACITATED","h->b",h)~=false or call("PED::IS_PED_RAGDOLL","h->b",h)~=false
        or call("PED::IS_PED_FALLING","h->b",h)~=false or call("ENTITY::IS_ENTITY_IN_WATER","h->b",h)~=false
        or call("PED::IS_PED_IN_ANY_VEHICLE","h,b,b,b->b",h,true,false,false)~=false
        or call("PED::IS_PED_USING_ANY_SCENARIO","h,b->b",h,false)~=false or not calm(call,h) then return end
    return {x=x,y=y,z=z,h=h,actor=a}
end
local function gesture(c,p,name)
    if c.NPC.set_scenario then
        pcall(c.NPC.set_scenario,p.h,name,{duration_ms=6000,keep_blocking=true})
    end
end
local function near(c,a,b,radius)
    return math.abs(a.z-b.z)<1.6 and (a.x-b.x)^2+(a.y-b.y)^2<=radius^2
        and c.call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",a.h,b.h,true,false)==true
end
local function rounds(c,s,o)
    local t=c.w.t
    if t<o.nextAt or (s.shift and s.shift.check) then return end
    o.nextAt=t+3
    local plan,now=c.w.plan,c.w.lastCalendar
    if plan and plan.site==s.i and plan.uid==s.uid and plan.at and now and plan.at-now<=3600 then return end
    local a,b
    for _,row in ipairs(c.rt.actors) do
        if row.against or row.intruder or row.calm or row.role=="raider" then return end
        if not (a and b) then
            local p=eligible(c,s,row)
            if p then
                if row.role=="guard" and not a then a=p else b=p end
            end
        end
    end
    if not a and not b then return end
    if not a and o.phase=="return" and t<o.busyUntil-8 then return end
    local style=styles[s.owner]
    local d=o.vehicle
    local car=d and d.car and parking.still(c,d) and {h=d.car,x=d.start.x,y=d.start.y,z=d.start.z}
    if o.phase=="face" and a and b and near(c,a,b,4) then
        gesture(c,a,style[2])
        gesture(c,b,style[3])
    elseif o.phase=="meet" and a and b and near(c,a,b,4) then
        c.call("TASK::TASK_TURN_PED_TO_FACE_COORD","h,v3,i32->",a.h,b.x,b.y,b.z,1200)
        c.call("TASK::TASK_TURN_PED_TO_FACE_COORD","h,v3,i32->",b.h,a.x,a.y,a.z,1200)
        o.phase,o.nextAt="face",t+1.4
        return
    elseif not o.phase and a and car and near(c,a,car,24) and not near(c,a,car,4) then
        c.call("TASK::TASK_GO_TO_ENTITY","h,h,i32,f32,f32->",a.h,car.h,8500,2.6,1.1)
        o.phase,o.nextAt,o.busyUntil="return",t+9,t+23
        return
    elseif not o.phase and a and b and not a.actor.resident and c.NPC.set_ambient_wander and near(c,a,b,12) then
        -- A director guard can still cover a small loop without a car.
        -- Anchor at the partner so the post cannot drift on each round.
        local ok,walk=pcall(c.NPC.set_ambient_wander,a.h,{x=b.x,y=b.y,z=b.z,
            radius=6,min_length=3,time_between_walks=4,keep_blocking=true})
        if ok and walk then
            o.phase,o.nextAt,o.busyUntil="return",t+7,t+22
            return
        end
    elseif (o.phase=="return" or not o.phase) and a and b and near(c,a,b,25) then
        local close=near(c,a,b,4)
        if not close then c.call("TASK::TASK_GO_TO_ENTITY","h,h,i32,f32,f32->",a.h,b.h,9000,1.9,1.1) end
        o.phase,o.nextAt,o.busyUntil="meet",t+(if close then .1 else 9.5),t+19
        return
    else
        gesture(c,a or b,style[2])
    end
    o.phase,o.nextAt,o.busyUntil=nil,t+24,t+7
end

function api.clear(c,s)
    if s and s.ownership then
        stopCar(c,s.ownership)
        s.ownership=nil
    end
end
function api.sweep(c)
    parking.sweep(c,key)
end
function api.tick(c:any,s:any)
    local w,r=c.w,c.rt
    local b=w.bases[s.i]
    local style=styles[s.owner]
    if not style or not b or not r.ready or r.stopped or r.scene~=s or s.center.retired
        or s.handoff or s.battle or w.claim or (w.war and w.war.site==s.i)
        or (w.job and w.job.active and w.job.site==s.i) or b.owner~=s.owner or b.vacantUntil or b.head.due
        or b.head.uid~=s.uid or (s.ownership and (s.ownership.owner~=s.owner or s.ownership.uid~=s.uid)) then
        api.clear(c,s)
        return
    end
    local o=s.ownership
    if o and o.vehicle and o.vehicle.car then park(c,s,o) end
    if s.seen or s.alert or c.ui.open or c.ui.talk or r.visit or (w.t-s.since)<4
        or (s.center.x-r.x)^2+(s.center.y-r.y)^2>85^2 then
        if o and o.vehicle and not o.vehicle.car then stopCar(c,o) end
        return
    end
    if not o then
        o={owner=s.owner,uid=s.uid,nextAt=w.t+5}
        s.ownership=o
        if not r[key] and not r.driveCleanup and parking.available(c,
            {"SHAPETEST::START_SHAPE_TEST_BOX","SHAPETEST::GET_SHAPE_TEST_RESULT"}) then
            o.vehicle={age=0,probe=0,model=style[1]}
        end
    end
    if w.t>=(o.check or 0) then
        o.check=w.t+.5
        o.quiet=c.call("PLAYER::GET_PLAYER_WANTED_LEVEL","h->i32",r.me)==0 and calm(c.call,r.me)
    end
    if o.quiet then
        if o.vehicle and not o.vehicle.car then park(c,s,o) end
        rounds(c,s,o)
    elseif o.vehicle and not o.vehicle.car then stopCar(c,o) end
end
return api
