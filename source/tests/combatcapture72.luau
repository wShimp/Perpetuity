-- Reproduce repeated free aim between 10 Hz world updates. Count calls,
-- not milliseconds. This fixture uses a seeded campaign and synthetic natives.
local Systems,C,cfg=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
local lib=require("../release/Perpetuity/scripts/lib/inperpetuity_people")
local Journal=require("../src/history")
local tags={11816,24816,24818,39317,31086,45509,61163,18905,40269,28252,57005,58271,63931,14201,2108,51826,36864,52301,20781}
local hashes={
    0x8133DE19,0xE07293B0,0x2B3FA955,0x5F057D66,0x34C53E77,
    0x3363E579,0x052EA8FA,0xA49BBD43,0x0295D8F8,0xB409B89D,0xB35ABA83,
    0x3314F242,0xAF6F89C0,0x3EC3BB37,0x7E92B994,0x364E7F26,0xD1BD2D01,0xAFCE3373,0xC5AE0503,
}
for i,tag in ipairs(hashes) do if tag>=0x80000000 then hashes[i]=tag-0x100000000 end end
local pose={{0,0,0},{0,.17,0},{0,.38,-.03},{0,.55,0},{0,.69,0},
    {.197,.49,0},{.27,.205,0},{.35,-.06,0},{-.197,.49,0},{-.27,.205,0},{-.35,-.06,0},
    {.1,-.04,0},{.12,-.46,0},{.16,-.87,0},{.19,-.94,.14},
    {-.1,-.04,0},{-.12,-.46,0},{-.16,-.87,0},{-.19,-.94,.14}}
local scan="PED::GET_PED_BONE_INDEX"
local coords="PED::GET_PED_BONE_COORDS"
local function run(legacy)
    local S=Systems(C,cfg)
    local w=S.new(710)
    w.options={nameRange=40}
    local j=Journal.new({get=function() end})
    S.bindNames(w,j)
    local h=string.rep("v",16)
    local me=string.rep("p",16)
    local rt={me=me,actors={},dirtyAt=1e8,x=10,y=17,z=2}
    local count,dead,model=0,false,next(lib.ambient)
    local fallen,flat,source=false,false,me
    local rig=if legacy then tags else hashes
    local calls,n={},0
    local function native(op,sig,a,b)
        n+=1 calls[op]=(calls[op] or 0)+1
        if op=="PLAYER::GET_ENTITY_PLAYER_IS_FREE_AIMING_AT" then buffer.writestring(b,0,h) return true end
        if op=="ENTITY::DOES_ENTITY_EXIST" then return a==h or a==me end
        if op=="ENTITY::GET_ENTITY_COORDS" then return 10,if a==me then 17 else 20,2 end
        if op=="ENTITY::IS_ENTITY_DEAD" then return a==h and dead end
        if op=="ENTITY::HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY" then return a==h and b==me end
        if op=="ENTITY::IS_ENTITY_A_PED" or op=="PED::IS_PED_HUMAN" or op=="ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY" then return true end
        if op=="PED::IS_PED_A_PLAYER" then return a==me end
        if op=="ENTITY::GET_ENTITY_MODEL" then return model end
        if op=="ENTITY::GET_ENTITY_HEALTH" then return 100-count*5 end
        if op=="PED::GET_PED_MAX_HEALTH" then return 100 end
        if op=="ENTITY::GET_LAST_ENTITY_TO_DAMAGE_ENTITY" or op=="PED::GET_PED_SOURCE_OF_DEATH" then return source end
        if op=="PED::IS_PED_INCAPACITATED" or op=="TASK::IS_PED_IN_WRITHE" then return fallen end
        if op=="MISC::_GET_NUMBER_OF_BULLETS_IMPACTED_ENTITY" then return count end
        if op=="PED::GET_PED_LAST_DAMAGE_BONE" then buffer.writeu32(b,0,58271) return true end
        if op==scan then return table.find(rig,b) or -1 end
        if op==coords then
            local i=table.find(rig,b)
            if not i then return end
            local q=pose[i]
            if flat then return 10+q[1],20+q[2],2-q[3] end
            return 10+q[1]+(if i==5 then count*.01 else 0),20-q[3],2+q[2]
        end
        return false
    end
    local function exists(a) return native("ENTITY::DOES_ENTITY_EXIST",nil,a) end
    local function killed(a) return native("ENTITY::IS_ENTITY_DEAD",nil,a) end
    local function pos(a) return native("ENTITY::GET_ENTITY_COORDS",nil,a) end
    local function hit(a,b) return a and b and native("ENTITY::HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY",nil,a,b) end
    local P=lib.people(C,S,w,j,rt,native,exists,killed,pos,hit,function()end,{},string.upper,40,{})
    local label=if legacy then "legacy" else "modern"
    -- The baseline used 2180 calls on held aim, 256/332 on the burst,
    -- 180/216 while prone and 1800 while looking at a confirmed corpse.
    local budgets={["sticky x120"]=1500,["burst x4"]=170,["lying x12"]=155,["dead x120"]=720}
    local function phase(title)
        assert(not budgets[title] or n<=budgets[title],title.." "..n)
        if title=="burst x4" or title=="lying x12" then
            assert(not calls[scan] and calls[coords]==(if title=="burst x4" then 76 else 36))
        end
        print(label,title,n,calls[scan] or 0,calls[coords] or 0)
        n=0 table.clear(calls)
    end
    count=1 P.sampleTarget()
    local a=assert(P.transient[h])
    local uid=a.identity.uid
    assert(a.lastState=="Wounded")
    local note=assert(j:detail(uid))
    assert(note.track and note.personal and note.bone==58271)
    phase("initial")
    for frame=1,120 do
        w.t=math.floor(frame/12)*.1
        P.sampleTarget()
    end
    assert(not calls[coords] and #lib.figure.details(note).frames==1)
    phase("sticky x120")
    -- Two separate hits can arrive between world ticks. Never freeze
    -- coordinates while reusing a joint binding.
    for i=1,4 do count+=1 P.sampleTarget() end
    local frames=lib.figure.details(note).frames
    assert(#frames==5 and a.observation.count==5)
    for i,frame in ipairs(frames) do
        assert(frame.pose:find("5,"..(60-i*10)..",690,0",1,true) and frame.projectile)
        assert(frame.pose:find("22,",1,true))
    end
    phase("burst x4")
    fallen=true flat=true
    for tick=1,12 do
        w.t+=.125
        assert(P.downed(h,a)==(tick>=5),"continuous live posture")
    end
    phase("lying x12")
    flat=false w.t+=.125
    assert(not P.downed(h,a),"a stale injured flag cannot hide a recovery")
    phase("standing")
    -- A finishing shot must capture the last live pose. A third-party
    -- final blow must not acquire a ray from the player's position.
    if legacy then source=string.rep("x",16) end
    count+=1 dead=true P.sampleTarget()
    local latest=lib.figure.details(note)
    assert(a.lastState=="Dead" and note.outcome=="Dead" and #latest.frames==5)
    assert(latest.pose:find("5,60,690,0",1,true))
    assert((latest.pose:find("22,",1,true)~=nil)==not legacy)
    phase("fatal")
    for frame=1,120 do w.t+=.1 P.sampleTarget() end
    assert(not calls[coords])
    phase("dead x120")
    model="0XABCDEF1000111122" rig=if legacy then hashes else tags
    fallen=false dead=false source=me
    w.t+=.2 P.sampleTarget()
    local b=P.transient[h]
    assert(b.identity.uid~=uid and j:detail(b.identity.uid).personal)
    assert(calls[scan]>=19 and calls[coords]>=19,"a changed entity must resolve its own rig")
    phase("replacement")
    -- Streamed rigs can also change their tag format without a model change.
    rig=if legacy then tags else hashes
    flat=true fallen=true w.t+=.2
    assert(not P.downed(h,b) and calls[scan] and calls[scan]>=3)
    phase("rebind posture")
    count+=1 w.t+=.2 P.sampleTarget()
    assert(lib.figure.details(j:detail(b.identity.uid)).pose)
    rig=if legacy then hashes else tags
    flat=false fallen=false count+=1 w.t+=.2 P.sampleTarget()
    local after=lib.figure.details(j:detail(b.identity.uid))
    assert(after.pose:find("5,80,690,0",1,true) and #after.frames==3)
    phase("rebind shot")
end
run(false)
run(true)
-- A chosen rival at arm's length outranks every other candidate. Avoid
-- making a crowd query into a scan after the winning score is known.
local function crowd()
    local S=Systems(C,cfg)
    local w=S.new(713)
    w.options={nameRange=40}
    local journal=Journal.new({get=function() end})
    S.bindNames(w,journal)
    local me=string.rep("P",16)
    local rt={me=me,actors={},dirtyAt=1e8,x=0,y=0,z=0}
    local target=string.rep("t",16)
    local id="0X0000000011111111"
    local locked=true
    local invalid,reused=false,false
    local far=true
    local n=0
    local dead=false
    local function call(k,s,h,b)
        n+=1
        if k=="PLAYER::GET_PLAYER_INTERACTION_TARGET_ENTITY" and locked then buffer.writestring(b,0,target) return true end
        if k=="ENTITY::IS_ENTITY_A_PED" and invalid and h==target then return false end
        if k=="ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY" or k=="ENTITY::DOES_ENTITY_EXIST" or k=="ENTITY::IS_ENTITY_A_PED" then return true end
        if k=="ENTITY::GET_ENTITY_MODEL" then return if reused and h==target then "0XFFFF0000AABBCCDD" else id end
        if k=="TASK::IS_PED_IN_WRITHE" or k=="PED::IS_PED_INCAPACITATED" then return h==target and locked end
        if k=="ENTITY::GET_ENTITY_COORDS" then return if h==me then 0 elseif h==target then 1 elseif far then 60 else 2,0,0 end
        if k=="ENTITY::IS_ENTITY_DEAD" then return dead and h==target end
        return false
    end
    local function exists(h) return call("ENTITY::DOES_ENTITY_EXIST",nil,h) end
    local function killed(h) return call("ENTITY::IS_ENTITY_DEAD",nil,h) end
    local function pos(h) return call("ENTITY::GET_ENTITY_COORDS",nil,h) end
    local function hit(h,b) return h and b and call("ENTITY::HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY",nil,h,b) end
    local P=lib.people(C,S,w,journal,rt,call,exists,killed,pos,hit,function()end,{},string.upper,40,{})
    for i=1,32 do
        rt.actors[i]={h=if i==1 then target else string.format("%016d",i),model=id,owner="M7",identity={name="Example",uid=100000+i}}
    end
    local function check(name,expected)
        w.t+=.3
        n=0
        local hint=P.hint()
        print("Crowd",name,hint,n)
        assert(hint==expected)
        return n
    end
    locked=false
    assert(check("distant",nil)<90)
    far=false
    assert(check("close",nil)<315)
    locked=true
    check("settling",nil)
    check("waiting",nil)
    assert(check("ready","Question")<50)
    invalid=true
    assert(not P.question(),"reject a non-ped lock")
    invalid=false reused=true
    assert(not P.question(),"reject a model change after the hint")
    reused=false
    dead=true
    assert(not P.question(),"revalidate a body on interaction")
    check("dead",nil)
end
crowd()
-- Labels still follow the head every render frame. Project hidden actors
-- immediately when they re-enter view, or if visibility is unknown.
local function labels()
    local S=Systems(C,cfg)
    local w=S.new(717)
    w.options={nameRange=40}
    local j=Journal.new({get=function() end})
    S.bindNames(w,j)
    local rt={me=string.rep("p",16),actors={},x=0,y=0,z=0}
    local n=0
    local visible,screen=false,false
    local used={}
    local x=.4
    local function call(k,s,a,b,c,left,top)
        n+=1
        if k=="ENTITY::IS_ENTITY_ON_SCREEN" then return visible end
        if k==coords then return 3,0,.8 end
        if k=="GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD" then
            used[left],used[top]=true,true
            if screen then buffer.writef32(left,0,x) buffer.writef32(top,0,.6) end
            return screen
        end
    end
    local function exists() n+=1 return true end
    local function pos() n+=1 return 3,0,0 end
    local function no() return false end
    local game={}
    function game.world_to_screen(x,y,z)
        local left,top=buffer.create(8),buffer.create(8)
        if call("GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD","v3,buf,buf->b",x,y,z,left,top)==true then
            return buffer.readf32(left,0),buffer.readf32(top,0)
        end
    end
    local P=lib.people(C,S,w,j,rt,call,exists,no,pos,no,function() end,{},string.upper,40,{})
    local rows={}
    for i=1,20 do
        local r={h=string.format("%016d",i),owner="M7",wx=3,wy=0,wz=0}
        P.project(game,r,true)
        rows[i]=r
    end
    n=0
    for frame=1,10 do
        for _,r in ipairs(rows) do P.project(game,r,false) assert(not r.x) end
    end
    assert(n<=405)
    print("Labels / 20 hidden x10",n)
    visible=true screen=true
    for _,r in ipairs(rows) do P.project(game,r,false) assert(math.abs(r.x-x)<.001) end
    n=0
    for frame=1,10 do
        x+=.01
        for _,r in ipairs(rows) do P.project(game,r,false) assert(math.abs(r.x-x)<.001) end
    end
    print("Labels / 20 visible x10",n)
    screen=false
    P.project(game,rows[1],false)
    P.project(game,rows[2],false)
    visible=nil screen=true
    P.project(game,rows[1],false)
    assert(rows[1].x,"unknown visibility must fall back to projection")
    rows[2].job=true visible=false
    P.project(game,rows[2],false)
    assert(rows[2].x,"target identification remains immediate")
    local unique=0
    for _ in pairs(used) do unique+=1 end
    assert(unique==2,"a single reusable projection pair per director")
    print("Labels / distinct projection buffers",unique)
end
labels()
