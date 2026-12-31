-- The visitor director owns every row here. Only the visit holds live
-- handles and deadlines. A cancelled visit leaves no pending action.
local scene={}
local two={Extortion=true,Execution=true,Deal=true}
local stages={
    Extortion={"stand_armscrossed_gangvibe","stand_stressed"},
    Deal={"stand_cellphone_gangvibe","stand_wait"},
    Execution={"stand_generic_gangvibe","sit_ground_depressed"},
    Defection={"stand_exhausted"},
    Wounded={"sit_ground_exhausted"},
}
local prompts={
    Extortion="Challenge the collector on foot within 9 m. H / D-pad Left",
    Execution="Warn the captive on foot within 10 m. H / D-pad Left",
    Deal="Listen in for 3 seconds. Stay 3 to 10 m from the dealer.",
    Defection="Offer protection on foot within 5 m. H / D-pad Left",
    Wounded="Give first aid on foot within 3 m. H / D-pad Left",
}
local function alive(c,h)
    return h and h~=c.rt.me and c.exists(h) and c.dead(h)==false
end
local function down(c,h)
    return c.call("PED::IS_PED_INCAPACITATED","h->b",h)==true
end
local function harmed(c,h)
    return c.hit(h,c.rt.me) or (c.rt.car and c.hit(h,c.rt.car))
end
local function gap(c,h,b)
    local x,y,z=c.pos(h)
    local i,j,k=c.rt.x,c.rt.y,c.rt.z
    if b then i,j,k=c.pos(b) end
    if not z or not k then return math.huge end
    return math.sqrt((x-i)^2+(y-j)^2+(z-k)^2)
end
local function clearView(c,h)
    return c.call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",c.rt.me,h,true,false)==true
end
local function close(c,h,meters)
    return not c.rt.car and gap(c,h)<=meters and clearView(c,h)
end
local function help(c,h,meters)
    return close(c,h,meters) and c.pressed("H","DPAD_LEFT")
end
local function follow(c,h,target,meters,speed)
    c.call("TASK::TASK_GO_TO_ENTITY","h,h,i32,f32,f32->",h,target,16000,meters,speed)
end
local function gesture(c,h,pose,ms)
    if not c.NPC.set_scenario(h,pose,{duration_ms=ms,keep_blocking=true}) then
        c.call("TASK::TASK_STAND_STILL","h,i32->",h,ms)
    end
end
local function leave(c,h,threat)
    if not alive(c,h) or down(c,h) then return end
    if threat and c.exists(threat) and c.NPC.set_flee_from_player(h,threat) then return end
    c.NPC.set_ambient_wander(h)
end
local function releaseWatch(c,v)
    for _,a in ipairs(v.actors) do
        if a.kind=="walker" and alive(c,a.h) then
            if a.against==v.lead then c.call("TASK::CLEAR_PED_TASKS","h,b->",a.h,true) end
            leave(c,a.h,c.rt.me)
        end
    end
end

-- An instruction replaces only this encounter's own card. Remove it from
-- anywhere in the queue if a travel, mission or save transition interrupts.
local function removePrompt(c,p)
    local list=c.rt.notices
    local i=p.card and list and table.find(list,p.card)
    if i then table.remove(list,i) end
    p.card=nil
end
local function cue(c,p,title,body,seconds)
    if not c.w.options.alerts then
        removePrompt(c,p)
        return
    end
    local list=c.rt.notices
    if p.card and list and table.find(list,p.card) then
        p.card.title,p.card.body=title,body
        p.card.remaining,p.card.slide=seconds+3,nil
    else
        local n=if list then #list else 0
        c.notify(title,body,seconds)
        list=c.rt.notices
        if list and #list>n then p.card=list[#list] end
    end
end
local function finish(c,v,title,text)
    local p=v.play
    p.ends=c.w.t+14
    v.outcome=title
    cue(c,p,title,text,4)
    p.card=nil -- the result can outlive a lead's succession or a departure
    local actor=v.actors[1].identity
    c.S.news(c.w,v.e.kind,text,v.e.site,actor and c.S.context(actor),{person=actor})
    c.rt.dirtyAt=c.w.t
end
local function setHealth(c,h,hp)
    local zero="0x0000000000000000"
    c.call("ENTITY::SET_ENTITY_HEALTH","h,i32,u64,u64,b,b->",h,hp,zero,zero,false,false)
end
function scene.start(c,v)
    local kind=v.e.kind
    local p={kind=kind}
    v.play=p
    local first,second=v.actors[1],v.actors[2]
    if not stages[kind] or not first or first.kind~="lead" or first.h~=v.lead or not alive(c,v.lead) then return end
    if two[kind] then
        if not second or second.kind~="contact" or not alive(c,second.h) or second.h==v.lead then return end
        p.contact=second.h
    end
    p.ready=true
    for _,a in ipairs(v.actors) do
        if not alive(c,a.h) or c.inCombat(a.h) or down(c,a.h) then continue end
        local pose=if a.kind=="walker" then "stand_guard_unarmed" elseif a.kind=="contact" then stages[kind][2] else stages[kind][1]
        if not pose then continue end
        -- Keep the staged cast out of unrelated street fights. Explicit
        -- follow, flee and combat orders still apply to these actors.
        c.call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS","h,b->",a.h,true)
        gesture(c,a.h,pose,95000)
    end
    if kind=="Wounded" and not harmed(c,v.lead) and not down(c,v.lead) and not c.inCombat(v.lead) then
        -- Give only a healthy, newly spawned survivor a nonlethal deficit.
        -- Never reduce an existing injury or manufacture a player hit.
        local hp=c.call("ENTITY::GET_ENTITY_HEALTH","h->i32",v.lead)
        local cap=c.call("PED::GET_PED_MAX_HEALTH","h->i32",v.lead)
        if type(hp)=="number" and hp>=100 and hp==cap then
            setHealth(c,v.lead,math.floor(hp*.8))
        end
    end
end
function scene.approach(c,v)
    local p=v.play
    if not p or not p.ready or p.start or not alive(c,v.lead) or (p.contact and not alive(c,p.contact)) then return end
    local kind,h=p.kind,v.lead
    p.start=c.w.t
    p.name=c.S.displayName(v.actors[1].identity or {uid=v.e.person,name=v.e.name})
    local title=kind
    if kind=="Defection" or kind=="Wounded" then title=p.name.." needs help" end
    cue(c,p,title,prompts[kind],14)
    if down(c,h) or c.inCombat(h) or harmed(c,h) then return end
    if kind=="Defection" then
        follow(c,h,c.rt.me,2.5,2)
        for _,a in ipairs(v.actors) do
            if a.kind=="walker" and alive(c,a.h) and not down(c,a.h) then follow(c,a.h,h,3,1.15) end
        end
    elseif p.contact then
        if kind=="Execution" then
            local preset=c.NPC.LOADOUTS and c.NPC.LOADOUTS.POLICE_OFFICER
            if preset and c.NPC.give_loadout then c.NPC.give_loadout(h,preset) end
        end
        follow(c,h,p.contact,if kind=="Execution" then 2.8 else 1.6,1.1)
    end
end

local function deal(c,v,p,t)
    local h,b=v.lead,p.contact
    local d=gap(c,h)
    if (d<3 and clearView(c,h)) or down(c,h) or down(c,b) or harmed(c,h) or c.inCombat(h) or c.inCombat(b) then
        leave(c,b,c.rt.me)
        leave(c,h,c.rt.me)
        releaseWatch(c,v)
        finish(c,v,"Deal interrupted","The buyer broke off the deal with "..p.name..".")
        return
    end
    local span=gap(c,h,b)
    local together=span<=3.5
    if span<=2.25 and not p.exchange then
        p.exchange=true
        gesture(c,h,"stand_checkmap",7000)
        gesture(c,b,"stand_cellphone",7000)
    end
    if together and d>=3 and d<=10 and clearView(c,h) then
        p.listen=p.listen or t
        if t-p.listen>=3 then
            if c.S and c.S.bank then c.S.bank.complete(c.w,v.e) end
            if not c.rt.pin then c.rt.pin=v.e.site end
            local where=c.C.sites[v.e.site].label
            local pin=if c.rt.pin==v.e.site then " Location pinned." else ""
            finish(c,v,"Overheard",p.name.." told the buyer to collect at "..where.."."..pin)
        end
    else p.listen=nil end
    if not p.ends and t-p.start>=18 then
        if together and c.S and c.S.bank then c.S.bank.complete(c.w,v.e) end
        finish(c,v,"Deal over",if together then p.name.." and the buyer went their separate ways."
            else "The buyer left before "..p.name.." could close the deal.")
    end
    if p.ends then
        leave(c,b)
        leave(c,h)
        releaseWatch(c,v)
    end
end

local function rescue(c,v,p,t)
    local h,b=v.lead,p.contact
    local execution=p.kind=="Execution"
    local incapacitated=c.call("PED::IS_PED_INCAPACITATED","h->b",b)
    if incapacitated==nil then return end
    if incapacitated then
        finish(c,v,"Victim down","A civilian went down in a confrontation with "..p.name..".")
        return
    end
    local dead=c.dead(h)==true
    local leadDown=dead or down(c,h)
    local hit=harmed(c,h)
    if dead and not hit then
        local source=c.call("PED::GET_PED_SOURCE_OF_DEATH","h->h",h)
        hit=source==c.rt.me or (c.rt.car and source==c.rt.car)
    end
    if not p.warned and (hit or (not leadDown and (if execution then help(c,b,10) else help(c,h,9)))) then
        p.warned=t
        leave(c,b,h)
        releaseWatch(c,v)
        if not leadDown then
            if execution then
                if p.attack then c.call("TASK::CLEAR_PED_TASKS","h,b->",h,true) end
                c.engage(v.actors[1],c.rt.me)
                cue(c,p,"Cover the escape","Keep the captive alive until they get clear.",9)
            else leave(c,h,c.rt.me) end
        end
    end
    if not execution and p.warned then
        local contact=v.actors[2].identity
        if contact and c.people and c.people.memory.aid then c.people.memory.aid(contact,"shakedown",v.e.owner,v.e.site) end
        finish(c,v,"Extortion stopped","You broke up "..p.name.."'s shakedown before the victim paid.")
        return
    end
    local distance=if p.warned and not leadDown then gap(c,b,h) else 0
    if leadDown or (distance>=12 and distance<math.huge) then
        if not p.warned then
            leave(c,b,h)
            releaseWatch(c,v)
            finish(c,v,"Threat over","The confrontation with "..p.name.." ended with the civilian alive.")
        else
            local contact=v.actors[2].identity
            if contact then c.people.memory.aid(contact,"rescue",v.e.owner,v.e.site) end
            finish(c,v,"Rescue","You saved the captive from "..p.name..".")
        end
        return
    end
    if p.warned then
        if t-p.warned>=18 then
            finish(c,v,"Intervention","You drew "..p.name.."'s attention. The captive's fate is unclear.")
        end
    elseif not execution then
        local span=gap(c,h,b)
        if span<=2.25 and not p.demand and not c.inCombat(h) then
            p.demand=true
            gesture(c,h,"stand_armscrossed_gangvibe",12000)
        end
        if t-p.start>=15 then
            local paid=span<=4
            local refused
            if paid and c.S and c.S.bank then
                local pocket=if Extended then Extended.circumstances else require("./circumstances")
                if v.e.billed and not v.e.settled then refused=pocket.shakedown(c.w,v.actors[2].identity) end
                if refused then
                    leave(c,b,h)
                    releaseWatch(c,v)
                    leave(c,h)
                    finish(c,v,"Shakedown failed","Short on cash, the local risked running. "..p.name.." collected nothing.")
                    return
                end
                c.S.bank.complete(c.w,v.e)
            end
            leave(c,b,if refused==false then nil else h)
            leave(c,h)
            releaseWatch(c,v)
            finish(c,v,"Extortion",if paid then p.name.." collected protection money from a local."
                else p.name.." left without collecting.")
        end
    elseif t-p.start>=12 then
        -- Let the game resolve the attempt. Never kill a captive by script
        -- or claim a death unless the director observed it.
        if not p.attack then
            p.attack=t
            cue(c,p,"Execution attempt","Stop the attacker or warn the captive within 10 m. H / D-pad Left",7)
        end
        if t-p.attack>=20 then
            c.call("TASK::CLEAR_PED_TASKS","h,b->",h,true)
            leave(c,b,h)
            leave(c,h)
            finish(c,v,"Execution attempt","The captive was still alive after "..p.name.."'s attack.")
        else c.engage(v.actors[1],b) end
    end
end

local function helped(c,v,p)
    local person=v.actors[1].identity
    if not person or person.uid~=v.e.person or person.fallen then return true end
    local aid=p.kind=="Wounded"
    local memory=c.people.memory
    memory.peace(person)
    if memory.aid then memory.aid(person,if aid then "aid" else "escape",v.e.owner,v.e.site) end
    person.metAt=c.w.t
    if not aid and c.S.displace and c.w.bases[v.e.site].head.uid~=person.uid then
        local ex=c.S.displace(c.w,v.e.site,person,v.e.owner)
        ex.defected=true ex.hurtAt=nil
        v.actors[1].identity=ex
        if c.people.reunion then c.people.reunion(v.actors[1]) end
    end
    releaseWatch(c,v)
    leave(c,v.lead)
    finish(c,v,memory.status(person.uid) or "Help given",if aid then "You treated "..p.name.."'s wounds."
        else "You sheltered "..p.name.." from the crew chasing them.")
    return false
end
local function firstAid(c,v,p,t)
    local h=v.lead
    if p.check then
        local hp=c.call("ENTITY::GET_ENTITY_HEALTH","h->i32",h)
        if type(hp)=="number" and hp>0 and (not p.before or hp>p.before)
            and c.call("PED::IS_PED_INCAPACITATED","h->b",h)==false
            and c.call("TASK::IS_PED_IN_WRITHE","h->b",h)==false then
            return helped(c,v,p)
        elseif t>=p.check then finish(c,v,"First aid","No recovery confirmed for "..p.name..".") end
        return false
    end
    if not p.accepted then
        if not help(c,h,3) then return false end
        p.accepted=t
        cue(c,p,"First aid","Stay beside "..p.name.." for two seconds.",3)
    elseif not close(c,h,3.5) then
        p.accepted=nil
        cue(c,p,"Treatment interrupted",prompts.Wounded,7)
    elseif t-p.accepted>=2 then
        local hp=c.call("ENTITY::GET_ENTITY_HEALTH","h->i32",h)
        if type(hp)~="number" or hp<=0 then return true end
        p.check=t+4
        if down(c,h) then
            c.call("PED::REVIVE_INJURED_PED","h->",h)
        else
            local cap=c.call("PED::GET_PED_MAX_HEALTH","h->i32",h)
            p.before=hp
            if type(cap)=="number" and cap>hp then setHealth(c,h,cap) end
        end
    end
    return false
end
local function defection(c,v,p,t)
    local h=v.lead
    if not p.accepted and help(c,h,5) then
        p.accepted=t
        follow(c,h,c.rt.me,2,1.8)
        cue(c,p,"Protection","Stay within 7 m for six seconds while the pursuers close in.",6)
    end
    if p.accepted and not close(c,h,7) then
        p.accepted=nil
        cue(c,p,"Separated",prompts.Defection,7)
    end
    if p.accepted and t-p.accepted>=6 then
        if c.call("PED::IS_PED_INCAPACITATED","h->b",h)~=false then return true end
        return helped(c,v,p)
    end
    if t-p.start>=14 then
        for _,a in ipairs(v.actors) do
            if a.kind=="walker" and alive(c,a.h) and not down(c,a.h) then
                c.engage(a,h)
            end
        end
    end
    return false
end
function scene.tick(c,v)
    local p,t=v.play,c.w.t
    if not p or not p.ready then return true end
    if p.ends then return t>=p.ends end
    local h,b=v.lead,p.contact
    if not c.exists(h) or (b and not c.exists(b)) then return true end
    if not p.start then return c.dead(h)==true or (b and c.dead(b)==true) or false end
    local kind=p.kind
    if b then
        if c.dead(b)==true then
            finish(c,v,"Civilian killed","A civilian died during the encounter with "..p.name..".")
            return true
        end
        if c.dead(b)~=false or c.dead(h)==nil then return true end
        if harmed(c,b) or v.actors[2].lastState=="Wounded" then
            leave(c,b,c.rt.me)
            finish(c,v,"Civilian hit","You hit the civilian in the encounter with "..p.name..".")
        elseif kind=="Deal" then
            if c.dead(h) then return true end
            deal(c,v,p,t)
        else rescue(c,v,p,t) end
    elseif c.dead(h)~=false then return true
    elseif harmed(c,h) or v.actors[1].lastState=="Wounded" or c.inCombat(h) or (kind=="Defection" and down(c,h)) then
        leave(c,h,c.rt.me)
        finish(c,v,"Help lost",p.name.." never reached safety.")
    elseif t-p.start>=90 and not p.check and not p.accepted then
        releaseWatch(c,v)
        leave(c,h)
        finish(c,v,"No help",p.name.." was left without help.")
    elseif kind=="Wounded" then return firstAid(c,v,p,t)
    else return defection(c,v,p,t) end
    return false
end
function scene.clear(c,v)
    if v.play then
        removePrompt(c,v.play)
        v.play=nil
    end
end
return scene
