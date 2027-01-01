-- Synthetic loaded ground at each real site. Exercise same deployment
-- reservations as the runtime. Never launch GTA or write a campaign.
local C=require("../src/catalog")
local deployment=require("../src/deployment")
local H=require("../src/homeprops")
local zero=string.rep("\0",16)
local stranger=string.rep("?",16)
local bed="0x95758A55E86A7159"
local spare="0xE8175E4066E81080"
local case="0x905AF98C04C5668C"
local dress,arms="0x55D4C39A585BCD93","0xBE5C4E13D5DF45FE"
local function vec(b,x,y,z)
    buffer.writef32(b,0,x) buffer.writef32(b,4,y) buffer.writef32(b,8,z)
end
local function setup(i)
    i=i or 1
    local site=C.sites[i]
    local s={i=i,center=site,owner=C.player,positions={}}
    local rt={scene=s,me=string.rep("P",16),x=site.x+12,y=site.y+14,z=site.z}
    local room,live,requests,shapes={},{},{},{}
    room.live,room.requests=live,requests
    room.logs,room.models,room.tries={},{},0
    room.blips,room.bound,room.made,room.removed={},{},0,0
    local function lookup(h) return live[h] end
    local total,cast,removed,released,waiting,asked,streams,budget=0,0,0,0,0,0,0,0
    local function call(name,sig,...)
        budget+=1
        local a,b,d,e,f,g,h,j,k,l=...
        if name=="PLAYER::GET_PLAYER_INTERACTION_TARGET_ENTITY" then
            assert(sig=="i32,buf,b,b->b" and a==0 and buffer.len(b)>=16 and d==false and e==false)
            room.tries+=1
            if not room.focus then return false end
            buffer.writestring(b,0,room.focus)
            return true
        elseif name=="ENTITY::_GET_LINKED_INTERACTION_HASH_OF_ENTITY" then
            assert(sig=="h->u32" and live[a])
            return if a==room.field then 177 else 0
        elseif name=="MAP::GET_BLIP_FROM_ENTITY" then
            assert(sig=="h,u32->i32" and b==0 and live[a])
            return room.blips[a] or 0
        elseif name=="MAP::BLIP_ADD_FOR_ENTITY" then
            assert(sig=="u32,h,u32,i32,v3,b->i32" and live[b] and not room.blips[b])
            if room.fail then return 0 end
            room.made+=1 room.style=a
            room.blips[b]=100+room.made
            return room.blips[b]
        elseif name=="ENTITY::_SET_ENTITY_INTERACTION_BLIP" then
            assert(sig=="h,i32->" and room.blips[a]==b and b>100)
            room.bound[a]=b
        elseif name=="ENTITY::_CLEAR_ENTITY_INTERACTION_BLIP" then
            assert(sig=="h->" and room.blips[a]==room.bound[a] and not live[a].reused)
            room.bound[a]=nil room.cleared=true
        elseif name=="MAP::GET_BLIP_COORDS" then
            assert(sig=="i32->v3")
            if room.relocated then return rt.x+100,rt.y,rt.z end
            return 0,0,0
        elseif name=="MAP::REMOVE_BLIP" then
            local id=buffer.readi32(a,0)
            assert(sig=="buf->" and id>100)
            room.removed+=1
            for key,v in pairs(room.blips) do if v==id then room.blips[key]=nil end end
        elseif name=="STREAMING::IS_MODEL_VALID" then
            room.models[a]=true
            return not room.unsupported and not (room.noBed and a==bed)
        elseif name=="STREAMING::REQUEST_MODEL" then
            assert(sig=="u64->") streams+=1
        elseif name=="STREAMING::HAS_MODEL_LOADED" then
            return not room.loading
        elseif name=="STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED" then
            streams-=1 assert(streams>=0)
        elseif name=="MISC::GET_MODEL_DIMENSIONS" then
            assert(sig=="u64,buf,buf->")
            if room.noBounds then return end
            if a==bed or a==spare then
                vec(b,-.7,-1.1,-.2) vec(d,.9,1.1,1.3)
            elseif a==case then
                vec(b,-.42,-.34,0) vec(d,.42,.34,.5)
            else
                vec(b,-.45,-.48,-.7) vec(d,.45,.48,1.3)
            end
        elseif name=="MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD" then
            buffer.writef32(e,0,if room.ledge and s.furniture.work.side then site.z+.35 else site.z)
            vec(f,0,0,if room.steep then .82 else 1)
            return not room.noFloor
        elseif name=="PATH::IS_POINT_ON_ROAD" then
            return room.road==true
        elseif name=="INTERIOR::GET_INTERIOR_AT_COORDS" then
            local w=s.furniture.work
            local threshold=room.entry and w and w.side and math.abs(w.y-b)>w.ry+1.5
            return if room.door or threshold then 4 else 0
        elseif name=="WATER::GET_WATER_HEIGHT_NO_WAVES" then
            if room.wet then buffer.writef32(e,0,d) return true end
            return false
        elseif name=="GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD" then
            return room.visible==true
        elseif name=="PED::GET_CLOSEST_PED" then
            assert(sig=="v3,f32,b,b,buf,b,b,b,b->b")
            return room.person==true
        elseif name=="VEHICLE::GET_CLOSEST_VEHICLE" then
            return if room.car then stranger else zero
        elseif name=="PATH::GET_SAFE_COORD_FOR_PED" then
            vec(f,if room.remote then a+6 else a,b,d) return true
        elseif name=="SHAPETEST::START_SHAPE_TEST_BOX" then
            assert(sig=="v3,v3,v3,i32,i32,h,i32->i32")
            assert(e>1.6 and f>2.7 and g>=2.2 and d-g/2>site.z)
            cast+=1 shapes[cast]={} return cast
        elseif name=="SHAPETEST::START_SHAPE_TEST_LOS_PROBE" then
            assert(sig=="v3,v3,i32,h,i32->i32" and a==e and b==f and d>site.z+1.5 and g<site.z)
            cast+=1 shapes[cast]={x=a,y=b,h=s.furniture.work.h} return cast
        elseif name=="SHAPETEST::GET_SHAPE_TEST_RESULT" then
            assert(sig=="i32,buf,buf,buf,buf,b->u32")
            local probe=assert(shapes[a])
            if not probe.polled or room.slow then probe.polled=true return 1 end
            shapes[a]=nil
            if room.noOutput then return 2 end
            if probe.h then
                buffer.writeu8(b,0,1)
                buffer.writestring(f,0,if room.wrongSurface then stranger else probe.h)
                vec(e,0,0,if room.tilted then .3 else 1)
                vec(d,probe.x,probe.y,site.z+(if room.high then 3 else .58))
            else buffer.writeu8(b,0,if room.blocked then 1 else 0) end
            return 2
        elseif name=="VISE::_CREATE_OBJECT_TRACKED" then
            assert(sig=="u64,v3,b->u32" and f==false)
            assert(not room.road and not room.wet and not room.blocked and not room.ledge)
            if room.refused then return 0 end
            asked+=1
            requests[asked]={h=string.format("%016d",asked),model=a,x=b,y=d,z=e+.45,untilTick=total+2}
            waiting+=1
            return asked
        elseif name=="VISE::_CREATE_RESULT" then
            assert(sig=="u32->i32,h")
            local entry=assert(requests[a])
            if room.late or total<entry.untilTick then return 1 end
            if room.failed then return 3,zero end
            if room.fakeHandle then return 2,stranger end
            live[entry.h]=entry
            return 2,entry.h
        elseif name=="VISE::_CREATE_RELEASE" then
            assert(sig=="u32->b" and requests[a])
            requests[a]=nil released+=1 waiting-=1
            return true
        elseif name=="ENTITY::IS_ENTITY_AN_OBJECT" then
            return lookup(a)~=nil and not lookup(a).other
        elseif name=="ENTITY::GET_ENTITY_MODEL" then
            if room.unreadable then return nil end
            return live[a].model:lower()
        elseif name=="ENTITY::SET_ENTITY_HEADING" then
            live[a].heading=b
        elseif name=="ENTITY::GET_ENTITY_HEADING" then
            return live[a].heading
        elseif name=="ENTITY::SET_ENTITY_COORDS_NO_OFFSET" then
            assert(sig=="h,v3,b,b,b,f32->" and f==false and g==false and h==false and j==0 and k==nil)
            local owner=assert(live[a])
            assert(not owner.other and not owner.reused)
            if not room.failedPosition then owner.x,owner.y,owner.z=b,d,e end
        elseif name=="ENTITY::FREEZE_ENTITY_POSITION" then
            assert(b==true and live[a])
        elseif name=="ENTITY::HAS_COLLISION_LOADED_AROUND_ENTITY" then
            return not room.noCollision
        elseif name=="OBJECT::DELETE_OBJECT" then
            assert(sig=="buf->" and buffer.len(a)==16)
            local item=buffer.readstring(a,0,16)
            local row=assert(live[item])
            assert(item~=stranger and not row.other and not row.reused,"deleted a world prop")
            if room.retry and not row.retried then row.retried=true return end
            removed+=1 live[item]=nil
        else error(name) end
    end
    local c={rt=rt,w={t=0,bases={[i]={owner=C.player}}},C=C,dt=.1,call=call,exists=function(h)
        return h==stranger or lookup(h)~=nil
    end,pos=function(h)
        local pos=assert(lookup(h))
        return pos.x,pos.y,pos.z
    end}
    c.log=function(msg) table.insert(room.logs,msg) end
    c.vise={input=setmetatable({}, {__index=function() error("fixture must never read keys") end})}
    rt.deployment=deployment(rt,nil,c.call,c.exists)
    function room.step(n,off)
        for _=1,n do
            budget=0 total+=1
            if rt.propCleanup then H.sweep(c) end
            if not off then H.update(c,s) end
            if budget>room.peak then room.peak=budget end
            assert(budget<=60,"native calls "..budget)
        end
    end
    function room.count() return asked,removed,waiting,released,streams end
    function room.done()
        H.clear(c,s)
        room.step(6,true)
        assert(not rt.propCleanup and not next(requests) and waiting==0 and asked==released and streams==0,
            "orphaned request or model")
    end
    room.peak=0
    return room,c,s
end

local peak,count=0,0
for i,site in ipairs(C.sites) do
    if site.retired then continue end
    local r,c,s=setup(i)
    -- A previously used arriving guard slot must not turn into a bed.
    local turn=i*1.13+.38
    table.insert(s.positions,{x=site.x+math.cos(turn)*8,y=site.y+math.sin(turn)*8})
    r.step(220)
    local n=0
    local function gap(a,b) return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2) end
    for _,key in ipairs({"bed","locker","coffee","snack","clothes","guns"}) do
        local p=assert(s.homeProps[key],i.." missing "..key)
        assert(H.valid(c,p) and p.heading==0 and p.h and gap(c.rt,p)>=8 and gap(site,p)>=4 and gap(site,p)<26)
        if key=="bed" then
            assert(math.abs(p.restZ-site.z-.58)<.005 and p.model==bed)
            assert(math.abs(r.live[p.h].x-(p.x-.1))<.001,"asymmetric pivot")
        else assert(not p.restZ) end
        for _,pad in ipairs(s.positions) do assert(gap(pad,p)>3.1) end
        for _,side in pairs(c.rt.deployment.plan(s)) do
            for _,pad in ipairs(side) do assert(gap(pad,p)>3.1) end
        end
        for _,other in pairs(s.homeProps) do
            if other~=p then
                assert(math.abs(p.x-other.x)>p.rx+other.rx+.8 or math.abs(p.y-other.y)>p.ry+other.ry+1.9)
            end
        end
        n+=1
    end
    assert(n==6 and r.count()==6,"unexpected additional creation")
    r.step(100)
    assert(r.count()==6)
    peak=math.max(peak,r.peak)
    count+=1
    r.done() assert(not next(r.live))
end
print("PASS four standard props and two automatically placed fixtures on flat mocks at "..count.." site anchors, peak "..peak.." native calls per normal tick")
for _,flag in ipairs({"unsupported","noBounds","road","noFloor","steep","wet","door","entry","noOutput","car","visible",
    "person","remote","blocked","ledge","slow","loading","refused","failed","failedPosition","noCollision","fakeHandle"}) do
    local r,c,s=setup()
    r[flag]=true
    r.step(2000)
    assert(not next(s.homeProps),flag)
    assert(not next(r.live),flag.." left an unverified prop")
    if not ({failed=true,failedPosition=true,noCollision=true,fakeHandle=true})[flag] then assert(r.count()==0,flag) end
    r.done()
end
for _,flag in ipairs({"wrongSurface","tilted","high","noBed"}) do
    local r,c,s=setup()
    r[flag]=true
    r.step(250)
    if r.noBed then assert(s.homeProps.bed.model==spare)
    else assert(not s.homeProps.bed and s.homeProps.clothes) end
    r.done()
    assert(not next(r.live))
end
print("PASS blocked access, slope, door, water, road, obstruction, failed stream, collision and bed-surface rejection")
do
    local r,c,s=setup()
    r.late=true r.step(12)
    assert(r.count()==1 and not next(s.homeProps))
    s.battle="S4S"
    r.step(1)
    assert(not s.homeProps and c.rt.propCleanup)
    r.late=false r.retry=true
    r.done()
    local made,removed=r.count()
    assert(made==1 and removed==1 and not next(r.live))
end
do
    local r,c,s=setup()
    r.late=true r.step(12)
    H.clear(c,s) H.shutdown(c)
    assert(not next(r.requests) and not c.rt.propCleanup)
    r.done()
end
do
    local r,c,s=setup()
    r.step(220)
    local old=s.homeProps
    r.live[old.clothes.h].other=true
    r.live[old.snack.h].reused=true r.live[old.snack.h].model="0x7777"
    r.live[old.locker.h].reused=true r.live[old.locker.h].x+=10
    r.step(10)
    assert(not s.homeProps.clothes and not s.homeProps.snack and not s.homeProps.locker)
    c.w.bases[s.i].owner="S4S" r.step(1)
    assert(not s.homeProps)
    r.done()
    local made,removed=r.count()
    assert(made==6 and removed==3,"only exact tracked props are removed")
end
do
    local r,c,s=setup()
    r.late=true r.step(12)
    r.person=true r.late=false r.step(200)
    assert(not next(s.homeProps) and not next(r.live),"actor entered the footprint during streaming")
    r.done()
end
do
    local r,c,s=setup()
    r.step(220)
    local p=s.homeProps.bed
    r.unreadable=true
    r.step(12)
    assert(s.homeProps.bed==p and not H.valid(c,p))
    H.clear(c,s)
    assert(next(r.live) and c.rt.propCleanup)
    r.unreadable=false r.done()
    assert(not next(r.live))
end
print("PASS late request, battle cancellation, delete retry, shutdown and reused handles")

-- No mod keys, no made-up prompt. A station with no native signal is silent.
for _,kind in ipairs({"clothes","guns"}) do
    for _,mode in ipairs({"field","target","stock","unavailable","swapped","interrupted","moved","other","reused","lost"}) do
        local r,c,s=setup()
        r.step(240)
        local p=assert(s.homeProps[kind])
        assert(p.model==(if kind=="clothes" then dress else arms))
        assert(not next(r.blips) and not p.blip)
        c.rt.x,c.rt.y,c.rt.z=p.x,p.y,p.z
        c.w.t=5
        if mode=="stock" then r.blips[p.h]=99
        elseif mode=="unavailable" then r.fail=true r.focus=p.h
        elseif mode=="other" then r.focus=s.homeProps.snack.h
        elseif mode=="field" then r.field=p.h
        else r.focus=p.h end
        r.step(26)
        if mode=="stock" or mode=="other" or mode=="unavailable" then
            assert(not p.blip and r.made==0)
            r.done()
            if mode=="stock" then assert(r.blips[p.h]==99) end
        else
            assert(p.blip and r.bound[p.h]==p.blip and r.made==1)
            assert(r.style==if kind=="clothes" then 0x7D199FA6 else 0x63351D54)
            c.w.t+=4 r.step(30)
            assert(r.made==1)
            if mode=="swapped" then r.blips[p.h]=99
            elseif mode=="interrupted" then s.battle="M7"
            elseif mode=="lost" then c.w.bases[s.i].owner="M7"
            elseif mode=="reused" then r.blips[p.h]=99 r.relocated=true
            elseif mode=="moved" then r.live[p.h].x+=6 r.live[p.h].reused=true
            else c.rt.x+=25 end
            r.step(12)
            assert(not p.blip and r.removed==(if mode=="reused" then 0 else 1))
            if mode=="swapped" or mode=="reused" then assert(r.blips[p.h]==99 and not r.cleared)
            elseif mode=="moved" then assert(not r.cleared)
            else assert(r.cleared) end
            r.done()
        end
    end
end
print("PASS no hotkeys, actual station target or link, two native blip styles, stock marker priority, cancellation and cleanup")

-- Walk from the physical toolbox to a distant station. A waypoint must
-- never masquerade as an actionable nearby prompt.
do
    local Home=require("../src/home")
    local r,c,s=setup(11)
    local rt,w=c.rt,c.w
    local native,exists=c.call,c.exists
    c.ui={}
    c.S={crew={rate=function() return 80 end},displayName=function() return "Manager" end}
    w.families={[C.player]={funds=5100}}
    w.bases[11].head={uid=92}
    s.uid=92 s.roster={}
    c.exists=function(h) return h==rt.me or exists(h) end
    c.dead=function() return false end
    local visible=true
    c.call=function(n,...)
        if n=="ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY" then return visible end
        if n=="PED::IS_PED_ON_FOOT" then return true end
        if n=="PED::IS_PED_USING_ANY_SCENARIO" or n=="PED::IS_PED_IN_COMBAT"
            or n=="PED::IS_PED_SHOOTING" or n=="PED::IS_PED_IN_MELEE_COMBAT" then return false end
        if n=="PLAYER::GET_PLAYER_WANTED_LEVEL" or n=="PED::COUNT_PEDS_IN_COMBAT_WITH_TARGET_WITHIN_RADIUS" then return 0 end
        return native(n,...)
    end
    local function walk(p)
        rt.x,rt.y,rt.z=p.x,p.y,p.z
        w.t+=.25
        Home.update(c,s)
    end
    r.step(220)
    local p=s.homeProps
    local reads=0
    local position=c.pos
    c.pos=function(h)
        reads+=1
        return position(h)
    end
    walk({x=s.center.x+42,y=s.center.y,z=s.center.z})
    assert(not rt.homeHint and reads<=1,"distant furniture incurred proximity reads")
    c.pos=position
    for _,key in ipairs({"clothes","guns"}) do
        walk(p[key])
        assert(not rt.homeHint,"competing prompt on native fixture "..key)
    end
    walk(p.locker)
    assert(rt.homeHint.key=="locker")
    local outside={guardCount=function() return 2,2,2 end}
    local t=assert(Home.open(c,outside,rt.homeHint))
    local dest
    for _,k in ipairs({"coffee","bed","snack"}) do
        if (p[k].x-rt.x)^2+(p[k].y-rt.y)^2>3^2 then dest=k break end
    end
    assert(dest)
    for i,row in ipairs(t.rows) do if row[2]==dest then t.row=i end end
    local function choose()
        return Home.input(c,t,{new=function() return {} end},{sample=function() return 0,0,true,false end},
            {gate=function() end},nil,.05,outside)
    end
    visible=false assert(not choose() and not rt.homeGuide)
    visible=true assert(not choose() and rt.homeGuide.key==dest and not rt.homeUse)
    walk(p.locker)
    assert(rt.homeHint.expires and rt.homeHint.text:find(" m") and rt.homeHint.z>p[dest].z)
    walk(p[dest])
    assert(not rt.homeGuide and not rt.homeHint.expires and rt.homeHint.key==dest)
    local direct=assert(Home.open(c,outside,rt.homeHint))
    assert(direct.rows[direct.row][2]==dest)
    r.done()
    print("PASS toolbox, one-frame LOS loss, compass guide and direct interaction at destination")
end
