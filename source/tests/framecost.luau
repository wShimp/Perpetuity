-- The shared world-position sample never replaces an existence, health or
-- identity read. Failed native observations can be retried within a tick.
local Q=require("../src/services")
local spatial=Q.positions()
local calls,answer,x=0,false,0
local function call(name,_,h)
    assert(name=="ENTITY::GET_ENTITY_COORDS")
    calls+=1
    if answer then return x,0,-14 end
end
local pos=spatial.bind(call)
spatial.open()
assert(not pos("a"))
answer=true
for _=1,100 do assert(pos("a")==0) end
assert(calls==2)
x=15
assert(pos("b")==15 and calls==3)
for _,k in ipairs({"ENTITY::SET_ENTITY_COORDS_NO_OFFSET","PED::SET_PED_INTO_VEHICLE","TASK::TASK_GO_TO_ENTITY","TASK::TASK_ENTER_VEHICLE"}) do
    assert(Q.moves[k])
    x+=1 spatial.forget("a")
    assert(pos("a")==x and pos("b")==15)
end
spatial.forget(buffer.create(16))
assert(pos("b")==x)
spatial.clear()
x=28
assert(pos("a")==28)
spatial.open() x=88 assert(pos("a")==88)
spatial.clear() x=0 assert(pos("a")==0)
spatial.open()
x=0/0 assert(not pos("a"))
x=math.huge assert(not pos("a"))
x=7 assert(pos("a")==7)
spatial.clear()
print("PASS single-tick position sampling with mutation, failed read, release and tick boundaries")

local A=require("../src/assault")
local C=require("../src/catalog")
local cfg=table.clone(require("../src/config"))
local S=require("../src/sim")(C,cfg)
local w=S.new(16)
w.options={}
local s={owner="M7"}
local cl={guards={},uid=7700}
local actors={}
for i=1,48 do
    cl.guards[i]={uid=i,unnamed=i%3==0}
    actors[i]={owner=s.owner,identity={uid=49-i}}
end
local scans=0
local counts={odds=function(...) scans+=1 return S.odds(...) end}
local function sync(p,g)
    if not g.dead then
        if p.dead then g.dead=true g.credit=true g.down=nil
        elseif not p.unknown then g.down=p.down==true end
    end
end
for _=1,300 do assert(not A.reconcile(s,actors,cl,w,counts,sync)) end
assert(scans==1,"unchanged claim recomputed")
for i=1,48 do
    local a=actors[i]
    for j=1,4 do
        local before=S.odds(cl,w)
        a.down=j==1 a.unknown=j==2 a.dead=j==4
        local changed=A.reconcile(s,actors,cl,w,counts,sync)
        assert(changed==(before~=S.odds(cl,w)),"mismatch on recovery or finishing hit")
        assert(not A.reconcile(s,actors,cl,w,counts,sync))
    end
end
assert(S.odds(cl,w)==100)
local clone=table.clone(cl)
clone.guards={{uid=512,unnamed=true}}
local boss={identity={uid=609},owner="M7",killed=true,killCredit=true,unnamed=true,role="raider"}
table.insert(actors,boss)
A.reconcile(s,actors,clone,w,counts,sync)
assert(#clone.guards==1)
boss.role="guard"
w.options.sbClaim=true
assert(not A.reconcile(s,actors,clone,w,counts,sync))
assert(#clone.guards==2 and clone.guards[2].bonus and s.frozen.odds==100)
w.options.sbClaim=nil
assert(not A.reconcile(s,actors,clone,w,counts,sync))
assert(#clone.guards==2 and s.frozen.odds==S.odds(clone,w))
print("PASS 48-person frozen claim, reversed order, recovery, assist, one credit per kill")

local F=require("../src/paintmap")
local geo=require("../src/siteview")
local player={x=-2722,y=1084,z=2,hudTime=0}
local samples=0
local function sample() samples+=1 return false end
local f
for i=1,1450 do
    player.hudTime+=16
    f=F.survey(f,sample,geo,player,false)
end
assert(f.scanned)
samples=0
for i=1,600 do
    player.hudTime+=1000/60
    f=F.survey(f,sample,geo,player,false)
end
print("10 s stationary closed-map native samples",samples,"formerly",600*5)
assert(samples>0 and samples<=255)
local before=samples
f=F.survey(f,sample,geo,player,true,true)
assert(samples==before+15)
before=samples
player.x+=1000
f=F.survey(f,sample,geo,player,false)
assert(samples==before+14)
before=samples
f=F.survey(f,sample,geo,player,true,true)
assert(samples==before+36)
print("PASS fog first pass, stationary budget, movement and immediate reopen")
