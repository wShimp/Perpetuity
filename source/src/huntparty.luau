local duty=(Extended and Extended.duty) or require("./duty")
-- One search party per visit. Generated coordinates and handles stay
-- local. Only confirmed guard losses follow the contract between visits.
local security={
    "0x4C526F3BBA2D8444", -- s_m_x_privatesecuritybodyguard_00  -- vise-validate: model-hash
    "0x416BE529F9324D33", -- s_m_x_aa_privatesecurityhigh_00  -- vise-validate: model-hash
    "0xB6652B39F971B7F6", -- s_m_x_di_privatesecurity_00  -- vise-validate: model-hash
    "0x338C29CB996D7D58", -- s_m_x_aa_privatesecurityhighend_00  -- vise-validate: model-hash
    "0xF63449A8E51DB6A3", -- s_m_m_aa_bouncerhigh_00  -- vise-validate: model-hash
    "0x3B0B638338D40714", -- s_m_x_aa_bouncerlow_00  -- vise-validate: model-hash
    "0x0CF7D6E42B585A9F", -- g_m_m_penthouse_security_00  -- vise-validate: model-hash
    "0xAFC1AF61FA615800", -- g_m_m_penthouse_security_01  -- vise-validate: model-hash
}
local function appearances(j)
    local choices={[0]="0x"..j.model:sub(3):upper()}
    local seed=j.hunt.seed
    -- Mix plainclothes bouncers, penthouse staff and private detail
    -- before taking a second model from any wardrobe.
    local order={{1,2,3,4},{5,6},{7,8}}
    for round=0,3 do
        for i=0,2 do
            local group=order[(seed+i)%3+1]
            if round<#group then
                local model=security[group[(math.floor(seed/7)+round)%#group+1]]
                if model~=choices[0] then table.insert(choices,model) end
            end
        end
    end
    return choices
end
local plans=if Extended then Extended.huntPlans else require("./huntplans")
return function(C,NPC,rt,call,exists,dead,pos,walkable,log,tough,drives)
    local H={walkable=walkable,npc=NPC,drives=drives}
    local dir=NPC.Director.new({auto_cleanup_on_unload=false})
    local visitor,request
    local out,height,screenX,screenY=buffer.create(16),buffer.create(16),buffer.create(4),buffer.create(4)
    local function owned(h,model)
        if not h or h==rt.me or duty.byHandle(rt,h) or not exists(h) then return false end
        local m=call("ENTITY::GET_ENTITY_MODEL","h->u64",h)
        return type(m)=="string" and m:upper()==model
    end
    local function check(g)
        for k=#g.actors,1,-1 do
            local a=g.actors[k]
            if not owned(a.h,a.model) then
                if a.h==g.lead then g.lead=nil end
                table.remove(g.actors,k)
            elseif a.slot==0 then
                if not g.ended and dead(a.h)==true then g.ended=true end
            elseif not a.loss and dead(a.h)==true then
                a.loss=true
                local hunt=g.hunt
                hunt.losses=bit32.bor(hunt.losses or 0,bit32.lshift(1,a.slot-1))
                rt.dirtyAt=math.min(rt.dirtyAt or math.huge,g.world.t)
            end
        end
    end
    -- Also work on runners without an itemset query. Always supply an
    -- async candidate function to enable the director's before snapshot.
    local function nearby(x,y,z,r)
        local list=rt.candidates and rt.candidates(x,y,z,r)
        if list then return list end
        buffer.fill(out,0,0)
        local ok=call("PED::GET_CLOSEST_PED","v3,f32,b,b,buf,b,b,b,b->b",x,y,z,r,true,true,out,true,true,true,true)
        if ok==true then
            local h=buffer.readstring(out,0,16)
            if exists(h) then return {h} end
        end
        if ok==false then return {} end
    end
    local function clear(p)
        if call("PATH::IS_POINT_ON_ROAD","v3->b",p.x,p.y,p.z)~=false then return false,"road" end
        local wet=call("WATER::GET_WATER_HEIGHT_NO_WAVES","v3,buf->b",p.x,p.y,p.z+.5,height)
        if wet~=false and not (wet==true and buffer.readf32(height,0)<p.z-.1) then return false,"water" end
        if exists(call("VEHICLE::GET_CLOSEST_VEHICLE","v3,f32,u64,i32->h",p.x,p.y,p.z,3,0,0)) then return false,"vehicle" end
        local around=nearby(p.x,p.y,p.z,3)
        return around and #around==0,"occupied"
    end
    H.routeClear=clear
    local function distance(a,b)
        return (a.x-b.x)^2+(a.y-b.y)^2
    end
    -- Spiral out through several staggered rings. The seed does not draw
    -- from campaign RNG. Guards use their own sector, then adjacent cover.
    local function probe(g,manual)
        local q=g.hunt
        local slot,lead=g.slot,g.anchor
        local radius=math.clamp(q.radius or 100,30,250)
        local limit=math.min(q.limit or 55,radius-6)
        local outside=math.min(limit+36,radius*.55)
        local origin=lead or q
        local budget,why=5,nil
        while budget>0 do
            budget-=1
            local n=g.probes
            g.probes+=1
            local u=(q.seed*.61803399+n*.381966+slot*.733)%1
            local angle,r
            local reach=limit
            if lead then
                -- Guards follow the verified lead, including a fallback
                -- outside a large showroom, and still stay inside the circle.
                reach=math.min(radius-5,math.max(limit,math.sqrt(distance(lead,q)))+12)
                angle=g.angle+slot*6.283185/g.count+(u-.5)*.72+math.floor(n/2)*2.399963
                r=4.5+u*5.5
            else
                angle=u*6.283185
                -- Keep the broad search circle, but hold the actual party
                -- close to the venue. Retries probe the frontage and sides.
                local fraction=(q.seed*.1732+n*.694)%1
                if g.indoor and outside>limit and n>=18 and n%3~=2 then
                    reach=outside
                    r=limit+(outside-limit)*fraction
                elseif manual or n>=18 then r=3+(limit-4)*((n%5+u)/5)
                else r=limit*(.53+.38*fraction) end
            end
            local x,y=origin.x+r*math.cos(angle),origin.y+r*math.sin(angle)
            -- Prefer the actual stop and its immediate surroundings. All
            -- attempts still pass the same floor, occupancy and camera tests.
            if not lead and g.plan and n<12 then
                local stop=g.plan.stops[1+math.floor(n/4)]
                local offset=if n%4==0 then 0 else 1.5+(n%4)*1.3
                x,y=q.x+stop[1]+offset*math.cos(angle),q.y+stop[2]+offset*math.sin(angle)
            end
            -- VISE world_poi_catalog.hpp puts the dealership's EV charger
            -- 45 m away. Probe around it, never place anyone on its marker.
            if not lead and reach>limit and n%3==0 and q.label=="Status Auto Imports" then
                x,y=-571.8+6*math.cos(angle),1415+6*math.sin(angle)
            end
            -- Start on actual terrain. A nearby route can suggest another
            -- XY after repeated failures, but it cannot establish a floor.
            local p,reason=walkable(x,y,q.z,nil,"huntGround",true)
            if not lead and (reason=="interior" or reason=="covered" or (p and p.interior)) then g.indoor=true end
            if not p and (manual or n>=30) and budget==3 then
                budget-=2
                local alt=walkable(x,y,origin.z,nil,if n%2==0 then "mesh" else "auto")
                if alt and not alt.interior then p,reason=walkable(alt.x,alt.y,q.z,nil,"huntGround",true) end
            end
            if not p or p.source~="huntGround" then why=reason or "ground" continue end
            if (p.interior and type(p.interior)~="number") or (lead and p.interior~=lead.interior) then
                why="interior" continue
            end
            if not (math.abs(p.z-q.z)<=12) or (lead and not (math.abs(p.z-lead.z)<1.8)) then why="height" continue end
            if distance(p,q)>reach^2
                or (lead and distance(lead,p)>12^2) then why="bounds" continue end
            local d=distance(rt,p)
            if d<(if lead then 16^2 else 26^2) then why="player" continue end
            local occupied=false
            for _,a in ipairs(g.actors) do if distance(p,a.p)<3.6^2 then occupied=true break end end
            if occupied then why="party" continue end
            -- Prefer a point outside the camera. A distant road approach
            -- may keep the entire search area in frame for several seconds.
            if (d<65^2 or (g.plan and g.plan.mode~="foot" and n<12)) and call("GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD","v3,buf,buf->b",p.x,p.y,p.z+1,screenX,screenY)
                and (n<12 or d<36^2) then why="camera" continue end
            local ok,blocked=clear(p)
            if ok then
                if not lead and g.plan then g.firstStop=if n<12 then 1+math.floor(n/4) else 1 end
                return p
            end
            why=blocked
        end
        if g.probes>=30 and g.world.t>=(g.collisionAt or 0) then
            call("STREAMING::REQUEST_COLLISION_AT_COORD","v3->",q.x,q.y,q.z)
            g.collisionAt=g.world.t+3
        end
        return nil,why
    end
    local function defer(g,reason)
        g.tries+=1
        g.nextTry=g.world.t+math.min(3,g.tries*.3)
        if g.world.t>=(g.logAt or 0) then
            log(string.format("Search deferred / %s / %s / %d probes / %s",g.hunt.label,
                if g.slot==0 then "target" else "guard",g.probes,tostring(reason)))
            g.logAt=g.world.t+20
        end
        if g.slot>0 and g.tries>=4 then
            g.slot+=1 g.tries=0 g.probes=0
        end
    end
    local function prepare(a)
        local h,p=a.h,a.p
        local preset=NPC.LOADOUTS and NPC.LOADOUTS.POLICE_OFFICER
        if preset and NPC.give_loadout then pcall(NPC.give_loadout,h,preset) end
        if not tough or tough() then
            call("PED::SET_PED_COMBAT_ABILITY","h,i32->",h,2)
            local aim=if a.slot==0 then 62 else 54
            local old=call("PED::GET_PED_ACCURACY","h->i32",h)
            if type(old)~="number" or old<aim then call("PED::SET_PED_ACCURACY","h,i32->",h,aim) end
        end
        for _,k in ipairs({7,8,65}) do call("PED::SET_PED_COMBAT_ATTRIBUTES","h,i32,b->",h,k,k==7) end
        call("PED::SET_PED_FLEE_ATTRIBUTES","h,i32,b->",h,0,false)
        NPC.set_ambient_wander(h,{x=p.x,y=p.y,z=p.z,radius=2.2,min_length=1.2,time_between_walks=10})
    end
    -- Collision may finish streaming during a model request. Check the
    -- original deck again and verify the actual landing before naming anyone.
    local function sameDeck(g,p,x,y,z)
        local floor=walkable(x,y,g.hunt.z,nil,"huntGround",true)
        return floor and floor.source=="huntGround" and floor.interior==p.interior
            and math.abs(floor.z-p.z)<=.6 and math.abs(floor.z-z)<=1.25
            and (not g.anchor or math.abs(floor.z-g.anchor.z)<1.8)
    end
    local function send(g,p)
        local slot=g.slot
        g.retryLeft=nil
        -- A failed guard model may use a spare. The named civilian's
        -- appearance always matches the one shown on the contract.
        if slot>0 and g.tries>0 then
            local extra=g.count+g.tries
            g.looks[slot],g.looks[extra]=g.looks[extra],g.looks[slot]
        end
        local model=g.looks[slot]
        local id=model:upper()
        local r={p=p,before={},checkAt=g.world.t+.25}
        request=r
        -- Exclude people already walking toward the search point, even
        -- when they were just outside the director's matching radius.
        for _,h in ipairs(nearby(p.x,p.y,p.z,9) or {}) do r.before[h]=true end
        local function candidates(x,y,z,range)
            local result={}
            for _,h in ipairs(nearby(x,y,z,range) or {}) do
                if not r.queued then r.before[h]=true
                elseif not r.before[h] and owned(h,id) and call("PED::IS_PED_A_PLAYER","h->b",h)==false then
                    table.insert(result,h)
                end
            end
            r.queued=true
            return result
        end
        local facing=if slot==0 then g.angle else math.atan2(p.x-g.anchor.x,g.anchor.y-p.y)
        dir:spawn_async({model=model,x=p.x,y=p.y,z=p.z,heading=facing,behavior="none",snap_ground=false,
            async_candidates=candidates,search_radius=2.5,timeout_ms=3500},function(h,err)
            if request~=r or visitor~=g then return end
            if h then dir:untrack(h) end
            request=nil
            if not h or r.before[h] or not owned(h,id) or call("PED::IS_PED_A_PLAYER","h->b",h)~=false then
                defer(g,err or "unverified actor")
                return
            end
            local x,y,z=pos(h)
            if not z or not ((x-p.x)^2+(y-p.y)^2+(z-p.z)^2<3.5^2) then
                defer(g,"outside arrival radius")
                return
            end
            if g.ended then dir:delete(h) return end
            if not sameDeck(g,p,x,y,z) or (p.interior and call("INTERIOR::GET_INTERIOR_FROM_ENTITY","h->i32",h)~=p.interior) then
                dir:delete(h)
                defer(g,"ground changed")
                return
            end
            -- Transfer only verified actors out of the pending director.
            -- A cancelled request can then never despawn a settled party.
            local a={h=h,slot=slot,kind=if slot==0 then "lead" else "guard",owner=g.job.owner,model=id,p=p}
            table.insert(g.actors,a)
            if slot==0 then
                g.lead=h g.anchor={x=x,y=y,z=z,interior=p.interior} g.ended=dead(h)==true
                if not g.closing then
                    log(string.format("Search target verified / %s / %.1f, %.1f, %.1f",g.hunt.label,x,y,z))
                end
            end
            g.slot+=1 g.probes=0 g.tries=0
            if not g.closing and dead(h)==false then prepare(a) end
        end)
    end
    function H.clear()
        local g=visitor
        if not g then return end
        g.closing=true
        if not g.ended and not g.hunt.found then g.hunt.field=nil g.hunt.street=nil end
        -- Poll an already queued creation once, never advance a pending
        -- model request on exit (doing that could create a fresh actor).
        if request and request.queued then dir:tick(.3) end
        visitor=nil request=nil
        dir:cleanup("delete")
        check(g)
        for _,a in ipairs(g.actors) do
            if dead(a.h)==true then rt.keepBody(dir,a.h) else dir:delete(a.h) end
        end
        if drives and g.plan and g.plan.mode~="foot" then drives.clear(g) end
    end
    local function start(w,j)
        local h=j.hunt
        local plan=if h.activity==1 and h.edition==2 then plans[h.index] else nil
        visitor={world=w,job=j,hunt=h,plan=plan,looks=appearances(j),actors={},slot=0,ready=false,probes=0,tries=0,nextTry=w.t,
            count=math.clamp(h.guards or (if j.rank=="Boss" then 4 elseif j.rank=="Captain" then 3 else 2),if plan then 0 else 2,4),
            angle=(j.hunt.seed*.314159%1)*6.283185}
    end
    function H.retry(w,j)
        if not w or not j or w.job~=j or not j.active or not j.hunt or not j.model then
            return false,"No active contract."
        end
        local q=j.hunt
        if visitor and (visitor.world~=w or visitor.job~=j or visitor.hunt~=q) then
            return false,"The last search is still closing."
        end
        if visitor and (visitor.lead or visitor.anchor or visitor.ended or visitor.closing) then
            return false,"The target is already here."
        end
        if request then return false,"The target is still loading." end
        if not rt.x or distance(rt,q)>=(q.radius+135)^2 then return false,"Move closer to the search area." end
        if rt.scene or rt.visit then return false,"Another encounter is active." end
        if not visitor then start(w,j) end
        -- Resume at the next untried bearing. Spread the retry over small
        -- batches so loading collision has time to arrive without a frame spike.
        visitor.nextTry=w.t
        visitor.tries=0
        visitor.retryLeft=12
        if w.t>=(visitor.collisionAt or 0) then
            call("STREAMING::REQUEST_COLLISION_AT_COORD","v3->",q.x,q.y,q.z)
            visitor.collisionAt=w.t+3
        end
        local p=probe(visitor,true)
        if not p then
            return false,"Checking nearby ground and walking paths."
        end
        send(visitor,p)
        if request then return true end
        return false,"The target could not load. Try again."
    end
    function H.tick(w,j,dt)
        if visitor and (visitor.job~=j or visitor.world~=w) then H.clear() end
        if visitor then
            check(visitor)
            if visitor.anchor and not visitor.lead and not visitor.ended then H.clear() end
        end
        -- The runtime may close the job while guards are still fighting.
        -- Retain that party until its owner calls clear; never replace the lead.
        if visitor and visitor.ended then
            if request then
                if request.queued then dir:tick(dt)
                else request=nil dir:cleanup("delete") end
            end
            return visitor
        end
        if not j or not j.active or not j.hunt or not j.model or j~=w.job then H.clear() return end
        if not visitor then start(w,j) end
        local g=visitor
        if request then
            local recheck=not request.queued and w.t>=request.checkAt
            local p=request.p
            if not request.queued and (distance(rt,p)<16^2 or (recheck and (not sameDeck(g,p,p.x,p.y,p.z) or not clear(p)))) then
                request=nil dir:cleanup("delete") defer(g,"post occupied")
            else
                if recheck then request.checkAt=w.t+.25 end
                dir:tick(dt)
            end
        -- Arrival validation takes a terrain probe. Start the next slot
        -- next tick so even a failed guard search stays within five probes.
        elseif not g.ended and w.t>=g.nextTry and not g.ready then
            while g.slot>0 and g.slot<=g.count and bit32.btest(j.hunt.losses or 0,bit32.lshift(1,g.slot-1)) do g.slot+=1 end
            if g.slot>g.count then g.ready=true
            else
                local retry=g.retryLeft
                local p,reason=probe(g,retry~=nil)
                if p then send(g,p) dir:tick(dt)
                elseif retry and retry>1 then g.retryLeft=retry-1
                elseif retry or g.probes>=30 then g.retryLeft=nil defer(g,reason) end
            end
        end
        if g.lead then return g end
    end
    return H
end
