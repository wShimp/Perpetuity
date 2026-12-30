-- Save only travel, commitment and combat results. A streamed party belongs
-- to one attack and one director. Losing sight of an actor is never a kill.
local loadModule=require
local motor=Convoy or loadModule("./convoy")
local T={sweep=motor.sweep}
function T.depart(C,w)
    local a=w.war
    if not a or a.attacker==C.player or a.ends-w.t<60 then return end
    local target=C.sites[a.site]
    local origin,distance
    for i,b in ipairs(w.bases) do
        local p=C.sites[i]
        if b.owner==a.attacker and not b.vacantUntil and not b.head.due and not p.retired
            and not (w.claim and w.claim.site==i) then
            local d=math.sqrt((p.x-target.x)^2+(p.y-target.y)^2)
            if not distance or d<distance then origin,distance=i,d end
        end
    end
    if not origin or distance<240 then return end
    a.origin=origin
    a.departed=w.t
    -- Use the opening portion of the response window. Keep its deadline
    -- and leave time for the regular defense and its reinforcement waves.
    a.arrival=w.t+math.min((a.ends-w.t)*.45,math.clamp(distance/18,15,105))
end
function T.valid(C,a)
    if a.bossUid~=nil and (not a.origin or not a.scouted or type(a.bossUid)~="number"
        or a.bossUid<=0 or a.bossUid%1~=0) then return false end
    if not a.origin then return a.arrival==nil and a.departed==nil end
    return type(a.origin)=="number" and C.sites[a.origin]~=nil and a.origin~=a.site
        and type(a.arrival)=="number" and type(a.departed)=="number"
        and a.departed>=0 and a.arrival>a.departed and a.arrival<a.ends
end
function T.moving(w)
    return w.war and w.war.arrival and w.war.arrival>w.t
end
-- The real passenger is away until the advance party arrives, including
-- a reload or early stream-out. A replacement never inherits the absence.
function T.away(w,i)
    local a=w.war
    if not a or not a.bossUid or a.origin~=i or not T.moving(w) then return false end
    local b=w.bases[i]
    return b~=nil and b.owner==a.attacker and b.head.uid==a.bossUid and not b.head.due
end
function T.fix(C,w)
    if not T.moving(w) then return end
    local a=w.war
    local p,q=C.sites[a.origin],C.sites[a.site]
    local t=math.clamp((w.t-a.departed)/(a.arrival-a.departed),0,1)
    return p.x+(q.x-p.x)*t,p.y+(q.y-p.y)*t,p.z+(q.z-p.z)*t
end
function T.clear(rt)
    local state=rt.scouts
    if state then
        rt.scouts=nil
        if state.convoy then motor.clear(state) else rt.cleanupCast(state.dir) end
    end
end
local function near(rt,x,y,range)
    return (x-rt.x)^2+(y-rt.y)^2<range^2
end
function T.watch(c,map,walkable,stageClear,closest,clearArea,calm,dry)
    local w,r,C=c.w,c.rt,c.C
    local a,v=w.war,r.scouts
    if r.footRaid~=a then r.footRaid=nil end
    local x,y,z=T.fix(C,w)
    if v and (v.attack~=a or not x or not clearArea or not c.S.enabled(w,"street")
        or (v.convoy and not c.S.enabled(w,"drive"))) then T.clear(r) v=nil end
    if not x then map.approach() return false end
    if not clearArea or not c.S.enabled(w,"street") then
        map.approach(w,x,y,z)
        return false
    end
    if not v then
        map.approach(w,x,y,z)
        if a.defeated>=2 or a.scouted or a.arrival-w.t<6 or not near(r,x,y,125)
            or w.t<(r.probeRoute or 0) then return false end
        r.probeRoute=w.t+.6
        if not calm(w,r,c.ui,c.call) then return false end
        v={attack=a,dir=c.NPC.Director.new({auto_cleanup_on_unload=false}),actors={},x=x,y=y,z=r.z,
            timeout=w.t+5,probes=0,started=w.t}
        r.scouts=v
        if r.footRaid~=a then v.convoy=motor.start(c,v,stageClear,closest,dry) end
    end
    if v.convoy then
        local status=motor.tick(c,v,map,x,y,z)
        if not status then return true end
        T.clear(r)
        if status=="foot" then
            r.footRaid=a r.probeRoute=w.t
            return true
        end
        return false
    end
    local dir=v.dir
    dir:tick(c.dt)
    local first,living
    for _,p in ipairs(v.actors) do
        if p.done then continue end
        local h=p.h
        if not c.exists(h) or c.call("ENTITY::GET_ENTITY_MODEL","h->u64",h)~=p.model then
            dir:untrack(h) p.done=true
        elseif c.dead(h)==true or (c.call("PED::IS_PED_INCAPACITATED","h->b",h)==true
            and p.downAt and w.t-p.downAt>=1.25) then
            p.done=true
            a.defeated+=1
            r.dirtyAt=math.min(r.dirtyAt or math.huge,w.t+1)
            c.notify("Interception",r.words[8]..C.sites[a.site].label..".",4)
        else
            if c.call("PED::IS_PED_INCAPACITATED","h->b",h)==true then
                p.downAt=p.downAt or w.t
            else p.downAt=nil end
            local px,py,pz=c.pos(h)
            if pz then
                if not first then first=p map.approach(w,px,py,pz) end
                if near(r,px,py,165) then living=true end
                if not p.downAt and not p.fighting and (c.hit(h,r.me) or (w.bases[a.site].owner==C.player and near(r,px,py,32))) then
                    p.fighting=true
                    c.NPC.set_combat_target(h,r.me)
                end
            end
        end
    end
    if not first then map.approach(w,x,y,z) end
    if #v.actors>=2 or v.probes>=10 or w.t>=v.timeout or not near(r,v.x,v.y,145) then
        if not living then T.clear(r) return false end
        return true
    end
    if dir:pending_count()>0 or w.t<(v.next or 0) then return true end
    v.next=w.t+.2
    v.probes+=1
    local angle=v.probes*2.4
    local p=walkable(v.x+math.sin(angle)*10,v.y+math.cos(angle)*10,v.z,nil,"roam")
    if not p or not stageClear(p) or closest(p.x,p.y,p.z,3) then return true end
    if not dry(p) or c.call("PATH::IS_POINT_ON_ROAD","v3->b",p.x,p.y,p.z)~=false
        or c.exists(c.call("VEHICLE::GET_CLOSEST_VEHICLE","v3,f32,u64,i32->h",p.x,p.y,p.z,3,0,0)) then return true end
    local g=C.groups[a.attacker]
    local dest=C.sites[a.site]
    dir:spawn_async({model=g.models[2+#v.actors] or g.models[1],x=p.x,y=p.y,z=p.z,
        heading=math.atan2(p.x-dest.x,dest.y-p.y),behavior="none",snap_ground=true,
        async_candidates=r.asyncCandidates,timeout_ms=3000,search_radius=2},function(h)
        if not h or not c.exists(h) then return end
        if r.scouts~=v or w.war~=a or not T.moving(w) or h==r.me then dir:release(h) return end
        local px,py,pz=c.pos(h)
        local model=c.call("ENTITY::GET_ENTITY_MODEL","h->u64",h)
        if not model or not pz or not stageClear({x=px,y=py,z=pz}) then dir:delete(h) return end
        a.scouted=true
        r.dirtyAt=math.min(r.dirtyAt or math.huge,w.t+1)
        table.insert(v.actors,{h=h,model=model})
        if #v.actors==1 then c.notify(r.words[7],g.label..r.words[9]..dest.label..".",5) end
        local dx,dy=dest.x-px,dest.y-py
        local scale=22/math.max(22,math.sqrt(dx*dx+dy*dy))
        c.NPC.set_ambient_wander(h,{x=px+dx*scale,y=py+dy*scale,z=pz,radius=17,time_between_walks=1})
    end)
    return true
end

-- A passing patrol can identify its own post, never a replacement leader
-- or a contract search target. Do not steal the camera or freeze the player.
function T.patrol(c,v,near)
    local w,e,r=c.w,v.e,c.rt
    local b=w.bases[e.site]
    if not b or b.owner~=e.owner or b.head.uid~=e.uid or b.head.due or b.vacantUntil
        or w.claim or (w.job and w.job.active) or not e.approached or not v.contact then return end
    if near>12 or r.car or c.ui.open or c.ui.talk or c.inCombat(v.lead) or c.inCombat(v.contact)
        or c.call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",r.me,v.lead,true,false)~=true then
        v.listen=nil
        return
    end
    if not v.listen then v.listen=w.t return end
    if w.t-v.listen<3 or v.briefed then return end
    v.briefed=true
    local site=c.C.sites[e.site].label
    local line
    if c.S.onWatch(w,e.site) then
        line="They hit one of ours. Double back to "..site.." and check the doors."
    elseif w.plan and w.plan.attacker==e.owner then
        line="Meet back at "..site.." before "..c.S.raidTime(w)..". We're moving out."
    else
        line="Last stop, "..site..". Check in with "..c.S.displayName(b.head).." when you get there."
    end
    b.tipUid=b.head.uid
    if w.seek==b.tipUid then w.seek=nil end
    c.S.say(w,"Overheard",line,e.site)
    -- Let the pair finish the conversation and resume their circuit.
    v.leaveAt=math.min(e.ends,w.t+5)
    local x,y,z=c.pos(v.contact)
    local u,s,t=c.pos(v.lead)
    if z and t then
        c.call("TASK::TASK_TURN_PED_TO_FACE_COORD","h,v3,i32->",v.lead,x,y,z,2200)
        c.call("TASK::TASK_TURN_PED_TO_FACE_COORD","h,v3,i32->",v.contact,u,s,t,1800)
    end
end
return T
