-- Build with node source/build.cjs --release, then run with the Luau CLI.
-- Exercise the actual packaged offer, director, life, search and map together.
-- Only the engine, player observations and frame clock are synthetic.
local Systems,C,cfg,_,_,Mail=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
local content=require("../release/Perpetuity/scripts/lib/inperpetuity_content")
local extra=require("../release/Perpetuity/scripts/lib/inperpetuity_extended")
local parking=require("../release/Perpetuity/scripts/lib/inperpetuity_crew").parking
local S=Systems(C,cfg)
local function no() return false end
local function noop() end
local function sq(a,b) return (a.x-b.x)^2+(a.y-b.y)^2+(a.z-b.z)^2 end

-- The contract marker must move only after identification. Include real
-- tracker coordinates so a stale blip cannot pass as a current fix.
local function markers()
    local seq,blips=0,{}
    local t={tick=noop}
    function t:add_coord_blip(x,y,z)
        seq+=1
        blips[seq]={x=x,y=y,z=z}
        return seq
    end
    t.add_radius_blip=t.add_coord_blip
    function t:remove_blip(id) blips[id]=nil end
    function t:set_blip_coords(id,x,y,z)
        local p=assert(blips[id])
        p.x,p.y,p.z=x,y,z
        return true
    end
    local function query(k,_,id)
        if k=="MAP::GET_BLIP_COORDS" and blips[id] then
            local p=blips[id]
            return p.x,p.y,p.z
        end
        if k=="MAP::DOES_BLIP_EXIST" then return blips[id]~=nil end
        return false
    end
    local nav={COLORS={YELLOW=6},BlipTracker={new=function() return t end}}
    return content.mapMarkers({native={call=query}},nav,C,noop,S,cfg),blips
end

-- Two synthetic engine profiles. Default runners lack vehicle support.
-- Flight-capable runners offer a level clearing with one available heli.
local function flightAPI(call,rows,q)
    local id,zero,seats=string.rep("V",16),string.rep("\0",16),{}
    return function(k,sig,h,x,y,z,v,u,...)
        local car=rows[id]
        if k=="MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD" then
            buffer.writef32(z,0,q.z)
            buffer.writef32(v,8,1)
            return true
        elseif k=="INTERIOR::GET_INTERIOR_AT_COORDS" then return 0
        elseif k=="VEHICLE::GET_CLOSEST_VEHICLE" then return car and id or zero
        elseif k=="ITEMSETS::CREATE_ITEMSET" then return 1
        elseif k=="ITEMSETS::GET_ITEMSET_SIZE" or k=="ENTITY::_GET_ENTITIES_NEAR_POINT" then return car and 1 or 0
        elseif k=="ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET" then return 7
        elseif k=="MISC::_GET_VEHICLE_FROM_INDEXED_ITEM" then return id
        elseif k=="STREAMING::HAS_MODEL_LOADED" or k=="VEHICLE::IS_THIS_MODEL_A_HELI" then return true
        elseif k=="VEHICLE::GET_VEHICLE_MODEL_NUMBER_OF_SEATS" then return 4
        elseif k=="VEHICLE::GET_VEHICLE_MAX_NUMBER_OF_PASSENGERS" then return 3
        elseif k=="VISE::_CREATE_VEHICLE" then
            assert(not car)
            rows[id]={x=x,y=y,z=z,model=h,heading=v}
            return 1
        elseif k=="ENTITY::GET_ENTITY_HEADING" then return rows[h].heading
        elseif k=="VEHICLE::IS_VEHICLE_SEAT_FREE" then return not rows[seats[x]]
        elseif k=="VEHICLE::GET_PED_IN_VEHICLE_SEAT" then return rows[seats[x]] and seats[x] or zero
        elseif k=="PED::IS_PED_IN_ANY_VEHICLE" then
            for _,passenger in pairs(seats) do if h==passenger then return true end end
            return false
        elseif k=="TASK::TASK_ENTER_VEHICLE" then
            assert(x==id and not seats[z])
            seats[z]=h
        elseif k=="TASK::TASK_HELI_MISSION" then
            assert(h==seats[-1] and x==id)
            car.goal={x=v,y=u,z=(...)}
        elseif k=="ENTITY::DELETE_ENTITY" then
            assert(buffer.readstring(h,0,16)==id)
            rows[id]=nil
        else return call(k,sig,h,x,y,z,v,u,...) end
    end
end

local function scene(w,flight)
    w.options=w.options or {searchTips=true}
    local j=w.job
    local q=j.hunt
    local rt={me="player",x=q.x+q.radius-10,y=q.y,z=q.z,dirtyAt=math.huge}
    local rows={player=rt}
    local pending,seq,blocked=nil,0,false
    local function exists(h) return rows[h]~=nil end
    local function dead(h) return rows[h] and rows[h].dead==true end
    local function pos(h) local p=rows[h] if p then return p.x,p.y,p.z end end
    local function ground(x,y,z,_,source)
        if blocked then return nil,"unloaded" end
        return {x=x,y=y,z=q.z,source=source}
    end
    function rt.candidates(x,y,z,r)
        local list={}
        for h,p in pairs(rows) do
            if (p.x-x)^2+(p.y-y)^2+(p.z-z)^2<r*r then table.insert(list,h) end
        end
        return list
    end
    local dir={}
    function dir:spawn_async(o,cb)
        assert(not pending,"two simultaneous requests for the same party")
        pending={o=o,cb=cb}
    end
    function dir:tick()
        if not pending then return end
        local o=pending.o
        local ids=o.async_candidates(o.x,o.y,o.z,o.search_radius)
        if not pending.h then
            seq+=1
            pending.h=string.format("P%015d",seq)
            rows[pending.h]={x=o.x,y=o.y,z=o.z,model=o.model,walks=0,poses=0}
        else
            local req=pending
            pending=nil
            assert(table.find(ids,req.h))
            req.cb(req.h)
        end
    end
    function dir:delete(h)
        assert(h~=rt.me and rows[h],"cleanup touched a foreign handle")
        rows[h]=nil
    end
    function dir:cleanup() pending=nil end
    dir.untrack=noop
    function rt.keepBody(d,h) assert(dead(h)) d:delete(h) end
    local NPC={Director={new=function() return dir end},set_ambient_wander=noop}
    function NPC.set_scenario(h,name,opts)
        local p=assert(rows[h])
        assert(not p.fight and not p.dead,"scenario replaced combat")
        assert(type(name)=="string" and opts.duration_ms>0 and opts.keep_blocking)
        p.poses+=1 p.scenario=name
        return true
    end
    local function call(k,_,h,x,y,z)
        local p=rows[h]
        if k=="ENTITY::GET_ENTITY_MODEL" then return p and p.model end
        if k=="ENTITY::IS_ENTITY_DEAD" then return dead(h) end
        if k=="ENTITY::GET_ENTITY_SPEED" or k=="PLAYER::GET_PLAYER_WANTED_LEVEL" then return 0 end
        if k=="PED::IS_PED_A_PLAYER" then return h==rt.me end
        -- Even if set_scenario returns true the game can reject the
        -- action later. Exercise both paths, using actual dwell times.
        if k=="PED::IS_PED_USING_ANY_SCENARIO" then return q.index%2==0 and p.scenario~=nil end
        if k=="ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY" or k=="ENTITY::IS_ENTITY_ON_SCREEN" then return true end
        if k=="TASK::TASK_GO_TO_COORD_ANY_MEANS" then
            assert(not p.fight and not p.dead,"walking replaced combat")
            p.scenario=nil
            p.walks+=1
            p.dest={x=x,y=y,z=z}
        end
        if k=="TASK::TASK_GO_TO_ENTITY" then p.follow=x end
        return false
    end
    local function engage(a,h) assert(h==rt.me) rows[a.h].fight=true end
    local function hit(h,by) return by==rt.me and rows[h].hit end
    local function responsible(h) return rows[h].hit==true end
    if flight then call=flightAPI(call,rows,q) end
    local function resolve(k)
        if flight or k~="VISE::_CREATE_VEHICLE" then return 1 end
    end
    local drives=extra.huntVehicles({vise={native={call=call,resolve=resolve}},rt=rt,call=call,exists=exists,dead=dead,
        pos=pos,log=noop,parking=parking,NPC=NPC})
    local party=content.huntParty(C,NPC,rt,call,exists,dead,pos,ground,noop,no,drives)
    local search=content.search(S,rt,party,call,exists,dead,pos,hit,responsible,engage,no,no,no)
    local seen=0
    local people={search=noop,sight=function() seen+=1 end}
    local map,blips=markers()
    local function tick(n,open)
        for _=1,n do
            w.t+=.25
            drives.sweep(.25)
            search.tick(w,people,.25,open)
            map.update(w,nil,rt.x,rt.y,search.lead(w))
        end
        return rt.visit
    end
    local function enter()
        for _=1,100 do
            local g=tick(1)
            if g and g.ready then
                assert(g.lead and rows[g.lead].model==j.model)
                return g,rows[g.lead]
            end
        end
        error("no verified party at "..q.label)
    end
    local function leave()
        search.clear()
        assert(not pending and not rt.visit)
        for h in pairs(rows) do assert(h==rt.me,"party leaked after departure") end
        map.update(w,nil,rt.x,rt.y)
    end
    local function pin(kind,p,h)
        local marker,actual=map.destination(w)
        assert(marker and actual==kind and marker.handle==h,"incorrect search or target marker")
        assert(sq(blips[marker.id],p)<4,"stale physical pin")
    end
    local function identify(g)
        local u={uid=j.uid,job=true,x=.5,y=.5,h=rt.me}
        u.wx,u.wy,u.wz=pos(g.lead)
        search.identify(w,u,people)
        u.h=g.lead u.x=2
        search.identify(w,u,people)
        assert(seen==0 and not q.found,"wrong actor or off-screen identification")
        u.x=.5
        search.identify(w,u,people)
        assert(seen==1 and q.found)
        tick(2)
        pin("Target",rows[g.lead],g.lead)
    end
    local function streaming()
        blocked=true
        tick(16)
        assert(seq==0 and not q.found and not q.lastX)
        pin("Search",q,nil)
        blocked=false
        assert(search.retry(w))
        assert(not search.retry(w),"manual retry duplicated an existing request")
    end
    return {enter=enter,tick=tick,leave=leave,identify=identify,pin=pin,streaming=streaming,rows=rows,rt=rt,search=search,
        block=function(value) blocked=value end}
end

-- Use the same party and the same Search as in normal play. Simulate
-- progress by feeding back the coordinates from the actual mission task.
local function testFlight(w)
    local sim=table.clone(w)
    local j=table.clone(w.job)
    sim.job=j
    j.hunt=table.clone(j.hunt)
    j.flags=table.clone(j.flags)
    local a=scene(sim,true)
    local g,p=a.enter()
    a.tick(14)
    assert(g.seated and g.riding and not g.rideFallback,"missing flight at "..j.hunt.label)
    assert(not a.search.follow() and not a.search.canLure(sim))
    local car=a.rows[g.ride.car]
    local function fly()
        local goal=assert(car.goal)
        assert(goal.z>j.hunt.z+30)
        car.x,car.y,car.z=goal.x,goal.y,goal.z
        for _,actor in ipairs(g.actors) do
            local r=a.rows[actor.h]
            r.x,r.y,r.z=goal.x,goal.y,goal.z
        end
        a.tick(4)
        assert(car.goal~=goal and g.riding,"flight stopped")
        assert(p.walks==0 and p.poses==0,"pedestrian task overrode flight")
    end
    fly()
    a.pin("Search",j.hunt,nil)
    assert(not j.contactClock)
    a.rt.x,a.rt.y=p.x,p.y
    a.tick(3)
    assert(not j.contactClock,"contact despite vertical separation")
    a.identify(g)
    assert(a.search.follow()=="Airborne" and not a.search.canLure(sim))
    fly()
    a.pin("Target",p,g.lead)
    local h=j.hunt
    local distance=math.sqrt((p.x-h.x)^2+(p.y-h.y)^2)
    for _=1,#g.plan.route do
        if distance+195>h.radius+135 then break end
        fly()
        a.pin("Target",p,g.lead)
        distance=math.sqrt((p.x-h.x)^2+(p.y-h.y)^2)
    end
    a.rt.x,a.rt.y=p.x+(p.x-h.x)*195/distance,p.y+(p.y-h.y)*195/distance
    assert(distance+195>h.radius+135 and a.search.near(sim),"lost a live pursuit")
    p.hit=true
    a.tick(2)
    assert(g.alert and g.riding and not a.search.follow())
    for _,actor in ipairs(g.actors) do
        assert(not a.rows[actor.h].fight,"crew ordered to leave an airborne helicopter")
    end
    a.rt.x,a.rt.y=p.x+500,p.y
    assert(not a.search.near(sim),"distant target kept scene alive")
    a.leave()
    a.pin("Target",p,nil)
end

-- A pre-update edition 2 contract stays a pre-update contract even if
-- the new catalog uses the same venue for aviation. The opt-out applies
-- immediately to fresh contracts as well.
local function testExisting(w,legacy)
    local sim=table.clone(w)
    local j=table.clone(w.job)
    sim.job=j
    j.hunt=table.clone(j.hunt)
    j.flags=table.clone(j.flags)
    if legacy then
        j.hunt.activity=nil
        j.hunt.guards=3
    else sim.features={only=true,routines=false} end
    local a=scene(sim,true)
    local g,p=a.enter()
    a.tick(80)
    assert(not g.riding and not g.seated and p.walks==0)
    if legacy then assert(not g.plan and #g.actors==4)
    else assert(not g.life and p.poses==0) end
    a.leave()
end

local function testTail(a,w,g,p)
    -- Stay in sight but far enough away to avoid a warning. Record only
    -- actual observed arrivals. Waiting in one spot does not earn credit.
    local function step()
        for _=1,100 do
            if g.life.walking then break end
            a.tick(1)
        end
        assert(g.life.walking and p.dest)
        a.tick(6)
        assert(not g.hunt.tailed)
        p.x,p.y,p.z=p.dest.x,p.dest.y,p.dest.z
        a.rt.x,a.rt.y=p.x+32,p.y
        a.tick(2)
    end
    step()
    assert(g.life.stops==1 and not a.search.canLure(w))
    step()
    assert(g.hunt.tailed and a.search.canLure(w))
    assert(a.search.lure(w))
    a.tick(2)
    assert(g.life.lure and g.life.walking and g.life.along==g.actors[2].h)
end

-- One complete deck, under Contracts only, through supported pedestrian
-- placement and through unavailable vehicle natives. No rolls on redraw.
local w=S.new(193)
w.features={only=true}
local modes,seen={},{}
local tested=false
for chapter=1,50 do
    S.offer(w)
    local j=assert(w.job)
    local h=j.hunt
    local plan=assert(extra.huntPlans[h.index])
    assert(h.activity and not seen[h.index])
    seen[h.index]=true
    modes[plan.mode]=(modes[plan.mode] or 0)+1
    if plan.mode=="bike" then assert(h.guards==0 or h.guards==1) end
    -- Island Dreams in particular has a northwest shore stop and a
    -- southeast boat. The initial clue must describe the right one.
    for _,onFoot in ipairs({true,false}) do
        local start=if not onFoot and plan.route then plan.route[1] else plan.stops[1]
        local bearing=S.hunts.sector(h,h.x+start[1],h.y+start[2]):gsub("the pin",function() return h.label end)
        local brief=S.hunts.brief(h,chapter,onFoot)
        assert(brief:find(bearing,1,true) and brief:find(if onFoot then plan.fallback else plan.activity,1,true),
            "mismatched directions at "..h.label)
    end
    assert(S.accept(w))
    if plan.mode=="heli" then
        testExisting(w,true)
        testExisting(w,false)
        testFlight(w)
    end
    local a=scene(w)
    local detailed=not tested and plan.mode=="foot" and h.guards>=2
    if detailed then a.streaming() end
    local g,p=a.enter()
    assert(g.plan==plan and #g.actors==1+h.guards)
    a.pin("Search",h,nil)
    local serial,rng=w.serial,w.rng
    if detailed then
        a.block(true)
        a.tick(80)
        assert(p.walks==0 and p.poses>=2,"unsafe destination or no fallback action")
        a.block(false)
    end
    for _=1,240 do
        a.tick(1)
        assert(a.rt.visit==g and g.lead and a.rows[g.lead]==p)
        if p.walks>0 then break end
    end
    assert(not h.found and not h.lastX and not h.tailed and not j.contactClock)
    assert(w.serial==serial and w.rng==rng,"routine created people or advanced campaign RNG")
    assert(p.walks>0 and p.poses>0,"missing stop and walk at "..h.label)
    local stop=plan.stops[g.life.stop]
    assert(math.abs(p.dest.x-h.x-stop[1])<.01 and math.abs(p.dest.y-h.y-stop[2])<.01,
        "ignored a valid stop at "..h.label)
    for i=2,#g.actors do
        assert(a.rows[g.actors[i].h].follow==g.lead,"security left behind")
    end
    if plan.mode~="foot" then
        assert(g.rideFallback and not g.riding,"vehicle unavailable without fallback")
        assert(a.search.onFoot(h) and S.hunts.brief(h,chapter,true):find(plan.fallback,1,true))
    end
    if detailed then
        tested=true
        assert(p.dest,"no pre-identification walk")
        assert(sq(p.dest,h)<h.radius^2)
        p.x,p.y,p.z=p.dest.x,p.dest.y,p.dest.z
        a.tick(4)
        a.pin("Search",h,nil)
        assert(not h.found and not h.tailed and not j.scouted)
        a.identify(g)
        a.rt.x,a.rt.y=p.x+36,p.y
        p.x+=6
        a.tick(4)
        a.pin("Target",p,g.lead)
        assert(h.lastX==p.x and j.contactClock)
        a.tick(24)
        assert(j.scouted,"five-second observation no longer works")
        testTail(a,w,g,p)
        local oldUID,guardUID=j.uid,h.guard1
        local body=a.rows[g.actors[2].h]
        body.dead,body.hit=true,true
        a.tick(1)
        assert(g.alert and p.fight and h.losses==1)
        local walks,poses=p.walks,p.poses
        a.tick(80)
        assert(p.walks==walks and p.poses==poses)
        a.leave()
        a.pin("Target",p,nil)
        local before=w.pending
        w=Mail.storage(w)
        Mail.restore(w) Mail.init(w)
        assert(S.valid(w) and w.pending==before)
        j=w.job h=j.hunt
        assert(j.uid==oldUID and h.guard1==guardUID and h.losses==1 and h.found and h.activity)
        a=scene(w)
        g,p=a.enter()
        assert(#g.actors==h.guards and g.actors[2].slot==2,"lost guard returned")
        a.pin("Target",p,g.lead)
    end
    local paid=w.pending
    p.hit,p.dead=true,true
    a.tick(2)
    assert(not w.job and w.jobs==chapter and w.pending>=paid+j.fee and not w.claim)
    assert(not S.completeHunt(w,j),"duplicate payout")
    a.leave()
    w.world=w.offerWorld
end
assert(tested and modes.bike==2 and modes.heli>=2 and modes.car>=1 and modes.boat>=2 and modes.airboat>=1)
print("PASS 50 searches, walking and escort fallback, flights and pursuit, saved jobs, tracking and lure, combat and settlement")
