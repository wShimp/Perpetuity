local duty=Duty or require("./duty")
-- IDs are campaign identities, never entity handles. Cold links are consulted
-- on a meeting, a death or the start of an interview, never by the HUD.
local A=Archive or require("./archive")
local B={}
local function valid(p)
    return p and type(p.uid)=="number" and p.uid>0 and type(p.name)=="string" and p.name~=""
end
local zero=string.rep("\0",16)
function B.source(w,rt,transient,handle,uid,call,exists,norm)
    local h=handle and call("PED::GET_PED_SOURCE_OF_DEATH","h->h",handle)
    if not h or h==0 or h==zero or h==handle then return false end
    if h==rt.me then return true end
    if h==rt.car then return rt.me~=nil and call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",h,-1)==rt.me end
    -- No nearest ped, family model or last attacker fallback. The source has
    -- to still belong to the same identified actor, even if also killed.
    local s=rt.scene
    if s and s.hold and s.hold[h] then return false end
    local a=s and s.roster and s.roster[h]
    if not a then a=duty.byHandle(rt,h) end
    local v=rt.scouts
    if not a and v then
        if v.reserved and v.reserved.h==h then return false end
        if v.boss and v.boss.h==h then
            local b=w.bases[v.boss.branch]
            if not w.war or w.war~=v.attack or not b or b.head~=v.boss.identity or b.owner~=v.boss.owner then return false end
            a=v.boss
        end
    end
    if not a and rt.visit then
        for _,row in ipairs(rt.visit.actors or {}) do if row.h==h then a=row break end end
    end
    if not a and rt.enc then
        a=if rt.enc.h==h then rt.enc elseif rt.enc.peer==h then rt.enc.contact else nil
    end
    a=a or transient[h]
    if not a or a.h~=h or not valid(a.identity) or a.identity.uid==uid or not w.families[a.owner]
        or not exists(h) or call("ENTITY::IS_ENTITY_A_PED","h->b",h)~=true
        or call("PED::IS_PED_HUMAN","h->b",h)~=true or call("PED::IS_PED_A_PLAYER","h->b",h)==true
        or call("PED::_IS_PED_A_COP","h->b",h)==true then return false end
    local expected=a.postModel or a.model or a.identity.look
    local model=norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",h))
    if not expected or model=="" or norm(expected)~=model then return false end
    return false,{uid=a.identity.uid,name=a.identity.name,owner=a.owner}
end

local function latest(w,id)
    if not A.enabled(w) then return end
    local rows=A.page(w,"bond",id,0,1)
    return rows[1]
end
function B.partner(w,id)
    local row=latest(w,id)
    if row and row.kind=="friend" and valid(row) and row.uid~=id then
        local back=latest(w,row.uid)
        if back and back.kind=="friend" and back.uid==id then return row.uid,row end
    end
end
function B.pair(w,r,q)
    if not valid(r) or not valid(q) or r.uid==q.uid then return end
    local a,b=latest(w,r.uid),latest(w,q.uid)
    if (a and a.kind=="dead") or (b and b.kind=="dead") then return end
    if (a and a.kind=="friend") or (b and b.kind=="friend") then
        return a and b and a.kind=="friend" and b.kind=="friend" and a.uid==q.uid and b.uid==r.uid
    end
    A.append(w,"bond",r.uid,{at=w.world,kind="friend",uid=q.uid,name=q.name})
    A.append(w,"bond",q.uid,{at=w.world,kind="friend",uid=r.uid,name=r.name})
    return true
end
-- Both are returning members actually seen on the same quiet shift. A fight,
-- random model match, borrowed employee or merely assigned name isn't a bond.
function B.post(C,S,w,s,a,memory,pos,dead)
    if s.linked or s.battle or not s.roster or w.claim or a.owner==C.player or a.role~="guard" or a.unnamed
        or a.staff or a.fought or a.lastState~="Seen" or not S.enabled(w,"sites") then return end
    local b=w.bases[s.i]
    if b.owner~=a.owner or not b.vets or not table.find(b.vets,a.identity) then return end
    local other=s.partner
    s.partner=a
    if not other or other==a or other.owner~=a.owner or other.lastState~="Seen" or other.fought
        or s.roster[other.h]~=other or not table.find(b.vets,other.identity) or dead(other.h)~=false then return end
    local x,y,z=pos(a.h)
    local u,v,h=pos(other.h)
    if z and h and (x-u)^2+(y-v)^2+(z-h)^2<=10^2 and memory.pair(other.identity,a.identity) then
        s.linked=true s.partner=nil
    end
end

-- Rebuild both ends after the 96-contact cache turns over. Require reciprocal
-- records, never a name match. An already closed relationship stays closed.
function B.restore(w,p,index,touch,gang)
    local r=index[p.uid]
    if (r and (r.dead or r.friend)) or not gang or not A.enabled(w) then return r end
    local id,row=B.partner(w,p.uid)
    if not id then return r end
    local q=index[id]
    if q and (q.dead or q.friend) then return r end
    r=touch(p)
    q=touch(row)
    r.friend=q.uid q.friend=r.uid
    return r
end
function B.protected(C,S,w,q)
    if q.peace or q.ally or (S.crew and S.crew.find(w,q.uid)) then return true end
    -- The automatic relief manager and local post guards aren't payroll hires.
    for _,b in ipairs(w.bases) do
        if b.owner~=C.player then continue end
        if b.head.uid==q.uid then return true end
        for _,p in ipairs(b.vets or {}) do if p.uid==q.uid then return true end end
    end
    return false
end
function B.loss(w,r,q,player,killer)
    local row={at=w.world,kind="loss",uid=r.uid,name=r.name,site=q.lossSite}
    if player then row.player=true
    elseif valid(killer) and killer.uid~=r.uid and w.families[killer.owner] then
        row.killer=killer.uid row.by=killer.name row.owner=killer.owner
    end
    A.append(w,"bond",q.uid,row)
    A.append(w,"bond",r.uid,{at=w.world,kind="dead",uid=q.uid,name=q.name})
    q.lossBy=row.by
    if row.by then
        if row.killer==q.uid then return "Killed their friend "..r.name,q.name.." killed their friend." end
        return row.by.." killed their friend "..r.name,q.name.." lost a friend to "..row.by.."."
    end
    if q.blames then return "Blames you for the death of "..r.name,"Their friend "..q.name.." blames you." end
    return (if player then "You killed their friend " else "Lost a friend, ")..r.name,"Their friend "..q.name.." is in mourning."
end
function B.recall(w,id)
    if not A.enabled(w) then
        -- Old contacts can remember a name. Without a corroborated ID they
        -- cannot supply a map lead, even if an officer has that same name.
        for _,q in ipairs(w.links or {}) do
            if q.uid==id and not q.dead and q.loss and (q.blames or (q.lossBy and q.lossBy~=q.name)) then
                return {name=q.loss,by=q.lossBy,player=q.blames}
            end
        end
        return
    end
    local rows=A.page(w,"bond",id,0,2)
    if rows[1] and rows[1].kind=="dead" then return end
    for _,r in ipairs(rows) do
        if r.kind=="loss" and valid(r) and r.uid~=id and r.killer~=id and r.killer~=r.uid
            and (r.player or (r.killer and r.by)) then
            local death=latest(w,r.uid)
            if death and death.kind=="dead" and death.uid==id and death.at==r.at then return r end
        end
    end
end
function B.greeting(r,peace)
    if not r then return end
    if r.player and peace then return "We're good. I still miss "..r.name.."." end
    if r.player then return "I remember "..r.name..". You took a friend from me." end
    return r.by.." killed my friend "..r.name.."."
end
-- Interview evidence only. No new attack order, quest or automatic disclosure.
-- Recheck the actual posting when the player commits, not just at preview.
function B.prospect(C,S,w,id,source,r)
    if not r or not r.killer or r.player or r.killer==source or w.seek or id==C.player or not w.families[id]
        or not S.enabled(w,"sites") or not S.enabled(w,"questions") or r.owner==C.player or not w.families[r.owner]
        or r.owner==id or S.relation(w,id,r.owner)>=0 or (S.peaceful and S.peaceful(r.killer))
        or S.tactics.truce(w,r.owner,C.player) then return end
    return r.killer
end
return B
