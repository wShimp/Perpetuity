-- Each reserve gets its own call, director and health state. Only active peds
-- enter the compact runtime list. A canceled director drains before reuse.
return function(C,S,w,rt,call,exists,dead,pos,NPC,people,notify,log,closest,Ambient)
    local sandbox=if Extended then Extended.sandbox else require("./sandbox")
    local team,slots,byId={},{},{}
    local created,playerModel,placing
    local guards={}
    rt.guards=guards
    rt.guard=nil
    local zero=string.rep("\0",16)
    local name=S.displayName or function(p) return p.name end
    local function ped(name,...)
        return call("PED::"..name,...)
    end
    local function currentModel(h)
        local id=call("ENTITY::GET_ENTITY_MODEL","h->u64",h)
        return if type(id)=="string" and id~="" then id:upper() else nil
    end
    local function validRelationship(rel)
        return type(rel)=="number" and rel~=0 and rel~=0x252FF97D
    end
    local function reserved(car,seat,except)
        for _,other in ipairs(guards) do
            local r=other.ride
            if other~=except and r and r.car==car and r.seat==seat then return true end
        end
        return false
    end
    -- Window indexes are 1..3 next to passenger seats 0..2. Don't touch a
    -- missing window, a different vehicle, the driver, or an unverified seat.
    local function closeWindow(a)
        local win=a.window
        if not win then return end
        a.window=nil
        if not exists(win.car) or currentModel(win.car)~=win.model then return end
        local other=call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",win.car,win.seat)
        if other==zero or other==a.h then
            call("VEHICLE::ROLL_UP_WINDOW","h,i32->",win.car,win.seat+1)
        end
    end
    local function passengerDone(a,valid)
        if a.passengerTarget then
            a.passengerTarget=nil
            if valid then call("TASK::CLEAR_PED_SECONDARY_TASK","h->",a.h) end
        end
        closeWindow(a)
    end
    local function windowStatus(a)
        local r=a and a.ride
        if not r or not r.aboard or r.car~=rt.car or not r.carModel or not r.seat or r.seat>2 then return nil end
        return a.window~=nil
    end
    local function openWindow(a,manual)
        if windowStatus(a)~=false then return false end
        local r=a.ride
        if not exists(r.car) or currentModel(r.car)~=r.carModel
            or call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",r.car,r.seat)~=a.h
            or call("VEHICLE::IS_VEHICLE_WINDOW_INTACT","h,i32->b",r.car,r.seat+1)~=true then return false end
        call("VEHICLE::ROLL_DOWN_WINDOW","h,i32->",r.car,r.seat+1)
        a.window={car=r.car,model=r.carModel,seat=r.seat,untilAt=w.t+2,manual=manual}
        a.closedFor=nil
        return true
    end
    local function updateWindow(a)
        local r=a.ride
        if not r or not r.aboard or r.car~=rt.car or a.needsAid or a.prone then
            passengerDone(a,true)
            return
        end
        if r.carModel==nil then
            local model=call("ENTITY::GET_ENTITY_MODEL","h->u64",r.car)
            r.carModel=type(model)=="string" and call("VEHICLE::IS_THIS_MODEL_A_CAR","u64->b",model)==true and model:upper() or false
        end
        local win=a.window
        if win and (win.car~=r.car or win.seat~=r.seat) then closeWindow(a) win=nil end
        if a.waiting or a.holdFire then return end
        if not a.passengerTarget then
            a.closedFor=nil
            if win and not win.manual and w.t>=win.untilAt then closeWindow(a) end
            return
        end
        if win then win.untilAt=w.t+2 return end
        if a.closedFor==a.passengerTarget or w.t<(a.windowAt or 0) then return end
        a.windowAt=w.t+1
        openWindow(a,false)
    end
    -- GTA exposes crouch as a movement task, not a reliable player toggle.
    -- Compare head-to-foot height against this character's standing pose.
    -- One shared sample serves both escorts. Ignore stairs, jumps and falls.
    local standing,low,streak,sampleAt
    local function joint(h,tag,old)
        local idx=ped("GET_PED_BONE_INDEX","h,i32->i32",h,tag)
        if type(idx)~="number" or idx<0 then
            idx=ped("GET_PED_BONE_INDEX","h,i32->i32",h,old)
            if type(idx)~="number" or idx<0 then return end
            tag=old
        end
        local _,_,z=ped("GET_PED_BONE_COORDS","h,i32,v3->v3",h,tag,0,0,0)
        if type(z)=="number" then return z end
    end
    local function sneaking()
        if sampleAt and w.t<sampleAt then return low end
        sampleAt=w.t+.24
        local me=rt.me
        if not rt.car and ped("IS_PED_RAGDOLL","h->b",me)==false and ped("IS_PED_INCAPACITATED","h->b",me)==false
            and call("ENTITY::IS_ENTITY_IN_AIR","h->b",me)==false then
            local head=joint(me,0x34C53E77,31086)
            if head then
                local left,right=joint(me,0x3EC3BB37,14201),joint(me,0xAFCE3373-0x100000000,52301)
                if left and right and math.abs(left-right)<.45 then
                    local height=head-math.min(left,right)
                    if height>1.35 and height<2.1 then standing=math.max(standing or 0,height) end
                    if standing and height>.48*standing and height<standing*(if low then .87 else .79) then
                        streak=math.min(2,(streak or 0)+1)
                        low=streak==2
                        return low
                    end
                end
            end
        end
        low,streak=false,0
        return false
    end
    local function slot(number)
        local g={}
        local who,me,dir,model,reply,delay,rejoin,actor,borrowed
        local pass,retry,stream=0,0,nil
        local function same(h)
            local id=h~=rt.me and exists(h) and call("ENTITY::GET_ENTITY_MODEL","h->u64",h)
            return type(id)=="string" and id:upper()==model:upper()
        end
        local function reserveAvailable(h)
            if not borrowed then return true end
            if call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)~=false then return false end
            if not actor then return true end
            -- A different squad can take a streamed civilian back. Never
            -- remove their buddy, disable their AI or change their affinity.
            local group=ped("GET_PED_GROUP_INDEX","h->h",h)
            if group and group~=zero and group~=ped("GET_PED_GROUP_INDEX","h->h",me) then return false end
            if ped("_HAS_BUDDY_GROUP","h->b",h)~=true then return true end
            local owner=actor.buddyOwner
            if owner and exists(owner) and ped("_ARE_BOTH_PEDS_IN_SAME_BUDDY_GROUP","h,h->b",owner,h)==true then return true end
            return owner~=me and exists(me) and ped("_ARE_BOTH_PEDS_IN_SAME_BUDDY_GROUP","h,h->b",me,h)==true
        end
        local function owned(h)
            for _,other in ipairs(guards) do if other.h==h and other~=actor then return false end end
            return h~=me and same(h) and ped("IS_PED_A_PLAYER","h->b",h)==false and reserveAvailable(h)
                and not (rt.scene and (rt.scene.roster[h] or rt.scene.dogs and rt.scene.dogs[h]))
                and not (rt.outside and rt.outside[h])
        end
        local function enlisted(h)
            local group=ped("GET_PED_GROUP_INDEX","h->h",h)
            return group and group~=zero and ped("IS_PED_GROUP_MEMBER","h,h,b->b",h,group,true)==true
        end
        -- The director snapshots this list before creation and checks it
        -- again before claiming a ped. Exclude other parties (including
        -- menu bodyguards) even if a matching model walks into the spot.
        local function candidates(x,y,z,r)
            local list=if rt.asyncCandidates then rt.asyncCandidates(x,y,z,r) else {closest(x,y,z,r)}
            local free={}
            for _,h in ipairs(list) do
                if owned(h) and not enlisted(h) then table.insert(free,h) end
            end
            return free
        end
        local function reserve(p)
            local found,i=S.crew.find(w,p.uid)
            return found==p and i==0 and not p.fallen and not (S.runs and S.runs.busy(w,p.uid))
        end
        local function setHP(h,hp)
            local zero="0x0000000000000000"
            call("ENTITY::SET_ENTITY_HEALTH","h,i32,u64,u64,b,b->",h,hp,zero,zero,false,false)
        end
        local function standard(h)
            local preset=NPC.LOADOUTS and NPC.LOADOUTS.POLICE_OFFICER
            if preset and NPC.give_loadout then pcall(NPC.give_loadout,h,preset) end
        end
        -- VISE 1.2 queues the individual grant. Wait for inventory ownership
        -- before selecting or adding ammo, never change a global weapon spec.
        local function supply(a)
            local item,h=a.supply,a.h
            if not item or a.prone or a.needsAid or a.aidCheck then return end
            local hash=item.hash
            if call("WEAPON::HAS_PED_GOT_WEAPON","h,u32,i32,b->b",h,hash,0,false)==true then
                a.supply=nil
                call("WEAPON::SET_CURRENT_PED_WEAPON","h,u32,b,i32,b,b,i32->",h,hash,true,0,false,false,0)
                local ammo=call("WEAPON::GET_PED_AMMO_TYPE_FROM_WEAPON","h,u32->u32",h,hash)
                if not ammo or ammo==0 then ammo=call("WEAPON::_GET_DEFAULT_AMMO_TYPE_FOR_WEAPON","u32->u32",hash) end
                if type(ammo)=="number" and ammo>0 then
                    call("WEAPON::SET_PED_AMMO_BY_TYPE","h,u32,i32,u32->",h,ammo,item.rounds,0xE5191663)
                end
            elseif w.t>=a.supplyUntil then
                a.supply=nil
                standard(h)
                notify("Bodyguard",item.label.." unavailable. Using the standard kit for this call.")
            end
        end
        local function baseAim() return S.crew.guardAim(who,w,true) end
        local function bonuses(h)
            local t=who.trait
            local item=S.crew.upgrades.issued(w,S.crew,who)
            if item and item.hash then
                local accepted=call("VISE::_GIVE_ITEM_TO_PED","h,u32,i32,i32->i32",h,item.hash,1,2)
                actor.supply=item
                actor.supplyUntil=w.t+(if accepted==1 or accepted==true then 4 else 0)
                supply(actor)
            else standard(h) end
            ped("SET_PED_COMBAT_ABILITY","h,i32->",h,2)
            ped("SET_PED_ACCURACY","h,i32->",h,baseAim())
            local max=ped("GET_PED_MAX_HEALTH","h->i32",h)
            if not borrowed and max and max>0 and call("ENTITY::GET_ENTITY_HEALTH","h->i32",h)==max then
                local goal=math.round(max*S.crew.guardHealth(who))
                ped("SET_PED_MAX_HEALTH","h,i32->",h,goal)
                local hp=ped("GET_PED_MAX_HEALTH","h->i32",h)
                if hp and hp>max and hp<=goal then setHP(h,hp) end
            end
            local modifier=S.crew.upgrades.damage(w)*(if t=="Cautious" then .5 else 1)
            if modifier<1 then ped("_SET_TOTAL_PED_DAMAGE_MODIFIER","h,f32->",h,modifier) end
            if t=="Hotheaded" then
                -- Outgoing is per damage type. The total modifier above is incoming.
                for i=0,18 do ped("_SET_DAMAGE_MODIFIER_FOR_DAMAGE_TYPE","h,i32,f32->",h,i,2) end
            elseif t=="Resourceful" then
                actor.ammoPerk=true
                call("WEAPON::_SET_PED_INFINITE_AMMO_ALL","h,b->",h,true)
                call("WEAPON::_SET_PED_INFINITE_AMMO_CLIP","h,b->",h,true)
            end
        end
        -- Preserve the player's existing party, formation and story companions.
        local function party(h,state,repair)
            local group=ped("GET_PED_GROUP_INDEX","h->h",me)
            if type(group)~="string" or #group~=16 then return nil,"party lookup" end
            if group==zero then
                -- A missing read is not an empty party. Create at most one
                -- group per call and let the engine publish its handle.
                if not created and not state.tried and not repair then
                    state.tried=true
                    local new=ped("CREATE_GROUP","i32->h",0)
                    if type(new)=="string" and #new==16 and new~=zero then created=new end
                end
                if not created then return nil,"party creation" end
                if not state.led and not repair then
                    state.led=true
                    ped("SET_PED_AS_GROUP_LEADER","h,h,b->",me,created,true)
                    ped("SET_GROUP_SEPARATION_RANGE","h,f32->",created,250)
                    ped("_SET_ENABLE_GROUP_FOLLOW","h,b->",created,true)
                end
                if ped("GET_PED_GROUP_INDEX","h->h",me)~=created then return nil,"party leader" end
                group=created
            elseif ped("DOES_GROUP_EXIST","h->b",group)~=true then
                return nil,"party lookup"
            end
            local member=ped("IS_PED_GROUP_MEMBER","h,h,b->b",h,group,true)
            if member==true then return group end
            if repair or state.askAt then
                local current=ped("GET_PED_GROUP_INDEX","h->h",h)
                if current==group then return group end
                if repair and (not current or member~=false) then return nil,"membership lookup" end
            end
            local now=state.wait or w.t
            if now>=(state.askAt or 0) then
                state.askAt=now+1
                ped("SET_PED_AS_GROUP_MEMBER","h,h->",h,group)
                if ped("IS_PED_GROUP_MEMBER","h,h,b->b",h,group,true)==true
                    or ped("GET_PED_GROUP_INDEX","h->h",h)==group then return group,nil,true end
            end
            return nil,"membership"
        end
        local function join(h,state)
            local rel=ped("GET_PED_RELATIONSHIP_GROUP_HASH","h->u32",me)
            if type(rel)~="number" or rel==0 or rel==0x252FF97D then return false,"player affinity" end
            if borrowed then
                -- An ambient reserve keeps their health, gear, combat flags
                -- and outfit. Borrow only a reversible affinity and buddy
                -- task. A busy or unreadable actor is never replaced here.
                if not borrowed.rel then
                    local now=ped("GET_PED_RELATIONSHIP_GROUP_HASH","h->u32",h)
                    if not validRelationship(now) then return false,"reserve affinity" end
                    borrowed.rel=now
                end
                if state.rel~=rel then
                    state.rel=rel
                    ped("SET_PED_RELATIONSHIP_GROUP_HASH","h,u32->",h,rel)
                end
                if ped("GET_PED_RELATIONSHIP_GROUP_HASH","h->u32",h)~=rel then return false,"guard affinity" end
                ped("_BUDDY_ADD_PED","h,h->",me,h)
                ped("_SET_ENABLE_BUDDY_MODE","h,b->",h,true)
                return true
            end
            -- Joining can change affiliation. Set it after the party request,
            -- then require a friendly readback before arming this guard.
            local group,why,added=party(h,state,false)
            if added or state.rel~=rel or group~=state.party or (state.wait>=(state.affinityAt or 0)
                and ped("GET_PED_RELATIONSHIP_GROUP_HASH","h->u32",h)~=rel) then
                ped("SET_PED_RELATIONSHIP_GROUP_DEFAULT_HASH","h,u32->",h,rel)
                ped("SET_PED_RELATIONSHIP_GROUP_HASH","h,u32->",h,rel)
                state.rel,state.affinityAt=rel,state.wait+1
            end
            state.party=group
            if ped("GET_PED_RELATIONSHIP_GROUP_HASH","h->u32",h)~=rel then return false,"guard affinity" end
            if group then
                ped("SET_PED_CAN_TELEPORT_TO_GROUP_LEADER","h,h,b->",h,group,true)
            elseif state.wait<state.deadline then return false,why
            else
                -- A friendly escort can still walk, board and protect us
                -- without replacing an unavailable party or its members.
                log("Bodyguard / Using direct follow / "..why)
            end
            -- Keep affinity and group membership, allow boarding and disable friendly attacks.
            for _,k in ipairs({31,33,41,222}) do ped("SET_PED_CONFIG_FLAG","h,i32,b->",h,k,k==31 or k==222) end
            -- Suppress the entry and bullet panic reactions of civilian models
            -- on this companion only. The defense controller still chooses foes.
            for _,k in ipairs({7,8,36,38,42,65}) do ped("SET_PED_COMBAT_ATTRIBUTES","h,i32,b->",h,k,k~=8 and k~=65) end
            -- Do not let a companion take the wheel or commandeer traffic.
            for _,k in ipairs({19,115,116}) do ped("SET_PED_COMBAT_ATTRIBUTES","h,i32,b->",h,k,false) end
            ped("SET_PED_KEEP_TASK","h,b->",h,true)
            ped("SET_PED_FLEE_ATTRIBUTES","h,i32,b->",h,0,false)
            -- Robbery scripts can recruit nearby civilians as hostages even
            -- after they join the player's group. Exempt only our own guard.
            ped("_SET_ROBBERY_IGNORES_PED","h,b->",h,true)
            ped("_BUDDY_ADD_PED","h,h->",me,h)
            ped("_SET_ENABLE_BUDDY_MODE","h,b->",h,true)
            return true
        end
        function g.claiming() return (dir and dir:pending_count()>0) or reply~=nil end
        function g.actor() return actor end
        function g.busy() return who or dir end
        local function forgetReturn()
            if who and (who.guardReturn or who.guardStance) then
                who.guardReturn,who.guardStance=nil,nil
                rt.dirtyAt=w.t
            end
        end
        -- Only the current call's own companion can receive help or earn Trust.
        local function nearby(a,radius)
            if not a or not who or a.identity~=who or rt.me~=me or not reserve(who)
                or not owned(a.h) or dead(a.h)~=false then return false end
            local x,y,z=pos(a.h)
            local u,v,q=pos(me)
            return z and q and (x-u)^2+(y-v)^2+(z-q)^2<=radius^2
        end
        function g.onContract()
            local a=actor
            if not a or a.lastJob==w.jobs or a.waiting then return end
            a.lastJob=w.jobs
            if not nearby(a,90) or (who.trust or 1)>=5 or a.aidCheck or (S.hostile and S.hostile(who.uid))
                or people.downed(a.h,a) or ped("IS_PED_INCAPACITATED","h->b",a.h)~=false
                or call("TASK::IS_PED_IN_WRITHE","h->b",a.h)==true then return end
            who.trust=(who.trust or 1)+1
            if who.trust==5 then who.trustProgress=nil end
            if who.trust>=3 and not who.nickname and S.trusted then S.trusted(who,true) end
            people.memory.escort(who)
            S.news(w,"Crew",name(who).." backed you up. Trust "..who.trust.."/5. Perks update on the next call.")
            rt.dirtyAt=w.t
        end
        function g.condition()
            local a=actor
            if not a then return end
            if a.aidCheck then return "treating" end
            if a.needsAid then return if a.usedAid then "spent" else "down" end
        end
        local function aid(p)
            local a=actor
            if who~=p or g.condition()~="down" then return false,"Their condition changed." end
            if rt.car or not nearby(a,3.5)
                or call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",me,a.h,true,false)~=true then
                return false,"Stand within 3.5 m with a clear view."
            end
            local hp=call("ENTITY::GET_ENTITY_HEALTH","h->i32",a.h)
            if type(hp)~="number" or hp<=0 or not people.downed(a.h,a)
                or ped("IS_PED_INCAPACITATED","h->b",a.h)~=true then return false,"Wait for a confirmed injury." end
            -- Give the game time to report recovery. Never reissue on a missing
            -- response or substitute a health write for a failed native call.
            a.usedAid=true
            a.aidCheck=w.t+4
            ped("REVIVE_INJURED_PED","h->",a.h)
            return true,"First aid attempted. Checking for recovery."
        end
        local function freeReserve(h)
            return owned(h) and dead(h)==false and ped("GET_PED_GROUP_INDEX","h->h",h)==zero
                and ped("_HAS_BUDDY_GROUP","h->b",h)==false
                and ped("_GET_BLOCKING_OF_NON_TEMPORARY_EVENTS","h->b",h)==false
                and ped("IS_PED_IN_COMBAT","h,h->b",h,zero)==false
                and ped("IS_PED_INCAPACITATED","h->b",h)==false and ped("IS_PED_RAGDOLL","h->b",h)==false
                and ped("IS_PED_IN_ANY_VEHICLE","h,b,b,b->b",h,true,false,false)==false
                and call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)==false
                and call("ENTITY::GET_LAST_ENTITY_TO_DAMAGE_ENTITY","h->h",h)~=rt.me
        end
        local function blockEvents(a,block)
            if borrowed then
                -- Adoption required the previous value to be false. Undo
                -- only our own change, never a flag set by another script.
                if not block and not a.guardBlocked then return end
                local now=ped("_GET_BLOCKING_OF_NON_TEMPORARY_EVENTS","h->b",a.h)
                if now==nil or now==block then return end
                a.guardBlocked=block
            end
            ped("SET_BLOCKING_OF_NON_TEMPORARY_EVENTS","h,b->",a.h,block)
        end
        local function restoreReserve(h,rel)
            if borrowed.rel and ped("GET_PED_RELATIONSHIP_GROUP_HASH","h->u32",h)==rel then
                ped("SET_PED_RELATIONSHIP_GROUP_HASH","h,u32->",h,borrowed.rel)
            end
        end
        function g.clear()
            local a=actor
            local killed
            if stream then call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED","u64->",model) end
            pass,retry,stream=0,0,nil
            local valid=a and owned(a.h)
            if a then passengerDone(a,valid and dead(a.h)==false) end
            if valid then
                local h=a.h
                killed=dead(h)
                sandbox.guard(a,nil,call,baseAim)
                ped("_SET_ENABLE_BUDDY_MODE","h,b->",h,false)
                local owner=a.buddyOwner or me
                if exists(owner) and (owner==me or currentModel(owner)==playerModel) then
                    ped("_BUDDY_REMOVE_PED","h,h->",owner,h)
                end
                if a.party then ped("REMOVE_PED_FROM_GROUP","h->",h) end
                if killed then forgetReturn() dir:untrack(h)
                elseif borrowed then
                    -- This actor existed before the call. Return it to the same
                    -- identity cache rather than deleting it with our spawns.
                    blockEvents(a,false)
                    restoreReserve(h,a.rel)
                    if a.sneak then call("TASK::TASK_SET_CROUCH_MOVEMENT","h,b,i32,b->",h,false,0,false) end
                    if people.detach then people.detach(borrowed.original) end
                end
            elseif a then
                dir:untrack(a.h)
                -- A mission may have taken over a live reserve. Leave its
                -- native state alone but keep the same person pinned.
                if borrowed and people.detach then people.detach(borrowed.original) end
            elseif dir and reply and reply[1] then
                local h=reply[1]
                if not owned(h) or dead(h)~=false or (not reply.askAt and enlisted(h)) then dir:untrack(h)
                elseif borrowed and call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)==false then restoreReserve(h,reply.rel)
                elseif reply.party then ped("REMOVE_PED_FROM_GROUP","h->",h) end
            end
            if dir then dir:cleanup("delete") end
            actor,who,me,dir,reply,rejoin,borrowed=nil,nil,nil,nil,nil,nil,nil
            if killed then
                people.guard(a,true)
                notify("Bodyguard",name(a.identity).." died.")
            end
            return killed
        end
        function g.request(p,treat)
            if treat then return aid(p) end
            if who then
                if who~=p then return false,"Their assignment changed." end
                local h=actor and actor.h
                if h then
                    -- A failed model/health read cannot cancel an injury or
                    -- release a UID while the original actor is unresolved.
                    if not owned(h) or dead(h)==nil then return false,"Wait for them to arrive." end
                    if not dead(h) and (g.condition() or actor.prone or ped("IS_PED_INCAPACITATED","h->b",h)~=false
                        or ped("IS_PED_IN_COMBAT","h,h->b",h,zero)~=false or people.downed(h,actor)) then
                        return false,"Wait until they are safe and back on their feet."
                    end
                end
                -- Let an accepted async creation finish so we can clean it up.
                forgetReturn()
                if dir and not actor then who=nil
                elseif g.clear() then return false,name(p).." died." end
                return true,name(p).." stood down."
            end
            if dir then return false,"The last call is still clearing." end
            if S.runs and S.runs.busy(w,p.uid) then return false,"Wait for this courier to return." end
            if not reserve(p) then return false,"Choose someone in reserve." end
            if S.hostile and S.hostile(p.uid) then return false,"They still hold a grudge." end
            local original=people.recallReserve and people.recallReserve(p.uid)
            if S.stillHere and S.stillHere(p.uid,original) then return false,"They are already here." end
            if original then
                model=original.model
                local h=original.h
                if not model or original.identity~=p or original.crewSite~=0 or original.owner~=C.player or not freeReserve(h) then
                    return false,"Wait for them to be free."
                end
                borrowed,reply={original=original},{h}
            else model=S.crew.model(p,Ambient) end
            who,me=p,rt.me
            return true,"Calling "..name(p).."."
        end
        local function fail(reason,message)
            forgetReturn()
            log("Bodyguard / "..tostring(reason))
            g.clear()
            notify("Bodyguard",message or "Could not join you. Try again in an open area.")
        end
        -- A path node can be missing or on another level. Use the collision
        -- currently loaded around the player for both arrival and recovery.
        local height,normal,out=buffer.create(4),buffer.create(16),buffer.create(16)
        local function floorAt(x,y,z)
            buffer.writef32(normal,8,0)
            buffer.writef32(height,0,-50000)
            if call("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD","v3,buf,buf->b",x,y,z+2,height,normal)==true then
                local nz=buffer.readf32(normal,8)
                if nz>=.85 and nz<1.01 then return buffer.readf32(height,0) end
            end
        end
        local function clear(x,y,z,inside,allowRoad)
            local floor=floorAt(x,y,z)
            if not floor or not (floor>=z-2.2 and floor<=z+.55) then return nil,"ground" end
            local road=call("PATH::IS_POINT_ON_ROAD","v3->b",x,y,floor)
            if road~=false and not (road==true and allowRoad and not rt.car) then return nil,"road" end
            if call("INTERIOR::GET_INTERIOR_AT_COORDS","v3->i32",x,y,floor+.85)~=inside then return nil,"interior" end
            buffer.writef32(height,0,50000)
            local wet=call("WATER::GET_WATER_HEIGHT_NO_WAVES","v3,buf->b",x,y,floor+.5,height)
            if wet~=false and not (wet==true and buffer.readf32(height,0)<floor-.1) then return nil,"water" end
            -- Some lots and shoulders are tagged road. Prefer unmarked ground
            -- and require a much wider vehicle-free area on the fallback pass.
            local car=call("VEHICLE::GET_CLOSEST_VEHICLE","v3,f32,u64,i32->h",x,y,floor,if road then 16 else 4,0,0)
            if car~=zero then return nil,"vehicle" end
            if call("PED::GET_CLOSEST_PED","v3,f32,b,b,buf,b,b,b,b->b",x,y,floor,2.65,true,true,out,true,true,true,true)~=false then
                return nil,"occupied"
            end
            for k=0,3 do
                local a=k*math.pi/2
                local side=floorAt(x+.68*math.cos(a),y+.68*math.sin(a),floor)
                if not side or not (math.abs(side-floor)<=.35) then return nil,"edge" end
            end
            return floor
        end
        local function spot(round)
            placing=true
            local x,y,z=pos(me)
            if not z or call("ENTITY::IS_ENTITY_IN_WATER","h->b",me)~=false
                or call("ENTITY::IS_ENTITY_IN_AIR","h->b",me)~=false then return nil,nil,nil,"player" end
            local inside=call("INTERIOR::GET_INTERIOR_AT_COORDS","v3->i32",x,y,z)
            if type(inside)~="number" then return nil,nil,nil,"interior" end
            local u,v=call("ENTITY::GET_ENTITY_FORWARD_VECTOR","h->v3",me)
            local back=if type(u)=="number" and type(v)=="number" then math.atan2(-v,-u) else 0
            local why
            for i=0,4 do
                local n=round*5+i
                local angle=back+n*2.399963+(if number==2 then math.pi/2 else 0)
                local r=4.6+(n%4)*1.47
                local a,b=x+r*math.cos(angle),y+r*math.sin(angle)
                local floor,reason=clear(a,b,z,inside,round>=2)
                if floor then return a,b,floor end
                why=reason
            end
            if round%3==0 then call("STREAMING::REQUEST_COLLISION_AT_COORD","v3->",x,y,z) end
            return nil,nil,nil,why
        end
        local function inVehicle(h,entering)
            return ped("IS_PED_IN_ANY_VEHICLE","h,b,b,b->b",h,entering,false,false)
        end
        local function ready(h)
            return dead(me)==false and ped("IS_PED_A_PLAYER","h->b",h)==false
                and ped("IS_PED_INCAPACITATED","h->b",me)==false and ped("IS_PED_INCAPACITATED","h->b",h)==false
                and call("TASK::IS_PED_IN_WRITHE","h->b",h)==false and ped("IS_PED_RAGDOLL","h->b",h)==false
        end
        local function follow(a)
            a.guardFight,a.against,a.nextTask,a.protecting,a.supportAt,a.flightAt=nil,nil,nil,nil,nil,nil
            ped("_SET_ENABLE_BUDDY_MODE","h,b->",a.h,true)
        end
        -- A store can already have issued a surrender task. Ask just that
        -- task to end, leaving fight orders, injury and vehicle tasks alone.
        local function resist(a)
            local h=a.h
            if w.t<(a.resistAt or 0) or a.guardFight or a.moving
                or ped("_IS_PED_INTIMIDATED","h->b",h)~=true or not ready(h)
                or inVehicle(h,true)~=false or ped("IS_PED_IN_COMBAT","h,h->b",h,zero)~=false then return end
            a.resistAt=w.t+2
            if not borrowed then ped("_SET_ROBBERY_IGNORES_PED","h,b->",h,true) end
            call("TASK::_EASE_PED_OUT_OF_INTIMIDATED_TASK","h,b->",h,true)
            ped("_SET_ENABLE_BUDDY_MODE","h,b->",h,true)
        end
        local function freeOnFoot(a)
            local h=a.h
            if not ready(h)
                or inVehicle(h,true)~=false or inVehicle(me,true)~=false
                or ped("IS_PED_GETTING_INTO_A_VEHICLE","h->b",h)==true
                or ped("IS_PED_GETTING_INTO_A_VEHICLE","h->b",me)==true
                or call("TASK::IS_PED_GETTING_UP","h->b",h)~=false
                or ped("_IS_PED_INTIMIDATED","h->b",h)~=false
                or ped("IS_PED_FLEEING","h->b",h)~=false
                or ped("IS_PED_IN_COMBAT","h,h->b",h,zero)~=false
                or ped("IS_PED_SHOOTING","h->b",h)~=false
                or ped("IS_PED_IN_MELEE_COMBAT","h->b",h)~=false then return false end
            local function opponent(target)
                return target~=me and target~=h and exists(target) and dead(target)~=true
            end
            return not opponent(ped("GET_CURRENT_TARGET_FOR_PED","h->h",h))
                and not opponent(ped("GET_MELEE_TARGET_FOR_PED","h->h",h))
        end
        -- A salon can change the current protagonist's relationship group or
        -- replace their handle. Never interpret player damage as a tag glitch.
        local function offended(a)
            if S.hostile and S.hostile(who.uid) then return true end
            local source=call("ENTITY::GET_LAST_ENTITY_TO_DAMAGE_ENTITY","h->h",a.h)
            local function hurt(by)
                return by and (source==by or call("ENTITY::HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY","h,h,b,b->b",a.h,by,true,true)==true)
            end
            if hurt(me) or hurt(rt.car) or (a.previousMe and source==a.previousMe) then a.playerHarm=true end
            return a.playerHarm
        end
        function g.rebind(new)
            if actor then
                actor.previousMe,actor.rebound,actor.checkAt=me,true,nil
                actor.party=nil
            end
            me=new
        end
        local function repair(a)
            if w.t<(a.checkAt or 0) then return end
            local h=a.h
            local rel=ped("GET_PED_RELATIONSHIP_GROUP_HASH","h->u32",me)
            local own=ped("GET_PED_RELATIONSHIP_GROUP_HASH","h->u32",h)
            -- Most checks observe unchanged groups. Only probe for a safe
            -- repair when there is something to fix or a player rebind.
            if not validRelationship(rel) or not validRelationship(own)
                or (not a.rebound and a.rel==rel and own==rel) then a.checkAt=w.t+.9 return end
            if not ready(h) then return end
            a.checkAt=w.t+.9
            if offended(a) or not playerModel or currentModel(me)~=playerModel then return end
            -- Avoid writes for a transient, unreadable or mixed identity.
            if not same(h) or not reserve(who) then return end
            if a.rebound and a.buddyOwner and a.buddyOwner~=me
                and exists(a.buddyOwner) and currentModel(a.buddyOwner)==playerModel then
                ped("_BUDDY_REMOVE_PED","h,h->",a.buddyOwner,h)
                a.buddyOwner=nil
            end
            if a.rebound and not a.waiting and not borrowed then
                local group=party(h,a,true)
                a.party=group
                if group then ped("SET_PED_CAN_TELEPORT_TO_GROUP_LEADER","h,h,b->",h,group,true) end
            end
            if own~=rel or a.rebound then
                if not borrowed then ped("SET_PED_RELATIONSHIP_GROUP_DEFAULT_HASH","h,u32->",h,rel) end
                ped("SET_PED_RELATIONSHIP_GROUP_HASH","h,u32->",h,rel)
            end
            if ped("GET_PED_RELATIONSHIP_GROUP_HASH","h->u32",h)~=rel then return end
            if offended(a) then return end
            local fighting=ped("IS_PED_IN_COMBAT","h,h->b",h,me)==true or ped("GET_CURRENT_TARGET_FOR_PED","h->h",h)==me
            if fighting and inVehicle(h,true)==false and not offended(a) then
                call("TASK::CLEAR_PED_TASKS","h,b->",h,true)
                a.guardFight,a.against,a.nextTask=nil,nil,nil
            end
            if a.rebound then
                ped("_BUDDY_ADD_PED","h,h->",me,h)
                a.buddyOwner=me
                if a.waiting then ped("_SET_ENABLE_BUDDY_MODE","h,b->",h,false) end
            end
            if not a.waiting and not a.sneak and not a.ride and not a.guardFight then
                ped("_SET_ENABLE_BUDDY_MODE","h,b->",h,true)
            end
            a.rel,a.rebound=rel,nil
        end
        local function stand(a)
            if not a.sneak then return end
            a.sneak,a.creepAt,a.crouchAt=nil,nil,nil
            call("TASK::TASK_SET_CROUCH_MOVEMENT","h,b,i32,b->",a.h,false,0,false)
            if not a.waiting and not a.guardFight and not a.against and not a.ride then
                ped("_SET_ENABLE_BUDDY_MODE","h,b->",a.h,true)
            end
        end
        local function creep(a,d)
            if a.waiting or a.ride or a.guardFight or a.against or d>=55^2 or not sneaking() or not freeOnFoot(a) then
                stand(a)
                return false
            end
            if not a.sneak then
                a.sneak=true
                a.stride=nil
                ped("_SET_ENABLE_BUDDY_MODE","h,b->",a.h,false)
            end
            if d>3.4^2 and w.t>=(a.creepAt or 0) then
                call("TASK::TASK_FOLLOW_TO_OFFSET_OF_ENTITY","h,h,v3,f32,i32,f32,b,b,b,b,b->",
                    a.h,me,if number==1 then -1.1 else 1.1,-1.8,0,if d>12^2 then 1.8 else 1.0,4200,1.2,true,false,false,false,false)
                a.creepAt,a.crouchAt=w.t+4,w.t+.3
            end
            if w.t>=(a.crouchAt or 0) then
                call("TASK::TASK_SET_CROUCH_MOVEMENT","h,b,i32,b->",a.h,true,0,false)
                a.crouchAt=w.t+1.5
            end
            return true
        end
        local function stopOrders(a)
            passengerDone(a,true)
            a.intercept,a.strictFight=nil,nil
            local busy=a.guardFight or a.against or ped("IS_PED_IN_COMBAT","h,h->b",a.h,zero)==true
            if busy and inVehicle(a.h,true)==false and ready(a.h) and not offended(a) then
                call("TASK::CLEAR_PED_TASKS","h,b->",a.h,true)
            end
            a.guardFight,a.against,a.nextTask,a.protecting,a.supportAt,a.flightAt=nil,nil,nil,nil,nil,nil
            a.stride,a.far,a.search,a.moving=nil,nil,nil,nil
        end
        local function orders(a)
            -- Native buddies sometimes choose their own target. In strict
            -- mode, leave confirmed threats to the protection controller.
            local idleDefense=a.defensive and not a.guardFight and not a.passengerTarget
            if not (a.waiting or a.holdFire or idleDefense) or w.t<(a.orderAt or 0) then return end
            a.orderAt=w.t+.7
            if not ready(a.h) then return end
            if a.ride and a.ride.aboard and ped("IS_PED_DOING_DRIVEBY","h->b",a.h)==true and not offended(a) then
                call("TASK::CLEAR_PED_SECONDARY_TASK","h->",a.h)
            end
            if a.waiting then
                if inVehicle(a.h,false)==true then return end
                if a.ride then a.ride=nil end
                if inVehicle(a.h,true)==false and w.t>=(a.postedUntil or 0) and not offended(a) then
                    call("TASK::TASK_STAND_STILL","h,i32->",a.h,8000)
                    a.postedUntil=w.t+7
                end
            elseif (a.holdFire or idleDefense) and not a.ride and ped("IS_PED_IN_COMBAT","h,h->b",a.h,zero)==true
                and not offended(a) and inVehicle(a.h,true)==false then
                local carry=a.intercept
                stopOrders(a)
                if idleDefense and not a.holdFire then a.intercept=carry end
                follow(a)
            end
        end
        function g.command(cmd)
            local a=actor
            if not a or not who or not reserve(who) or not owned(a.h) or dead(a.h)~=false then
                return false,"Wait for them to arrive."
            end
            if cmd~="wait" and cmd~="follow" and cmd~="hold" and cmd~="defensive" and cmd~="window" then return false,"Unknown order." end
            if a.prone or a.aidCheck or a.needsAid or not ready(a.h) then return false,"Wait until they are back on their feet." end
            if offended(a) then return false,"They won't take orders right now." end
            local h=a.h
            local status
            if cmd=="window" then
                if a.window then
                    a.closedFor=a.passengerTarget
                    closeWindow(a)
                    return true,"Passenger window up."
                end
                if not openWindow(a,true) then return false,"Passenger window unavailable." end
                return true,"Passenger window down."
            elseif cmd=="hold" then
                a.holdFire=not a.holdFire
                if a.holdFire then stopOrders(a) end
                status=if a.holdFire then " is holding fire." else " can fire again."
            elseif cmd=="defensive" then
                a.defensive=not a.defensive
                if a.defensive then stopOrders(a) end
                status=if a.defensive then " will respond only to threats." else " is back on regular duty."
            else
                a.waiting=cmd=="wait"
                if a.party then ped("SET_PED_CAN_TELEPORT_TO_GROUP_LEADER","h,h,b->",h,a.party,not a.waiting) end
                a.orderAt,a.postedUntil=nil,nil
                if a.waiting then
                    stand(a)
                    stopOrders(a)
                    ped("_SET_ENABLE_BUDDY_MODE","h,b->",h,false)
                    if a.ride and not a.ride.aboard and inVehicle(h,false)==false then
                        call("TASK::CLEAR_PED_TASKS","h,b->",h,true)
                        a.ride=nil
                    end
                else
                    if inVehicle(h,true)==false and not a.guardFight then call("TASK::CLEAR_PED_TASKS","h,b->",h,true) end
                    follow(a)
                end
                status=if a.waiting then " is waiting here." else " is following you."
            end
            if cmd=="hold" or cmd=="defensive" then
                if who.guardReturn then
                    who.guardStance=(if a.holdFire then 1 else 0)+(if a.defensive then 2 else 0)
                    rt.dirtyAt=w.t
                end
                if not a.waiting and not a.sneak and not a.ride and not a.guardFight then
                    ped("_SET_ENABLE_BUDDY_MODE","h,b->",h,true)
                end
                a.orderAt=nil
            end
            blockEvents(a,a.holdFire or a.waiting or a.defensive)
            orders(a)
            return true,name(who)..status
        end
        -- Buddy mode can remain enabled after its movement task disappears.
        -- Watch actual progress before borrowing control of this one recruit.
        -- The task tracks the moving player and ends naturally at their side.
        local function jog(a,x,y,d)
            if d<5^2 or a.guardFight or a.against then a.stride=nil return end
            local s=a.stride
            if not s then
                a.stride={x=x,y=y,gap=math.sqrt(d),check=w.t+.75}
                return
            end
            if w.t<s.check then return end
            local gap=math.sqrt(d)
            local moving=(x-s.x)^2+(y-s.y)^2>=.6^2
            -- Tolerate a turn nearby, but catch a slower walk gradually
            -- losing ground. Retry sooner if a jog was dropped altogether.
            local keepingUp=moving and gap<=s.gap+(if gap>=10 then .15 else 1)
            s.x,s.y,s.gap,s.check=x,y,gap,w.t+.75
            if keepingUp or (s.sent and w.t-s.sent<(if moving then 8 else 3)) or not freeOnFoot(a) then return end
            if not borrowed and w.t>=(a.repairAt or 0) and not offended(a) then
                local group,_,added=party(a.h,a,true)
                if group and (added or group~=a.party) then
                    local rel=ped("GET_PED_RELATIONSHIP_GROUP_HASH","h->u32",me)
                    if type(rel)=="number" and rel~=0 and rel~=0x252FF97D then
                        ped("SET_PED_RELATIONSHIP_GROUP_DEFAULT_HASH","h,u32->",a.h,rel)
                        ped("SET_PED_RELATIONSHIP_GROUP_HASH","h,u32->",a.h,rel)
                    end
                    ped("SET_PED_CAN_TELEPORT_TO_GROUP_LEADER","h,h,b->",a.h,group,true)
                    ped("_BUDDY_ADD_PED","h,h->",me,a.h)
                    a.buddyOwner=me
                    ped("_SET_ENABLE_BUDDY_MODE","h,b->",a.h,true)
                end
                a.party=group
                a.repairAt=if not group then w.t+12 else nil
            end
            call("TASK::TASK_GO_TO_ENTITY","h,h,i32,f32,f32->",a.h,me,10000,2.4,2.0)
            s.sent=w.t
        end
        -- Seats are zero-based after the driver. A bike's pillion is passenger
        -- zero only on a two-up model. Do not ask for "any seat", clear a
        -- reservation, shuffle a companion, or interpret a failed read as empty.
        local function capacity(car)
            local n=call("VEHICLE::GET_VEHICLE_MAX_NUMBER_OF_PASSENGERS","h->i32",car)
            if type(n)~="number" or n%1~=0 or n<1 then return end
            local id=call("ENTITY::GET_ENTITY_MODEL","h->u64",car)
            if type(id)=="string" then
                local total=call("VEHICLE::GET_VEHICLE_MODEL_NUMBER_OF_SEATS","u64->i32",id)
                if type(total)=="number" then
                    if total<2 or total%1~=0 then return end
                    n=math.min(n,total-1)
                end
                if call("VEHICLE::IS_THIS_MODEL_A_BICYCLE","u64->b",id)==true then return end
                if call("VEHICLE::IS_THIS_MODEL_A_BIKE","u64->b",id)==true then n=1 end
            end
            return math.min(n,7)
        end
        local function seatOf(h,car)
            for seat=0,(capacity(car) or 0)-1 do
                if call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",car,seat)==h then return seat end
            end
        end
        local function passenger(car)
            for seat=0,(capacity(car) or 0)-1 do
                if not reserved(car,seat,actor) and call("VEHICLE::IS_VEHICLE_SEAT_FREE","h,i32->b",car,seat)==true
                    and call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",car,seat)==zero then return seat end
            end
        end
        local function sitting(h,car)
            if ped("IS_PED_SITTING_IN_VEHICLE","h,h->b",h,car)==true then return true end
            -- A rider can be mounted without the enclosed-seat animation.
            -- Require a confirmed vehicle match after the mount has completed.
            if inVehicle(h,false)~=true then return false end
            local id=call("ENTITY::GET_ENTITY_MODEL","h->u64",car)
            return type(id)=="string" and call("VEHICLE::IS_THIS_MODEL_A_BIKE","u64->b",id)==true
                and ped("IS_PED_GETTING_INTO_A_VEHICLE","h->b",h)==false
                and ped("GET_VEHICLE_PED_IS_USING","h,b->h",h,false)==car
        end
        -- Own only our reserve's boarding task. On a vehicle switch, get out
        -- normally before considering the next car. Never bail out at speed.
        local function leave(a,r)
            local h=a.h
            passengerDone(a,true)
            if exists(r.car) and sitting(h,r.car) then
                if w.t>=(r.exitAt or 0) and ready(h) then
                    local speed=call("ENTITY::GET_ENTITY_SPEED","h->f32",r.car)
                    if type(speed)=="number" and speed>=0 and speed<2 then
                        call("TASK::TASK_LEAVE_ANY_VEHICLE","h,i32,i32->",h,0,0)
                        r.exitAt=w.t+4
                    end
                end
                return
            end
            if inVehicle(h,false)~=false then return end
            if r.sent and not r.aboard and ready(h) then call("TASK::CLEAR_PED_TASKS","h,b->",h,true) end
            a.ride,a.moving,a.rideScan=nil,nil,nil
            follow(a)
        end
        local function ride(a,d)
            local h,car,r=a.h,rt.car,a.ride
            if r and r.car~=car then
                -- The game's own buddy behavior may already have transferred
                -- the passenger while we were waiting to get out.
                if car and sitting(h,car) then
                    passengerDone(a,true)
                    a.ride={car=car,aboard=true,seat=seatOf(h,car)}
                else leave(a,r) end
                return
            end
            if not car then return end
            if a.trip~=car then a.trip,a.rideScan,a.behind=car,nil,nil end
            a.behind=if d>=24^2 then a.behind or w.t+2 else nil
            if dead(car)~=false or not sitting(me,car) then
                if r and inVehicle(me,true)==false then leave(a,r) end
                return
            end
            if sitting(h,car) then
                if not r or not r.aboard then
                    a.ride={car=car,aboard=true,seat=seatOf(h,car)}
                    if a.guardFight or a.moving then follow(a) end
                    a.moving=nil
                elseif w.t>=(r.seatAt or 0) then
                    r.seatAt=w.t+1
                    -- Reconfirm the occupied seat directly in a known car.
                    -- A swap or missing read still needs the full seat scan.
                    if not r.seat or not r.carModel or r.carModel~=currentModel(car)
                        or call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",car,r.seat)~=h then
                        r.seat=seatOf(h,car)
                    end
                end
                return
            end
            if r and r.sent then
                local occupant=call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",car,r.seat)
                if occupant==h then return end
                if occupant~=zero then leave(a,r) return end
                if d<24^2 and w.t<r.untilAt then return end
            end
            if w.t<(a.rideScan or 0) then return end
            -- Let an automatic buddy entry, dismount or door animation finish.
            if inVehicle(h,true)~=false or ped("IS_PED_GETTING_INTO_A_VEHICLE","h->b",h)==true then return end
            if r and r.aboard then a.ride=nil r=nil end
            if r and w.t<r.catchAt then return end
            a.rideScan=w.t+.7
            if not ready(h) then return end
            local seat=passenger(car)
            if not seat then
                if r and w.t>=r.untilAt then leave(a,r) end
                return
            end
            if not r then
                if a.guardFight then follow(a) end
                r={car=car,catchAt=a.behind or w.t+2,untilAt=w.t+7}
                a.ride=r
                if d<24^2 then
                    -- Specific passenger seat, normal entry, no takeover flags.
                    r.sent,r.seat=true,seat
                    call("TASK::TASK_ENTER_VEHICLE","h,h,i32,i32,f32,i32->",h,car,7000,seat,2.0,0)
                    return
                end
                if w.t<r.catchAt then return end
            end
            -- Far behind, or unable to walk around a blocked door. Re-check the
            -- seat at placement time and wait for the game to confirm boarding.
            r.seat=seat
            ped("SET_PED_INTO_VEHICLE","h,h,i32->",h,car,seat)
            r.catchAt=w.t+1
            a.moving=true
        end
        -- Use the existing ped. The engine's group teleport can catch up on its
        -- own during the grace period. Failed placements retry at most once a second.
        local function recall(a)
            local h,car=a.h,rt.car
            local x,y,z=pos(h)
            if a.prone or a.needsAid or a.aidCheck then a.awayHP=nil a.far=nil a.moving=nil a.stride=nil return end
            if not z then return end
            local d=(x-rt.x)^2+(y-rt.y)^2+(z-rt.z)^2
            a.awayHP=if d>=35^2 then call("ENTITY::GET_ENTITY_HEALTH","h->i32",h) else nil
            if a.waiting then
                a.stride,a.moving,a.far=nil,nil,nil
                return
            end
            if car or a.ride then
                stand(a)
                if a.moving and d<15^2 and inVehicle(h,false)==true then follow(a) a.moving=nil end
                a.far,a.search,a.stride=nil,nil,nil
                ride(a,d)
                return
            end
            a.rideScan,a.trip,a.behind=nil,nil,nil
            resist(a)
            if creep(a,d) then return end
            if not (d>=55^2) then
                -- A fresh combat order can arrive after placement but before
                -- this tick confirms it. Let the combat controller finish it.
                if a.moving and d<15^2 and not a.guardFight and not a.against then follow(a) end
                a.far=nil a.moving=nil a.search=nil
                jog(a,x,y,d)
                return
            end
            a.stride=nil
            a.far=a.far or w.t+2
            if w.t<a.far or placing then return end
            a.far=w.t+1 a.moving=nil
            if not ready(h) or inVehicle(h,true)~=false or inVehicle(me,true)~=false or offended(a) then return end
            x,y,z=spot(a.search or 0)
            a.search=(a.search or 0)+1
            if z then
                -- The no-offset native places the ped's root above its feet.
                call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET","h,v3,b,b,b,f32->",h,x,y,z+.85,false,false,false,0)
                a.moving=true
            end
        end
        function g.assists()
            if actor and me==rt.me and reserve(who) and owned(actor.h) and dead(actor.h)==false then
                sandbox.guard(actor,w.options,call,baseAim)
            end
        end
        function g.tick(dt)
            if not who and not dir then return end
            if actor then
                delay-=dt
                if delay>0 then return end
                delay=.25
                local h=actor.h
                if me~=rt.me or not reserve(who) then g.clear() return end
                local a=actor
                -- An empty seat can open up long after departure. Never dismiss
                -- for distance. Recover only after a known live, separated ped
                -- has actually streamed out, never on a failed query or death.
                local present=call("ENTITY::DOES_ENTITY_EXIST","h->b",h)
                if present==nil then return end
                if present==false and type(a.awayHP)=="number" and a.awayHP>0 then
                    a.missing=a.missing or w.t+2
                    if w.t>=a.missing then
                        passengerDone(a,false)
                        if a.waiting then
                            fail("Waiting actor streamed out","They left their post. Call them again when ready.")
                            return
                        end
                        dir:untrack(h)
                        borrowed=nil
                        rejoin={hp=a.awayHP,holdFire=a.holdFire,defensive=a.defensive,usedAid=a.usedAid,warned=a.warned,lastJob=a.lastJob}
                        actor=nil
                    end
                    return
                end
                a.missing=nil
                local id=present and call("ENTITY::GET_ENTITY_MODEL","h->u64",h)
                if id==nil then return end
                if h==me or type(id)~="string" or id:upper()~=model:upper() then g.clear() return end
                if borrowed and not owned(h) then forgetReturn() g.clear() return end
                local gone=dead(h)
                if gone then g.clear() return end
                if gone~=false then return end
                sandbox.guard(a,w.options,call,baseAim)
                local was=a.needsAid
                a.needsAid=people.downed(h,a) and ped("IS_PED_INCAPACITATED","h->b",h)==true
                local retired=a.needsAid and not was and who.guardReturn
                if a.needsAid and not was then
                    forgetReturn()
                    local pocket=if Extended then Extended.circumstances else require("./circumstances")
                    pocket.guardDown(w,who.uid,h,me,rt.car,call)
                end
                if a.aidCheck then
                    if w.t>=a.aidCheck then
                        a.aidCheck=nil
                        notify("Bodyguard","No recovery confirmed. Keep them safe.")
                    elseif not a.needsAid and nearby(a,6) and ped("IS_PED_INCAPACITATED","h->b",h)==false
                        and call("TASK::IS_PED_IN_WRITHE","h->b",h)==false then
                        a.aidCheck=nil
                        local hp=call("ENTITY::GET_ENTITY_HEALTH","h->i32",h)
                        local maximum=ped("GET_PED_MAX_HEALTH","h->i32",h)
                        if type(hp)=="number" and type(maximum)=="number" and hp>0 and hp<maximum/2 then
                            setHP(h,math.floor(maximum/2))
                        end
                        people.memory.aid(who)
                        rt.dirtyAt=w.t
                        notify("Bodyguard",name(who).." is back on their feet.")
                    end
                elseif a.needsAid and not was and not a.usedAid and not a.warned then
                    a.warned=true
                    notify("Bodyguard",name(who).." is down. Move close and open Crew / Roster for first aid."..
                        (if retired then " Automatic return off." else ""))
                elseif retired then
                    notify("Bodyguard",name(who).." is down. Automatic return turned off.")
                end
                if not a.needsAid and not a.aidCheck and not a.prone then repair(a) end
                if a.playerHarm or (S.hostile and S.hostile(who.uid)) then
                    -- Do not task, rearm or transport a guard in a real
                    -- dispute. Let the usual memory and departure rules run.
                    a.awayHP,a.far=nil,nil
                    if a.window then closeWindow(a) end
                    return
                end
                if not a.needsAid and not a.aidCheck and not a.prone then orders(a) end
                supply(a)
                recall(a)
                updateWindow(a)
                return
            end
            if who and (not reserve(who) or (S.hostile and S.hostile(who.uid))) then
                -- Recheck after an async call and before any streaming
                -- rejoin. A grudge must still be able to trigger defection.
                forgetReturn()
                who=nil
                notify("Bodyguard","No longer available for duty.")
            end
            if who and (me~=rt.me or not exists(me)) then who=nil end
            if not who and (not dir or dir:pending_count()==0) then g.clear() return end
            dir=dir or NPC.Director.new({auto_cleanup_on_unload=false})
            if not reply and dir:pending_count()==0 then
                if rejoin and (rt.car or inVehicle(me,true)~=false) then return end
                -- Resolve collision after model streaming, so a moving player or
                -- passing car cannot leave a stale spawn location in the queue.
                if call("STREAMING::HAS_MODEL_LOADED","u64->b",model)~=true then
                    if not stream then call("STREAMING::REQUEST_MODEL","u64->",model) stream=0 end
                    stream+=dt
                    if stream>=3.5 then fail("Model unavailable","Could not load their appearance. Call again.") end
                    return
                end
                retry-=dt
                if retry>0 or placing then return end
                local x,y,z,reason=spot(pass)
                if not z then
                    pass+=1
                    retry=.32
                    if pass>=9 then
                        if rejoin then pass,retry=0,3 else fail("No free space / "..tostring(reason)) end
                    end
                    return
                end
                pass,retry,stream=0,0,nil
                dir:spawn_async({model=model,x=x,y=y,z=z,snap_ground=false,search_radius=2,
                    async_candidates=if rt.asyncCandidates or closest then candidates else nil,behavior="none",timeout_ms=3500},
                    function(h,err) reply={h,err} end)
            end
            if not reply then dir:tick(dt) end
            if not reply then return end
            local h,err=reply[1],reply[2]
            if not who then g.clear() return end
            if not h then
                reply=nil
                fail(err) return
            end
            -- The director already owns this ped. Keep its reply until the
            -- game confirms the join, never queue another spawn while waiting.
            -- The Crew action can be waiting for GTA while campaign time is held.
            reply.wait=if reply.wait then reply.wait+dt else 0
            if reply.wait<(reply.poll or 0) then return end
            reply.poll=reply.wait+.25
            reply.deadline=2.5
            if borrowed and (not freeReserve(h)
                or people.recallReserve(who.uid)~=borrowed.original) then fail("Reserve unavailable") return end
            if not owned(h) or not reply.askAt and enlisted(h) then dir:untrack(h) reply=nil fail("Occupied") return end
            local gone=dead(h)
            if gone then dir:untrack(h) reply=nil fail("Dead on arrival") return end
            local ready,reason=false,"life check"
            if gone==false then ready,reason=join(h,reply) end
            if not ready then
                if reply.wait>=reply.deadline then fail("Could not confirm "..reason,"Could not confirm a friendly escort. Try calling again.") end
                return
            end
            actor={h=h,identity=who,ID=who.uid,rel=reply.rel,borrowed=borrowed~=nil,waiting=false,holdFire=false,defensive=false,owner=C.player,post="Bodyguard",model=model:upper(),crewSite=0,lastJob=w.jobs,
                party=reply.party,repairAt=if not reply.party then w.t+12 else nil}
            reply=nil
            delay=.25
            if rejoin then
                actor.holdFire,actor.defensive=rejoin.holdFire,rejoin.defensive
            elseif who.guardReturn==true and type(who.guardStance)=="number"
                and who.guardStance>=0 and who.guardStance<=3 and who.guardStance%1==0 then
                actor.holdFire=bit32.band(who.guardStance,1)~=0
                actor.defensive=bit32.band(who.guardStance,2)~=0
            end
            actor.buddyOwner=me
            if actor.holdFire or actor.defensive then blockEvents(actor,true) end
            if not borrowed then
                S.crew.dress(who,h,model,call,Ambient)
                bonuses(h)
            end
            if rejoin then
                local hp=call("ENTITY::GET_ENTITY_HEALTH","h->i32",h)
                if type(hp)=="number" and hp>rejoin.hp then setHP(h,rejoin.hp) end
                actor.usedAid,actor.warned,actor.lastJob=rejoin.usedAid,rejoin.warned,rejoin.lastJob
                rejoin=nil
            end
            sandbox.guard(actor,w.options,call,baseAim)
            people.guard(actor,false)
            notify("Bodyguard",name(who).." joined you.")
        end
        return g
    end
    slots[1],slots[2]=slot(1),slot(2)

    local function sync()
        table.clear(guards)
        for _,g in ipairs(slots) do
            local a=g.actor()
            if a then table.insert(guards,a) end
            if g.id and not g.busy() then
                byId[g.id]=nil
                g.id=nil
            end
        end
        rt.guard=guards[1]
        if not next(byId) then
            playerModel,standing,streak,sampleAt,low=nil,nil,nil,nil,nil
            -- A group created for the first guard is shared. Only remove
            -- it after the last guard leaves and no other member remains.
            if created and ped("DOES_GROUP_EXIST","h->b",created) then
                local n=buffer.create(4)
                buffer.writei32(n,0,-1)
                ped("GET_GROUP_SIZE","h,buf,buf->",created,buffer.create(4),n)
                if buffer.readi32(n,0)==0 then ped("REMOVE_GROUP","h->",created) end
            end
            created=nil
        end
    end
    function team.active(uid)
        if uid~=nil then return if byId[uid] then uid else nil end
        return if guards[1] then guards[1].ID else slots[1].id or slots[2].id
    end
    function team.actor(uid)
        if uid==nil then return guards[1] end
        local g=byId[uid]
        return if g then g.actor() else nil
    end
    function team.count()
        return (if slots[1].id then 1 else 0)+(if slots[2].id then 1 else 0)
    end
    function team.ids()
        local result={}
        for _,g in ipairs(slots) do if g.id then table.insert(result,g.id) end end
        return result
    end
    function team.pending(uid)
        if uid~=nil then return byId[uid]~=nil and not byId[uid].actor() end
        return team.count()>#guards
    end
    function team.polling()
        if team.pending() then return true end
        for _,a in ipairs(guards) do if a.aidCheck or a.supply then return true end end
        return false
    end
    function team.condition(uid)
        local g=byId[uid or team.active()]
        if g then return g.condition() end
    end
    function team.request(p,aid)
        if not p or not p.uid then return false,"Choose someone in reserve." end
        local g=byId[p.uid]
        if not g then
            if aid then return false,"Their condition changed." end
            for _,free in ipairs(slots) do if not free.id then g=free break end end
            if not g then return false,"Two bodyguards are already on duty." end
        end
        local ok,msg=g.request(p,aid)
        if ok and not g.id then
            g.id=p.uid
            byId[p.uid]=g
            if not playerModel then playerModel=currentModel(rt.me) end
        end
        sync()
        return ok,msg
    end
    function team.window(uid) return windowStatus(team.actor(uid)) end
    function team.command(uid,cmd)
        local g=byId[uid]
        if not g then return false,"Bodyguard duty ended." end
        return g.command(cmd)
    end
    function team.rebind(new)
        if not playerModel or not exists(new) or dead(new)~=false or ped("IS_PED_A_PLAYER","h->b",new)~=true
            or currentModel(new)~=playerModel then return false end
        for _,a in ipairs(guards) do if a.h==new then return false end end
        for _,g in ipairs(slots) do if g.id then g.rebind(new) end end
        standing,low,streak,sampleAt=nil,nil,nil,nil
        return true
    end
    function team.onContract()
        for _,g in ipairs(slots) do if g.actor() then g.onContract() end end
    end
    function team.clear()
        for _,g in ipairs(slots) do if g.id then g.clear() end end
        sync()
    end
    function team.assists()
        for _,g in ipairs(slots) do g.assists() end
    end
    function team.tick(dt)
        if not next(byId) then return end
        -- Offset simultaneous recalls by one update. Each slot still gets
        -- its complete set of five placements with fresh ground checks.
        placing=false
        -- Only one director can be waiting for an async ped at a time.
        -- A delayed response cannot be claimed by both same-model calls.
        local busy
        for _,g in ipairs(slots) do if g.claiming() then busy=g break end end
        for _,g in ipairs(slots) do
            if g.id and (g.actor() or not busy or busy==g) then
                local before=g.actor()
                g.tick(dt)
                if before~=g.actor() or not g.busy() then sync() end
                if g.claiming() then busy=g end
            end
        end
    end
    return team
end
