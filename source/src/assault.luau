-- Reinforcements must belong to the current defenders. People resolves
-- faction models, previously seen members and GTA's own faction labels.
local raid={}
-- Ordinary senior officers practice marksmanship. A rival or contract
-- target already receives its own package. No additional armor or healing.
function raid.train(p,rank,call)
    local aim=if rank=="Boss" then 56 elseif rank=="Captain" then 48 elseif rank=="Lieutenant" then 40 else nil
    if not aim or p.checked or p.prone or p.resident or not p.identity or p.identity.tier or p.lastState=="Wounded" then return end
    if call("PED::IS_PED_INCAPACITATED","h->b",p.h)~=false then return end
    local before=call("PED::GET_PED_ACCURACY","h->i32",p.h)
    if type(before)=="number" and before>=0 and before<aim then
        call("PED::SET_PED_ACCURACY","h,i32->",p.h,aim)
    end
end
-- A doorway is only a landmark. It may be a back room, a locked gate or
-- on another level. Never change the lock, collision or mission state.
local function doorway(call,x,y,z)
    local id=call("VISE::_DOOR_FIND_NEAREST","f32,f32,f32,f32->u64",x,y,z,10)
    if type(id)~="string" or id=="" or id=="0x0000000000000000" then return end
    local ok,u,v,q=call("VISE::_DOOR_GET_POS","u64->b,v3",id)
    if ok==true and type(q)=="number" and type(u)=="number" and type(v)=="number"
        and math.abs(q-z)<2.4 and (u-x)^2+(v-y)^2<=100 then return u,v end
end
local function bearing(x,y)
    if x*x+y*y<4 then return "close" end
    return ({"E","NE","N","NW","W","SW","S","SE"})[math.round(math.atan2(y,x)*4/math.pi)%8+1]
end
-- Called from the simulation tick, never the UI. Keep a coarse last sighting
-- per live handle, and only expose it for a stalled fight or a frozen claim.
function raid.survey(w,s,rt,call,pos,cl,cfg)
    if w.t<(s.surveyAt or 0) then return end
    s.surveyAt=w.t+.8
    local wanted=nil
    s.unconfirmed=nil
    if cl then
        wanted={}
        for _,g in ipairs(cl.guards or {}) do
            if not g.dead and not (cfg.countIncapacitated and g.down) then wanted[g.uid]=true end
        end
    end
    local focus,last,n=nil,nil,0
    for _,p in ipairs(rt.actors) do
        if p.role=="raider" or p.owner~=s.owner or p.killed or (wanted and not wanted[p.identity and p.identity.uid]) then continue end
        if p.down or p.unknown then last=p.area or last continue end
        if wanted then wanted[p.identity.uid]=nil end
        if p.prone and (s.battle or cfg.countIncapacitated) then continue end
        local x,y,z=pos(p.h)
        if not z then continue end
        n+=1
        local side=bearing(x-s.center.x,y-s.center.y)
        p.area=if side=="close" then "near center" else side.." of site"
        if not focus or p.role=="head" then focus={x=x,y=y,z=z,h=p.h} end
    end
    s.where=nil
    if wanted then
        local missing=0
        for _ in pairs(wanted) do missing+=1 end
        if missing>0 then s.unconfirmed=missing end
    end
    if n>2 or (not cl and not s.engaged and not s.alert) then return end
    if not focus then
        if last and (cl or s.unseen) then s.where="Last seen "..last end
        return
    end
    local x,y,z=focus.x,focus.y,focus.z
    local dx,dy=x-rt.x,y-rt.y
    local inside=call("INTERIOR::GET_INTERIOR_FROM_ENTITY","h->i32",focus.h)
    local floor=if z-rt.z>2.6 then "above" elseif z-rt.z< -2.6 then "below"
        elseif type(inside)=="number" and inside>0 then "inside" else nil
    local u,v=doorway(call,x,y,z)
    local clue="Defender "..bearing(dx,dy).." "..math.round(math.sqrt(dx*dx+dy*dy)).." m"
    if floor then clue..=" / "..floor end
    if u and not floor then clue..=" / door "..bearing(u-rt.x,v-rt.y) end
    s.where=clue
end
-- Confirmed incapacitations are reversible until resolution. No change to
-- the campaign death counters, and an absent handle can never win a raid.
function raid.result(a,s,holding,attacking,resting,foesDown,allowDown,pending)
    if not a.wave or pending then return end
    local lost=a.lost+(if allowDown then resting else 0)
    local beaten=a.defeated+(if allowDown then foesDown else 0)
    if not attacking and beaten>=a.wave and (holding or a.defeated>=a.wave) then return false end
    if not holding and attacking and lost>0 and lost>=s.defenseSize and (a.leaderDown or s.engaged)
        and (lost>=(a.posts or 3) or (s.guardFailures or 0)>=3) then return true end
end
function raid.discover(w,s,rt,call,exists,dead,pos,closest,ownerOf,register,radius,crew)
    if w.t<(s.sweepAt or 0) then return end
    s.sweepAt=w.t+.38
    local c=s.center
    local n=s.search or 0
    s.search=n+1
    local rad=if n%3==0 then 0 elseif n%3==1 then 19 else math.min(37,radius-10)
    local x,y,z=c.x+math.cos(n*2.4)*rad,c.y+math.sin(n*2.4)*rad,c.z
    if n%4==0 and (rt.x-c.x)^2+(rt.y-c.y)^2<radius^2 then x,y,z=rt.x,rt.y,rt.z end
    local checked={}
    local function member(h)
        if not h or checked[h] or h==rt.me or s.roster[h] or (rt.guard and rt.guard.h==h)
            or (rt.outside and rt.outside[h]) or not exists(h) or dead(h)~=false then return end
        checked[h]=true
        local u,v,q=pos(h)
        if not q or (u-c.x)^2+(v-c.y)^2>radius^2 or math.abs(q-c.z)>12 then return end
        if call("PED::IS_PED_HUMAN","h->b",h)~=true or call("PED::_IS_PED_A_COP","h->b",h)~=false
            or call("PED::IS_PED_A_PLAYER","h->b",h)~=false or call("PED::IS_PED_INCAPACITATED","h->b",h)~=false
            or call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)~=false then return end
        local id=call("ENTITY::GET_ENTITY_MODEL","h->u64",h)
        if type(id)~="string" or id=="" then return end
        local owner=ownerOf(h,id:upper())
        if owner~=s.owner then
            if crew and s.owner==crew and owner then
                -- Pass a lead, never an order. People checks authored posts,
                -- ongoing fights, truces and the current identity first.
                s.flank=s.flank or {}
                if #s.flank<8 then table.insert(s.flank,h) end
            end
            return
        end
        register(s,h,s.owner,"guard",true,true)
    end
    local capacity,attack=0,{}
    for _,p in ipairs(rt.actors) do
        if p.down then continue end
        if p.role~="raider" then capacity+=1
        elseif not p.prone then table.insert(attack,p.h) end
    end
    local function sweep(u,v,q,flank)
        if not q or capacity>=18 or #rt.actors>=48 then return end
        local nearby=rt.candidates and rt.candidates(u,v,q,16)
        if not nearby or #nearby==0 then
            if not closest then return end
            -- A closest-ped probe on the raider's own feet returns himself.
            if flank then u+=6*math.cos(n*2.4) v+=6*math.sin(n*2.4) end
            nearby={closest(u,v,q,16,true)}
        end
        for i=1,math.min(#nearby,8) do
            if capacity>=18 or #rt.actors>=48 then break end
            local before=#rt.actors
            member(nearby[(n*7+i-1)%#nearby+1])
            capacity+=#rt.actors-before
        end
    end
    -- Scan a moving flank alongside the regular site and player sweep.
    if #attack>0 then
        local h=attack[n%#attack+1]
        if exists(h) then
            local u,v,q=pos(h)
            sweep(u,v,q,true)
        end
    end
    sweep(x,y,z,false)
    -- Rotate a small slice of VISE's ped snapshot when a battle stalls.
    -- Pool membership alone never establishes allegiance or clears a post.
    if s.engaged and capacity<=2 and w.t>=(s.poolAt or 0) then
        s.poolAt=w.t+2
        local size=call("VISE::_POOL_SNAPSHOT","i32->i32",0)
        if type(size)=="number" and size>0 and size<65536 then
            for j=1,math.min(size,10) do
                if #rt.actors>=48 then break end
                local k=(s.poolIndex or 0)%size
                s.poolIndex=k+1
                local h=call("VISE::_POOL_SNAPSHOT_AT","i32,i32->h",0,k)
                if type(h)~="string" or #h~=16 or s.roster[h] or not exists(h) then continue end
                local u,v,q=pos(h)
                if not q or (u-c.x)^2+(v-c.y)^2>22^2 or math.abs(q-c.z)>9 then continue end
                member(h)
            end
        end
    end
end

-- A combat order can be accepted even when the actor has no shot and
-- never moves. Let the game's pathfinder close the gap to a living target.
function raid.advance(w,s,rt,call,pos,engage)
    if w.t<(s.assaultAt or 0) then return end
    s.assaultAt=w.t+.44
    local attack,defend={},{}
    for _,p in ipairs(rt.actors) do
        if p.down or p.unknown or p.prone or p.killed or s.roster[p.h]~=p or p.h==rt.me or (rt.guard and p.h==rt.guard.h) then continue end
        if p.role=="raider" then
            if p.owner==s.owner or (s.battle and p.owner~=s.battle) then continue end
        elseif p.owner~=s.owner then continue end
        local model=call("ENTITY::GET_ENTITY_MODEL","h->u64",p.h)
        if type(model)~="string" or model=="" then continue end
        p.raidModel=p.raidModel or p.model or model:upper()
        if model:upper()~=p.raidModel:upper() then continue end
        local x,y,z=pos(p.h)
        if z then
            table.insert(if p.role=="raider" then attack else defend,{p=p,x=x,y=y,z=z,load=0})
        end
    end
    if #defend==0 or (#attack==0 and not (s.intruders and next(s.intruders))) then return end
    local function sight(h,row)
        return call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",h,row.p.h,true,false)
    end
    local function order(row,opposition,push)
        local p=row.p
        local best,score,dist=nil,math.huge,0
        local alt,second,range=nil,math.huge,0
        for _,other in ipairs(opposition) do
            local gap=math.sqrt((row.x-other.x)^2+(row.y-other.y)^2+(row.z-other.z)^2)
            -- Share distant objectives. In close contact, even an enemy
            -- already engaged by a teammate is an immediate threat.
            local close=gap<=12
            local weight=gap+(if close then math.min(2,other.load*.7)-9 else other.load*8)
            if p.objective==other.p.h then weight-=if close then 1 else 4 end
            if weight<score then
                alt,second,range=best,score,dist
                best,score,dist=other,weight,gap
            elseif weight<second then alt,second,range=other,weight,gap end
        end
        -- Bound LOS queries to two per actor, even at a crowded site.
        local clear=sight(p.h,best)
        if clear==false and alt and range<=math.max(16,dist+7) and sight(p.h,alt)==true then
            best,dist,clear=alt,range,true
        end
        best.load+=1
        local foe=best.p.h
        if p.objective~=foe then
            p.objective=foe p.closeAt=nil p.pushAfter=nil p.progressAt=w.t p.gap=dist
            p.against=nil p.nextTask=nil
        end
        if p.against==foe and call("PED::IS_PED_SHOOTING","h->b",p.h)==true then
            local current=not p.station and call("PED::GET_CURRENT_TARGET_FOR_PED","h->h",p.h)
            if current==foe and w.war and w.war.site==s.i and p.identity and not p.unnamed
                and p.owner==s.owner and best.p.role=="raider" and best.p.owner==w.war.attacker then
                p.foughtFor=w.war p.foughtAs=p.identity.uid
            end
            if not current or current==foe then p.progressAt=w.t p.gap=dist return end
        end
        if dist<=p.gap-2 then p.progressAt=w.t p.gap=dist end
        -- A five-meter stopping distance often puts a raider on the wrong
        -- side of a wall. Let the pathfinder cross the threshold or stairs.
        local blocked=clear==false and dist>1.5
        local pressing=push and (blocked or dist>16 and w.t-p.progressAt>3.8)
        if p.closeAt and w.t<p.closeAt and (blocked or dist>13) then return end
        if pressing and not p.closeAt and w.t>=(p.pushAfter or 0) then
            local indoor=blocked and (math.abs(row.z-best.z)>2.6 or dist<9
                or doorway(call,best.x,best.y,best.z)~=nil)
            local duration=if indoor then 7 else 4.5
            p.closeAt=w.t+duration p.pushAfter=p.closeAt+1.5
            p.against=nil p.nextTask=nil
            call("TASK::TASK_GO_TO_ENTITY","h,h,i32,f32,f32->",p.h,foe,duration*1000,if indoor then 1.25 elseif blocked then 2 else 5,2)
            return
        end
        if p.closeAt then p.closeAt=nil p.progressAt=w.t end
        -- A combat flag can stay set on an idle ped. Give a fresh order
        -- after a stall, without restarting active fire or every animation.
        if p.against==foe then
            if w.t<(p.retryCombat or 0) then return end
            if w.t-p.progressAt<2.5 and call("PED::IS_PED_IN_COMBAT","h,h->b",p.h,foe)==true then return end
            p.against=nil p.nextTask=nil
        end
        engage(p,foe)
        p.retryCombat=w.t+2.5
    end
    for _,row in ipairs(attack) do order(row,defend,true) end
    -- An outsider never enters the roster, reinforcement count or result.
    -- Pair one nearby defender per verified threat and keep the other posts
    -- fighting the actual wave. Never chase passersby away from the site.
    if s.battle and s.intruders then
        for h,p in pairs(s.intruders) do
            if s.roster[h] or w.t>p.untilTime or h==rt.me or (rt.guard and h==rt.guard.h) or (rt.outside and rt.outside[h])
                or not p.victim
                or call("ENTITY::DOES_ENTITY_EXIST","h->b",h)~=true
                or call("ENTITY::IS_ENTITY_DEAD","h->b",h)~=false
                or call("PED::IS_PED_INCAPACITATED","h->b",h)~=false
                or call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)~=false then continue end
            local id=call("ENTITY::GET_ENTITY_MODEL","h->u64",h)
            if type(id)~="string" or id:upper()~=p.model then continue end
            local x,y,z=pos(h)
            if not z then continue end
            local enemy={p=p,x=x,y=y,z=z,load=0}
            local closest,best,alt,second=nil,math.huge,nil,math.huge
            for _,row in ipairs(defend) do
                if row.taken or row.p.owner==p.owner then continue end
                local d=(row.x-x)^2+(row.y-y)^2+(row.z-z)^2
                if d>38^2 then continue end
                if row.p.h==p.victim then d-=2000 elseif row.p.objective==h then d-=100 end
                if d<best then alt,second=closest,best closest,best=row,d
                elseif d<second then alt,second=row,d end
            end
            -- Two probes per entrant even on a large, crowded compound.
            if closest and sight(closest.p.h,enemy)~=true then
                closest=if alt and sight(alt.p.h,enemy)==true then alt else nil
            end
            if closest then
                closest.taken=true
                order(closest,{enemy},false)
            end
        end
    end
    if #attack>0 then
        for _,row in ipairs(defend) do if not row.taken then order(row,attack,false) end end
    end
end
-- Only observed return fire during this exact raid earns a journal entry.
-- Keep the marker on the streamed row and out of the save.
function raid.remember(s,war,base,crew,exists,dead,credit)
    if not war or war.site~=s.i or s.owner~=crew or base.owner~=crew or base.head.uid~=war.uid then return end
    local seen={}
    for h,p in pairs(s.roster) do
        if p.foughtFor~=war then continue end
        p.foughtFor=nil
        local person=p.identity
        if person and person.uid and person.uid==p.foughtAs and not seen[person.uid] and p.owner==crew and h==p.h
            and not (p.down or p.unknown or p.prone or p.killed or p.unnamed or p.role=="raider")
            and exists(h) and dead(h)==false then
            seen[person.uid]=true
            credit(person,s.i)
        end
    end
end
return raid
