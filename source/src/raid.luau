local duty=(Extended and Extended.duty) or require("./duty")
-- A local raid has its own cast. Residents always defend the site. Keep
-- quotas, losses and reinforcement timing in the campaign, never handles.
-- Minimum attackers by site. tests/waves4.luau recomputes every tier from
-- resident footprint, span, vertical range and number of authored positions.
-- Nova's observed opposition overrides its narrow footprint. La Cascara's
-- stacked floors explain why counting only the ground area missed it.
local attackers={
    [2]=6,[3]=6,[11]=6,[13]=6,[16]=6,[25]=6,[27]=6,[29]=6,[31]=6,[37]=6,[38]=6,
    [4]=8,[5]=8,[6]=8,[7]=8,[8]=8,[12]=8,[19]=8,[20]=8,[21]=8,[24]=8,[26]=8,[30]=8,[39]=8,
    [1]=10,[10]=10,[15]=10,[22]=10,[28]=10,[34]=10,[35]=10,
    [9]=12,[17]=12,[18]=12,[23]=12,[32]=12,[33]=12,[36]=12,
}
local defense={[6]=3,[8]=5,[10]=6,[12]=6}
local minGap,maxGap=8,25
local function pushGap(war) return maxGap-3*math.clamp(war.support or 0,0,3) end
local source=require
local function new(C,NPC,rt,walkable,register,exists,dead,log,call,factory)
    local deployment=(factory or source("./deployment"))(rt,walkable,call,exists)
    rt.deployment=deployment
    -- The saved setting counts guards, not the officer, native workers,
    -- or animals. Freeze this number when a visit or wave actually begins.
    local function requested(s,w)
        if s.owner~=C.player then return end
        local n=w.bases[s.i].postCount
        if type(n)=="number" and n==n then return math.clamp(math.floor(n),2,5) end
    end
    function deployment.staffing(s,w)
        local normal=if rt.independent then (defense[attackers[s.i]] or 3)-1 else 1
        return normal,requested(s,w) or normal
    end

    -- Start only once a resident or a newly created lead has been identified.
    -- Keep guard requests separate so loading one never delays the target scan.
    local pending=NPC.Director.new({auto_cleanup_on_unload=false})
    local function accompany(w,s,lead,staffing)
        -- A friendly guard belongs to this visit, never to an unrelated job.
        local j=if staffing then {} else w.job
        local title=if staffing then "Crew guard" else "Contract guard"
        local limit=if j.rank=="Boss" then 4 elseif j.rank=="Captain" then 3 else 2
        if staffing then
            local _,count=deployment.staffing(s,w)
            limit=count
        end
        local nextTry,remaining=w.t,j.escortCount or limit
        local existing,accepting
        local interior
        local sent,tries,timeouts=0,0,0
        local missedLook=false
        local function loss()
            j.escortCount=math.max(0,(j.escortCount or limit)-1)
            rt.dirtyAt=math.min(rt.dirtyAt,w.t+1)
        end
        local function enlist(a)
            if a.onDefeat==loss then return end
            remaining-=1
            a.onDefeat=loss
            if not staffing then a.escort=j.uid end
            if a.killed then loss() end
        end
        local function posts(x,y,z)
            -- A local guard fills one post for the visit, even if they move
            -- away. Only confirmed casualties reduce the next visit's quota.
            for _,a in ipairs(rt.actors) do
                if remaining<=0 then break end
                if a.h~=lead and a.owner==s.owner and (a.role=="guard" or a.role=="officer")
                    and a.onDefeat~=loss and exists(a.h) then
                    local u,v,h=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",a.h,true)
                    if staffing and (a.down or a.prone or dead(a.h)~=false
                        or (a.staff and s.returningGuard)
                        or (a.resident and call("PED::IS_PED_FLEEING","h->b",a.h))) then continue end
                    -- A guard on another floor or out at the gate can defend
                    -- that post without displacing the foreman's own detail.
                    if h and math.abs(h-z)<=4 and (u-x)^2+(v-y)^2<=22^2 then
                        local room=call("INTERIOR::GET_INTERIOR_AT_COORDS","v3->i32",u,v,h)
                        if room==interior or ((not room or room<=0) and not interior) then enlist(a) end
                    end
                end
            end
        end
        local request
        local function arrived(h,err)
            -- Never claim a resident who walked into the director's query.
            -- A newly spawned escort may already have been seen by the
            -- resident probe. Only the pre-request snapshot proves ownership.
            if h and existing[h] then pending:untrack(h) return end
            if not accepting or rt.scene~=s or rt.focus~=lead or (not staffing and w.job~=j)
                or w.bases[s.i].head.uid~=s.uid or w.bases[s.i].owner~=s.owner then return end
            if not h then
                deployment.retry(s,request)
                missedLook=true
                -- Limit duplicate risk if an accepted creation arrives late.
                if err=="spawned ped did not arrive before timeout" then timeouts+=1 end
                nextTry=w.t+math.min(3,.4*tries)
                log(title.." deferred / "..s.center.label.." / "..tostring(err))
                return
            end
            if not s.roster[h] and remaining<=0 then pending:delete(h) return end
            pending:untrack(h)
            if not exists(h) then return end
            s.guest:track(h)
            if dead(h)==true then remaining-=1 loss() return end
            register(s,h,s.owner,"guard")
            if not s.roster[h] then return end
            if staffing then s.roster[h].onDuty=true end
            deployment.accept(s,request,h)
            enlist(s.roster[h])
            tries=0
            sent+=1
            missedLook=false
            log(title.." arrived / "..s.center.label.." / "..sent)
        end
        return function(dt,active)
            local ended=not active or (not staffing and j~=w.job) or rt.focus~=lead or not exists(lead) or dead(lead)~=false
            -- GTA can flag a brief fall. Pause arrivals but keep this visit's
            -- filled posts and casualty count in case the lead gets back up.
            if ended or (s.roster[lead] and s.roster[lead].prone)
                or call("PED::IS_PED_INCAPACITATED","h->b",lead)==true then
                if pending:pending_count()>0 then
                    -- Collect a creation already queued last frame without
                    -- issuing a new request or adding it to a frozen takeover.
                    accepting=false
                    pending:tick(dt)
                    pending:cleanup("delete")
                end
                if active and ended then s.escort=nil end
                return
            end
            if w.t<nextTry then return end
            local x,y,z=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",lead,true)
            if not z then return end
            local room=call("INTERIOR::GET_INTERIOR_AT_COORDS","v3->i32",x,y,z)
            interior=if room and room>0 then room else nil
            posts(x,y,z)
            if pending:pending_count()>0 then
                pending:tick(dt)
                if pending:pending_count()>0 or w.t<nextTry then return end
            end
            if remaining<=0 or timeouts>=2 then s.escort=nil return end
            local models=C.groups[s.owner].models
            local slot=2+(sent+tries)%(if staffing and rt.independent then #models-1 else 2)
            local alternate=if sent==0 and s.returningGuard then nil else C.pickWoman(s.owner,s.uid*31+sent)
            local model=if s.guardModel and sent==0 and not missedLook then s.guardModel
                elseif alternate and not missedLook and call("STREAMING::HAS_MODEL_LOADED","u64->b",alternate)==true then alternate
                else models[slot]
            local outfits=C.groups[s.owner].outfits
            local returning=s.guardModel and sent==0 and s.returningGuard
            if outfits and s.owner==C.player and not (returning and returning.originCrew) and not missedLook then
                local female=C.womanModel(model) or model==outfits[2] or returning and C.isWoman(returning)
                local chosen=outfits[if female then 2 else 1]
                if call("STREAMING::HAS_MODEL_LOADED","u64->b",chosen)==true then
                    model=chosen
                    -- Match the sentry to this scene, keeping their
                    -- original saved look intact when the uniform is off.
                    if returning then s.guardModel=chosen end
                end
            end
            if call("STREAMING::HAS_MODEL_LOADED","u64->b",model)~=true then
                model=models[if slot==2 then 3 else 2]
                if call("STREAMING::HAS_MODEL_LOADED","u64->b",model)~=true then nextTry=w.t+.25 return end
            end
            local p,searching=deployment.pick(s,true,"escort",{x=x,y=y,z=z,interior=interior,relax=not staffing and tries>=3},w.t)
            if searching then return end
            tries+=1
            if not p then nextTry=w.t+math.min(1,.25*tries) return end
            request=p
            existing=table.clone(s.roster)
            accepting=true
            pending:spawn_async({model=model,x=p.x,y=p.y,z=p.z,heading=math.atan2(p.x-x,y-p.y),
                snap_ground=false,behavior="none",block_non_temp_events=staffing,search_radius=2.8,
                async_candidates=if staffing and rt.staffCandidates then rt.staffCandidates(model) else rt.asyncCandidates,timeout_ms=3500},arrived)
            pending:tick(dt)
        end
    end

    local function standEasy(row)
        row.against=nil row.nextTask=nil row.objective=nil row.retryCombat=nil
        row.closeAt=nil row.pushAfter=nil row.gap=nil row.progressAt=nil
    end
    -- Finishing a defense is not leaving the block. Retain every defender
    -- (including the injured) under the site's normal cleanup director.
    local function standDown(s,winner)
        -- On a transfer only the incoming side stays. Detach the winning
        -- visitors before normal cleanup restores the outgoing site's posts.
        if winner then
            local kept={}
            for n=#rt.actors,1,-1 do
                local row=rt.actors[n]
                if row.role=="raider" and row.owner==winner and not row.down
                    and exists(row.h) and dead(row.h)==false then
                    s.wave:untrack(row.h)
                    standEasy(row)
                    row.role="guard" row.arrived=true
                    -- Only a winning raider who stays on the block becomes
                    -- a sentry. Station orders cannot attack rival posts.
                    if winner==C.player then
                        row.homePost=true
                        row.station=rt.independent
                    end
                    table.insert(kept,table.remove(rt.actors,n))
                end
            end
            return function(scene)
                scene.guest=NPC.Director.new({auto_cleanup_on_unload=false})
                for _,row in ipairs(kept) do
                    scene.guest:track(row.h)
                    scene.roster[row.h]=row
                    table.insert(rt.actors,row)
                end
            end
        end
        for n=#rt.actors,1,-1 do
            local row=rt.actors[n]
            if row.role=="raider" then
                s.roster[row.h]=nil
                table.remove(rt.actors,n)
            else
                if row.reinforcement and s.wave then
                    s.wave:untrack(row.h)
                    s.guest=s.guest or NPC.Director.new({auto_cleanup_on_unload=false})
                    if exists(row.h) then s.guest:track(row.h) end
                    row.reinforcement=nil
                end
                standEasy(row)
            end
        end
        if s.wave then
            if rt.cleanupCast then rt.cleanupCast(s.wave) else s.wave:cleanup("delete") end
        end
        s.wave=nil s.sentLeader=nil s.battle=nil s.engaged=nil s.defenseSize=nil s.raiders=0
        s.unseen=nil s.pendingPost=nil s.resting=nil s.where=nil
        s.entryBlocked=nil s.sendNext=nil s.positions=nil s.blocked=nil s.searchLanes=nil
        s.intruders=nil s.flank=nil s.watchVisitor=nil
        s.priorLosses=nil s.raidProbe=nil s.raidStart=nil s.nextArrival=nil s.retries=nil s.guardFailures=nil
    end

    -- GTA doesn't repeat a spawn callback when a resident is still loaded
    -- on a quick return. Only reattach the same resident during this war.
    local function residents(s,war,leaving,radius)
        if leaving then
            local list={war=war}
            for _,row in ipairs(rt.actors) do
                if row.resident and not row.transferred and not row.down and exists(row.h) then
                    table.insert(list,{row.h,call("ENTITY::GET_ENTITY_MODEL","h->u64",row.h),row.role})
                end
            end
            rt.raidLocals=list
            return
        end
        local list=rt.raidLocals
        if not list or list.war~=war then return end
        rt.raidLocals=nil
        for _,v in ipairs(list) do
            local h=v[1]
            if not v[2] or not exists(h) or call("ENTITY::GET_ENTITY_MODEL","h->u64",h)~=v[2]
                or call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)~=false then continue end
            local x,y,z=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",h,true)
            local p=s.center
            if z and (x-p.x)^2+(y-p.y)^2+(z-p.z)^2<=radius^2 then
                register(s,h,s.owner,if v[3]=="head" then "officer" else v[3],true)
            end
        end
    end

    -- Divide the remaining attackers evenly across groups of at most four.
    -- Keep at least one group in reserve on every new raid, even a 2+1.
    local function release(w,s,war,posts)
        local sent=war.released or 0
        local remaining=war.wave-sent
        local groups=math.max(if sent==0 then 2 else 1,math.ceil(remaining/4))
        local count=math.ceil(remaining/groups)
        war.released=sent+count
        war.nextPush=nil
        if war.released<war.wave then
            war.pushLoss=war.defeated
            war.pushPosts=posts
        else
            war.pushLoss=nil war.pushPosts=nil
        end
        rt.dirtyAt=math.min(rt.dirtyAt,w.t+1)
        log("Turf war / "..s.center.label.." / "..C.groups[war.attacker].label.." sending "..count
            .." / "..war.released.." of "..war.wave.." committed")
    end
    local function raid(w,s,war,dt,defenders)
        if w.war~=war then return end
        -- The remote countdown starts long before the site streams. Allow
        -- one late arrival enough time for both sides and their reserves.
        -- Never reset it on a return, a saved wave or an expired battle.
        local minimum=attackers[s.i] or 6
        local window=if minimum>8 or defenders>8 then 90 else 60
        if not war.wave and not war.extended and war.ends>w.t and war.ends<w.t+window then
            war.extended=true
            war.ends=w.t+window
            rt.dirtyAt=math.min(rt.dirtyAt,w.t+1)
            log("Turf war / "..s.center.label.." / late arrival, "..window.." seconds remaining")
        end
        local elapsed=w.t-(s.raidStart or s.since)
        if elapsed<2 then return end
        if s.wave and s.wave:pending_count()>0 then
            s.wave:tick(dt)
            return
        end
        -- A live raid still owes its remaining waves after the remote deadline.
        if w.t<(s.nextArrival or 0) then return end
        s.priorLosses=s.priorLosses or war.defeated
        local sent=s.raiders+s.priorLosses
        if war.wave and sent>=war.wave and not war.extra then return end
        -- Old saves without released already committed the full attacking force.
        -- Rebuild only surviving members of committed groups before advancing.
        local waiting=war.released and sent>=war.released
        if waiting and not war.nextPush then
            war.nextPush=w.t+pushGap(war)
            rt.dirtyAt=math.min(rt.dirtyAt,w.t+1)
        end
        -- A saved wave without a post count predates sized raids. It keeps
        -- its original three posts even when the site's new quota is higher.
        local quota=if war.wave then war.posts or 3 else defense[minimum]
        if not war.wave then
            local count=requested(s,w)
            if count then quota=count+1 end
        end
        -- The opening detail includes residents, injured defenders and
        -- confirmed losses. Never refill a casualty by recounting survivors.
        local posts,onlyStaff=war.lost,true
        for _,row in ipairs(rt.actors) do
            -- Rows whose handles streamed out are marked down, unlike
            -- wounded posts (prone). Count confirmed deaths via war.lost.
            if row.role~="raider" and not row.down and not row.killed then
                posts+=1
                if not row.staff then onlyStaff=false end
            end
        end
        -- Transferred guards must stay members. Even at a fully staffed post,
        -- allow the current owner's officer to join the opening detail.
        local lead=(posts<quota or (onlyStaff and posts>war.lost)) and not rt.focus
            and not war.leaderDown and not s.sentLeader and not rt.failed
            and not w.bases[s.i].head.due and (s.owner==C.player or not s.original or s.stock)
        if not war.wave then
            -- Freeze the reinforcement quota on the first visit. A crowded
            -- site can already exceed its minimum before the first wave.
            if war.extra then quota=math.min(6,math.max(quota,posts))+war.extra end
            if posts<quota and elapsed<2.5 then return end
            war.posts=quota
            war.wave=math.clamp(posts+(if lead then 1 else 0),minimum,12)
            log("Turf war / "..s.center.label.." / "..defenders.." defenders present, "..quota.." posts")
            release(w,s,war,math.max(quota,posts+(if lead then 1 else 0)))
            -- An intercepted column can account for the entire opening
            -- group. Keep the remaining groups on their ordinary clock.
            waiting=sent>=war.released
            if waiting then war.nextPush=w.t+pushGap(war) end
        end
        if sent>=war.wave and not war.extra then return end
        local defending=(posts<quota or lead) and (s.guardFailures or 0)<3
        -- A missing perimeter post must never starve a committed assault.
        -- Once a defender is present, alternate with the player's arrivals.
        if sent>=war.wave then
            if not defending then return end
        elseif (s.sendNext and (not waiting or w.t>=war.nextPush)) or (not waiting and war.attacker==C.player and defenders>0 and not lead and s.raiders==0) then
            defending=false
        end
        -- On re-entry the defending survivors still need their posts even
        -- when every raider in the previous group has already fallen.
        if waiting and not defending then
            if w.t<war.nextPush-pushGap(war)+minGap then return end
            if w.t<war.nextPush and war.defeated<=(war.pushLoss or war.defeated)
                and posts<=(war.pushPosts or posts) then return end
            release(w,s,war,posts)
        end
        lead=lead and defending
        local p,searching=deployment.pick(s,defending,nil,nil,w.t)
        if searching then return end
        if not p then
            if defending then s.sendNext=true else s.entryBlocked=true end
            if defending and war.extra and sent>=war.wave then s.guardFailures=(s.guardFailures or 0)+1 end
            s.nextArrival=w.t+.5
            if w.t>=(s.raidWarning or 0) then
                log("Turf war / "..s.center.label.." / looking for a clear arrival point")
                s.raidWarning=w.t+12
            end
            return
        end
        local owner=if defending then s.owner else war.attacker
        s.sendNext=defending and war.attacker==C.player and not waiting
        local models=C.groups[owner].models
        local index=if defending then posts+32 else sent
        local model=if lead then models[1] else models[2+(index+(s.retries or 0))%2]
        if not lead and (s.retries or 0)==0 then
            model=C.pickWoman(owner,math.floor(war.ends*10)*97+s.i*71+index) or model
        elseif lead and s.original then
            if C.isWoman(w.bases[s.i].head) then
                model=if (s.retries or 0)==0 then s.original else C.women[owner][1]
            elseif (s.retries or 0)==0 and call("STREAMING::HAS_MODEL_LOADED","u64->b",s.original) then model=s.original end
        end
        if defending and not lead and s.guardModel and posts==1 and (s.retries or 0)==0
            and call("STREAMING::HAS_MODEL_LOADED","u64->b",s.guardModel) then model=s.guardModel end
        local outfits=C.groups[owner].outfits
        local returning=defending and not lead and s.guardModel and posts==1 and s.returningGuard
        if owner==C.player and outfits and (s.retries or 0)==0 and not (lead and w.bases[s.i].head.originCrew)
            and not (returning and returning.originCrew) then
            local female=C.womanModel(model) or model==outfits[2] or returning and C.isWoman(returning)
            local chosen=outfits[if female then 2 else 1]
            if call("STREAMING::HAS_MODEL_LOADED","u64->b",chosen)==true then
                model=chosen
                if returning then s.guardModel=chosen end
            end
        end
        s.wave=s.wave or NPC.Director.new({auto_cleanup_on_unload=false})
        s.nextArrival=w.t+.15
        local role=if lead then "officer" elseif defending then "guard" else "raider"
        local existing=table.clone(s.roster)
        local wave=s.wave
        s.pendingPost=defending
        -- Friendly reinforcements on either side use the same model-specific
        -- census as site staff. They only engage on explicit assault orders.
        local localCrew=owner==C.player
        wave:spawn_async({model=model,x=p.x,y=p.y,z=p.z,heading=math.atan2(p.x-s.center.x,s.center.y-p.y),
            snap_ground=false,behavior="none",block_non_temp_events=localCrew,search_radius=2.8,
            async_candidates=if localCrew and rt.staffCandidates then rt.staffCandidates(model) else rt.asyncCandidates,timeout_ms=if localCrew then 5000 else 3500},function(h,err)
            if s.wave==wave then s.pendingPost=nil end
            if h and (existing[h] or s.roster[h]) then wave:untrack(h) return end
            if rt.scene~=s or w.war~=war or s.wave~=wave then
                -- Only discard an actor still owned by this canceled director.
                if h and h~=rt.me and not duty.byHandle(rt,h)
                    and not (rt.scene and rt.scene.roster and rt.scene.roster[h])
                    and wave.peds and table.find(wave:peds(),h) and exists(h) and dead(h)==false
                    and call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)==false
                    and call("ENTITY::GET_ENTITY_MODEL","h->u64",h)==model then wave:delete(h) end
                return
            end
            if not h or not exists(h) or dead(h)~=false then
                deployment.retry(s,p)
                if not defending then s.entryBlocked=true end
                if defending then s.guardFailures=(s.guardFailures or 0)+1 end
                s.retries=(s.retries or 0)+1
                s.nextArrival=w.t+.5
                log("Turf war / "..s.center.label.." / arrival deferred / "..tostring(err))
                return
            end
            register(s,h,owner,role)
            local row=s.roster[h]
            if not row or row.owner~=owner or row.role~=role or row.resident then s.wave:untrack(h) return end
            deployment.accept(s,p,h)
            if not defending then s.entryBlocked=nil end
            if localCrew and not defending and call("PED::GET_PED_CONFIG_FLAG","h,i32->b",h,33)==true then
                row.attackFriends=true
                call("PED::SET_PED_CONFIG_FLAG","h,i32,b->",h,33,false)
            end
            -- The director's "none" behavior does not grant equipment.
            -- Only prepare our own newly arrived fighters, never residents.
            local preset=NPC.LOADOUTS and NPC.LOADOUTS.POLICE_OFFICER
            if (not row.station or not defending) and preset and NPC.give_loadout then
                row.equipped=pcall(NPC.give_loadout,h,preset)
            end
            if localCrew then call("PED::SET_PED_COMBAT_ABILITY","h,i32->",h,2) end
            for _,k in ipairs({7,8,65}) do call("PED::SET_PED_COMBAT_ATTRIBUTES","h,i32,b->",h,k,k==7) end
            call("PED::SET_PED_FLEE_ATTRIBUTES","h,i32,b->",h,0,false)
            s.retries=nil
            if defending then
                row.reinforcement=true
                if lead then s.sentLeader=h end
                log("Turf war / "..s.center.label.." / "..role.." arrived / "..owner)
            else
                local timing=if w.t>=war.ends then "overtime" else math.ceil(war.ends-w.t).." s left"
                log("Turf war / "..s.center.label.." / "..owner.." raider "..s.raiders..
                    " arrived / "..timing.." / "..tostring(p.source))
            end
            if not defending and war.released and war.released<war.wave
                and s.raiders+s.priorLosses>=war.released and not war.nextPush then
                -- Start the gap only after the last arrival. Slow streaming
                -- cannot collapse two groups into a single rush.
                war.nextPush=w.t+pushGap(war)
                rt.dirtyAt=math.min(rt.dirtyAt,w.t+1)
            elseif s.raiders+s.priorLosses>=war.wave then
                log("Turf war / "..s.center.label.." / "..s.raiders.." attackers arrived, "..s.priorLosses.." prior losses")
            end
        end)
        s.wave:tick(dt)
    end
    return raid,accompany,standDown,residents
end
return new
