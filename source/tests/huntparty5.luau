-- Standalone Luau CLI. Simulate VISE's two-phase model request and
-- candidate scan with the same before/after callback order as its director.
local make=require("../src/huntparty")
local C=require("../src/catalog")
local rt={me="player",x=130,y=0,z=12,guard={h="friend"},dirtyAt=math.huge}
local rows={player={x=130,y=0,z=12},friend={x=130,y=3,z=12}}
local function exists(h) return rows[h]~=nil end
local function dead(h) return rows[h].dead==true end
local function pos(h) local p=rows[h] return p.x,p.y,p.z end
local function distance(a,b) return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2) end
local scans,probes,created,rejected=0,0,0,0
local pending,hold,fail,obstacle,visible,foreign
local routes,ground,collision,logs=0,0,{},{}
local elevation,redirect,adjacent
local w={t=0,rng=72}
local function nearby(x,y,z,r)
    assert(r<=16)
    local result={}
    for h,p in pairs(rows) do
        if (p.x-x)^2+(p.y-y)^2+(p.z-z)^2<r*r then table.insert(result,h) end
    end
    return result
end
rt.candidates=nearby
local function call(k,_,a,b,c,d,e,f,out)
    if k=="STREAMING::REQUEST_COLLISION_AT_COORD" then
        local q=w.job.hunt
        assert(_=="v3->" and a==q.x and b==q.y and c==q.z)
        if #collision>0 then assert(w.t-collision[#collision]>=3,"collision request spam") end
        table.insert(collision,w.t)
        return
    end
    if k=="ENTITY::GET_ENTITY_MODEL" then return rows[a].model end
    if k=="PED::IS_PED_A_PLAYER" then return a=="player" end
    if k=="PED::GET_PED_ACCURACY" then return 33 end
    if k=="PED::SET_PED_COMBAT_ABILITY" then rows[a].ability=b return end
    if k=="PED::SET_PED_ACCURACY" then rows[a].aim=b return end
    if k=="PED::SET_PED_COMBAT_ATTRIBUTES" then assert(c==(b==7)) return end
    if k=="PED::SET_PED_FLEE_ATTRIBUTES" then rows[a].brave=b==0 and c==false return end
    if k=="PED::GET_CLOSEST_PED" then
        local id=nearby(a,b,c,d)[1]
        if id then buffer.writestring(out,0,id,16) end
        return id~=nil
    end
    if k=="GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD" then return visible or false end
    if k=="PATH::IS_POINT_ON_ROAD" then return obstacle=="road" end
    if k=="VEHICLE::GET_CLOSEST_VEHICLE" then return if obstacle=="car" then "friend" else nil end
    if k=="WATER::GET_WATER_HEIGHT_NO_WAVES" then
        if obstacle=="water" then buffer.writef32(d,0,c) return true end
        return false
    end
    error("unexpected native "..k)
end
local function walkable(x,y,z,site,source)
    assert(not site)
    probes+=1
    if source~="huntGround" then
        assert(source=="auto" or source=="mesh")
        routes+=1
        if obstacle=="redirect" or obstacle=="routeOnly" then
            redirect=x+1
            return {x=redirect,y=y,z=z}
        end
        return nil,"path"
    end
    ground+=1
    assert(z==w.job.hunt.z,"wrong ground probe reference")
    if obstacle=="unloaded" or obstacle=="routeOnly" then return nil,"unloaded" end
    if obstacle=="redirect" and x~=redirect then return nil,"edge" end
    -- Keep the lead's own landing intact while testing an adjacent deck.
    local level=if adjacent and (x-adjacent.x)^2+(y-adjacent.y)^2>1 then z+2 else elevation
    return {x=x,y=y,z=level or (if obstacle=="ledge" then z+12.1 else z),
        source=if obstacle=="unverified" then "mesh" else "huntGround",interior=obstacle=="inside"}
end
local tracked={}
local director={}
local NPC={Director={new=function() return director end},LOADOUTS={POLICE_OFFICER=123}}
function NPC.give_loadout(h,preset)
    assert(preset==123 and rows[h].ours and not rows[h].armed)
    rows[h].armed=true
end
function NPC.set_ambient_wander(h,p)
    assert(rows[h].ours and p.radius>0 and p.radius<=4 and distance(rows[h],p)<.01)
    rows[h].idle=true
end
function director:spawn_async(o,cb)
    assert(not pending and o.behavior=="none" and o.snap_ground==false and o.async_candidates)
    assert(o.search_radius<=3 and o.timeout_ms>0)
    pending={o=o,cb=cb}
end
local function complete(h,reason)
    local cb=pending.cb
    pending=nil
    if h then tracked[h]=true end
    cb(h,reason)
end
function director:tick(dt)
    if not pending or hold then return end
    local o=pending.o
    if fail then fail=false rejected+=1 complete(nil,"model streaming timed out") return end
    scans+=1
    local list=o.async_candidates(o.x,o.y,o.z,o.search_radius)
    if not pending.queued then
        pending.queued=true
        if foreign then
            -- A pedestrian already at the scene must remain untouched,
            -- even when a director hands back the wrong handle.
            rows[foreign]={x=o.x,y=o.y,z=o.z,model=o.model}
            complete(foreign)
            foreign=nil
            return
        end
        created+=1
        local h=string.format("N%015d",created)
        rows[h]={ours=true,x=o.x,y=o.y,z=o.z,model=o.model}
        pending.h=h
        return
    end
    assert(table.find(list,pending.h),"new ped was not discoverable")
    complete(pending.h)
end
function director:untrack(h) tracked[h]=nil end
local kept={}
function rt.keepBody(dir,h)
    assert(rows[h].dead and rows[h].ours and not tracked[h])
    kept[h]=true rows[h]=nil
end
function director:delete(h)
    assert(rows[h] and rows[h].ours,"deleted an unrelated actor")
    rows[h]=nil tracked[h]=nil
end
function director:cleanup(mode)
    assert(mode=="delete")
    pending=nil
    for h in pairs(tracked) do self:delete(h) end
end
local H=make(C,NPC,rt,call,exists,dead,pos,walkable,function(message) table.insert(logs,message) end)
local function issue(i,seed,rank)
    table.clear(collision)
    w.job={uid=600+i,model="0X37E46824DE0001A9",rank=rank,active=true,hunt={x=0,y=0,z=12,radius=100,label="Promenade",seed=seed}}
    return w.job
end
local function step()
    w.t+=.1
    local before=probes
    local group=H.tick(w,w.job,.1)
    assert(probes-before<=5 and w.rng==72)
    if group then assert(group.lead and group.actors[1].h==group.lead) end
    return group
end
local function load(count)
    for _=1,200 do
        local g=step()
        if not g or not g.ready then continue end
        assert(#g.actors==1+count and not pending)
        local origin=rows[g.lead]
        local models={}
        assert(distance(origin,w.job.hunt)>0 and distance(origin,w.job.hunt)<w.job.hunt.radius)
        for n,a in ipairs(g.actors) do
            local p=rows[a.h]
            assert(p.ours and p.idle and p.model:upper()==a.model and a.owner==w.job.owner)
            assert(not models[a.model] and (n~=1 or a.model==w.job.model:upper()))
            models[a.model]=true
            assert(p.brave and p.armed and p.ability==2 and p.aim==(if n==1 then 62 else 54))
            assert(a.kind==(if n==1 then "lead" else "guard") and distance(p,origin)<=12)
            assert(distance(p,rt)>=16 and distance(p,w.job.hunt)<w.job.hunt.radius)
            for k=1,n-1 do assert(distance(p,rows[g.actors[k].h])>3) end
        end
        return g
    end
    error("group failed to load")
end
local function clean()
    assert(not pending and not next(tracked))
    for _,r in pairs(rows) do assert(not r.ours,"leaked director ped") end
end
-- No usable pedestrian routing anywhere. Every member must land on the
-- verified player-level floor, even 12 m above the landmark's published Z.
do
    assert(not H.retry(w,nil))
    local j=issue(3,45,"Boss")
    rt.z=24 rows.player.z=24 elevation=24
    local g=load(4)
    assert(routes==0 and ground>=5,"requested paths on clear ground")
    for _,a in ipairs(g.actors) do assert(rows[a.h].z==24 and a.p.source=="huntGround") end
    assert(#logs==1 and logs[1]:find("Search target verified / Promenade") and logs[1]:find("24.0",1,true))
    local ok,why=H.retry(w,j)
    assert(not ok and why and not pending)
    H.clear() clean()
    rt.z=12 rows.player.z=12 elevation=nil

    -- A route alone is not proof of support. Neither a successful path
    -- query nor manual retries can approve a missing floor.
    j=issue(3,47,"Enforcer")
    obstacle="routeOnly"
    local count,before=created,#logs
    for _=1,5 do assert(not step() and not pending and routes==0) end
    for _=1,72 do assert(not step() and not pending) end
    assert(routes>0 and #collision>=2 and #logs==before+1 and logs[#logs]:find("unloaded"))
    assert(not H.retry(w,j) and not pending and created==count)
    assert(not H.retry(w,{}) and created==count)
    rt.x=500 assert(not H.retry(w,j)) rt.x=130
    rt.scene={} assert(not H.retry(w,j)) rt.scene=nil
    rt.visit={} assert(not H.retry(w,j)) rt.visit=nil
    for _,bad in ipairs({"water","road","car","inside","ledge","unverified"}) do
        obstacle=bad
        local ready,reason=H.retry(w,j)
        assert(not ready and reason and not pending and created==count,bad)
    end
    obstacle=nil
    assert(H.retry(w,j) and pending,"manual retry did not bypass automatic delay")
    local request=pending
    assert(not H.retry(w,j) and pending==request,"duplicated streaming request")
    assert(not step() and pending.queued)
    assert(not H.retry(w,j) and pending==request,"duplicated queued actor")
    adjacent=request.o
    for _=1,8 do step() end
    assert(created==count+1,"guards appeared on another floor")
    adjacent=nil
    load(2)
    assert(created==count+3 and not H.retry(w,j))
    H.clear() clean()

    j=issue(3,48,"Enforcer")
    obstacle="routeOnly"
    for _=1,80 do step() end
    local n=routes
    assert(not H.retry(w,j) and not pending and routes>n)
    for _=1,3 do step() end
    obstacle=nil
    step()
    assert(pending,"retry waited for the old backoff after ground loaded")
    load(2)
    H.clear() clean()
    -- After repeated misses, a routed alternate XY still has to pass
    -- another real ground probe before the director gets it.
    issue(3,9,"Enforcer")
    obstacle="redirect"
    for _=1,12 do if step() then break end end
    assert(redirect and rows[string.format("N%015d",created)].x==redirect)
    obstacle=nil load(2)
    H.clear() clean()
    print("PASS ground-first target and guards, vertical limits, collision throttle, verified reroute and duplicate-safe manual retry")
end
local j=issue(3,32,"Boss")
for _,block in ipairs({"unloaded","road","water","car","inside","ledge"}) do
    obstacle=block
    for _=1,7 do assert(not step() and not pending) end
end
obstacle=nil fail=true
local g=load(4)
assert(rejected==1)
local target=rows[g.lead]
rows[g.actors[3].h].dead=true
step()
assert(j.hunt.losses==2 and rt.dirtyAt<=w.t)
rows[g.actors[5].h].dead=true
H.clear() clean()
assert(j.hunt.losses==10)
assert(kept[g.actors[3].h] and kept[g.actors[5].h],"dead guards deleted")
-- Save only scalar hunt data. Re-enter without resurrecting either guard.
j.hunt=table.clone(j.hunt)
local again=load(2)
assert(again.actors[2].slot==1 and again.actors[3].slot==3 and not dead(again.lead))
local stale=again.actors[2].h
rows[stale]={x=0,y=0,z=12,model="unrelated"}
H.clear() clean()
assert(rows[stale] and j.hunt.losses==10)
-- A pending model is cancelled without ever queueing a ped. An already
-- queued arrival must be collected and deleted even on that first tick.
issue(28,508,"Captain")
hold=true
local before=created
assert(not step() and pending)
hold=false
H.clear() clean()
assert(created==before)
assert(not step() and pending and pending.queued)
H.clear() clean()
assert(created==before+1)
-- The fallback closest-ped search must work when the population index is
-- unavailable. Switching jobs midstream must retire only the former party.
rt.candidates=nil
local captain=load(3)
assert(distance(target,rows[captain.lead])>1)
local closed=w.job
rows[captain.lead].dead=true closed.active=false w.job=nil
local guards=created
for _=1,250 do
    w.t+=.1
    assert(H.tick(w,closed,.1)==captain and captain.ended and created==guards)
end
assert(exists(captain.actors[2].h))
issue(2,713,"Lieutenant")
local pair=load(2)
assert(not exists(captain.lead) and kept[captain.lead],"contract victim deleted")
w.job.active=false
assert(not step())
clean()
-- Prefer off-camera positions and allow a distant visible approach. Never
-- create a character over the player when they enter the search area first.
rt.x=0 rows.player.x=0 visible=true
issue(6,99,"Enforcer")
assert(not step() and not pending)
assert(not step() and not pending)
load(2)
H.clear() clean()
visible=false rt.x=130 rows.player.x=130
-- A same-model bystander just outside the matching radius walks in during
-- streaming. The initial wide snapshot prevents adoption and deletion.
rt.candidates=nearby
foreign="bystander"
local old=rt.candidates
rt.candidates=function(x,y,z,r)
    if foreign and r==9 then rows[foreign]={x=x+5,y=y,z=z,model=w.job.model} end
    return old(x,y,z,r)
end
issue(4,202,"Boss")
load(4)
assert(rows.bystander and not rows.bystander.idle)
H.clear() clean()
assert(rows.bystander and scans>10)
-- Exercise all real search centers on synthetic walkable terrain. Confirm
-- their published sizes and civilian models survive the director handoff.
local hunts=require("../src/hunts")
local venues=require("../src/venues")
rt.candidates=nearby
w.dogSent=1 w.serial=300 w.rep=0
local used,guardModels={},{}
for chapter=1,#venues do
    w.job=hunts.make(w,chapter)
    w.job.active=true
    local area=w.job.hunt
    local venue=assert(venues[area.index])
    assert(area.label==venue.label and area.radius==venue.radius and area.limit==venue.limit)
    assert(not used[area.index] and w.job.owner=="Civilian" and w.job.site==0)
    used[area.index]=true
    rt.x,rt.y,rt.z=area.x+135,area.y,area.z
    rows.player.x,rows.player.y,rows.player.z=rt.x,rt.y,rt.z
    local current=load(area.guards)
    local point=rows[current.lead]
    assert(distance(point,area)<=venue.limit,area.label)
    -- This director has no transport. Check the pedestrian bearing against
    -- the verified spawn. curated63 checks both branches of every clue.
    assert(hunts.brief(area,chapter,true):find(hunts.sector(area,point.x,point.y):gsub("the pin",area.label),1,true))
    for n,a in ipairs(current.actors) do
        assert(a.p.source=="huntGround" and not a.p.interior and distance(a.p,area)<=venue.limit+12)
        if n>1 then guardModels[a.model]=true end
    end
    H.clear() clean()
end
local distinct=0
for _ in pairs(guardModels) do distinct+=1 end
assert(#venues==50 and distinct==8)
print("PASS all 50 published search areas on mock terrain, exact civilian target appearances and eight escort models")
print("PASS hunt party rank, spread, ground and clearance, isolated requests, retry, cancellation, guard losses, re-entry")
