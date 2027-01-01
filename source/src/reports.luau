-- Only the bounded, handle-free summaries go to disk.
local Figure=Figure or require("./figure")
local tags={}
local function index(region,names,legacy)
    -- Accept RAGE name hashes as well as the short tags used by older rigs.
    for _,key in ipairs(legacy) do tags[key]=region end
    for name in names:gmatch("%S+") do
        local n=0
        for c in ("skel_"..name):lower():gmatch(".") do
            n+=c:byte() n+=bit32.lshift(n,10) n=bit32.bxor(n,bit32.rshift(n,6))
        end
        n+=bit32.lshift(n,3) n=bit32.bxor(n,bit32.rshift(n,11))
        tags[bit32.band(n+bit32.lshift(n,15),0xffffffff)]=region
    end
end
index("Head","head neck0 neck1 neck2 neck3 neck_1 neck_2",{31086,39317})
index("Torso","spine_root spine0 spine1 spine2 spine3 spine4 spine5 spine6",{57597,23553,24816,24817,24818})
index("Pelvis","pelvis",{11816})
index("Left arm","l_upperarm l_forearm l_hand l_clavicle",{45509,61163,18905,64729})
index("Right arm","r_upperarm r_forearm r_hand r_clavicle",{40269,28252,57005,10706})
index("Left leg","l_thigh l_calf l_foot l_toe0",{58271,63931,14201,2108})
index("Right leg","r_thigh r_calf r_foot r_toe0",{51826,36864,52301,20781})
index("Tail","tail0 tail1 tail2 tail3 tail4",{})
return function(w,journal,rt,call,pos,hit)
    local R={}
    local damage=buffer.create(32)
    local equipment=buffer.create(16)
    local impact=buffer.create(32)
    local function captionKey(h,killed,personal)
        if killed then
            local cause=call("PED::GET_PED_CAUSE_OF_DEATH","h->u32",h)
            if Figure.caption(cause) then return cause,false end
            if cause and cause~=0 then return end
        end
        if not personal then return end
        buffer.fill(equipment,0,0)
        if call("WEAPON::GET_CURRENT_PED_WEAPON","h,buf,i32,b->b",rt.me,equipment,0,false)==true then
            return buffer.readu32(equipment,0),true
        end
    end
    local function active(h)
        return call("ENTITY::IS_ENTITY_IN_AIR","h->b",h)==true
            or call("TASK::IS_PED_GETTING_UP","h->b",h)==true
            or call("PED::IS_PED_FALLING","h->b",h)==true
            or call("PED::IS_PED_SWIMMING","h->b",h)==true
            or call("PED::IS_PED_SHOOTING","h->b",h)==true
            or call("PED::IS_PED_IN_MELEE_COMBAT","h->b",h)==true
    end
    -- A fall is not an incapacitation. Keep the impact snapshot immediately,
    -- but require a continuing live signal before clearing a defender.
    local nearby={}
    function R.downed(h,a)
        local state=a or nearby
        if state.checkHandle~=h then
            state.checkHandle=h state.postureAt=nil state.proneAt=nil state.prone=false
            state.rest=nil
        end
        if state.postureAt==w.t then return state.prone end
        local last=state.postureAt
        state.postureAt=w.t
        local flag=call("PED::IS_PED_INCAPACITATED","h->b",h)
        local was=state.prone and last and w.t-last<.8
        -- A rival can go down in crossfire without a hit from the player.
        -- Require live native evidence to start the hold, whichever side hit them.
        local writhe=call("TASK::IS_PED_IN_WRITHE","h->b",h)==true
        local moving
        local function up()
            state.proneAt=nil state.prone=false state.recheck=nil
            return false,flag or writhe,moving
        end
        if not flag and not writhe and not was then return up() end
        moving=active(h)
        if moving then state.rest=nil return up() end
        local x,y,z=pos(h)
        if not z then return up() end
        if not writhe and call("PED::IS_PED_IN_COMBAT","h,h->b",h,rt.me)==true then return up() end
        local lying=Figure.lying(call,h,x,y,z,false,a)
        if lying==false or (not flag and not writhe and not lying) then return up() end
        -- A ragdoll tumbling down a staircase can hold the injured animation.
        -- Confirm it at one location. Moving or a long sampling gap restarts
        -- the hold, even if a previous observation had counted the defender.
        if not last or w.t-last>=.8 or not state.proneAt or not state.proneX
            or (x-state.proneX)^2+(y-state.proneY)^2+(z-state.proneZ)^2>.55^2 then
            state.recheck=was
            state.proneAt=w.t state.proneX=x state.proneY=y state.proneZ=z
            was=false
            if not flag and not writhe then return up() end
        end
        state.prone=was or w.t-state.proneAt>=(if writhe or state.recheck then .5 else 1.25)
        return state.prone
    end
    -- Conversation only. A stale combat flag needs a longer stillness check.
    -- Never use this evidence to clear a takeover defender.
    local settling="Stay close. Questioning starts when they settle."
    function R.canTalk(h,a,hurt)
        -- Share fresh probes within this call only. A cached posture from
        -- an earlier hint must not skip fresh checks on interaction.
        local prone,down,moving=R.downed(h,a)
        if prone then return true,true end
        if not a then return false end
        if a.proneAt then return false,false,settling end
        -- A hit from another gang is enough for the conversation hold.
        -- Never attribute that injury to the player.
        if down==nil then
            down=call("PED::IS_PED_INCAPACITATED","h->b",h)==true or call("TASK::IS_PED_IN_WRITHE","h->b",h)==true
        end
        if not (down or hurt or a.injured or a.lastState=="Wounded" or (a.observation and a.observation.hurt)
            or call("ENTITY::HAS_ENTITY_BEEN_DAMAGED_BY_ANY_PED","h->b",h)==true) then a.rest=nil return false end
        local x,y,z=pos(h)
        if not z or moving or (moving==nil and active(h)) then a.rest=nil return false end
        local lying=Figure.lying(call,h,x,y,z,true,a)
        -- Some injured rigs have no readable foot joints. A sustained,
        -- stationary ragdoll can stand in for missing bones, never an upright pose.
        if lying==false or (not lying and not down and call("PED::IS_PED_RAGDOLL","h->b",h)~=true) then
            a.rest=nil
            return false
        end
        local combat=not lying or call("PED::IS_PED_IN_COMBAT","h,h->b",h,rt.me)==true
        local r=a.rest
        if not r or r.h~=h or w.t-r.last>.8 or (combat and not r.combat)
            or (x-r.x)^2+(y-r.y)^2+(z-r.z)^2>.35^2 then
            r={h=h,x=x,y=y,z=z,at=w.t,combat=combat}
            a.rest=r
        end
        r.last=w.t
        return w.t-r.at>=(if combat then 3 else 2),false,settling
    end
    function R.observe(h,a,killed,hurt,knownDown)
        if not a.identity then return end
        local animal=a.owner=="Animal"
        local health,source
        local uid=a.identity.uid
        local o=a.observation
        if not o or o.uid~=uid then
            if not hurt and not killed and not knownDown then return end
            o={uid=uid,t=w.t}
            a.observation=o
        end
        if o.final then return end
        if hurt then o.hurt=true end
        -- A question can report an existing injury, never create a new
        -- posture hold that a later takeover check might mistake for proof.
        local down=not animal and killed==false and (knownDown or R.downed(h,a))
        local outcome=if killed then "Dead" elseif down then "Incapacitated" elseif o.down then "Back up" else "Wounded"
        if down then o.down=true end
        buffer.fill(damage,0,0)
        local bone,tag
        if call("PED::GET_PED_LAST_DAMAGE_BONE","h,buf->b",h,damage)==true then
            bone=buffer.readu32(damage,0)
            tag=tags[bone] or Figure.region(bone)
        end
        -- The native count is a hint. Never invent missing frames for a jump.
        local n=if tag then call("MISC::_GET_NUMBER_OF_BULLETS_IMPACTED_ENTITY","h,b,b->i32",h,false,false) else nil
        local counted=type(n)=="number" and n>=0 and n<65536
        local fresh=tag and (o.bone~=bone or (counted and o.count and n>o.count))
        local bullet=counted and n>(o.count or 0)
        if counted then o.count=math.max(n,o.count or 0) end
        if outcome~=o.outcome or fresh then
            local r=journal:detail(uid,true)
            if not o.outcome then r.side=nil end
            r.outcome=outcome
            if fresh or (not r.track and not o.outcome) then
                local from,personal
                if tag and (hurt or (animal and killed)) and rt.me then
                    local who=call("ENTITY::GET_LAST_ENTITY_TO_DAMAGE_ENTITY","h->h",h)
                    source=who
                    local empty=string.rep("\0",16)
                    if killed and (animal or who~=rt.me) then
                        local final=call("PED::GET_PED_SOURCE_OF_DEATH","h->h",h)
                        if final and final~=empty then who=final end
                    end
                    -- The source handle can disappear before the pose is sampled.
                    -- Require the game's player-specific damage flag and a fresh
                    -- impact. Never override another known source or a vehicle.
                    personal=who==rt.me or (hurt and (not who or who==empty) and fresh and hit(h,rt.me)
                        and not (rt.car and hit(h,rt.car)))
                    if personal then
                        local x,y,z=pos(rt.me)
                        if z then from={x,y,z,bone} end
                    end
                end
                if tag then r.region=tag r.bone=bone o.bone=bone end
                local bx,by,bz=pos(h)
                local item,equipped=captionKey(h,killed,personal)
                local projectile=not animal and tag and Figure.projectile(item,bullet)
                if projectile and from and fresh then
                    buffer.fill(impact,0,0)
                    if call("WEAPON::GET_PED_LAST_WEAPON_IMPACT_COORD","h,buf->b",rt.me,impact)==true then
                        from[5]={buffer.readf32(impact,0),buffer.readf32(impact,4),buffer.readf32(impact,8)}
                    end
                end
                -- A burst can hit several people on the same update. Keep every
                -- verified hit, but limit fresh full-skeleton reads to one actor.
                local pose
                if not rt.lightReports and (rt.poseTick~=w.t or rt.poseActor==h) then
                    rt.poseTick,rt.poseActor=w.t,h
                    pose=Figure.capture(call,h,animal,from,bx,by,bz,tag and bone,a)
                end
                if tag or pose then
                    -- A fresh observation is the only time we sample severity.
                    -- A later death, recovery or roster state cannot rewrite a hit.
                    local severity
                    if tag then
                        local hp=call("ENTITY::GET_ENTITY_HEALTH","h->i32",h)
                        health=hp
                        local max=call("PED::GET_PED_MAX_HEALTH","h->i32",h)
                        local prior=o.hp or a.hitHP
                        if type(hp)=="number" and type(max)=="number" and max>0 then
                            if type(prior)=="number" and prior<=max and prior>hp then
                                local loss=(prior-math.max(hp,0))/max
                                severity=if loss>=.45 then 4 elseif loss>=.23 then 3 elseif loss>=.09 then 2 else 1
                            end
                            o.hp=hp
                        end
                        if killed or down then severity=severity or 3 end
                    end
                    local previous=r.track
                    Figure.append(r,tag,bone,pose,w.t,item,equipped,severity,projectile)
                    if journal.pending and r.track then
                        Extended.records.injury(journal,uid,r.track:match("^[^|]+"),previous)
                    end
                end
            end
            if hurt and not animal then r.personal=true end
            o.outcome=outcome
        end
        -- A fatal wildlife hit may report death a tick before its bone tag.
        -- Only retry that missing sample. Never append the same impact twice.
        if killed and animal and not tag then o.retry=o.retry or w.t+.6 end
        o.final=killed and (not o.retry or tag~=nil or w.t>=o.retry)
        return health,source
    end
    return R
end
