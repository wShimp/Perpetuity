local duty=Duty or require("./duty")
-- Contract transit is scoped to a single verified hunt party. No handles,
-- vehicle positions or pending requests enter the campaign. A failed
-- departure hands the SAME actors back to the pedestrian schedule.
local loadModule=require
local history=Vehicles or loadModule("./vehicles")
local zero=string.rep("\0",16)
-- Game 1.0.2.1 vehicle catalog. Check class and seat count at runtime too.
local fleet={
    car={"0xBF0A70C52349C98F","0xAC66DA55BED1EB5F"}, -- vise-validate: model-hash (Stanier G2 / Baller)
    bike={"0xBBE573F0B7DA49A8","0x10D323D555AC74DB"}, -- vise-validate: model-hash (Double-T / Sanchez)
    boat={"0xCA0D7CD291657C2A"}, -- vise-validate: model-hash (Dingus Como)
    airboat={"0x10880FEC5B245C35"}, -- vise-validate: model-hash (Airgator Airboat 09)
    heli={"0x7261F9EAA39B720E"}, -- vise-validate: model-hash (Maverick)
}
local classes={car="VEHICLE::IS_THIS_MODEL_A_CAR",bike="VEHICLE::IS_THIS_MODEL_A_BIKE",
    boat="VEHICLE::IS_THIS_MODEL_A_BOAT",airboat="VEHICLE::IS_THIS_MODEL_A_BOAT",heli="VEHICLE::IS_THIS_MODEL_A_HELI"}
local speed={car=8.5,bike=9,airboat=6.5,boat=7.5,heli=12}
local function gap(a,b)
    return (a.x-b.x)^2+(a.y-b.y)^2
end
local function bearing(a,b)
    return math.atan2(a.x-b.x,b.y-a.y)
end
local function classTask(d)
    if d.water then return "TASK::TASK_BOAT_MISSION" end
    if d.air then return "TASK::TASK_HELI_MISSION" end
    return "TASK::TASK_VEHICLE_DRIVE_TO_COORD"
end
local function supported(c,d)
    return c.parking and c.parking.available(c,{
        "PED::SET_PED_INTO_VEHICLE","PED::IS_PED_IN_ANY_VEHICLE","TASK::TASK_ENTER_VEHICLE",
        "TASK::TASK_LEAVE_ANY_VEHICLE","VEHICLE::SET_VEHICLE_ENGINE_ON","VEHICLE::GET_VEHICLE_MODEL_NUMBER_OF_SEATS",
        "ITEMSETS::CREATE_ITEMSET","ENTITY::_GET_ENTITIES_NEAR_POINT","ITEMSETS::GET_ITEMSET_SIZE",
        "MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD","WATER::GET_WATER_HEIGHT_NO_WAVES",
        "CAMERA::IS_SPHERE_VISIBLE","ENTITY::IS_ENTITY_ON_SCREEN",
        classes[d.mode],classTask(d),
    })
end

return function(c)
    local rt,call=c.rt,c.call
    local D={}
    local height,normal,ped=buffer.create(16),buffer.create(16),buffer.create(16)
    local function ground(x,y,z)
        buffer.writef32(normal,8,0)
        if call("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD","v3,buf,buf->b",x,y,z+5,height,normal)==true then
            return buffer.readf32(height,0),buffer.readf32(normal,8)
        end
        return nil
    end
    local function water(x,y,z)
        local ok=call("WATER::GET_WATER_HEIGHT_NO_WAVES","v3,buf->b",x,y,z+.5,height)
        if ok==true then return buffer.readf32(height,0) end
        if ok==false then return false end
        return nil
    end
    local function surface(d,x,y,z)
        local floor,slope=ground(x,y,z)
        if d.water then
            local level=water(x,y,z)
            if level and math.abs(level-z)<14 and (not floor or level-floor>(if d.mode=="airboat" then .35 else 1.15)) then
                return level
            end
            return
        end
        if not floor or not (math.abs(floor-z)<8 and slope>(if d.air then .98 else .9)) then return end
        local wet=water(x,y,floor)
        if wet==nil or (wet and wet>floor-.15) then return end
        if call("PATH::IS_POINT_ON_ROAD","v3->b",x,y,floor)==(not d.air) then return floor end
        return nil
    end
    -- Check depth across the hull or terrain under the wheelbase. Helicopters
    -- start on a dry, level clearing. Aerial points describe the flight only.
    local function footprint(d,p,a)
        local reach=if d.air then 6 elseif d.water then 2.7 elseif d.mode=="bike" then 1 else 2.2
        local width=if d.air then 4 elseif d.mode=="bike" then .38 else 1.1
        local u,v=-math.sin(a),math.cos(a)
        for _,l in ipairs({-reach,reach}) do
            for _,w in ipairs({-width,width}) do
                local z=surface(d,p.x+l*u+w*v,p.y+l*v-w*u,p.z)
                if not z or math.abs(z-p.z)>.55 then return false end
            end
        end
        return true
    end
    local function free(d,p)
        local reach=gap(rt,p)
        if reach<30^2 or reach>200^2 then return false end
        if reach<(if d.air then 140 else 90)^2 and
            call("CAMERA::IS_SPHERE_VISIBLE","v3,f32->b",p.x,p.y,p.z+1,if d.air then 9 else 4)~=false then return false end
        return call("INTERIOR::GET_INTERIOR_AT_COORDS","v3->i32",p.x,p.y,p.z+1)==0
            and call("VEHICLE::GET_CLOSEST_VEHICLE","v3,f32,u64,i32->h",p.x,p.y,p.z,if d.air then 13 else 8,0,0)==zero
            and call("PED::GET_CLOSEST_PED","v3,f32,b,b,buf,b,b,b,b->b",p.x,p.y,p.z,if d.air then 10 else 3.5,true,true,ped,true,true,true,true)==false
    end
    local function inside(h,p)
        return gap(h,p)<(h.radius-6)^2
    end
    local function channel(d,a,b)
        -- A wet destination on the other side of a causeway is not a route.
        local steps=math.clamp(math.ceil(math.sqrt(gap(a,b))/10),2,24)
        for i=1,steps-1 do
            local t=i/steps
            local x,y=a.x+(b.x-a.x)*t,a.y+(b.y-a.y)*t
            if not surface(d,x,y,a.z) then return false end
        end
        return true
    end
    -- Resolve one proposed waypoint at a time with bounded, local offsets.
    -- A blocked point may be skipped, never replaced by an unrelated road.
    local function probe(g,d)
        local h=g.hunt
        local hint=d.hints[d.index]
        if not hint then
            local n=#d.path
            if n<2 then return "no usable route" end
            if d.water and not channel(d,d.path[n],d.path[1]) then d.shuttle=true end
            d.start=d.path[1]
            d.heading=bearing(d.start,d.path[2])
            if not footprint(d,d.start,d.heading) then return "departure footprint" end
            if d.air then
                -- Keep the launch pad and the overhead waypoint separate.
                -- Otherwise every circuit orders a descent into the clearing.
                d.path[1]={x=d.start.x,y=d.start.y,z=math.max(d.start.z+35,h.z+d.lift)}
            end
            d.phase="load"
            return
        end
        local n,index=d.probes,d.index
        d.probes+=1
        local angle=n*2.39996
        local radius=if n==0 then 0 else (3+math.floor((n-1)/7)*6)
        local x,y=h.x+hint[1]+radius*math.cos(angle),h.y+hint[2]+radius*math.sin(angle)
        local anchor={x=x,y=y}
        local last=d.path[#d.path]
        if d.probes>=36 then d.probes,d.index=0,d.index+1 end
        if not inside(h,anchor) or (last and gap(anchor,last)<(if d.air then 30 else 18)^2) then return end
        local z
        if d.air and last then
            z=h.z+math.clamp(hint[3] or 47,35,65)
            local terrain=ground(x,y,z)
            if terrain and terrain>z-22 then return end
        else
            z=surface(d,x,y,h.z)
        end
        if not z then return end
        anchor.z=z
        if not last then
            if not free(d,anchor) then return end
            local nextPoint=d.hints[index+1]
            if not nextPoint then return end
            local a=bearing(anchor,{x=h.x+nextPoint[1],y=h.y+nextPoint[2]})
            if not footprint(d,anchor,a) then return end
            if d.air then d.lift=math.clamp(hint[3] or 47,35,65) end
        elseif d.water and not channel(d,last,anchor) then return end
        table.insert(d.path,anchor)
        if d.probes~=0 then d.probes,d.index=0,d.index+1 end
        return nil
    end

    local function same(h,id)
        if not h or h==zero or h==rt.me or duty.byHandle(rt,h) or not c.exists(h) then return false end
        local m=call("ENTITY::GET_ENTITY_MODEL","h->u64",h)
        return type(m)=="string" and m:upper()==id:upper()
    end
    local function alive(a)
        return same(a.h,a.model) and c.dead(a.h)==false and call("PED::IS_PED_A_PLAYER","h->b",a.h)==false
            and call("PED::IS_PED_INCAPACITATED","h->b",a.h)==false
    end
    -- Record all nearby vehicles before queueing. Reject occupied, moving,
    -- off-heading and ambiguous arrivals. Never substitute the nearest car.
    local function nearby(p)
        local set=call("ITEMSETS::CREATE_ITEMSET","b->i32",true)
        if type(set)~="number" or set<0 then return end
        local ok,list=pcall(function()
            local n=call("ENTITY::_GET_ENTITIES_NEAR_POINT","v3,f32,i32,i32->i32",p.x,p.y,p.z,23,set,2)
            if type(n)~="number" or n<0 or n>32 or n~=call("ITEMSETS::GET_ITEMSET_SIZE","i32->i32",set) then return end
            local result={}
            for i=0,n-1 do
                local item=call("ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET","i32,i32->i32",i,set)
                if type(item)~="number" then return end
                local h=call("MISC::_GET_VEHICLE_FROM_INDEXED_ITEM","i32->h",item)
                if not h or not c.exists(h) then return end
                result[h]=true
            end
            return result
        end)
        call("ITEMSETS::DESTROY_ITEMSET","i32->",set)
        if ok then return list end
        return nil
    end
    local function occupant(d,i)
        return call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",d.car,i)
    end
    local function empty(d)
        if d.car==rt.car or call("VEHICLE::GET_VEHICLE_MAX_NUMBER_OF_PASSENGERS","h->i32",d.car)~=d.seats-1 then return false end
        for i=-1,d.seats-2 do
            if occupant(d,i)~=zero or call("VEHICLE::IS_VEHICLE_SEAT_FREE","h,i32->b",d.car,i)~=true then return false end
        end
        return true
    end
    local function match(d)
        local p=d.start
        local list=nearby(p)
        if not list then return end
        local found
        for h in pairs(list) do
            if d.before[h] or not same(h,d.model) then continue end
            d.car=h
            local x,y,z=c.pos(h)
            local a=call("ENTITY::GET_ENTITY_HEADING","h->f32",h)
            local s=call("ENTITY::GET_ENTITY_SPEED","h->f32",h)
            if not z or (x-p.x)^2+(y-p.y)^2>1.7^2 or math.abs(z-p.z)>2.2 or not a or math.cos(a-d.heading)<.96
                or not s or s>1.8 or c.dead(h)~=false or not empty(d) then
                d.before[h]=true
            elseif found then
                d.ambiguous,d.car=true,nil
                return
            else found=h end
            d.car=nil
        end
        d.car=found
        return found
    end
    local function release(d)
        if d.loading then
            call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED","u64->",d.model)
            d.loading=nil
        end
    end
    local pending
    function D.sweep(dt)
        local d=pending
        if not d then return end
        d.waited+=dt or 0
        if not d.car and not d.ambiguous and d.waited<3 then match(d) end
        if d.car and same(d.car,d.model) then
            local buf=buffer.create(16)
            buffer.writestring(buf,0,d.car,16)
            if not d.relinquish and not d.deleted and empty(d) and d.waited<3 then
                call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY","h,b,b->",d.car,true,true)
                call("ENTITY::DELETE_ENTITY","buf->",buf)
                d.deleted=true
                if c.exists(d.car) then return end
            elseif not d.relinquish and d.waited<1 and d.car~=rt.car then return
            else call("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED","buf->",buf) end
        elseif not d.car and not d.ambiguous and d.waited<3 then return end
        release(d)
        pending=nil
    end
    local function retire(d)
        if d.retired then return end
        d.retired=true
        if not d.queued then
            release(d)
            return
        end
        d.waited=0
        pending=d
        D.sweep(0)
    end
    function D.clear(g)
        if not g then return end
        if g.ride then history.lost(c,g.ride,g.world) retire(g.ride) end
        g.ride,g.seated,g.riding=nil,nil,nil
    end
    local function aboard(d)
        return d.car and d.car~=rt.car and same(d.car,d.model)
            and occupant(d,-1)==d.crew[1].h and alive(d.crew[1])
    end
    local function cleanSeats(d)
        if not same(d.car,d.model) or d.car==rt.car or c.dead(d.car)~=false then return false end
        for i=-1,d.seats-2 do
            local h=occupant(d,i)
            local a=d.crew[i+2]
            if h~=zero and (not a or a.h~=h or not same(h,a.model)) then return false end
        end
        return true
    end
    local function disembark(d)
        if not d.car or not d.boarded or d.leaving or not cleanSeats(d) then return end
        -- Do not order a jump out of a moving vehicle, over water, or
        -- under a turning rotor. Preserve normal escape and combat AI.
        if d.water or (call("ENTITY::GET_ENTITY_SPEED","h->f32",d.car) or 100)>2 then return end
        if d.air then
            local x,y,z=c.pos(d.car)
            if not z or math.abs(d.start.z-z)>2.5 or (x-d.start.x)^2+(y-d.start.y)^2>25 then return end
            call("VEHICLE::SET_VEHICLE_ENGINE_ON","h,b,b,b->",d.car,false,true,false)
        end
        d.leaving=true
        for i,a in ipairs(d.crew) do
            if alive(a) and occupant(d,i-2)==a.h then call("TASK::TASK_LEAVE_ANY_VEHICLE","h,i32,i32->",a.h,0,0) end
        end
    end
    local function cancel(d)
        if d.boarded and not d.started then
            for i,a in ipairs(d.crew) do
                if alive(a) and call("PED::IS_PED_IN_ANY_VEHICLE","h,b,b,b->b",a.h,false,false,false)==false then
                    call("TASK::CLEAR_PED_TASKS","h,b->",a.h,true)
                end
            end
        end
        disembark(d)
    end
    function D.interrupt(g)
        local d=g.ride
        if not d then return false end
        local now=g.world and g.world.t or 0
        if not d.interrupted then
            d.interrupted=true
            history.lost(c,d,g.world)
            cancel(d)
            d.watchStop=now+.5
            if not d.car then retire(d) end
        elseif not d.water and not d.air and not d.leaving and now>=d.watchStop then
            -- An alert while driving must not force the target off a
            -- moving motorcycle. Wait for a safe stop before combat.
            d.watchStop=now+.5
            disembark(d)
        end
        local active=not d.retired and aboard(d) or false
        g.riding,g.seated=active,active
        return active
    end
    local function stop(g,d,why)
        history.lost(c,d,g.world)
        if c.log then c.log("Contract transport / "..d.mode.." / "..tostring(why)) end
        if not d.interrupted then cancel(d) end
        if d.car and not cleanSeats(d) then d.relinquish=true end
        retire(d)
        g.riding,g.seated,g.rideFallback,g.ride=false,false,true,nil
        return false
    end
    local function book(g,d)
        if not d.loading then
            call("STREAMING::REQUEST_MODEL","u64->",d.model)
            d.loading=d.age
        end
        if d.age-d.loading>5 then return "model timeout" end
        if call("STREAMING::HAS_MODEL_LOADED","u64->b",d.model)~=true then return end
        local seats=call("VEHICLE::GET_VEHICLE_MODEL_NUMBER_OF_SEATS","u64->i32",d.model)
        if not seats or seats%1~=0 or seats<#d.crew or seats>12 or call(classes[d.mode],"u64->b",d.model)~=true then return "model or seats" end
        d.seats=seats
        local p=d.start
        if not free(d,p) or not footprint(d,p,d.heading) then return "departure blocked" end
        d.before=nearby(p)
        if not d.before then return "traffic unavailable" end
        local taken=call("VISE::_CREATE_VEHICLE","u64,v3,f32->i32",d.model,p.x,p.y,p.z+.5,d.heading)
        if taken==0 then return end
        if taken~=1 then return "vehicle declined" end
        d.queued,d.phase=d.age,"wait"
        return nil
    end
    local function board(g,d)
        if d.age-d.queued>3 then return "vehicle timeout" end
        if not match(d) then
            if d.ambiguous then return "ambiguous arrival" end
            return
        end
        release(d)
        local boardNormally=g.hunt.found or gap(rt,d.start)<70^2
        local reach=0
        for _,a in ipairs(d.crew) do
            if not alive(a) or call("PED::IS_PED_IN_ANY_VEHICLE","h,b,b,b->b",a.h,true,false,false)~=false then return "party unavailable" end
            local x,y,z=c.pos(a.h)
            if not z then return "party moved" end
            reach=math.max(reach,(x-d.start.x)^2+(y-d.start.y)^2)
            if (x-rt.x)^2+(y-rt.y)^2<65^2 or call("ENTITY::IS_ENTITY_ON_SCREEN","h->b",a.h)~=false then boardNormally=true end
        end
        if boardNormally and reach>(if d.water then 8 else 32)^2 then return "boarding in view" end
        if not cleanSeats(d) or not empty(d) then
            d.relinquish=true
            return "seat taken"
        end
        call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY","h,b,b->",d.car,true,true)
        d.boarded,d.phase,d.timeout=d.age,"seat",if boardNormally then 13 else 2
        for i,a in ipairs(d.crew) do
            call("TASK::CLEAR_PED_TASKS","h,b->",a.h,true)
            if boardNormally then
                call("TASK::TASK_ENTER_VEHICLE","h,h,i32,i32,f32,i32->",a.h,d.car,12000,i-2,1.6,0)
            else
                call("PED::SET_PED_INTO_VEHICLE","h,h,i32->",a.h,d.car,i-2)
            end
        end
        return nil
    end
    local function drive(g,d)
        local q=d.path[d.nextPoint]
        local h=d.crew[1].h
        local pace=speed[d.mode]
        -- GTA VI 1.0.2.1 signatures, including both trailing heli
        -- vectors. Mission 4 is a trip to a fixed point without a target.
        if d.air then
            call("TASK::TASK_HELI_MISSION","h,h,h,h,v3,i32,f32,f32,f32,i32,f32,i32,v3,v3->",
                h,d.car,zero,zero,q.x,q.y,q.z,4,pace,8,-1,24,18,0,0,0,0,0,0,0)
        elseif d.water then
            call("TASK::TASK_BOAT_MISSION","h,h,h,h,v3,i32,f32,u32,f32,i32->",
                h,d.car,zero,zero,q.x,q.y,q.z,4,pace,0x800000,5,0)
        else
            -- Keep the legacy model slot in this ABI, even though the
            -- engine ignores it. Both the driver and the car are explicit.
            call("TASK::TASK_VEHICLE_DRIVE_TO_COORD","h,h,v3,f32,i32,u64,i32,f32,f32->",
                h,d.car,q.x,q.y,q.z,pace,0,d.model,0x104083,4,7)
        end
        d.ordered=d.age
    end
    local function seat(g,d)
        if not cleanSeats(d) then return "vehicle changed" end
        for i,a in ipairs(d.crew) do
            if not alive(a) then return "passenger unavailable" end
            if occupant(d,i-2)==a.h then continue end
            if d.age-d.boarded<=d.timeout then return end
            -- Never strand a seated pilot on a boat because a guard
            -- missed boarding. Keep that guard at the departure point.
            if not d.water or i==1 or not aboard(d)
                or call("PED::IS_PED_IN_ANY_VEHICLE","h,b,b,b->b",a.h,false,false,false)~=false then
                return "boarding timed out"
            end
            call("TASK::CLEAR_PED_TASKS","h,b->",a.h,true)
            if a.p then
                call("TASK::TASK_GO_TO_COORD_ANY_MEANS","h,v3,f32,h,b,u32,f32->",a.h,a.p.x,a.p.y,a.p.z,1,zero,false,0,-1)
            end
        end
        call("VEHICLE::SET_VEHICLE_ENGINE_ON","h,b,b,b->",d.car,true,true,false)
        if d.air then call("VEHICLE::SET_HELI_BLADES_FULL_SPEED","h->",d.car) end
        if d.water then call("VEHICLE::SET_BOAT_ANCHOR","h,b->",d.car,false) end
        d.nextPoint,d.direction,d.last,d.progress=2,1,d.start,d.age
        d.started,d.phase,d.check=d.age,"travel",d.age+.25
        g.seated,g.rideLeg=true,0
        history.contract(g,d)
        drive(g,d)
        return nil
    end
    local function advance(d)
        -- Reflect at either end of an open channel, including after a
        -- retry or detour. Only circuits with a checked closure can wrap.
        if d.shuttle and d.nextPoint==#d.path then d.direction=-1
        elseif d.shuttle and d.nextPoint==1 then d.direction=1 end
        d.nextPoint=(d.nextPoint+d.direction-1)%#d.path+1
    end
    local function travel(g,d)
        if d.age<d.check then return end
        d.check=d.age+.33
        if not cleanSeats(d) or not aboard(d) then return "driver or vehicle changed" end
        local x,y,z=c.pos(d.car)
        if not z then return "vehicle lost" end
        local p={x=x,y=y,z=z}
        local goal=d.path[d.nextPoint]
        local distance=gap(goal,p)
        if gap(d.last,p)>3^2 or math.abs(z-d.last.z)>3 then
            d.progress,d.last=d.age,p
            if d.motor and not d.motor.unit.moved and gap(d.start,p)>10^2 then history.travel(g.world,d) end
        end
        if distance<(if d.air then 14 else 9)^2 and (not d.air or math.abs(goal.z-z)<18) then
            g.rideLeg+=1
            advance(d)
            d.retries,d.progress,d.last=0,d.age,p
            drive(g,d)
        elseif gap(g.hunt,p)>(g.hunt.radius-3)^2 then
            -- An unexpected detour may not carry the target off the map.
            if d.age-d.ordered>3 then
                local near,dist=nil,math.huge
                for i,q in ipairs(d.path) do
                    local delta=gap(q,p)
                    if delta<dist and (not d.water or channel(d,p,q)) then near,dist=i,delta end
                end
                if not near then
                    d.ordered=d.age
                    return
                end
                d.nextPoint=near
                drive(g,d)
            end
        elseif d.age-d.progress>9 or d.age-d.ordered>34 then
            d.retries=(d.retries or 0)+1
            if d.retries>2 and not d.water and (not d.air or math.abs(z-d.start.z)<2.5) then return "blocked departure" end
            if d.retries%2==0 then
                -- A boat reverses to the last proven water point, never
                -- cuts across an unprobed bank to recover.
                d.direction=-d.direction
                advance(d)
            end
            d.progress=d.age
            drive(g,d)
        end
        return nil
    end
    local function begin(g,plan)
        local list=fleet[plan.mode]
        if pending or not list or not plan.route or #plan.route<2 or (g.anchor and g.anchor.interior) then return end
        local choice=if plan.mode=="bike" then 1+(plan.guards or 0) else 1+((g.hunt.index or 1)%#list)
        local d={mode=plan.mode,water=plan.mode=="boat" or plan.mode=="airboat",air=plan.mode=="heli",phase="probe",
            model=list[choice] or list[1],path={},crew={},hints=plan.route,shuttle=plan.shuttle,index=1,probes=0,age=0}
        if not supported(c,d) then return end
        for _,a in ipairs(g.actors) do
            if a.h==g.lead then table.insert(d.crew,1,a)
            elseif not a.loss then table.insert(d.crew,a) end
        end
        if not d.crew[1] or d.crew[1].h~=g.lead or (d.mode=="bike" and #d.crew>2) then return end
        g.ride=d
        return d
    end
    function D.tick(g,plan,dt)
        if g.rideFallback or not g.lead or not g.ready or not plan or not fleet[plan.mode] then return false end
        if g.ended or g.alert then return D.interrupt(g) end
        local d=g.ride or begin(g,plan)
        if not d then
            g.rideFallback=true
            return false
        end
        if d.interrupted then return D.interrupt(g) end
        g.riding=true
        if d.phase=="probe" and gap(rt,g.hunt)>180^2 then return true end
        d.age+=dt
        local reason
        if d.phase=="probe" then
            for _=1,4 do
                reason=probe(g,d)
                if reason or d.phase~="probe" then break end
            end
        elseif d.phase=="load" then reason=book(g,d)
        elseif d.phase=="wait" then reason=board(g,d)
        elseif d.phase=="seat" then reason=seat(g,d)
        elseif d.phase=="travel" then reason=travel(g,d) end
        if reason then return stop(g,d,reason) end
        return true
    end
    return D
end
