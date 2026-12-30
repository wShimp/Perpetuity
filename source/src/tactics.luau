-- Rival adaptation inspired by Bessv2's Perpetuity Extended RC20,
-- source/src/tactics.luau (MIT). Calendar seconds, never real time.
local T={delay=6}
local rest=2*86400
function T.valid(w)
    for _,f in pairs(w.families) do
        if type(f)~="table" then return false end
        if f.alert~=nil or f.alertAt~=nil then
            if type(f.alert)~="number" or f.alert%1~=0 or f.alert<1 or f.alert>3
                or type(f.alertAt)~="number" or not (f.alertAt>=0 and f.alertAt<=w.world) then return false end
        end
    end
    local a=w.war
    if a then
        local extra=a.extra
        if extra~=nil and (type(extra)~="number" or extra%1~=0 or extra<1 or extra>3 or a.attacker~="Crew") then return false end
        if a.posts~=nil and (type(a.posts)~="number" or a.posts%1~=0 or a.posts<3 or a.posts>6+(extra or 0)) then return false end
    end
    return true
end
function T.alert(w,id)
    local f=w.families[id]
    if not f or not f.alert then return 0 end
    return math.max(0,f.alert-math.floor(math.max(0,w.world-f.alertAt)/rest))
end
function T.raise(w,id,S)
    local f=w.families[id]
    if not f or id=="Crew" then return end
    if type(w.life)=="table" and w.life.pact==id then
        w.life.pact=nil
        S.say(w,"Crew","The no-raid agreement ended when you took their site.")
    end
    f.alert,f.alertAt=math.min(3,T.alert(w,id)+1),w.world
end
-- A standing agreement blocks future plans only. Keep a tipped raid's
-- date, an attack already underway, and wars against other families.
function T.truce(w,id,owner)
    return owner=="Crew" and type(w.life)=="table" and w.life.pact==id
end
function T.fortify(w,a)
    if a.attacker~="Crew" then return end
    local n=T.alert(w,w.bases[a.site].owner)
    a.extra=if n>0 then n else nil
end

-- Use the existing encounter director. Keep its clearance, local faction,
-- safe arrival, off-camera and frequency checks. The lookout is a member,
-- never a family's boss and never a second copy of an active raid party.
local function ready(w,p)
    local b=p and w.bases[p.site]
    return b and b.owner=="Crew" and b.head.uid==p.uid and not b.head.due and not b.vacantUntil
        and p.attacker~="Crew" and type(p.at)=="number" and p.at>(w.lastCalendar or w.world)
end
function T.source(w,C,S,x,y,available)
    local p=w.plan
    if not ready(w,p) or p.scouted or not S.enabled(w,"raids") or S.crew.protected(w,p.site)
        or (w.job and w.job.active) then return end
    local site=C.sites[p.site]
    if not site or site.retired or (x-site.x)^2+(y-site.y)^2>800^2 then return end
    local best,range
    for i,b in ipairs(w.bases) do
        if b.owner==p.attacker and available(i,b) then
            local s=C.sites[i]
            local d=(x-s.x)^2+(y-s.y)^2
            if not best or range>d then best,range=i,d end
        end
    end
    return best
end
-- Pin the target, defender's UID, attacking family and the committed scout.
-- A later raid on that site by the same family cannot inherit this delay.
function T.current(w,e)
    local p=w.plan
    return e.scout and ready(w,p) and p.site==e.scout and p.uid==e.scoutUid and p.attacker==e.owner
        and p.lookout==e.person and w.event==e
end
function T.bind(w,e)
    local p=w.plan
    if e.scout and ready(w,p) and not p.scouted and p.site==e.scout and p.uid==e.scoutUid
        and p.attacker==e.owner then p.lookout=e.person end
end
function T.discover(w,S,C,e)
    if not T.current(w,e) or w.plan.scouted then return end
    w.plan.scouted=true
    S.say(w,"Rival scouts",e.name.." is watching "..C.sites[e.scout].label..". Take out the lead scout to delay the raid by six hours.")
end
function T.stopped(w,S,C,e)
    if e.stopped or not T.current(w,e) then return false end
    local p=w.plan
    e.stopped,p.scouted,p.lookout=true,true,nil
    p.at+=T.delay*3600
    S.say(w,"Scouts stopped",C.groups[p.attacker].label.." delayed the raid on "..C.sites[p.site].label.." until "..S.raidTime(w)..".")
    return true
end

-- Health is sampled at world-update frequency from the current resolved
-- actor. Never retain the handle, reveal an unidentified hunt target or
-- infer injury severity from a label or the historical hit record.
function T.health(w,S,r,call,exists,dead,pos)
    if not w.options.alerts then return end
    local o=r.officer
    local h,i,uid,x,y,z
    if o then
        h,i,uid,x,y,z=o.h,o.i,o.uid,o.wx,o.wy,o.wz
    else
        local b=r.scouts and r.scouts.attack==w.war and r.scouts.boss
        local v=r.visit
        if b and b.identity then
            h,i,uid=b.h,b.branch,b.identity.uid
        elseif v and v.e==w.event and v.e and v.e.kind=="Funeral" then
            h,i,uid=v.lead,v.e.site,v.e.person
        end
        if not h or not exists(h) or dead(h)~=false then return end
        x,y,z=pos(h)
    end
    if not z or h==r.me or (r.x-x)^2+(r.y-y)^2+(r.z-z)^2>130^2 then return end
    local j=w.job
    local target=j and j.active and j.uid==uid and (if i==0 then j.hunt and j.hunt.found else j.site==i)
    local branch=w.bases[i]
    if i~=0 and (not branch or branch.owner=="Crew" or branch.head.uid~=uid or branch.head.due) then return end
    if not target and (not branch or S.rank(w,i)~="Boss") then return end
    local hp=call("ENTITY::GET_ENTITY_HEALTH","h->i32",h)
    if type(hp)~="number" or hp<=0 then return end
    local max=call("PED::GET_PED_MAX_HEALTH","h->i32",h)
    if type(max)~="number" or hp>=max or max<=0 then return end
    if call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",r.me,h,true,false)~=true then return end
    return {name=S.displayName(if target then j else branch.head),ratio=hp/max}
end
function T.meter(q,rect,label,face,ink,white,gold,red)
    local x,y,w=565,42,310
    local pct=math.clamp(math.ceil(100*q.ratio),1,99)
    local c=if pct<=25 then red else gold
    label(q.name,x,y,w-62,white,face(20,true))
    label(pct.."%",x+w-61,y,61,c,face(20,true),1)
    rect(x,y+27,w,6,ink,2,.74)
    rect(x,y+27,math.max(2,w*q.ratio),6,c,2)
end
return T
