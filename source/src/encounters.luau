-- Only committed street visits can spend a cooldown. The cast, marker,
-- vehicle and interaction belong to the visit and never to the save.
local E={}
local play=ScenePlay or require("./sceneplay")
local places=Memorials or require("./memorials")
local car=DriveBy or require("./driveby")
local paired={Execution=true,Deal=true,Extortion=true}
local staged={Execution=true,Deal=true,Extortion=true,Wounded=true,Defection=true}
local special={Ambush=true,Funeral=true,DriveBy=true,Informant=true}
local civilian={"0x37E46824DE0001A9","0xFD8BE3600D59CC8B","0x58F87C69C353258B"}
-- Don't bank an instant street cast while driving or flying around in a
-- trainer. Read the position already sampled by the runtime. Tracking the
-- last sample here also catches a teleport without relying on engine speed.
function E.pace(w,rt,dt,cfg)
    if not cfg.encounters or (cfg.arrivalQuiet or 0)<=0 then return end
    local last=rt.travelSample
    local settling=not last
    if last then
        local dx,dy,dz=rt.x-last.x,rt.y-last.y,rt.z-last.z
        settling=dx*dx+dy*dy+dz*dz>math.max(2,dt*12)^2
    else
        last={}
        rt.travelSample=last
    end
    local arrived=last.car and not rt.car
    last.x,last.y,last.z,last.car=rt.x,rt.y,rt.z,rt.car
    if settling or arrived then
        w.encounterAt=math.max(w.encounterAt,w.t+dt+cfg.arrivalQuiet)
        rt.street=nil
    end
end
-- Once per staged offer, look for a single gang present around the player.
-- Mixed or empty neighborhoods keep the normal campaign draw. No territory
-- or previously saved sighting can nominate a gang here.
function E.streetOwner(rt,people,closest)
    local seen,owner={},nil
    local function mixed(h)
        if not h or seen[h] then return end
        seen[h]=true
        local group=people.streetMember(h)
        if not group then return end
        if owner and owner~=group then return true end
        owner=group
    end
    for h,a in pairs(people.transient) do
        if a.owner~="Civilian" and a.owner~="Animal" and mixed(h) then return end
    end
    for h in pairs(rt.outside or {}) do if mixed(h) then return end end
    -- The population index accepts at most a 16 m radius. Cover the
    -- immediate block with overlapping probes and deduplicate people.
    for i=0,8 do
        local r=if i==0 then 0 else 22
        local x,y=rt.x+r*math.cos(i*math.pi/4),rt.y+r*math.sin(i*math.pi/4)
        local rows=rt.candidates and rt.candidates(x,y,rt.z,16)
        if rows then
            for _,h in ipairs(rows) do if mixed(h) then return end end
        elseif mixed(closest(x,y,rt.z,16,true)) then return end
    end
    return owner
end
function E.loss(w,p,owner,site)
    local list=w.losses or {}
    for _,q in ipairs(list) do
        if q.uid==p.uid or (owner==q.owner and w.t-q.at<=3600 and (q.revealed or w.t-q.at<60)) then return end
    end
    table.insert(list,1,{uid=p.uid,name=p.name,owner=owner,at=w.t,site=site})
    if #list>5 then
        local i=#list
        while i>1 and list[i].revealed and w.t-list[i].at<=3600 do i-=1 end
        table.remove(list,i)
    end
    w.losses=list
end
-- A service needs a real loss and a different living host. The location
-- belongs to the family, independent of the player's travel or tension.
function E.memorial(w,owner,x,y,revealed,radius)
    if not w.losses then return end
    local chosen,where,host
    for _,loss in ipairs(w.losses or {}) do
        local spot=places[loss.owner]
        if not spot or (owner and owner~=loss.owner) or loss.at+60>w.t or w.t-loss.at>3600
            or (revealed and not loss.revealed)
            or (x and (spot.x-x)^2+(spot.y-y)^2>(if loss.revealed and radius then radius else 110)^2) then continue end
        for i,b in ipairs(w.bases) do
            if b.owner==loss.owner and not b.vacantUntil and not b.head.due and not b.head.fallen
                and b.head.uid~=loss.uid and not (w.war and w.war.site==i) and not (w.claim and w.claim.site==i) then
                if loss.revealed then return loss,spot,i end
                if not chosen then chosen,where,host=loss,spot,i end
                break
            end
        end
    end
    return chosen,where,host
end
function E.ground(spot,walkable,clear)
    for n=0,15 do
        local a,r=n*2.399963,if n==0 then 0 else 3+math.floor(n/4)*4
        local x,y=spot.x+math.cos(a)*r,spot.y+math.sin(a)*r
        local p=walkable(x,y,spot.z,nil,"huntGround") or walkable(x,y,spot.z,nil,"auto")
        if p and (p.x-spot.x)^2+(p.y-spot.y)^2<=19^2 and math.abs(p.z-spot.z)<5 and clear(p) then return {p} end
    end
    return {}
end
function E.choose(w,e,person,remembered,pick,S,loss)
    local function odds(n) return pick(w,100)<=n end
    if loss then
        e.kind="Funeral" e.memorial=loss e.party=3
    elseif e.rival then
        if w.lastVisit~="DriveBy" and odds(42) then e.kind="DriveBy" e.party=3 end
    elseif remembered and (person.hurtAt or (person.grudge or 0)>0 or person.motive)
        and not (S.peaceful and S.peaceful(person.uid)) then
        if person.hurtAt and w.lastVisit~="Wounded" and odds(12) then
            e.kind="Wounded" e.party=1
        else
            local options={"Reprisal","Ambush"}
            if w.families[e.owner].funds>=280 then table.insert(options,"DriveBy") end
            e.kind=options[pick(w,#options)]
            if e.kind=="DriveBy" then e.personal=true e.party=2
            elseif e.kind=="Ambush" then e.party=3 end
        end
    elseif remembered and person.hurtAt and w.lastVisit~="Wounded" and odds(29) then
        e.kind="Wounded" e.party=1
    elseif not remembered or odds(34) then
        local k=pick(w,100)
        local kind=if k<=16 then "Extortion" elseif k<=30 then "Deal" elseif k<=39 then "Execution"
            elseif k<=46 then "Defection" elseif k<=55 then "Informant" else nil
        if kind and w.lastVisit~=kind and (kind~="Defection" or (not remembered and #(w.displaced or {})<18)) then
            e.kind=kind
            e.party=if kind=="Informant" then 1 elseif kind=="Extortion" and odds(40) then 3 else 2
        end
    end
end
-- A survivor is a candidate, not a standing reservation on the director.
-- Count discoveries, never casts that failed or markers the player missed.
function E.returnVisit(w,person,peace,job,pick)
    if pick(w,100)>40 then return false,false end
    local canMeet=not w.plan and w.lastVisit~="Reunion" and (w.reunionGap or 0)==0
        and (w.lastReunion~=person.uid or w.t-(w.reunionAt or 0)>=1200)
    if peace then return canMeet,canMeet end
    local quiet=canMeet and pick(w,12)==1
    return not job or quiet,quiet
end
function E.commit(w,e)
    if e.kind=="Reunion" then
        w.reunionGap=3
        w.lastReunion=e.person
        w.reunionAt=w.t
    elseif (w.reunionGap or 0)>0 then
        w.reunionGap-=1
    end
    w.lastVisit=e.kind
    if e.memorial then
        for i,loss in ipairs(w.losses or {}) do
            if loss.uid==e.memorial.uid then table.remove(w.losses,i) break end
        end
    end
end
-- Several single-person sidewalk samples do not make a scene. Check
-- a separate ring on actual solid ground for each supporting actor.
function E.cast(c,v,from,lead,group,add,walkable,clear)
    local e=v.e
    if not (special[e.kind] or staged[e.kind]) then return false end
    local seed=math.atan2(c.rt.y-from.y,c.rt.x-from.x)
    for slot=2,e.party do
        local contact=slot==2 and paired[e.kind]
        local rival=e.kind=="DriveBy" and slot>2
        local base=if rival then c.C.groups[e.rival] else group
        local model=if contact then civilian[1+e.person%#civilian] else base.models[2+slot%2]
        local angle=seed+(if e.kind=="Ambush" then (if slot==2 then 1.08 else -1.08)
            elseif e.kind=="Defection" then math.pi else (slot-2)*2.25+.7)
        local radius=if e.kind=="Defection" then 11 elseif e.kind=="Ambush" then 14 elseif rival then 9 else 4.3
        for n=0,5 do
            local a=angle+n*1.047
            local p=walkable(from.x+math.cos(a)*radius,from.y+math.sin(a)*radius,from.z,nil,"huntGround")
            if not p or math.abs(p.z-from.z)>1.5 or not clear(p) then continue end
            local before=#v.rows
            add(p,model,if contact then "contact" else "walker",rival,contact)
            if #v.rows>before then
                local row=v.rows[#v.rows]
                row.civilian=contact or nil
                row.hidden=e.kind=="DriveBy" and not rival
                row.face=math.atan2(p.x-from.x,from.y-p.y)
                break
            end
        end
    end
    return true
end
local function role(c,v,a)
    local e=v.e
    if a.civilian then
        a.owner="Civilian"
        a.identity=c.S.identity(c.w,"Civilian",nil,true,a.p.x,a.p.y)
        a.peaceful=true
    elseif a.kind=="lead" then
        a.owner=e.owner a.identity=c.S.roster(c.w,e.site,e.person)
        a.peaceful=e.kind=="Wounded" or e.kind=="Defection" or e.kind=="Informant"
    end
    if e.kind=="Funeral" then a.peaceful=true end
end
function E.prepare(c,v)
    local e,k=v.e,v.e.kind
    if special[k] or staged[k] then
        if not v.cast then
            v.cast=true
            for i,a in ipairs(v.actors) do
                if not c.exists(a.h) or c.dead(a.h)~=false then return "failed" end
                role(c,v,a)
            end
            if paired[k] and not v.contact then return "failed" end
            if (k=="Defection" or k=="Funeral" or k=="Ambush") and #v.actors<2 then return "failed" end
        end
        if k=="DriveBy" then
            local state=car.prepare(c,v)
            -- Missing driver, road or car. Keep the known survivor on foot
            -- only before boarding, and release any pending vehicle request.
            if state=="failed" and e.personal and not (v.drive and v.drive.car) then
                car.clear(c,v)
                e.kind="Reprisal" e.personal=nil e.party=#v.actors
                for _,a in ipairs(v.actors) do
                    c.call("ENTITY::SET_ENTITY_VISIBLE","h,b->",a.h,true)
                    c.call("ENTITY::SET_ENTITY_ALPHA","h,i32,b->",a.h,255,false)
                end
                return "ready"
            end
            return state
        end
    end
    return "ready"
end
function E.start(c,v)
    local k=v.e.kind
    if not (special[k] or staged[k]) then return false end
    v.phase="scene"
    if k=="Defection" then
        -- A junior member can change sides without duplicating their boss.
        local model=c.C.womanModel(v.actors[1].model)
        local p=v.e.member or c.S.identity(c.w,v.e.owner,nil,not model)
        if model then p.look=model:upper() end
        v.actors[1].identity=p
        v.e.person,v.e.name=p.uid,p.name
    end
    if staged[k] then play.start(c,v)
    elseif k=="Funeral" or k=="Informant" then
        for i,a in ipairs(v.actors) do
            local pose=if k=="Informant" then "stand_wait" elseif i==1 then "sit_ground_depressed" else "stand_stressed"
            c.NPC.set_scenario(a.h,pose,{duration_ms=if k=="Funeral" then 360000 else 180000})
        end
    elseif k=="Ambush" then
        for i,a in ipairs(v.actors) do
            if c.NPC.LOADOUTS and c.NPC.give_loadout then c.NPC.give_loadout(a.h,c.NPC.LOADOUTS.POLICE_OFFICER) end
            local gesture=if i==1 then "stand_cellphone_gangvibe" elseif i%2==0 then "stand_smoke" else "stand_guard_unarmed"
            if not c.NPC.set_scenario or not c.NPC.set_scenario(a.h,gesture,{duration_ms=98000,keep_blocking=true}) then
                c.call("TASK::TASK_STAND_STILL","h,i32->",a.h,98000)
            end
        end
    end
    return true
end
function E.approach(c,v)
    local e,k=v.e,v.e.kind
    local w,S=c.w,c.S
    local p=v.actors[1].identity or S.roster(w,e.site,e.person)
    if not p then return end
    local name=S.displayName(p)
    if staged[k] then play.approach(c,v)
    elseif k=="Ambush" then
        S.say(w,"Ambush",name.." set a trap. Watch the flanks.",e.site,S.context and S.context(p),nil,{person=p})
    elseif k=="Funeral" then
        local loss=e.memorial
        local text=c.C.groups[e.owner].label.." gathered to mourn "..loss.name.."."
        S.news(w,"Funeral",text,e.site,"You killed "..loss.name..". "..name.." attended the service.",{person=loss})
        if w.options.alerts then c.notify("In memory of "..loss.name,"Stand quietly with the mourners for 20 seconds.",9) end
    elseif k=="Informant" and w.options.alerts then
        c.notify("Informant",name.." has a tip. Meet them on foot within 5 m.",8)
    end
end
function E.tick(c,v,near)
    local e,k=v.e,v.e.kind
    local w,S=c.w,c.S
    if staged[k] then return play.tick(c,v) end
    if k=="DriveBy" then
        local done=car.tick(c,v)
        if v.drive and v.drive.fired and not v.reported then
            v.reported=true
            local victim=if e.personal then "you" else c.C.groups[e.rival].label
            S.news(w,"DriveBy",c.C.groups[e.owner].label.." opened fire on "..victim.." from a passing car.",nil,
                e.name.." was behind the wheel.",{person=v.actors[1].identity})
        end
        return done
    end
    if k=="Ambush" then
        if e.approached or c.inCombat(v.lead) or c.hit(v.lead,c.rt.me) then
            for _,a in ipairs(v.actors) do
                if c.exists(a.h) and c.dead(a.h)==false and not a.prone then c.engage(a,c.rt.me) end
            end
        end
        return
    end
    if not e.approached or v.settled then return end
    for _,a in ipairs(v.actors) do
        if c.dead(a.h) or c.inCombat(a.h) or c.hit(a.h,c.rt.me) or (c.rt.car and c.hit(a.h,c.rt.car)) then
            v.settled=true v.outcome="interrupted" return
        end
    end
    if c.rt.car or near>(if k=="Funeral" then 7 else 5) or c.ui.open or c.ui.talk
        or c.call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",c.rt.me,v.lead,true,false)~=true then
        v.stood=nil return
    end
    if k=="Funeral" and c.call("PED::IS_PED_SHOOTING","h->b",c.rt.me)==true then v.stood=nil return end
    v.stood=v.stood or w.t
    if w.t-v.stood<(if k=="Funeral" then 20 else 1.5) then return end
    v.settled=true
    v.outcome=if k=="Funeral" then "respects paid" else "tip received"
    local p=S.roster(w,e.site,e.person)
    if not p then return end
    if k=="Funeral" then
        c.people.memory.peace(p)
        S.say(w,"Respect",S.displayName(p).." let you stand with the family.")
    else
        local raid=w.plan and w.plan.attacker==e.owner and S.raidTime(w)~="Pending"
        local at=if raid then w.plan.site else S.findLead(w,e.owner,p.uid) or e.site
        local b,place=w.bases[at],c.C.sites[at].label
        if not c.rt.pin then c.rt.pin=at end
        S.discover(w,at)
        local line
        if raid then
            line=c.C.groups[e.owner].label.." plan to hit "..place.." at "..S.raidTime(w).."."
        else
            b.tipUid=b.head.uid
            if w.seek==b.head.uid then w.seek=nil end
            line=if p.uid==b.head.uid then S.displayName(p).." runs "..place..". "..p.trait.." type."
                else S.displayName(p).." named "..b.head.name.." as the "..S.rank(w,at):lower().." at "..place.."."
        end
        S.say(w,"Informant",line,at,nil,if raid then "Planned" else nil,{person=p})
    end
    -- Let the gathering continue after the acknowledgement.
end
-- An idle task can expire without ending the interaction. Once the result
-- is known, keep the cast available for a follow-up or a change of heart.
function E.progress(c,v,near)
    local e,t=v.e,c.w.t
    if v.drive then return false end
    local rivals,fighting,talking=false,false,false
    for _,a in ipairs(v.actors) do
        if c.exists(a.h) and c.dead(a.h)==false then
            if a.other then rivals=true end
            if c.ui.talk and c.ui.talk.h==a.h then talking=true end
            if c.inCombat(a.h) then fighting=true end
        end
    end
    if v.phase=="skirmish" and not rivals then v.outcome="rivals defeated" end
    if v.broken then v.outcome="reunion broken" end
    if fighting or talking then
        v.resolvedAt=nil
        e.ends=math.max(e.ends,t+45)
    elseif v.outcome then
        v.resolvedAt=v.resolvedAt or t
        local linger=if near<25 then 180 else 60
        e.ends=math.max(e.ends,v.resolvedAt+linger+1)
        return near>65 or t-v.resolvedAt>=linger
    elseif near<=70 and (v.stood or (v.play and (v.play.accepted or v.play.check))
        or (v.discovered and t-v.discovered<300 and (e.quiet or e.kind=="Meeting" or e.kind=="Informant" or e.kind=="Funeral"))) then
        e.ends=math.max(e.ends,t+30)
    end
    return false
end
function E.clear(c,v)
    if v.play then play.clear(c,v) end
    if v.drive then car.clear(c,v) end
end
E.sweep=car.sweep
return E
