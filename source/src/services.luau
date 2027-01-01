-- VISE 0.9 services with no saved handles or campaign state.
local service={}
-- Both target getters can fault during a camera switch or a ped stream-out.
-- Sample camera state once per tick, and validate the actual entity at use.
function service.targetReady(call,state,h)
    if state.camera==nil then
        -- VISE's IS_PLAYER_CONTROL_ON validates an interaction ID, not player input.
        state.camera=call("CAMERA::IS_GAMEPLAY_CAM_RENDERING","->b")==true
    end
    -- Give the streamed collision and actor population time to recover after freecam.
    local t=state.clock or 0
    if not state.camera then state.resumeAt=t+500 return false end
    if state.resumeAt and t<state.resumeAt and t>=state.resumeAt-500 then return false end
    state.resumeAt=nil
    return type(h)=="string" and #h==16 and h~=string.rep("\0",16)
        and call("ENTITY::DOES_ENTITY_EXIST","h->b",h)==true
        and call("ENTITY::IS_ENTITY_A_PED","h->b",h)==true
        and call("ENTITY::IS_ENTITY_DEAD","h->b",h)==false
        and call("PED::IS_PED_READY_TO_RENDER","h->b",h)==true
end

-- Log each reason only once per cold start, even if two checks alternate.
function service.waitFor(rt,log,reason)
    rt.warmTime=0
    if rt.settled or rt.ready then return end
    rt.waitReasons=rt.waitReasons or {}
    if not rt.waitReasons[reason] then
        rt.waitReasons[reason]=true
        log("Waiting for free roam / "..reason)
    end
end

function service.interruption(vise,call)
    if service.busy(vise) then return "mission or transition" end
    if call("ANIMSCENE::_IS_CUTSCENE_PLAYING","->b") then return "cutscene" end
    if call("CAMERA::IS_SCREEN_FADED_OUT","->b") then return "screen faded out" end
    return nil
end

-- A cold load should see consecutive playable frames, not merely elapsed wall
-- time during the loading screen. Never advance the simulation while waiting.
function service.settled(rt,call,me,delta,seconds,log)
    if seconds==0 or rt.settled then return true end
    if rt.warming~=me then
        if rt.warming then service.waitFor(rt,log,"player changed") end
        rt.warming=me rt.warmTime=0
    end
    if call("CAMERA::IS_GAMEPLAY_CAM_RENDERING","->b")==false then
        service.waitFor(rt,log,"gameplay camera inactive")
        return false
    end
    rt.warmTime+=math.min(delta,.125)
    rt.settled=rt.warmTime>=seconds
    return rt.settled
end
local function integer(n)
    return type(n)=="number" and n>=0 and n<=2147483647 and n%1==0
end

-- The newer story check also covers a VISE flow transition. Preserve the
-- stock check when the newer bridge is missing or has no reading.
function service.busy(vise)
    if vise.story and vise.story.is_mission_active then
        local ok,flag=pcall(vise.story.is_mission_active)
        if ok and type(flag)=="boolean" then return flag end
    end
    if vise.gameui and vise.gameui.mission_flag then
        local ok,flag=pcall(vise.gameui.mission_flag)
        return ok and flag==true
    end
    return false
end

-- Probe the game population index using the actual player. Never assume a
-- ped class id, and do not use a failed query as evidence that a post is empty.
function service.population(rt,call,exists,closest,log)
    local kind,tries,check=nil,0,0
    local function nearby(k,x,y,z,r,offset,limit)
        local set=call("ITEMSETS::CREATE_ITEMSET","b->i32",true)
        if not integer(set) then return nil end
        local ok,list,page,total=pcall(function()
            local size=call("ENTITY::_GET_ENTITIES_NEAR_POINT","v3,f32,i32,i32->i32",x,y,z,r,set,k)
            if not integer(size) then return nil end
            local n=call("ITEMSETS::GET_ITEMSET_SIZE","i32->i32",set)
            if not integer(n) or n>24 then return nil end
            local rows,seen={},{}
            -- For rotating probes, convert only the requested raw entries. Keep
            -- gaps in the cursor even when handles are stale or duplicated.
            local count=if limit then math.min(limit,n) else n
            for i=0,count-1 do
                local slot=if limit then (offset+i)%n else i
                local item=call("ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET","i32,i32->i32",slot,set)
                if type(item)~="number" then return nil end
                local h=call("MISC::_GET_PED_FROM_INDEXED_ITEM","i32->h",item)
                if h and not seen[h] and exists(h) then
                    seen[h]=true
                    table.insert(rows,h)
                end
            end
            if limit then return rows,if n>0 then (offset+count)%n else 0,n end
            return rows
        end)
        call("ITEMSETS::DESTROY_ITEMSET","i32->",set)
        if ok and list then
            if limit then return list,page,total end
            return list
        end
    end
    local function candidates(x,y,z,r,offset,limit)
        if not kind or not rt.ready or r<=0 or r>16 then return nil end
        if limit and (not integer(offset) or not integer(limit) or limit<1 or limit>24) then return nil end
        return nearby(kind,x,y,z,r,offset,limit)
    end
    local function collect(x,y,z,r)
        local rows=candidates(x,y,z,r)
        if rows then return rows end
        local h=closest(x,y,z,r,true)
        return if h then {h} else {}
    end
    rt.candidates=candidates
    rt.testPopulation=function(t)
        if kind or tries>=4 or t<check or not rt.ready or not rt.me then return end
        tries+=1
        check=t+(if tries%2==0 then 8 else .4)
        local k=if tries%2==1 then 1 else 3
        local rows=nearby(k,rt.x,rt.y,rt.z,5)
        if rows and table.find(rows,rt.me) then
            kind=k
            rt.asyncCandidates=collect
            log("Nearby ped index verified / "..kind)
        elseif tries==4 then
            log("Nearby ped index unavailable. Using the existing search.")
        end
    end
end

-- Use only the four story model keys recognized in the shipped banking plugin.
local leads={["0X6B13B6B43F959856"]=true,["0XFBF1DAE41545B75D"]=true,
    ["0XB7431D4F0C0A634F"]=true,["0XA6B910D64A400959"]=true}
local function storyActor(call,h)
    if not h or call("PLAYER::PLAYER_PED_ID","->h")~=h then return false end
    local model=call("ENTITY::GET_ENTITY_MODEL","h->u64",h)
    return type(model)=="string" and leads[model:upper()]==true
end
function service.quote(vise,call,h)
    local native=vise.native
    if not vise.story or not native or not native.resolve then return nil end
    for _,name in ipairs({"VISE::_BANK_ROOM","VISE::_BANK_CREDIT","VISE::_GET_BANK_BALANCE"}) do
        local ok,id=pcall(native.resolve,name)
        if not ok or not id then return nil end
    end
    if not storyActor(call,h) then return {limit=0,reason="unavailable"} end
    local room=call("VISE::_BANK_ROOM","->i64")
    local before=call("VISE::_GET_BANK_BALANCE","u32->i64",0)
    if not integer(room) or not integer(before) then return {limit=0,reason="unavailable"} end
    local limit=math.max(0,math.min(room,2000000-before))
    return {actor=h,limit=limit,before=before,reason=if limit==0 then "full" else nil}
end
function service.deposit(q,req,call,validSlot)
    local r={id=req.id,amount=0,status=q.reason or "unavailable"}
    if q.reason or req.amount>q.limit or not validSlot() or not storyActor(call,q.actor) then return r end
    if call("VISE::_GET_BANK_BALANCE","u32->i64",0)~=q.before then return r end
    r.before=q.before
    -- The persistent transfer exists before this point. Never call a second
    -- payment provider after issuing a credit, even on a missing response.
    r.status="uncertain"
    local n=call("VISE::_BANK_CREDIT","i64->i64",req.amount)
    if not validSlot() or not storyActor(call,q.actor) then return r end
    local after=call("VISE::_GET_BANK_BALANCE","u32->i64",0)
    if n==-1 and after==q.before then
        -- Documented inventory refusal. A missing return, a changed actor,
        -- or unexpected balance movement must not trigger another credit.
        r.status="unavailable"
    elseif integer(n) and n<=req.amount and after==q.before+n then
        r.amount=n r.after=after
        r.status=if n==0 then "full" else "paid"
    end
    return r
end

-- Brief, one-shot lines at the recognition beat. No phone, pause or input grab.
local greetings={
    Bold="Back again? Take a good look. I'm still here.",
    Cautious="Keep your hands where I can see them.",
    Hotheaded="You've got some nerve showing up here.",
    Loyal="My people remember you, too.",
    Resourceful="We could both use a clean way out."
}
function service.recognize(vise,rt,p,name,status,withFriend)
    if not vise.subtitle or not vise.subtitle.show then return end
    local line=if status=="Ally" then "Good to see you on your feet."
        elseif status=="Truce" then "We had a deal. Let's keep it."
        elseif withFriend then "Easy. You remember who I told you about?"
        elseif p.tier then greetings[p.trait] or "I know that face. You remember mine?"
        else "Wait. I know you."
    local ok,id=pcall(vise.subtitle.show,name.."   "..line,3300)
    if ok and type(id)=="number" and id>0 then rt.subtitle=id end
end
function service.silence(vise,rt)
    if rt.subtitle and vise.subtitle and vise.subtitle.clear then pcall(vise.subtitle.clear,rt.subtitle) end
    rt.subtitle=nil
end

-- Check only when an encounter can begin, and once more when its actors
-- have arrived. A fight delays the encounter without consuming its turn.
function service.calm(w,rt,ui,call)
    if ui.open or ui.talk or w.t<(rt.calmAt or 0) then return false end
    local me=rt.me
    if (call("PLAYER::GET_PLAYER_WANTED_LEVEL","h->i32",me) or 0)>0
        or call("PED::IS_PED_SHOOTING","h->b",me)==true
        or call("PED::IS_PED_IN_MELEE_COMBAT","h->b",me)==true
        or (call("PED::COUNT_PEDS_IN_COMBAT_WITH_TARGET_WITHIN_RADIUS","h,v3,f32,i32->i32",me,rt.x,rt.y,rt.z,150,0) or 0)>0 then
        rt.calmAt=w.t+4
        return false
    end
    return true
end

function service.clearOfHunt(rt,x,y)
    local q=rt.huntZone
    return not q or (q.x-x)^2+(q.y-y)^2>70^2
end
-- Both directors retain ownership of their own actors. People needs a
-- combined view for labels, identity checks and bodyguard exclusions.
function service.combine(hunt,visit)
    if not visit then return hunt end
    local group=table.clone(hunt)
    group.roaming=visit
    group.actors=table.clone(hunt.actors)
    for _,a in ipairs(visit.actors) do table.insert(group.actors,a) end
    if visit.e.quiet then group.e=table.clone(hunt.e) group.e.quiet=true end
    return group
end

-- Prefer a farther approach for ordinary street scenes. Vary by playable
-- time and campaign seed without drawing from the character/story RNG.
-- The lead must still stream inside 115 m, with room for the player to move.
local function streetRange(w,nearSite)
    local roll=((w.rng or 0)%997*281+math.floor(w.t)*181)%997
    local r=if roll<150 then 30+roll%18 elseif roll<400 then 48+roll%24 else 72+roll%29
    return if nearSite then 30+(r-30)*.4 else r
end
function service.streetSpots(rt,w,field,nearSite,walkable,clear,outing,block)
    if block and #block.anchors==0 then return {} end
    local points={}
    for _,p in ipairs(rt.civilianSites or {}) do
        local d=(rt.x-p.x)^2+(rt.y-p.y)^2+(rt.z-p.z)^2
        if w.t-p.t<=90 and d>=25^2 and d<=(if nearSite then 60 else 105)^2
            and math.abs(rt.z-p.z)<6 and (not block or block.supports(p)) then table.insert(points,p) end
    end
    if field and #points<2 then return {} end
    local plan=if field then outing(w) else nil
    local offset=if plan then math.floor(math.abs(plan.ax*31+plan.by)) else math.floor(w.t)
    local spots={}
    local target=if field then nil else streetRange(w,nearSite)
    local best,delta=1,math.huge
    local function add(p)
        if not p or not service.clearOfHunt(rt,p.x,p.y) then return end
        local diff
        if target then
            local d=math.sqrt((p.x-rt.x)^2+(p.y-rt.y)^2)
            if d<25 or d>(if nearSite then 60 else 105) then return end
            diff=math.abs(d-target)
        end
        for _,q in ipairs(spots) do
            if (p.x-q.x)^2+(p.y-q.y)^2+(p.z-q.z)^2<3.2^2 then return end
        end
        if clear(p) then
            table.insert(spots,p)
            if diff and diff<delta then best,delta=#spots,diff end
        end
    end
    local function candidate(x,y,z)
        local p=walkable(x,y,z,nil,"roam")
        if not p and block then
            -- Some streets expose the pedestrian mesh but no safe-coordinate
            -- result. Only accept a local projection on the same surface.
            p=walkable(x,y,z,nil,"mesh")
            if not p or (x-p.x)^2+(y-p.y)^2>3^2 or math.abs(z-p.z)>1.2 then return end
        end
        if not p or math.abs(rt.z-p.z)>=3 or (block and not block.supports(p)) then return end
        local ground=walkable(p.x,p.y,p.z,nil,"huntGround")
        if ground and math.abs(rt.z-ground.z)<3 and math.abs(ground.z-p.z)<1.2 then add(ground) end
    end
    for n=1,math.min(14,#points) do
        local p=points[1+(offset+n)%#points]
        if field then add(walkable(p.x,p.y,p.z))
        else candidate(p.x,p.y,p.z) end
    end
    -- Try the closest matching frontage first. No arbitrary terrain fallback
    -- if a pedestrian route or the local context is missing.
    if block and (#spots<3 or delta>8) then
        local bestAnchor,bestError=nil,math.huge
        for _,a in ipairs(block.anchors) do
            local error=math.abs(math.sqrt((a.x-rt.x)^2+(a.y-rt.y)^2)-target)
            if error<bestError then bestAnchor,bestError=a,error end
        end
        for n=1,8 do
            local a=if n<=4 then bestAnchor else block.anchors[1+(n+offset)%#block.anchors]
            local angle=offset+n*1.570796
            local r=if n<=4 then 11 else a.r*.74
            candidate(a.x+math.cos(angle)*r,a.y+math.sin(angle)*r,a.z)
            if #spots>=4 and delta<=8 then break end
        end
    end
    if target and (#spots<3 or delta>8) then
        for n=1,8 do
            local angle=offset+n*.785398
            local r=if n<=5 then target elseif n==6 then 55 elseif n==7 then 43 else 33
            local x,y=rt.x+math.cos(angle)*r,rt.y+math.sin(angle)*r
            if not block or block.supports({x=x,y=y,z=rt.z}) then candidate(x,y,rt.z) end
            if #spots>=4 and delta<=8 then break end
        end
    end
    if best>1 then spots[1],spots[best]=spots[best],spots[1] end
    return spots,plan
end
-- Positions are a read-only sample of this game tick. Use raw calls
-- outside the update. Never memoize life, damage, ownership or eligibility.
service.moves={
    ["ENTITY::SET_ENTITY_COORDS_NO_OFFSET"]=true,["PED::SET_PED_INTO_VEHICLE"]=true,
    ["TASK::TASK_ENTER_VEHICLE"]=true,["TASK::TASK_LEAVE_ANY_VEHICLE"]=true,
    ["TASK::TASK_GO_TO_ENTITY"]=true,["TASK::TASK_GO_TO_COORD_ANY_MEANS"]=true,
    ["PED::REVIVE_INJURED_PED"]=true,["ENTITY::DELETE_ENTITY"]=true,
    ["ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED"]=true,["OBJECT::DELETE_OBJECT"]=true
}
function service.positions()
    local xs,ys,zs={},{},{}
    local active=false
    local p={}
    function p.open() active=true end
    function p.clear()
        table.clear(xs) table.clear(ys) table.clear(zs)
        active=false
    end
    function p.forget(h)
        if type(h)=="string" then
            zs[h]=nil
        elseif active then
            -- Buffer-based deletion provides no stable key.
            table.clear(zs)
        end
    end
    function p.bind(call)
        return function(h)
            local z=zs[h]
            if z~=nil then return xs[h],ys[h],z end
            local x,y,v=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",h,true)
            if type(x)~="number" or type(y)~="number" or type(v)~="number"
                or not (math.abs(x)+math.abs(y)+math.abs(v)<math.huge) then return nil end
            if active and type(h)=="string" then
                xs[h],ys[h],zs[h]=x,y,v
            end
            return x,y,v
        end
    end
    return p
end
-- Only the selected person has a dossier. Classic also shows the last
-- outcome on each row, but never needs the other recorded poses.
function service.decoratePeople(v,w,S,C,crew,journal,people,news,figure,classic)
    for i,p in ipairs(v.people) do
        local hire=p.owner==crew and S.crew.find(w,p.uid)
        if i==v.selected and p.role=="Contract target" then p.life=S.hunts.life(p.name) end
        p.name=S.displayName(hire or p)
        if i~=v.selected and not classic then continue end
        p.group=if C.groups[p.owner] then C.groups[p.owner].label else p.owner
        p.age=if w.t-p.t<60 then "Just now" else math.floor((w.t-p.t)/60).." min ago"
        local record=journal:detail(p.uid)
        if i~=v.selected then
            if record and record.outcome then p.report={outcome=record.outcome} end
            continue
        end
        p.report=figure.details(record,figure.subject(p))
        if not p.report and people.poses[p.uid] then p.report={pose=people.poses[p.uid]} end
        p.waiting=people.injury(p.uid)
        p.sighting=news and news.notes(p.uid)
        p.where=if C.sites[p.site] then (if S.mapKnown(w,p.site) then C.sites[p.site].label else "Location unknown")
            elseif p.sighting and p.status=="Seen" then p.sighting.where else "Street"
    end
end
return service
