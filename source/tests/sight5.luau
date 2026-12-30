-- Physical camera and world projection. A constant world_to_screen mock and
-- a north-facing camera would both hide the radians/degrees regression.
local Sight=require("../src/sight")
local function run(yaw,pitch,fov,reach,depth,side,opt)
    opt=opt or {}
    local rt={x=234,y=-530,z=17,me="player"}
    local dx,dy,dz=-math.sin(yaw)*math.cos(pitch),math.cos(yaw)*math.cos(pitch),math.sin(pitch)
    local rx,ry=math.cos(yaw),math.sin(yaw)
    local x,y,z=rt.x+depth*dx+side*rx,rt.y+depth*dy+side*ry,rt.z+depth*dz
    local game={}
    function game.world_to_screen(a,b,c)
        a,b,c=a-rt.x,b-rt.y,c-rt.z
        local length=a*dx+b*dy+c*dz
        if length<=0 then return end
        local height=2*math.tan(math.rad(fov/2))*length
        local u=.5+(a*rx+b*ry)*9/(16*height)
        local v=.5-((a*ry-b*rx)*dz+c*math.cos(pitch))/height
        if u>=0 and u<=1 and v>=0 and v<=1 then return u,v end
    end
    local ok,on,alive,streamed=true,true,true,true
    local probes,fallback,first,sights=0,0,nil,0
    local function native(name,sig,h,t)
        if opt.secondary and name:find("FINAL_RENDERED") then return end
        if name:find("CAM_COORD") then return rt.x,rt.y,rt.z end
        if name:find("CAM_ROT") then
            assert(sig=="i32->v3" and h==2)
            local b=if opt.mirror then -yaw else yaw
            if opt.degrees then return math.deg(pitch),0,math.deg(b) end
            return pitch,0,b
        end
        if name=="ENTITY::IS_ENTITY_ON_SCREEN" then return on end
        assert(name=="ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY" and h=="player" and t=="person")
        return ok
    end
    local function near(a,b,c,r)
        assert(r<=16)
        return (a-x)^2+(b-y)^2+(c-z)^2<=r^2
    end
    function rt.candidates(a,b,c,r)
        probes+=1
        if opt.closest or opt.target then return nil end
        return if near(a,b,c,r) then {"person"} else {}
    end
    local function closest(a,b,c,r)
        fallback+=1
        if not opt.target and opt.closest and near(a,b,c,r) then return "person" end
    end
    local people={opticalTarget=if opt.target then "person" else nil}
    function people.subject(h) return h=="person" end
    function people.closeEnough(a,b,c)
        return (a-rt.x)^2+(b-rt.y)^2+(c-rt.z)^2<=reach^2
    end
    local now=0
    function people.sight(h,a,b,c)
        assert(h=="person" and a==x and b==y and c==z and ok and on and alive and streamed)
        assert(now>=.65)
        first=first or now
        sights+=1
    end
    local see=Sight(native,rt,closest,function(h) return h=="person" and streamed end,
        function() return not alive end,function() return x,y,z end,game)
    local function frame()
        probes,fallback=0,0
        see(people,now,reach,fov)
        assert(probes<=5 and fallback<=8)
        now+=.125
    end
    for _=1,6 do frame() end
    assert(not first,"quick glance")
    see(people,nil)
    ok=false
    for _=1,14 do frame() end
    assert(not first,"sighting through cover")
    ok=true
    for _=1,18 do frame() end
    if opt.reject then assert(not first,"missed range or viewport gate") return end
    assert(first,"visible person missed at "..depth.." m, side "..side..", yaw "..yaw)
    local n=sights
    on=false frame()
    on=true frame() frame()
    assert(sights==n,"offscreen interruption did not reset the dwell")
    alive=false frame()
    alive=true streamed=false frame()
    assert(sights==n)
end
run(math.pi/2,.04,24,150,110,0)
run(-math.pi/2,-.14,24,150,106,21,{reject=true})
run(-math.pi/2,-.14,24,150,106,2)
run(2.76,-.1,12,300,299,0,{closest=true})
run(-2.1,.27,12,300,280,-25,{closest=true,reject=true})
run(-2.1,.27,12,300,280,-3,{closest=true})
run(1.6,.03,18,201,196,0,{degrees=true})
run(-1.4,-.09,18,201,189,0,{mirror=true,secondary=true})
run(math.rad(3),.01,12,300,260,0,{degrees=true})
run(-2,.05,18,201,122,0,{target=true})
run(2,0,24,150,151,0,{reject=true})
run(2,0,12,300,301,0,{reject=true})
run(1,0,12,300,100,17,{target=true,reject=true})
-- Feed the off-center leader first and reverse the population order.
-- Both people start within the center window. Only one may gain time.
local rt={me="me",x=0,y=0,z=0}
local ax,bx,blocked=.53,.5,nil
local found={}
local people={opticalTarget="a"}
function people.subject(h) return h=="a" or h=="b" end
function people.closeEnough() return true end
function people.sight(h) table.insert(found,h) end
local function native(name,_,_,target)
    if name:find("CAM_") then return 0,0,0 end
    if name:find("CLEAR_LOS") then return target~=blocked end
    return true
end
local function pos(h) return if h=="a" then ax else bx,if h=="a" then 40 else 20,0 end
local game={world_to_screen=function(x) return x,.5 end}
local see=Sight(native,rt,nil,people.subject,function() return false end,pos,game)
local leader={h="a"}
local now=0
local function hold(n,only)
    for i=1,n do
        rt.candidates=function() return if i%2==0 then {"a","b"} else {"b","a"} end
        see(people,now,150,20,leader,only)
        now+=.125
    end
end
hold(7)
assert(table.concat(found)=="b","peripheral leader or parallel identification")
ax,bx=.5,.52
hold(5)
assert(#found==1,"time transferred between people")
ax=.7 hold(1)
ax=.5 hold(6)
assert(#found==1,"leaving the center did not reset the timer")
hold(1)
assert(table.concat(found)=="ba")
blocked="a" hold(7)
assert(table.concat(found)=="bab","occlusion did not release the best candidate")
blocked=nil ax=.6 bx=.5
hold(9,true)
assert(#found==3,"contracts-only bypassed the center requirement")
ax=.5 hold(6,true)
see(people,nil)
hold(6,true)
assert(#found==3,"lowering optics did not reset the timer")
hold(1,true)
assert(table.concat(found)=="baba")
see(people,nil)
hold(7)
assert(table.concat(found)=="babab","nearer overlapping subject should win")
print("PASS center-only sightings, crowds, interruptions, contract filters, zoom, rotated views and fallback")
