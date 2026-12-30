-- Eligibility adapted from Bessv2's Perpetuity Extended RC20, rivals.luau.
-- Grudges affect behaviour, never combat stats outside these three roles.
local function targetTier(j,p)
    if not j or not p or not p.uid or p.uid~=j.uid or p.fallen or p.due then return end
    local rank=if j.rank=="Boss" then 3 elseif j.rank=="Captain" then 2 else 1
    return math.clamp(math.max(rank,p.tier or 0),1,3)
end
local function rivals(call,exists,NPC,rt,on)
    local seen={}
    local function armor(h,tier)
        local before=call("PED::_GET_PED_TOTAL_ARMOUR","h->f32",h)
        if type(before)~="number" or before~=before or before<0 then return false end
        local budget=12+10*tier
        if before>=budget then return true end -- preserve stronger existing equipment
        local count,slots=0,{}
        for z=0,5 do
            local cap=call("PED::_GET_PED_MAX_ARMOUR_ON_BODY_PART","h,i32->f32",h,z)
            if type(cap)=="number" and cap>0 then
                local equipped=if before>0 then call("PED::_GET_PED_ARMOUR_ON_BODY_PART","h,i32->f32",h,z) else 0
                if type(equipped)=="number" and equipped>=0 and cap>equipped then
                    count+=1 slots[z]={cap=cap,now=equipped}
                end
            end
        end
        if count==0 then return before>0 end
        local each=(budget-before)/count
        for z,slot in pairs(slots) do
            call("PED::_FORCE_SET_PED_ARMOUR_ON_BODY_PART","h,f32,i32,b->",h,math.min(slot.cap,slot.now+each),z,false)
        end
        local after=call("PED::_GET_PED_TOTAL_ARMOUR","h->f32",h)
        return type(after)=="number" and after>0
    end
    local function prepare(a,hurt,job,special)
        if on and not on() then return end
        local h,p=a.h,a.identity
        if not p or p.fallen or p.due or a.checked==p.uid then return end
        -- An officer may already be on screen when the player accepts.
        -- Seeing an ordinary officer during the offer consumes no attempt.
        local strength=(job and job.active and targetTier(job,p))
            or (if special=="Boss" then 3 elseif special=="Bodyguard" then 1 else nil)
        if not strength or not h or not exists(h) then return end
        a.checked=p.uid
        if seen[h] then return end
        for key in pairs(seen) do if not exists(key) then seen[key]=nil end end
        seen[h]=true
        if hurt or a.down or a.prone or a.hitActive or a.lastState=="Wounded" or (a.observation and a.observation.hurt)
            or h==rt.me or call("PED::IS_PED_INCAPACITATED","h->b",h)~=false
            or call("PED::IS_PED_A_PLAYER","h->b",h)~=false or call("PED::IS_PED_HUMAN","h->b",h)~=true then return end
        local max=call("PED::GET_PED_MAX_HEALTH","h->i32",h)
        local hp=call("ENTITY::GET_ENTITY_HEALTH","h->i32",h)
        if type(max)~="number" or max<=0 or hp~=max then return end
        local tier=math.clamp(strength,1,3)
        -- The same tier should feel different after a personality change.
        -- Preserve a better stock marksman and don't reset an ongoing task.
        local accuracy=28+14*tier+(if p.trait=="Bold" then 10 elseif p.trait=="Resourceful" then 5 else 0)
        local prior=call("PED::GET_PED_ACCURACY","h->i32",h)
        if type(prior)~="number" or prior<accuracy then
            call("PED::SET_PED_ACCURACY","h,i32->",h,accuracy)
        end
        call("PED::SET_PED_COMBAT_ABILITY","h,i32->",h,if tier==1 and special~="Bodyguard" and not a.huntLead then 1 else 2)
        local goal=max*(1+tier)
        if goal>max then
            call("PED::SET_PED_MAX_HEALTH","h,i32->",h,goal)
            local applied=call("PED::GET_PED_MAX_HEALTH","h->i32",h)
            if type(applied)=="number" and applied>max and applied<=goal then
                local empty="0x0000000000000000"
                call("ENTITY::SET_ENTITY_HEALTH","h,i32,u64,u64,b,b->",h,applied,empty,empty,false,false)
            end
        end
        if not armor(h,tier) then
            call("PED::_SET_TOTAL_PED_DAMAGE_MODIFIER","h,f32->",h,1-(.05+.04*tier))
        end
        call("PED::_SET_STAMINA_DEPLETION_MULTIPLIER","h,f32->",h,1-.1*tier)
        call("PED::_SET_STAMINA_RECHARGE_MULTIPLIER","h,f32->",h,1+.1*tier)
        -- A supported NPC inventory preset. No model, faction or behavior swap.
        local preset=NPC and NPC.LOADOUTS and NPC.LOADOUTS.POLICE_OFFICER
        if preset and NPC.give_loadout then pcall(NPC.give_loadout,h,preset) end
    end
    return prepare,function(j,p) if not on or on() then return targetTier(j,p) end end
end
return rivals
