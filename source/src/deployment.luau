-- Three home posts and three opposing approaches per compound. Use the
-- actual resident footprint to orient them, never the camera or player.
-- Only session-local cursors survive a visit. A campaign reload clears them.
local source=require
local authored=Residents or source("./residents")
local function new(rt,walkable,call,exists)
    local plans={}
    local D={}
    function D.plan(s)
        if plans[s.i] then return plans[s.i] end
        local site=s.center
        local x,y,n,spread=0,0,0,0
        for _,offsets in pairs(authored[s.i] or {}) do
            for k=1,#offsets,3 do
                local a,b=offsets[k],offsets[k+1]
                x+=a y+=b n+=1 spread+=a*a+b*b
            end
        end
        local axis=if x~=0 or y~=0 then math.atan2(y,x) else math.atan2(site.y,site.x)
        local size=math.clamp(math.sqrt(spread/math.max(1,n))*.1,8,30)
        local layout={}
        for _,home in ipairs({true,false}) do
            local side={next=1}
            layout[home]=side
            local radius=if home then 11+size*.23 else 26+size*.28
            for i,turn in ipairs({0,-1.04,1.04}) do
                local angle=axis+turn+(if home then 0 else math.pi)
                side[i]={x=site.x+radius*math.cos(angle),y=site.y+radius*math.sin(angle),z=site.z,angle=angle}
            end
        end
        plans[s.i]=layout
        return layout
    end
    local function gap(a,b)
        return (a.x-b.x)^2+(a.y-b.y)^2
    end
    local function safe(rows,point,home)
        for _,q in ipairs(rows) do
            -- No opposing side may reuse a location, including a cleared
            -- post. Give the two sides room beyond their arrival searches.
            if gap(q,point)<(if home==q.home then 3.5^2 else 10^2) then return false end
        end
        return true
    end
    function D.accept(s,p,h)
        if not p or not p.lane or p.accepted then return end
        p.accepted=true
        local side=D.plan(s)[p.home]
        side.next=p.lane%3+1
        side.last={x=p.x,y=p.y}
        s.positions=s.positions or {}
        table.insert(s.positions,{x=p.x,y=p.y,z=p.z,home=p.home,h=h})
        if s.blocked then s.blocked[p.home]=nil end
    end
    function D.retry(s,p)
        if not p or not p.lane then return end
        s.blocked=s.blocked or {}
        s.blocked[p.home]={x=p.x,y=p.y}
    end
    function D.pick(s,home,kind,lead)
        local site=s.center
        local wave=kind==nil or kind=="kennel"
        -- A barricaded compound may have no usable floor near the pin.
        -- Only extend the foreman's search after a full local pass fails.
        local exterior=kind=="officer" and s.exterior
        local side=D.plan(s)[home]
        local occupied={}
        local post
        for _,actor in ipairs(rt.actors or {}) do
            if actor.down or actor.killed or actor.unknown or not exists(actor.h) then continue end
            local x,y,z=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",actor.h,true)
            if type(z)~="number" then continue end
            local q={x=x,y=y,z=z,home=actor.role~="raider"}
            table.insert(occupied,q)
            if not post and q.home and not actor.prone and gap(q,site)<=38^2 then post=q end
        end
        local previous=s.positions or {}
        local attempt=s.blocked and s.blocked[home]
        local other=s.blocked and s.blocked[not home]
        local turn=s.searchLanes or 0
        local function probe(k,u,v,z,mode)
            local p=walkable(u,v,z,site,mode)
            if not p or type(p.z)~="number" or math.abs(p.z-z)>2.5
                or (p.x-u)^2+(p.y-v)^2>4^2 or gap(site,p)>52^2 then return end
            if wave then
                if p.interior or (rt.x and rt.y and gap(p,rt)<12^2) then return end
            elseif lead then
                if gap(p,lead)<4^2 or gap(p,lead)>14^2 or (p.interior~=lead.interior and not lead.relax) then return end
            elseif gap(site,p)>32^2 and (not exterior or p.interior or not rt.x or not rt.y or gap(p,rt)<12^2) then return end
            if side.last and gap(p,side.last)<3.5^2 or attempt and gap(p,attempt)<3.5^2
                or other and gap(p,other)<10^2 then return end
            if not safe(previous,p,home) or not safe(occupied,p,home) then return end
            p.home=home p.lane=k
            return p
        end
        local origin=lead or site
        -- The next slot always gets first refusal. Alternate surfaces are
        -- also checked after navmesh snapping and cannot cross an occupied post.
        for j=0,2 do
            local k=(side.next+j-1)%3+1
            local a=side[k]
            local x=if lead then lead.x+6*math.cos(a.angle) else a.x
            local y=if lead then lead.y+6*math.sin(a.angle) else a.y
            local p=probe(k,x,y,origin.z,nil)
            if p then return p end
        end
        -- Docks can be several metres below the map pin. A verified post
        -- supplies the floor and a reference for a dry flanking approach.
        if wave and not home and post then
            for j=0,5 do
                local k=(side.next+j-1)%3+1
                local angle=side[k].angle+turn*.47+(if j<3 then 0 else .48)
                local r=if j<3 then 14 else 11
                local p=probe(k,post.x+r*math.cos(angle),post.y+r*math.sin(angle),post.z,
                    if j<2 then nil elseif j<4 then "terrain" else "mesh")
                if p and gap(post,p)<=19^2 then return p end
            end
        end
        -- Probe the same three directions for alternate ground. On sealed
        -- apartment blocks, both sides can reach distinct exterior sidewalks.
        for j=0,(if lead then 8 else 14) do
            local k=(side.next+j-1)%3+1
            local ring=math.floor(j/3)
            local a=side[k].angle+(turn%7-3)*.08+(if ring%2==0 then .29 else -.33)
            local radius=if lead then 5+ring*3 elseif (wave or exterior) and ring>=2 then 37+5*(ring-2)
                elseif home then 7+ring*5 else 21+ring*8
            local p=probe(k,origin.x+radius*math.cos(a),origin.y+radius*math.sin(a),origin.z,
                if ring==0 then "mesh" elseif ring==1 or ring==3 then "auto" elseif ring==2 then nil else "terrain")
            if p then return p end
        end
        if kind=="officer" then s.exterior=not exterior end
        s.searchLanes=turn+1
        if s.blocked then s.blocked[home]=nil end
    end
    return D
end
return new
