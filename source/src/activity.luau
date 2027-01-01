local duty=(Extended and Extended.duty) or require("./duty")
-- Short, stationary routines for the two director posts at an occupied site.
-- These are VISE 0.9.1 scenario catalog names for 1.0.2.1. Only use gestures
-- which do not assume a particular workbench, vehicle, wall or weapon.
local inventory="stand_clipboard_inventory"
local notes="stand_write_notebook"
local routes="stand_checkmap"
local phone="stand_cellphone_gangvibe"
local inspection="stand_inspect"
local tablet="stand_tablet"
local watch="stand_armscrossed_gangvibe"
local idle="stand_generic_gangvibe"
local freight={inventory,tablet,routes}
local garage={inspection,notes,inventory}
local waterfront={routes,inventory,tablet}
local grow={inspection,notes,tablet}
local front={phone,tablet,notes}
local hideout={routes,phone,idle}
local social={phone,idle,tablet}
-- Stable site IDs, following the business when its management changes.
-- The retired Backroom site (14) never gets a shift.
local shifts={
    [1]=hideout,[2]=front,[3]=freight,[4]=garage,[5]=front,[6]=front,[7]=freight,[8]=hideout,
    [9]=freight,[10]=freight,[11]=garage,[12]=social,[13]=front,
    [15]=waterfront,[16]=freight,[17]=social,[18]=front,[19]=hideout,[20]=waterfront,
    [21]=front,[22]=hideout,[23]=hideout,[24]=freight,[25]=grow,[26]=hideout,[27]=hideout,
    [28]=grow,[29]=garage,[30]=freight,[31]=front,[32]=freight,[33]=garage,[34]=grow,
    [35]=hideout,[36]=grow,[37]=front,[38]=waterfront,[39]=grow,
}
local night={phone,notes,tablet}
local sentry={watch,idle,phone}
local lookout={watch,phone}
local briefing={routes,phone}
local nobody=string.rep("\0",16)

-- onDuty is issued by the creation callbacks, then revoked on combat,
-- damage, and raids. An ambient resident can never substitute for either
-- post. In particular, leave transferred native guards with their own AI.
local function posted(p,s,rt)
    local h=p.h
    return p.onDuty and p.owner==s.owner and p.site==s.i and s.roster[h]==p
        and not (p.resident or p.staff or p.transferred or p.arrived or p.reinforcement)
        and not (p.down or p.killed or p.prone or p.against or p.intruder or p.calm)
        and h~=rt.me and not duty.byHandle(rt,h)
        and ((p.role=="head" and h==rt.focus and p.identity and p.identity.uid==s.uid)
            or (p.role=="guard" and h~=rt.focus))
end

local function same(p,call,exists,dead)
    if not p.group or not p.model or p.model=="" or not exists(p.h) or dead(p.h)~=false then return false end
    local model=call("ENTITY::GET_ENTITY_MODEL","h->u64",p.h)
    return type(model)=="string" and string.upper(model)==p.model
        and call("PED::GET_PED_RELATIONSHIP_GROUP_HASH","h->u32",p.h)==p.group
end

local function quiet(h,call)
    return call("PED::IS_PED_IN_COMBAT","h,h->b",h,nobody)==false
        and call("PED::IS_PED_SHOOTING","h->b",h)==false
end

local function available(p,s,rt,call)
    local h=p.h
    local x,y,z=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",h,true)
    if not z or (x-s.center.x)^2+(y-s.center.y)^2>65^2 then return false end
    local d=(x-rt.x)^2+(y-rt.y)^2+(z-rt.z)^2
    if d<2.5^2 or d>75^2 then return false end
    local speed=call("ENTITY::GET_ENTITY_SPEED","h->f32",h)
    return type(speed)=="number" and speed>=0 and speed<.2
        and call("PED::IS_PED_HUMAN","h->b",h)==true
        and call("PED::IS_PED_A_PLAYER","h->b",h)==false
        and call("PED::_IS_PED_A_COP","h->b",h)==false
        and call("PED::IS_PED_INCAPACITATED","h->b",h)==false
        and call("PED::IS_PED_RAGDOLL","h->b",h)==false
        and call("PED::IS_PED_FALLING","h->b",h)==false
        and call("PED::IS_PED_FLEEING","h->b",h)==false
        and call("PED::IS_PED_IN_ANY_VEHICLE","h,b,b,b->b",h,false,false,false)==false
        and call("PED::IS_PED_USING_ANY_SCENARIO","h,b->b",h,false)==false
        and call("ENTITY::IS_ENTITY_IN_WATER","h->b",h)==false
        and quiet(h,call)
end

local function routine(w,s,p,shift)
    local now=w.lastCalendar
    local hour=if now then math.floor(now/3600)%24 else 12
    local late=hour>=21 or hour<5
    local plan=w.plan
    local warning=plan and plan.site==s.i and plan.uid==s.uid and plan.at and now
        and plan.at>now and plan.at-now<=3600
    local manager=p.role=="head"
    local list=if warning then (if manager then briefing else lookout)
        elseif manager then (if late then night else shifts[s.i])
        elseif late then lookout else sentry
    if list~=shift[p.role] then
        shift[p.role]=list
        shift.turn[p.role]=0
    end
    for _=1,#list do
        local k=shift.turn[p.role]%#list+1
        shift.turn[p.role]=k
        if not shift.missed[list[k]] then return list[k] end
    end
end

-- runSite calls this after settling the cast and issuing any combat orders.
-- All scheduling belongs to the visit. Never advance the campaign RNG or
-- write activity into a person's history. A combat order supersedes the
-- finite scenario, and normal director cleanup owns the actor on departure.
return function(w,s,rt,NPC,call,exists,dead)
    if s.owner~="Crew" or not shifts[s.i] or w.t<(s.shiftAt or s.since+4) then return end
    if s.ownership and w.t<(s.ownership.busyUntil or 0) then return end
    s.shiftAt=w.t+2.5
    local b=w.bases[s.i]
    if rt.scene~=s or not s.guest or not rt.focus or not rt.ready or rt.stopped
        or s.alert or s.seen or s.battle or s.handoff or s.center.retired
        or w.claim or (w.war and w.war.site==s.i) or b.owner~=s.owner
        or b.vacantUntil or b.head.due or b.head.uid~=s.uid
        or not NPC or type(NPC.set_scenario)~="function" then return end
    local shift=s.shift
    if not shift then
        shift={turn={},missed={}}
        s.shift=shift
    end
    -- The director can confirm dispatch, not acceptance. Check once and
    -- retire unsupported names for this visit. Never clear an actor's tasks.
    local check=shift.check
    if check then
        shift.check=nil
        local a=check.actor
        if w.t<check.ends and posted(a,s,rt) and same(a,call,exists,dead)
            and call("PED::IS_PED_USING_ANY_SCENARIO","h,b->b",a.h,false)~=true then
            shift.missed[check.name]=true
        end
        s.shiftAt=math.max(w.t+1,check.ends+4)
        return
    end
    local pick
    for _,a in ipairs(rt.actors) do
        if a.owner==s.owner and (a.intruder or a.against or a.calm) then return end
        if posted(a,s,rt) and (not pick or a.role==shift.nextRole or (not shift.nextRole and a.role=="head")) then
            pick=a
        end
    end
    if not pick then return end
    shift.nextRole=if pick.role=="head" then "guard" else "head"
    if call("PLAYER::GET_PLAYER_WANTED_LEVEL","h->i32",rt.me)~=0 or not quiet(rt.me,call)
        or not same(pick,call,exists,dead) or not available(pick,s,rt,call) then return end
    local name=routine(w,s,pick,shift)
    if not name then return end
    local duration=if pick.role=="head" then 7000 else 5500
    local ok,started=pcall(NPC.set_scenario,pick.h,name,{duration_ms=duration,keep_blocking=true})
    if ok and started then
        shift.check={actor=pick,name=name,ends=w.t+duration/1000}
        s.shiftAt=w.t+1.7
    else
        shift.missed[name]=true
    end
end
