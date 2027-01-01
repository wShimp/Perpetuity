-- A roster is compact. The first actor is also exposed as rt.guard for old
-- single-guard callers. Lookups never enumerate the world or allocate arrays.
local D={}
function D.at(rt,i)
    if i==1 then return rt.guard end
    return rt.guards and rt.guards[i]
end
function D.byHandle(rt,h)
    if not rt or not h then return end
    local a=rt.guard
    if a and a.h==h then return a end
    local b=rt.guards and rt.guards[2]
    if b and b.h==h then return b end
end
function D.member(rt,a)
    return a~=nil and (rt.guard==a or (rt.guards~=nil and rt.guards[2]==a))
end

-- Only a player-confirmed, successfully arrived reserve may be remembered.
-- A remembered assignment is a preference, not a claim on a courier or site.
function D.install(M,S)
    function M.persist(w,p,save)
        local current,site=M.find(w,p.uid)
        local a=S.guard and S.guard.actor and S.guard.actor(p.uid)
        if current~=p or site~=0 or p.fallen or not a or a.identity~=p
            or a.needsAid or a.aidCheck or a.missing or a.killed or a.prone or a.down
            or (p.guardReturn~=true and (a.playerHarm or (S.hostile and S.hostile(p.uid)))) then
            return false,"Choose an active bodyguard."
        end
        local old,stance=p.guardReturn,p.guardStance
        if old~=true then
            local n=0
            for _,other in ipairs(w.crew) do if other.guardReturn==true then n+=1 end end
            if n>=2 then return false,"Two bodyguards already set to return." end
        end
        p.guardReturn=if old==true then nil else true
        p.guardStance=if p.guardReturn then (if a.holdFire then 1 else 0)+(if a.defensive then 2 else 0) else nil
        local ok,done=pcall(save,true)
        if not ok or not done then p.guardReturn,p.guardStance=old,stance return false,"Could not save. No change made." end
        return true,if p.guardReturn then "Will return in free roam." else "Automatic return off."
    end
end

-- A brief wardrobe fade can span several ticks. Freeze the escort and world
-- during it, with the usual full stop for mission loads and long blackouts.
function D.fade(rt,reason,delta)
    if reason=="screen faded out" and rt.ready and rt.guard and not rt.blocked
        and not rt.wallHeld and not (rt.scene and rt.scene.battle) then
        rt.guardFade=(rt.guardFade or 0)+delta
        return rt.guardFade<2
    end
    rt.guardFade=nil
    return false
end

-- Arm only when entering a playable session. Never turn a failed deployment
-- into a permanent spawn loop or toggle a manual call by calling it again.
local empty=string.rep("\0",16)
function D.resume(w,rt,S,notify,call,deferGuard)
    if rt.returnChecked or not S.guard or rt.car or rt.blocked or rt.noSave or rt.awaiting
        or rt.hidden or not rt.ready or w.claim or w.transfer or (w.job and w.job.active)
        or (rt.scene and rt.scene.battle)
        or (S.enabled and not S.enabled(w,"sites")) then return end
    if call then
        local assigned=false
        for _,p in ipairs(w.crew or {}) do
            if p.guardReturn==true then assigned=true break end
        end
        if assigned and (call("PLAYER::GET_PLAYER_WANTED_LEVEL","h->i32",rt.me)~=0
            or call("PED::IS_PED_IN_COMBAT","h,h->b",rt.me,empty)~=false) then return end
    end
    rt.returnChecked=true
    local count=0
    for _,p in ipairs(w.crew or {}) do
        if p.guardReturn~=true then continue end
        count+=1
        if S.guard.active(p.uid)==p.uid then continue end
        if p.fallen or count>2 or (S.runs and S.runs.busy(w,p.uid))
            or (S.hostile and S.hostile(p.uid)) then
            p.guardReturn,p.guardStance=nil,nil
            rt.dirtyAt=w.t
            continue
        end
        local ok,why=S.guard.request(p)
        if not ok then
            -- A known reserve may still be under temporary story control.
            -- Keep their preference but never loop or spawn a replacement.
            if not (deferGuard and deferGuard(p.uid)) then
                p.guardReturn,p.guardStance=nil,nil
                rt.dirtyAt=w.t
            end
            notify("Bodyguard",why or "Wait for them to be free.")
        end
    end
end
return D
