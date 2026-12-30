-- Furniture is scoped to the loaded site. A request ID, a streamed entity
-- and an available interaction are three distinct things. None are saved.
local H={}
local props={
    -- Identified in the GTA 1.0.2.1 model list. Keep the bed first so its
    -- larger footprint gets first refusal. Pair machines and paired lockers.
    {"bed","0x95758A55E86A7159","0xE8175E4066E81080"}, -- vise-validate: model-hash prop_am_bed_double_nm16_apt_1_02a, prop_am_mattress_queen_megarig_01a
    {"locker","0x905AF98C04C5668C"}, -- vise-validate: model-hash prop_am_toolbox_05a
    {"coffee","0xCA1EB949EE05B38A"}, -- vise-validate: model-hash prop_am_vending_coffee_01a
    {"snack","0xB82F4058E281CD4F"}, -- vise-validate: model-hash prop_am_vending_snacks_01a
    {"clothes","0x55D4C39A585BCD93","0x59F6316D9E608EB4"}, -- vise-validate: model-hash prop_am_furnset02_wardrobe_01a, prop_am_locker_changing_01a
    {"guns","0xBE5C4E13D5DF45FE"}, -- vise-validate: model-hash prop_am_locker_02b
}
local beside={locker="bed",coffee="locker",snack="coffee",clothes="locker",guns="clothes"}
local zero=string.rep("\0",16)
local function number(x) return type(x)=="number" and math.abs(x)<50000 end
local function handle(h) return type(h)=="string" and #h==16 and h~=zero end
local function close(a,b,r)
    return a and a.x and a.y and (a.x-b.x)^2+(a.y-b.y)^2<r*r
end
local function release(c,p)
    if p.req then
        c.call("VISE::_CREATE_RELEASE","u32->b",p.req)
        p.req=nil
    end
    if p.stream then
        c.call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED","u64->",p.model)
        p.stream=nil
    end
end

-- Accept only the handle returned for this exact request. Do not adopt
-- nearby objects of the same model, even if the request is late or lost.
local function receive(c,p)
    local state,h=c.call("VISE::_CREATE_RESULT","u32->i32,h",p.req)
    if state==1 or state==nil then return end
    if state==2 and handle(h) and h~=c.rt.me then p.h=h end
    release(c,p)
    return true
end
local function belongs(c,p)
    if not p.h or p.h==c.rt.me or not c.exists(p.h) then return false end
    local object=c.call("ENTITY::IS_ENTITY_AN_OBJECT","h->b",p.h)
    if object~=true then return object end
    local model=c.call("ENTITY::GET_ENTITY_MODEL","h->u64",p.h)
    if type(model)~="string" then return nil end
    if model:upper()~=p.model:upper() then return false end
    local x,y,z=c.pos(p.h)
    if not (number(x) and number(y) and number(z)) then return nil end
    -- Before final alignment a create can offset the pivot by the model
    -- radius. Later, reject moved objects instead of repossessing them.
    return math.abs(x-p.px)<.24 and math.abs(y-p.py)<.24
        and math.abs(z-p.pz)<(if p.settled then .2 else p.height+1)
end
-- The game owns the interaction and inventory. This module owns only the
-- two tracked objects it places and any new local blips it creates on them.
-- Use the game's pickup-object / pickup-weapon styles, never a GPS route.
local styles={clothes=0x7D199FA6,guns=0x63351D54}
local function attached(c,p)
    return c.call("MAP::GET_BLIP_FROM_ENTITY","h,u32->i32",p.h,0)
end
local function unlink(c,p,ours)
    local id=p.blip
    if not id then return end
    p.blip=nil
    -- A streamed-out entity may be replaced. Never clear the interaction
    -- on a replacement. The handle below is exclusively our own marker.
    if ours and attached(c,p)==id then
        c.call("ENTITY::_CLEAR_ENTITY_INTERACTION_BLIP","h->",p.h)
    end
    -- A recycled ID may now point to another object elsewhere.
    local x,y,z=c.call("MAP::GET_BLIP_COORDS","i32->v3",id)
    if number(x) and number(y) and number(z) and (x~=0 or y~=0 or z~=0)
        and (x-p.px)^2+(y-p.py)^2+(z-p.pz)^2>9 then return end
    local cell=buffer.create(4)
    buffer.writei32(cell,0,id)
    c.call("MAP::REMOVE_BLIP","buf->",cell)
end
local function storage(c,p)
    local rt=c.rt
    if rt.car or math.abs(rt.z-p.z)>3 or not close(rt,p,if p.blip then 20 else 16) then
        unlink(c,p,true)
        return
    end
    local old=attached(c,p)
    if type(old)~="number" then return end
    if p.blip and old~=p.blip then
        unlink(c,p,true)
        p.retry=c.w.t+2
        return
    end
    if old~=0 and old~=-1 or c.w.t<(p.retry or 0) then return end
    p.retry=c.w.t+(if close(rt,p,4) then .35 else 1)
    -- A furniture model by itself doesn't make a usable wardrobe. Wait
    -- for evidence on this particular object before advertising it.
    local hash=c.call("ENTITY::_GET_LINKED_INTERACTION_HASH_OF_ENTITY","h->u32",p.h)
    local linked=type(hash)=="number" and hash>0 and hash<4294967295
    if not linked then
        if not close(rt,p,4) then return end
        local focus=buffer.create(16)
        if not c.call("PLAYER::GET_PLAYER_INTERACTION_TARGET_ENTITY","i32,buf,b,b->b",0,focus,false,false)
            or buffer.readstring(focus,0,16)~=p.h then return end
    end
    local id=c.call("MAP::BLIP_ADD_FOR_ENTITY","u32,h,u32,i32,v3,b->i32",
        styles[p.key],p.h,0,0,0,0,0,false)
    if type(id)~="number" or id==0 or id==-1 then return end
    p.blip=id
    if attached(c,p)~=id then unlink(c,p,false) return end
    c.call("ENTITY::_SET_ENTITY_INTERACTION_BLIP","h,i32->",p.h,id)
    if c.log then c.log("Stock interaction / "..p.key.." / native marker attached / "..p.model) end
end
local function dispose(c,p,last)
    if p.req and not receive(c,p) and not last then return false end
    release(c,p)
    -- An unreadable model or position is temporarily unusable. Keep
    -- tracking it for a bounded retry. A known mismatch ends ownership.
    local ours=belongs(c,p)
    if p.blip then unlink(c,p,ours==true) end
    if ours~=true then return ours==false or last end
    c.call("OBJECT::DELETE_OBJECT","buf->",buffer.fromstring(p.h))
    p.tries=(p.tries or 0)+1
    return last or p.tries>=3 or not c.exists(p.h)
end
local function retire(c,p)
    if not p or dispose(c,p,false) then return end
    local rt=c.rt
    rt.propCleanup=rt.propCleanup or {}
    p.delay=0
    table.insert(rt.propCleanup,p)
end
function H.sweep(c)
    local pending=c.rt.propCleanup
    if not pending then return end
    for i=#pending,1,-1 do
        local p=pending[i]
        p.delay+=c.dt
        if dispose(c,p,p.delay>=15) then table.remove(pending,i) end
    end
    if #pending==0 then c.rt.propCleanup=nil end
end
function H.clear(c,s)
    if not s then return end
    local q=s.furniture
    if not q then return end
    s.furniture=nil
    retire(c,q.work)
    for _,p in pairs(q.installed) do retire(c,p) end
    s.homeProps=nil
end
function H.shutdown(c)
    H.clear(c,c.rt.scene)
    for _,p in ipairs(c.rt.propCleanup or {}) do dispose(c,p,true) end
    c.rt.propCleanup=nil
end

local function vector() return buffer.create(32) end
local low,high,normal,ground=vector(),vector(),vector(),vector()
local function bounds(call,p)
    -- Model-space bounds, not a guessed 1 m origin. Reject broken, giant
    -- or remote pivots before asking for any object to be created.
    buffer.fill(low,0,0)
    buffer.fill(high,0,0)
    call("MISC::GET_MODEL_DIMENSIONS","u64,buf,buf->",p.model,low,high)
    local function axis(i)
        local a,b=buffer.readf32(low,i),buffer.readf32(high,i)
        return b-a,(a+b)*.5
    end
    local w,dx=axis(0)
    local d,dy=axis(4)
    local h=axis(8)
    local dz=buffer.readf32(low,8)
    if not (w>=.15 and w<=3.2 and d>=.15 and d<=3.2 and h>=.08 and h<=3.1
        and math.abs(dx)<1.65 and math.abs(dy)<1.65 and math.abs(dz)<3) then return false end
    if p.key=="bed" and math.min(w,d)<1 then return false end
    p.rx,p.ry,p.height=w/2,d/2,h
    p.dx,p.dy,p.dz=dx,dy,dz
    p.margin=math.sqrt(p.rx*p.rx+p.ry*p.ry)+1.3
    return true
end
local function floorAt(call,x,y,z)
    buffer.writef32(normal,8,0)
    if call("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD","v3,buf,buf->b",x,y,z+2,ground,normal)~=true
        or not (buffer.readf32(normal,8)>=.988) then return end
    local floor=buffer.readf32(ground,0)
    if not number(floor) or call("PATH::IS_POINT_ON_ROAD","v3->b",x,y,floor)~=false
        or call("INTERIOR::GET_INTERIOR_AT_COORDS","v3->i32",x,y,floor+.85)~=0 then return end
    local water=call("WATER::GET_WATER_HEIGHT_NO_WAVES","v3,buf->b",x,y,floor+.5,ground)
    if water==false or (water==true and buffer.readf32(ground,0)<floor-.15) then return floor end
end
local function reserved(c,s,q,p)
    if close(c.rt,p,8) or close(s.center,p,4) or not close(s.center,p,26) then return true end
    for _,a in pairs(q.installed) do
        if math.abs(a.x-p.x)<a.rx+p.rx+.85 and math.abs(a.y-p.y)<a.ry+p.ry+2 then return true end
    end
    for _,a in ipairs(s.positions or {}) do if close(a,p,p.margin+1.6) then return true end end
    local D=c.rt.deployment
    if D and D.plan then
        local plan=D.plan(s)
        for _,side in ipairs({plan[true],plan[false]}) do
            for _,a in ipairs(side) do if close(a,p,p.margin+1.6) then return true end end
        end
    end
    return false
end
local ped,xout,yout=vector(),vector(),vector()
local function vacant(c,s,q,p)
    if reserved(c,s,q,p) then return false end
    local call,x,y,z=c.call,p.x,p.y,p.z
    -- At close range avoid assembling objects in the player's view.
    if close(c.rt,p,40) and call("GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD","v3,buf,buf->b",x,y,z+p.height*.5,xout,yout)~=false then return false end
    if call("PED::GET_CLOSEST_PED","v3,f32,b,b,buf,b,b,b,b->b",x,y,z,p.margin,true,true,ped,true,true,true,true)~=false
        or call("VEHICLE::GET_CLOSEST_VEHICLE","v3,f32,u64,i32->h",x,y,z,p.margin+1,0,0)~=zero then return false end
    return true
end
local function candidate(c,s,q,p)
    p.attempt+=1
    local a=q.installed[beside[p.key]]
    local i=p.attempt
    if a and i<=4 then
        -- Place paired objects on one line, with a clear aisle on both sides.
        local gap=a.rx+p.rx+(if i<=2 then 1.1 else 2.2)
        p.x=a.x+(if i%2==1 then gap else -gap)
        p.y=a.y
    else
        -- Search the perimeter of the confirmed site. This visits opposing
        -- sides first so a tight entrance or a road can't monopolize probes.
        local turn=(i-1)*2.39996+s.i*1.13+q.index*.38
        local r=({8,10,14,17,20})[1+math.floor((i-1)/5)]
        p.x=s.center.x+math.cos(turn)*r
        p.y=s.center.y+math.sin(turn)*r
    end
    if reserved(c,s,q,p) then return end
    local z=floorAt(c.call,p.x,p.y,s.center.z)
    if not z or math.abs(z-s.center.z)>2 then return end
    p.z=z
    if not vacant(c,s,q,p) then return end
    -- Check a usable pedestrian approach before committing a footprint.
    local x,y=p.x,p.y-p.ry-1
    buffer.fill(ground,0,0)
    if c.call("PATH::GET_SAFE_COORD_FOR_PED","v3,b,buf,i32->b",x,y,z,true,ground,0)~=true then return end
    local u,v,w=buffer.readf32(ground,0),buffer.readf32(ground,4),buffer.readf32(ground,8)
    if (u-x)^2+(v-y)^2<=1.2^2 and math.abs(w-z)<=.35 then
        p.side=-1
    end
end

local impact,hit,point,norm=vector(),vector(),vector(),vector()
local function outside(call,p)
    -- Probe two corners per tick. Reject steps, drop-offs, water, doors
    -- between interior and exterior, and points spanning different grades.
    for _,k in ipairs({-1,1}) do
        local x,y=p.x+(p.rx+.08)*k,p.y+(p.ry+.08)*p.side
        local edge=floorAt(call,x,y,p.z)
        if not edge or math.abs(edge-p.z)>.075 then return end
    end
    -- Check the four points just beyond the footprint, two per tick.
    -- Reject a flat porch directly across an interior threshold.
    if call("INTERIOR::GET_INTERIOR_AT_COORDS","v3->i32",p.x,p.y+(p.ry+1.6)*p.side,p.z+.85)~=0
        or call("INTERIOR::GET_INTERIOR_AT_COORDS","v3->i32",p.x+(p.rx+1.6)*p.side,p.y,p.z+.85)~=0 then return end
    return true
end
local function room(call,p)
    -- Include standing room, wall clearance and the approach. Do not
    -- trust a navmesh that happens to run straight through a doorway.
    local height=math.max(2.2,p.height+.25)
    local id=call("SHAPETEST::START_SHAPE_TEST_BOX","v3,v3,v3,i32,i32,h,i32->i32",
        p.x,p.y,p.z+.13+height/2,p.rx*2+1.5,p.ry*2+2.6,height,0,0,0,2,511,zero,0)
    if type(id)=="number" and id>0 then p.shape=id p.delay=0 end
end
local function shape(c,p)
    -- A timeout or unavailable shape result is unknown, never clear.
    p.delay+=c.dt
    buffer.writei32(hit,0,if p.h then 0 else 1)
    buffer.fill(impact,0,0)
    buffer.writef32(norm,8,0)
    local state=c.call("SHAPETEST::GET_SHAPE_TEST_RESULT","i32,buf,buf,buf,buf,b->u32",
        p.shape,hit,point,norm,impact,false)
    if state==1 and p.delay<.8 then return end
    p.shape=nil
    if state~=2 then return false end
    if not p.h then return buffer.readi32(hit,0)==0 end
    if buffer.readi32(hit,0)~=1 or buffer.readstring(impact,0,16)~=p.h then return false end
    local x,y,z=buffer.readf32(point,0),buffer.readf32(point,4),buffer.readf32(point,8)
    if not (math.abs(x-p.x)<=.12 and math.abs(y-p.y)<=.12 and z>p.z+.09 and z<=p.z+1.25
        and z<=p.z+p.height+.08 and buffer.readf32(norm,8)>.92) then return false end
    p.restZ=z
    return true
end
local function start(c,s,q,p)
    if not vacant(c,s,q,p) then return end
    p.px,p.py,p.pz=p.x-p.dx,p.y-p.dy,p.z-p.dz+.02
    local id=c.call("VISE::_CREATE_OBJECT_TRACKED","u64,v3,b->u32",p.model,p.px,p.py,p.pz,false)
    if type(id)=="number" and id>0 then p.req=id p.delay=0 return true end
    return false
end
local function align(c,s,q,p)
    if not belongs(c,p) or not vacant(c,s,q,p) then return false end
    c.call("ENTITY::SET_ENTITY_HEADING","h,f32->",p.h,0)
    c.call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET","h,v3,b,b,b,f32->",p.h,p.px,p.py,p.pz,false,false,false,0)
    c.call("ENTITY::FREEZE_ENTITY_POSITION","h,b->",p.h,true)
    p.delay=0
    p.align=true
    return true
end
local function level(c,p)
    if not belongs(c,p) then return false end
    local angle=c.call("ENTITY::GET_ENTITY_HEADING","h->f32",p.h)
    if not number(angle) or math.cos(angle)<.999 then return false end
    local x,y,z=c.pos(p.h)
    return number(x) and number(y) and number(z)
        and math.abs(x-p.px)<.08 and math.abs(y-p.py)<.08 and math.abs(z-p.pz)<.055
end
local function install(c,p)
    if not level(c,p) then return false end
    if c.call("ENTITY::HAS_COLLISION_LOADED_AROUND_ENTITY","h->b",p.h)~=true then
        p.delay+=c.dt
        if p.delay<1.5 then return end
        return false
    end
    p.heading=0
    p.settled=true
    p.align=nil
    if p.key~="bed" then return true end
    -- A frame or headboard can be higher than the mattress. Check the
    -- actual surface under the sleeper, including which object was hit.
    local id=c.call("SHAPETEST::START_SHAPE_TEST_LOS_PROBE","v3,v3,i32,h,i32->i32",
        p.x,p.y,p.z+p.height+.4,p.x,p.y,p.z-.05,511,zero,0)
    if type(id)~="number" or id<=0 then return false end
    p.shape=id
    p.delay=0
end
local function nextProp(c,s,q,success,alternate)
    local p=q.work
    q.work=nil
    if success then
        q.installed[p.key]=p
    else
        retire(c,p)
        if alternate and props[q.index][q.choice+1] then
            q.choice+=1
            return
        end
    end
    q.index+=1
    q.choice=2
end
local function step(c,s,q)
    local p=q.work
    if not p then
        local spec=props[q.index]
        if not spec then return end
        p={key=spec[1],model=spec[q.choice],attempt=0,delay=0}
        q.work=p
        if c.call("STREAMING::IS_MODEL_VALID","u64->b",p.model)~=true then return nextProp(c,s,q,false,true) end
        c.call("STREAMING::REQUEST_MODEL","u64->",p.model)
        p.stream=true
    elseif p.req then
        p.delay+=c.dt
        if receive(c,p) then
            if not p.h or not align(c,s,q,p) then nextProp(c,s,q,false,true) end
        elseif p.delay>=10 then nextProp(c,s,q,false) end
    elseif p.shape then
        local ok=shape(c,p)
        if ok==nil then return end
        if p.h then
            local ready=ok and level(c,p)
            return nextProp(c,s,q,ready,not ready)
        end
        if ok and start(c,s,q,p)==false then nextProp(c,s,q,false) end
    elseif p.align then
        local ready=install(c,p)
        if ready~=nil then nextProp(c,s,q,ready,not ready) end
    elseif not p.rx then
        p.delay+=c.dt
        if c.call("STREAMING::HAS_MODEL_LOADED","u64->b",p.model)==true then
            if not bounds(c.call,p) then nextProp(c,s,q,false,true) end
        elseif p.delay>=5 then nextProp(c,s,q,false,true) end
    elseif p.side then
        if not outside(c.call,p) then p.side=nil
        elseif p.side==-1 then p.side=1
        else p.side=nil room(c.call,p) end
    elseif p.attempt>=25 then nextProp(c,s,q,false)
    else candidate(c,s,q,p) end
end
function H.valid(c,p)
    return p and p.settled and (p.key~="bed" or p.restZ~=nil) and belongs(c,p)
end
function H.update(c,s)
    local rt,w=c.rt,c.w
    local b=s and w and w.bases[s.i]
    if not b or rt.scene~=s or s.battle or s.handoff or s.owner~=c.C.player or b.owner~=s.owner
        or not s.center or s.center.retired or not close(rt,s.center,65) then return H.clear(c,s) end
    local q=s.furniture
    if not q then
        if rt.propCleanup then return end
        q={installed={},index=1,choice=2,check=0,age=0}
        s.furniture=q
        s.homeProps=q.installed
    end
    -- One placement phase and at most one existing prop per game tick.
    -- The pass is finite. A failed placement uses the manager instead.
    step(c,s,q)
    q.age+=c.dt
    if q.age>=.1 then
        q.age=0
        q.check=q.check%#props+1
        local key=props[q.check][1]
        local p=q.installed[key]
        if p then
            local ours=H.valid(c,p)
            if ours==false then
                unlink(c,p,false)
                q.installed[key]=nil
            elseif ours and styles[key] then storage(c,p) end
        end
    end
end
return H
