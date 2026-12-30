-- Standalone Luau CLI. Simulate the asynchronous director, seat reservations
-- and vehicle transitions without a player profile, VISE, or actual game.
local Bodyguard=require("../src/bodyguard")
local me,car,bike,other,zero=string.rep("P",16),string.rep("C",16),string.rep("B",16),string.rep("O",16),string.rep("\0",16)
local hash="0x1234567890123456"
local rides={
    [car]={model="0x1234567890123457",count=3,seats=4},
    [bike]={model="0x1234567890123458",count=1,seats=2},
}
local recruit={name="Test Guard",uid=74}
local catalog=require("../src/catalog")
local C={player="Gang",groups={Gang={models={hash}}},women={Gang={}},members={},isWoman=catalog.isWoman,womanModel=catalog.womanModel}
local w={t=0,jobs=0,crew={recruit},bases={}}
local rt={me=me,x=30,y=50,z=1}
local S={}
S.crew=require("../src/crew")(C,S)
local function ignore() end
local actor,queued,serial,member=nil,nil,0,nil
local seated,aboard,mounting,blocked,injured,dead,invalid=false,nil,false,false,false,false,false
local gap,hp,speed,unloaded=4,100,0,false
local entries,warps,exits,clears,followers,retired,killed=0,0,0,0,0,0,0
local driverSeat,otherPed=-1,other
local chosen
local function exists(h) return h==me or rides[h]~=nil or h==actor and not unloaded end
local director={}
function director:pending_count() return if queued then 1 else 0 end
function director:spawn_async(spec,cb)
    assert(not queued and spec.model==hash)
    queued=cb
end
function director:tick()
    assert(queued)
    serial+=1
    local cb=queued
    queued=nil
    actor=string.rep(tostring(serial),16)
    unloaded,hp,gap=false,100,3
    cb(actor)
end
function director:untrack(h)
    assert(h==actor)
    retired+=1
end
function director:cleanup() end
local function call(native,sig,a,b,c,d,e,f)
    if native=="ENTITY::DOES_ENTITY_EXIST" then
        if invalid then return nil end
        return exists(a)
    elseif native=="ENTITY::GET_ENTITY_MODEL" then return rides[a] and rides[a].model or hash
    elseif native=="ENTITY::GET_ENTITY_HEALTH" then return hp
    elseif native=="ENTITY::SET_ENTITY_HEALTH" then assert(a==actor) hp=b
    elseif native=="ENTITY::GET_ENTITY_SPEED" then return speed
    elseif native=="ENTITY::SET_ENTITY_COORDS_NO_OFFSET" then error("unexpected road teleport")
    elseif native=="STREAMING::HAS_MODEL_LOADED" then return true
    elseif native=="MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD" then
        if blocked=="terrain" then return false end
        buffer.writef32(d,0,.1) buffer.writef32(e,8,1) return true
    elseif native=="VEHICLE::GET_CLOSEST_VEHICLE" then return zero
    elseif native=="INTERIOR::GET_INTERIOR_AT_COORDS" then return 0
    elseif native=="PED::GET_PED_RELATIONSHIP_GROUP_HASH" then return 44
    elseif native=="PED::GET_PED_GROUP_INDEX" then return other
    elseif native=="PED::DOES_GROUP_EXIST" then return true
    elseif native=="PED::SET_PED_AS_GROUP_MEMBER" then assert(a==actor and b==other) member=a
    elseif native=="PED::CREATE_GROUP" or native=="PED::REMOVE_GROUP" then error("changed existing party")
    elseif native=="PED::IS_PED_GROUP_MEMBER" then return member==a
    elseif native=="PED::_SET_ENABLE_BUDDY_MODE" then assert(a==actor) if b then followers+=1 end
    elseif native=="PED::GET_PED_MAX_HEALTH" then return 100
    elseif native=="PED::IS_PED_INCAPACITATED" or native=="PED::IS_PED_RAGDOLL" then return injured and a==actor
    elseif native=="PED::IS_PED_IN_ANY_VEHICLE" then
        return if a==me then rt.car~=nil else aboard~=nil or (b and mounting)
    elseif native=="PED::IS_PED_SITTING_IN_VEHICLE" then
        if b==bike then return false end
        return if a==me then rt.car==b and seated else aboard==b
    elseif native=="PED::GET_VEHICLE_PED_IS_USING" then return if a==me and seated then rt.car else aboard
    elseif native=="PED::IS_PED_GETTING_INTO_A_VEHICLE" then return a==actor and mounting
    elseif native=="VEHICLE::GET_VEHICLE_MAX_NUMBER_OF_PASSENGERS" then return rides[a].count
    elseif native=="VEHICLE::GET_VEHICLE_MODEL_NUMBER_OF_SEATS" then return if rides[bike].model==a then rides[bike].seats else rides[car].seats
    elseif native=="VEHICLE::IS_THIS_MODEL_A_BIKE" then return rides[bike].model==a
    elseif native=="VEHICLE::IS_THIS_MODEL_A_BICYCLE" then return blocked=="bicycle"
    elseif native=="VEHICLE::GET_PED_IN_VEHICLE_SEAT" or native=="VEHICLE::IS_VEHICLE_SEAT_FREE" then
        assert(b~=driverSeat and b>=0 and b<rides[a].seats-1,"queried invalid seat")
        if native=="VEHICLE::IS_VEHICLE_SEAT_FREE" then return blocked~="reserved" end
        if blocked=="unknown" then return nil end
        return rides[a][b] or zero
    elseif native=="TASK::TASK_ENTER_VEHICLE" or native=="PED::SET_PED_INTO_VEHICLE" then
        assert(a==actor and rt.car==b and seated and not mounting and not aboard and not injured)
        chosen=if native=="PED::SET_PED_INTO_VEHICLE" then c else d
        assert(chosen>=0 and chosen<rides[b].seats-1 and not rides[b][chosen] and not blocked,"unavailable passenger seat")
        if native=="PED::SET_PED_INTO_VEHICLE" then
            assert(sig=="h,h,i32->")
            warps+=1
        else
            assert(sig=="h,h,i32,i32,f32,i32->" and c>=5000 and e>0 and f==0)
            entries+=1
        end
    elseif native=="TASK::TASK_LEAVE_ANY_VEHICLE" then
        assert(a==actor and speed<2 and aboard and aboard~=rt.car and b==0 and c==0)
        exits+=1
    elseif native=="TASK::CLEAR_PED_TASKS" then assert(a==actor and not aboard) clears+=1
    elseif native:find("RESERVATION") or native:find("SHUFFLE") then error("unsafe seat mutation "..native)
    else return false end
end
local g=Bodyguard(C,S,w,rt,call,exists,function(h) return dead and h==actor end,
    function(h) return rt.x+(if h==actor then gap else 0),rt.y,rt.z end,
    {Director={new=function() return director end}},
    {guard=function(_,lost) if lost then killed+=1 end end,downed=function() return injured end},ignore,ignore,nil,{})
local function advance(t)
    for _=1,math.round(t*4) do
        w.t+=.25
        g.tick(.25)
        assert(g.active()==recruit.uid,"unexpected dismissal")
    end
end
assert(g.request(recruit))
advance(.5)
local original=actor
assert(rt.guard and followers==1 and serial==1)
-- Let the protagonist finish getting in. Preserve a story passenger even
-- when the free-seat check disagrees with the actual occupant.
rides[car][0]=otherPed
rt.car=car
advance(2)
assert(entries==0 and warps==0)
seated=true
rt.guard.guardFight=other
advance(1)
assert(entries==1 and chosen==1 and rt.guard.ride and not rt.guard.guardFight)
mounting=true
advance(8)
assert(entries==1 and warps==0)
mounting,aboard=false,car
advance(4)
assert(exits==0 and warps==0 and entries==1)
-- Switch vehicles at speed. Never eject a passenger or force a jump.
rt.car=bike
speed=13
advance(1)
assert(exits==0)
speed=0
advance(2)
assert(exits==1 and entries==1)
aboard=nil
advance(1)
assert(entries==2 and chosen==0)
aboard=bike
advance(1)
rt.car=nil
advance(1)
assert(exits==2)
aboard=nil
advance(1)
assert(not rt.guard.ride and followers>=4 and rides[car][0]==otherPed)
print("PASS passenger entry, occupied front seat, uninterrupted mounting, car-to-bike change, safe exit and buddy follow")

-- A one-seater cannot gain a passenger because the controller reported a
-- second seat. Reject unknown occupants, bicycles and AI reservations.
rt.car=bike
rides[bike].seats=1
gap=66
advance(4)
rides[bike].seats=2
for _,flag in ipairs({"unknown","reserved","bicycle"}) do blocked=flag advance(3) end
blocked=false
rides[bike][0]=otherPed
advance(3)
rides[bike][0]=nil
injured=true
advance(2)
assert(warps==0 and entries==2 and serial==1 and actor==original)
injured=false
advance(1)
assert(warps==1 and chosen==0)
gap,aboard=0,bike
advance(1)
rt.car=nil
advance(.5)
aboard=nil
advance(.5)
assert(not rt.guard.ride and actor==original)
print("PASS single-seat bike, reservations, full seats, unreadable occupants, injuries and long-distance same-ped recovery")

-- A passenger can take the seat while our recruit walks to the door.
gap,rt.car=7,car
advance(.5)
assert(entries==3 and chosen==1)
rides[car][1]=otherPed
advance(1.5)
assert(clears==1 and entries==4 and chosen==2)
advance(5)
assert(warps==1)
advance(1.25)
assert(warps==2 and chosen==2)
aboard=car
advance(1)
rt.car=nil
advance(1)
aboard=nil
advance(1)
rt.car=car
advance(.5)
rt.car=nil
advance(1)
assert(clears==2 and not rt.guard.ride)
print("PASS changed seat, blocked door timeout and canceled entry")

-- A lost query, full bike or brief streaming gap never authorizes a clone.
rt.car=bike
rides[bike][0]=otherPed
gap,hp=102,47
rt.guard.usedAid=true
advance(2)
invalid=true advance(3) invalid=false
unloaded=true advance(1) unloaded=false
advance(.5)
assert(serial==1 and retired==0 and rt.guard.h==original)
unloaded=true
advance(12)
assert(g.pending() and serial==1 and retired==1)
rt.car=nil
blocked="terrain"
advance(12)
assert(serial==1 and g.pending())
blocked=false
advance(5)
assert(serial==2 and not g.pending() and hp==47 and rt.guard.usedAid and rt.guard.identity==recruit)
dead=true
g.tick(.25)
assert(not g.active() and killed==1)
print("PASS confirmed streaming loss preserves assignment, health and first aid, uncertain reads and death never duplicate a guard")
