local duty=(Extended and Extended.duty) or require("./duty")
-- Read-only projection for an open People record. Resolve from this tick's
-- campaign and cast, never from the saved appearance, name or nearest ped.
local V={}
local function finite(n)
    return type(n)=="number" and n==n and math.abs(n)<1e6
end
local function resolve(c,uid)
    local r,w,P,S=c.rt,c.w,c.people,c.S
    if not w or not r or not r.ready or r.hidden or r.blocked or r.waiting or r.stopped
        or not P or P.campaign~=w or not r.me or not c.journal or c.journal.locked
        or not c.journal.index[uid] then return end
    local found,conflict
    local function add(a,h)
        if not a or not a.identity or a.identity.uid~=uid or a.down or a.unknown or a.killed
            or a.hidden or a.lastState=="Dead" or a.identity.fallen or a.owner=="Animal" then return end
        if not h or h~=a.h or h==r.me or (found and found.h~=h) then conflict=true return end
        if P.identified[h] and P.identified[h]~=uid then conflict=true return end
        found=a
    end
    if r.guard then
        local person=S.crew.find(w,uid)
        for i=1,2 do
            local a=duty.at(r,i)
            if a and person and person==a.identity then add(a,a.h) end
        end
    end
    local s=r.scene
    local b=s and w.bases[s.i]
    if b and b.owner==s.owner and b.head.uid==s.uid and not b.vacantUntil and not s.handoff then
        for _,a in ipairs(r.actors) do
            if s.roster[a.h]==a and (a.role~="head" or (uid==s.uid and S.located(w,s.i))) then add(a,a.h) end
        end
    end
    local v=r.visit
    if v and ((w.event and v.e==w.event) or (v.hunt and w.job and w.job.active and w.job.hunt)) then
        for _,a in ipairs(v.actors) do
            if not a.huntLead or P.identified[a.h]==uid then add(a,a.h) end
        end
    end
    if r.enc and w.event then
        add(r.enc,r.enc.h)
        add(r.enc.contact,r.enc.peer)
    end
    local function managed(h)
        if (s and s.roster[h]) or duty.byHandle(r,h)
            or (r.enc and (r.enc.h==h or r.enc.peer==h)) then return true end
        if v then for _,a in ipairs(v.actors) do if a.h==h then return true end end end
        if r.scouts then for _,a in ipairs(r.scouts.actors) do if a.h==h then return true end end end
        return false
    end
    if P.transient and S.enabled(w,"ambient") then
        for h,a in pairs(P.transient) do
            if a.identity and a.identity.uid==uid and a.t and w.t>=a.t and w.t-a.t<=90
                and not managed(h) then add(a,h) end
        end
    end
    if not found or conflict then return end
    local record=c.journal:lookup(uid)
    if not record or record.uid~=uid or record.owner=="Animal" or record.status=="Dead" then return end
    return found
end
-- Normalized top-left and extents. The two projected joints follow the
-- real pose, including a lean or crouch. Clipped or invalid poses are skipped.
function V.find(c,game,uid)
    if type(uid)~="number" or uid<=0 or uid>=2^53 or uid%1~=0 or not game or not game.world_to_screen then return end
    local a=resolve(c,uid)
    if not a then return end
    local h,r,call=a.h,c.rt,c.call
    local expected=a.postModel or a.model or a.raidModel
    if type(expected)~="string" or expected=="" or not c.exists(h) or not c.people.subject(h)
        or c.dead(h)~=false then return end
    local model=call("ENTITY::GET_ENTITY_MODEL","h->u64",h)
    if type(model)~="string" or model:upper()~=expected:upper()
        or (a.model and (type(a.model)~="string" or model:upper()~=a.model:upper())) then return end
    local x,y,z=c.pos(h)
    if not (finite(x) and finite(y) and finite(z) and finite(r.x) and finite(r.y) and finite(r.z)) then return end
    local dist=math.sqrt((r.x-x)^2+(r.y-y)^2+(r.z-z)^2)
    if dist>32 or call("ENTITY::IS_ENTITY_ON_SCREEN","h->b",h)~=true
        or call("ENTITY::IS_ENTITY_VISIBLE","h->b",h)~=true
        or call("ENTITY::IS_ENTITY_OCCLUDED","h->b",h)==true
        or call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",r.me,h,true,false)~=true then return end
    local function joint(tag)
        local u,v,q=call("PED::GET_PED_BONE_COORDS","h,i32,v3->v3",h,tag,0,0,0)
        if not (finite(u) and finite(v) and finite(q)) or (u-x)^2+(v-y)^2+(q-z)^2>4
            or u*u+v*v+q*q<.0001 then return end
        local px,py=game.world_to_screen(u,v,q)
        if finite(px) and finite(py) and px>=0 and px<=1 and py>=0 and py<=1 then return px,py end
    end
    local hx,hy=joint(0x34C53E77)
    local px,py=joint(0x8133DE19)
    if not hx or not px or py-hy<.018 or py-hy>.65 then return end
    local height=math.max(.12,(py-hy)*1.48)
    local width=math.max(.068,height*.45+math.abs(px-hx))
    local left,top=(px+hx-width)/2,hy-height*.21
    if left<0 or top<0 or left+width>1 or top+height>1 then return end
    return {x=left,y=top,w=width,h=height,distance=dist}
end
return V
