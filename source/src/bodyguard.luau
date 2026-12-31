-- One reserve travels with the current protagonist. All handles are session-local.
return function(C,S,w,rt,call,exists,dead,pos,NPC,people,notify,log,closest,Ambient)
    local g={}
    local who,me,dir,model,reply,created,delay,rejoin
    local pass,retry,stream=0,0,nil
    local zero=string.rep("\0",16)
    local name=S.displayName or function(p) return p.name end
    local function ped(name,...)
        return call("PED::"..name,...)
    end
    local function same(h)
        local id=h~=rt.me and exists(h) and call("ENTITY::GET_ENTITY_MODEL","h->u64",h)
        return type(id)=="string" and id:upper()==model:upper()
    end
    local function owned(h)
        return h~=me and same(h) and ped("IS_PED_A_PLAYER","h->b",h)==false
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
    local function bonuses(h)
        local t=who.trait
        local item=S.crew.upgrades.issued(w,S.crew,who)
        if item and item.hash then
            local accepted=call("VISE::_GIVE_ITEM_TO_PED","h,u32,i32,i32->i32",h,item.hash,1,2)
            rt.guard.supply=item
            rt.guard.supplyUntil=w.t+(if accepted==1 or accepted==true then 4 else 0)
            supply(rt.guard)
        else standard(h) end
        ped("SET_PED_COMBAT_ABILITY","h,i32->",h,2)
        ped("SET_PED_ACCURACY","h,i32->",h,S.crew.guardAim(who,w))
        local max=ped("GET_PED_MAX_HEALTH","h->i32",h)
        if max and max>0 and call("ENTITY::GET_ENTITY_HEALTH","h->i32",h)==max then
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
        ped("SET_PED_KEEP_TASK","h,b->",h,true)
        ped("SET_PED_FLEE_ATTRIBUTES","h,i32,b->",h,0,false)
        -- Robbery scripts can recruit nearby civilians as hostages even
        -- after they join the player's group. Exempt only our own guard.
        ped("_SET_ROBBERY_IGNORES_PED","h,b->",h,true)
        ped("_BUDDY_ADD_PED","h,h->",me,h)
        ped("_SET_ENABLE_BUDDY_MODE","h,b->",h,true)
        return true
    end
    function g.active()
        return who and who.uid
    end
    function g.pending()
        return who~=nil and not rt.guard
    end
    -- Only the current call's own companion can receive help or earn Trust.
    local function nearby(a,radius)
        if not a or not who or a.identity~=who or rt.me~=me or not reserve(who)
            or not same(a.h) or dead(a.h)~=false or ped("IS_PED_A_PLAYER","h->b",a.h)~=false then return false end
        local x,y,z=pos(a.h)
        local u,v,q=pos(me)
        return z and q and (x-u)^2+(y-v)^2+(z-q)^2<=radius^2
    end
    function g.onContract()
        local a=rt.guard
        if not a or a.lastJob==w.jobs then return end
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
        local a=rt.guard
        if not a then return end
        if a.aidCheck then return "treating" end
        if a.needsAid then return if a.usedAid then "spent" else "down" end
    end
    local function aid(p)
        local a=rt.guard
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
    function g.clear()
        local a=rt.guard
        local killed
        if stream then call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED","u64->",model) end
        pass,retry,stream=0,0,nil
        if a and owned(a.h) then
            local h=a.h
            killed=dead(h)
            ped("_SET_ENABLE_BUDDY_MODE","h,b->",h,false)
            if exists(me) then ped("_BUDDY_REMOVE_PED","h,h->",me,h) end
            if a.party then ped("REMOVE_PED_FROM_GROUP","h->",h) end
            if killed then dir:untrack(h) end
        elseif a then dir:untrack(a.h)
        elseif reply and reply[1] then
            local h=reply[1]
            if not owned(h) or dead(h)~=false or (not reply.askAt and enlisted(h)) then dir:untrack(h)
            elseif reply.party then ped("REMOVE_PED_FROM_GROUP","h->",h) end
        end
        if dir then dir:cleanup("delete") end
        if created and ped("DOES_GROUP_EXIST","h->b",created) then
            local n=buffer.create(4)
            buffer.writei32(n,0,-1)
            ped("GET_GROUP_SIZE","h,buf,buf->",created,buffer.create(4),n)
            if buffer.readi32(n,0)==0 then ped("REMOVE_GROUP","h->",created) end
        end
        rt.guard,who,me,dir,reply,created,rejoin=nil,nil,nil,nil,nil,nil,nil
        if killed then
            people.guard(a,true)
            notify("Bodyguard",name(a.identity).." died.")
        end
        return killed
    end
    function g.request(p,treat)
        if treat then return aid(p) end
        if who then
            if who.uid~=p.uid then return false,"Dismiss "..name(who).." first." end
            local h=rt.guard and rt.guard.h
            if h and same(h) and not dead(h) and (g.condition() or ped("IS_PED_INCAPACITATED","h->b",h)
                or ped("IS_PED_IN_COMBAT","h,h->b",h,string.rep("\0",16)) or people.downed(h,rt.guard)) then
                return false,"Wait until they are safe and back on their feet."
            end
            -- Let an accepted async creation finish so we can clean it up.
            if dir and not rt.guard then who=nil
            elseif g.clear() then return false,name(p).." died." end
            return true,name(p).." stood down."
        end
        if dir then return false,"The last call is still clearing." end
        if S.runs and S.runs.busy(w,p.uid) then return false,"Wait for this courier to return." end
        if not reserve(p) then return false,"Choose someone in reserve." end
        if S.stillHere and S.stillHere(p.uid) then return false,"They are already here." end
        who,me=p,rt.me
        model=S.crew.model(p,Ambient)
        return true,"Calling "..name(p).."."
    end
    local function fail(reason,message)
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
            local angle=back+n*2.399963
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
        ped("_SET_ROBBERY_IGNORES_PED","h,b->",h,true)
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
        if w.t>=(a.repairAt or 0) then
            local group,_,added=party(a.h,a,true)
            if group and (added or group~=a.party) then
                local rel=ped("GET_PED_RELATIONSHIP_GROUP_HASH","h->u32",me)
                if type(rel)=="number" and rel~=0 and rel~=0x252FF97D then
                    ped("SET_PED_RELATIONSHIP_GROUP_DEFAULT_HASH","h,u32->",a.h,rel)
                    ped("SET_PED_RELATIONSHIP_GROUP_HASH","h,u32->",a.h,rel)
                end
                ped("SET_PED_CAN_TELEPORT_TO_GROUP_LEADER","h,h,b->",a.h,group,true)
                ped("_BUDDY_ADD_PED","h,h->",me,a.h)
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
    local function passenger(car)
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
        for seat=0,math.min(n,7)-1 do
            if call("VEHICLE::IS_VEHICLE_SEAT_FREE","h,i32->b",car,seat)==true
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
            if car and sitting(h,car) then a.ride={car=car,aboard=true}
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
                a.ride={car=car,aboard=true}
                if a.guardFight or a.moving then follow(a) end
                a.moving=nil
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
        if car or a.ride then
            if a.moving and d<15^2 and inVehicle(h,false)==true then follow(a) a.moving=nil end
            a.far,a.search,a.stride=nil,nil,nil
            ride(a,d)
            return
        end
        a.rideScan,a.trip,a.behind=nil,nil,nil
        resist(a)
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
        if w.t<a.far then return end
        a.far=w.t+1 a.moving=nil
        if not ready(h) or inVehicle(h,true)~=false or inVehicle(me,true)~=false then return end
        x,y,z=spot(a.search or 0)
        a.search=(a.search or 0)+1
        if z then
            -- The no-offset native places the ped's root above its feet.
            call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET","h,v3,b,b,b,f32->",h,x,y,z+.85,false,false,false,0)
            a.moving=true
        end
    end
    function g.tick(dt)
        if not who and not dir then return end
        if rt.guard then
            delay-=dt
            if delay>0 then return end
            delay=.25
            local h=rt.guard.h
            if me~=rt.me or not reserve(who) then g.clear() return end
            local a=rt.guard
            -- An empty seat can open up long after departure. Never dismiss
            -- for distance. Recover only after a known live, separated ped
            -- has actually streamed out, never on a failed query or death.
            local present=call("ENTITY::DOES_ENTITY_EXIST","h->b",h)
            if present==nil then return end
            if present==false and type(a.awayHP)=="number" and a.awayHP>0 then
                a.missing=a.missing or w.t+2
                if w.t>=a.missing then
                    dir:untrack(h)
                    rejoin={hp=a.awayHP,usedAid=a.usedAid,warned=a.warned,lastJob=a.lastJob}
                    rt.guard=nil
                end
                return
            end
            a.missing=nil
            local id=present and call("ENTITY::GET_ENTITY_MODEL","h->u64",h)
            if id==nil then return end
            if h==me or type(id)~="string" or id:upper()~=model:upper() then g.clear() return end
            local gone=dead(h)
            if gone then g.clear() return end
            if gone~=false then return end
            local was=a.needsAid
            a.needsAid=people.downed(h,a) and ped("IS_PED_INCAPACITATED","h->b",h)==true
            if a.needsAid and not was then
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
                notify("Bodyguard",name(who).." is down. Move close and open Crew / Roster for first aid.")
            end
            supply(a)
            recall(a)
            return
        end
        if who and (me~=rt.me or not exists(me) or not reserve(who)) then who=nil end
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
            if retry>0 then return end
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
        if not owned(h) or not reply.askAt and enlisted(h) then dir:untrack(h) reply=nil fail("Occupied") return end
        local gone=dead(h)
        if gone then dir:untrack(h) reply=nil fail("Dead on arrival") return end
        local ready,reason=false,"life check"
        if gone==false then ready,reason=join(h,reply) end
        if not ready then
            if reply.wait>=reply.deadline then fail("Could not confirm "..reason,"Could not confirm a friendly escort. Try calling again.") end
            return
        end
        rt.guard={h=h,identity=who,owner=C.player,post="Bodyguard",model=model:upper(),crewSite=0,lastJob=w.jobs,
            party=reply.party,repairAt=if not reply.party then w.t+12 else nil}
        reply=nil
        delay=.25
        S.crew.dress(who,h,model,call,Ambient)
        bonuses(h)
        if rejoin then
            local hp=call("ENTITY::GET_ENTITY_HEALTH","h->i32",h)
            if type(hp)=="number" and hp>rejoin.hp then setHP(h,rejoin.hp) end
            rt.guard.usedAid,rt.guard.warned,rt.guard.lastJob=rejoin.usedAid,rejoin.warned,rejoin.lastJob
            rejoin=nil
        end
        people.guard(rt.guard,false)
        notify("Bodyguard",name(who).." joined you.")
    end
    return g
end
