-- Synthetic handles and a small asynchronous director. No live save or VISE.
local Bodyguard=if ...=="packaged" then require("../release/Perpetuity/scripts/lib/inperpetuity_crew").bodyguard else require("../src/bodyguard")
local function handle(c) return string.rep(c,16) end
local zero,me,party,car,bike=handle("\0"),handle("p"),handle("g"),handle("c"),handle("b")
local skin="0xABC0000000123456"
local models={player="0x0000111111111111",car="0x0000222222222222",bike="0x0000333333333333"}
local C={player="Crew"}
local rt={me=me,x=0,y=0,z=1}
local first,second,third={uid=11,name="A",trust=1},{uid=12,name="B",trust=1},{uid=13,name="C",trust=1}
local w={t=0,jobs=0,crew={first,second,third}}
local function inert() end
local grudge={}
local S={crew={upgrades={issued=inert,damage=function() return 1 end},
    model=function() return skin end,dress=inert,guardAim=function() return 60 end,guardHealth=function() return 1 end,
    find=function(_,uid) for _,p in ipairs(w.crew) do if p.uid==uid then return p,0 end end end},
    news=inert,hostile=function(uid) return grudge[uid] end}
local world={[me]={model=models.player,player=true,group=party,rel=101,x=0},[car]={model=models.car},[bike]={model=models.bike}}
local transient,assigned,seenDeath
local calls,serial,pending,delay=0,0,0,1
local seats,open,close,glass={}, {}, {}, {}
local standing,sabotage=1.70,nil
local function exists(h) return world[h]~=nil and not world[h].missing end
local function dead(h) return world[h] and world[h].dead==true end
local function pos(h) return world[h].x,0,1 end
local function add(x)
    serial+=1
    local h=string.format("%016d",serial)
    world[h]={x=x or 2,hp=100,model=skin,rel=48,tries=0,clears=0,low=0,walk=0,group=zero}
    return h
end
local function director()
    local d={}
    function d:pending_count() return if self.cb then 1 else 0 end
    function d:spawn_async(opts,cb)
        assert(opts.model==skin and not self.cb and pending==0,"simultaneous pending claims")
        pending+=1 calls+=1
        self.cb,self.delay=cb,delay
    end
    function d:tick()
        self.delay-=1
        if self.delay>0 then return end
        self.h=add()
        pending-=1
        self.cb(self.h)
        self.cb=nil
    end
    function d:untrack(h) if self.h==h then self.h=nil end end
    function d:cleanup(mode)
        assert(mode=="delete")
        if self.h then world[self.h]=nil end
        if self.cb then pending-=1 end
    end
    return d
end
local NPC={Director={new=director}}
local people={
    memory={aid=inert,escort=inert},
    guard=function(a,lost)
        if lost then seenDeath=a.identity.uid
        elseif transient and transient.h==a.h then transient=nil end
    end,
    recallReserve=function(uid) return transient and transient.identity.uid==uid and transient or nil end,
    detach=function(a) transient=a end,
    downed=function(h) return world[h].down end
}
S.stillHere=function(uid,ignore)
    return assigned==uid or transient and transient.identity.uid==uid and transient~=ignore
end
local profile
local function call(k,sig,h,b,c,d,e,f)
    if profile then
        if k=="PED::GET_CLOSEST_PED" then profile.near+=1 return profile.blocked end
        if k=="VEHICLE::GET_VEHICLE_MAX_NUMBER_OF_PASSENGERS" then profile.capacity+=1 end
    end
    local p=world[h]
    if k=="ENTITY::DOES_ENTITY_EXIST" then return exists(h)
    elseif k=="ENTITY::GET_ENTITY_MODEL" then return if p and not p.unreadable then p.model else nil
    elseif k=="ENTITY::GET_ENTITY_HEALTH" then return p.hp or 100
    elseif k=="ENTITY::SET_ENTITY_HEALTH" then assert(not p.player) p.hp=b
    elseif k=="ENTITY::GET_LAST_ENTITY_TO_DAMAGE_ENTITY" then return p.hurtBy or zero
    elseif k=="ENTITY::HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY" then return p.hurtBy==b
    elseif k=="ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY" then return true
    elseif k=="ENTITY::GET_ENTITY_SPEED" then return 0
    elseif k=="ENTITY::SET_ENTITY_COORDS_NO_OFFSET" then p.x=b p.hops=(p.hops or 0)+1
    elseif k=="MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD" then
        buffer.writef32(d,0,.1) buffer.writef32(e,8,1) return true
    elseif k=="VEHICLE::GET_CLOSEST_VEHICLE" then return zero
    elseif k=="INTERIOR::GET_INTERIOR_AT_COORDS" then return 0
    elseif k=="STREAMING::HAS_MODEL_LOADED" then return true
    elseif k=="PED::IS_PED_A_PLAYER" then return p.player==true
    elseif k=="PED::_HAS_BUDDY_GROUP" then return p.foreign==true or p.link~=nil
    elseif k=="PED::_ARE_BOTH_PEDS_IN_SAME_BUDDY_GROUP" then return world[b].link==h
    elseif k=="PED::_BUDDY_ADD_PED" then
        assert(p.player and not world[b].player)
        world[b].link=h
    elseif k=="PED::_BUDDY_REMOVE_PED" then
        assert(p.player and not world[b].player and (not world[b].link or world[b].link==h),"wrong buddy owner")
        world[b].link=nil
    elseif k=="PED::_GET_BLOCKING_OF_NON_TEMPORARY_EVENTS" then return if p.noBlockRead then nil else p.block==true
    elseif k=="ENTITY::IS_ENTITY_A_MISSION_ENTITY" then return p.mission==true
    elseif k=="PED::SET_PED_RELATIONSHIP_GROUP_DEFAULT_HASH" then p.defaultRel=b
    elseif k=="ENTITY::GET_ENTITY_CAN_BE_DAMAGED" then return p.damage~=false
    elseif k=="ENTITY::SET_ENTITY_CAN_BE_DAMAGED" then assert(not p.player and sig=="h,b->") p.damage=b p.writes=(p.writes or 0)+1
    elseif k=="PED::GET_PED_ACCURACY" then return p.accuracy
    elseif k=="PED::SET_PED_ACCURACY" then assert(not p.player) p.accuracy=b
    elseif k=="PED::SET_PED_CONFIG_FLAG" then p.config=true
    elseif k=="WEAPON::_SET_PED_INFINITE_AMMO_ALL" then assert(not p.player) p.freeAmmo=b
    elseif k=="WEAPON::_SET_PED_INFINITE_AMMO_CLIP" then assert(not p.player) p.clip=b
    elseif k=="PED::_SET_ROBBERY_IGNORES_PED" then p.robbery=b
    elseif k=="PED::GET_PED_GROUP_INDEX" then return p.group
    elseif k=="PED::IS_PED_GROUP_MEMBER" then return p.group==b and b~=zero
    elseif k=="PED::SET_PED_AS_GROUP_MEMBER" then assert(b==party and not p.player) p.group=b
    elseif k=="PED::REMOVE_PED_FROM_GROUP" then assert(not p.player) p.group=zero
    elseif k=="PED::DOES_GROUP_EXIST" then return h==party
    elseif k=="PED::GET_PED_RELATIONSHIP_GROUP_HASH" then return p.rel
    elseif k=="PED::SET_PED_RELATIONSHIP_GROUP_HASH" then
        assert(not p.player)
        p.rel=b p.tags=(p.tags or 0)+1
        if sabotage==h then p.hurtBy=rt.me end
    elseif k=="PED::IS_PED_DOING_DRIVEBY" then return p.driveby==true
    elseif k=="TASK::CLEAR_PED_SECONDARY_TASK" then
        assert(not p.player)
        p.driveby=nil
        p.secondary=(p.secondary or 0)+1
    elseif k=="PED::IS_PED_IN_COMBAT" then return p.fight~=nil and (b==p.fight or b==zero)
    elseif k=="PED::GET_CURRENT_TARGET_FOR_PED" then return p.fight or zero
    elseif k=="PED::GET_PED_BONE_INDEX" then return 42
    elseif k=="PED::GET_PED_BONE_COORDS" then return 0,0,if b==0x34C53E77 then standing else 0
    elseif k=="PED::GET_PED_MAX_HEALTH" then return 100
    elseif k=="PED::IS_PED_INCAPACITATED" then return p.down==true
    elseif k=="PED::REVIVE_INJURED_PED" then assert(p.down) p.down=false p.tries+=1
    elseif k=="PED::_SET_ENABLE_BUDDY_MODE" then p.buddy=b
    elseif k=="PED::SET_PED_CAN_TELEPORT_TO_GROUP_LEADER" then p.tele=c
    elseif k=="PED::SET_PED_COMBAT_ATTRIBUTES" then p.attributes=p.attributes or {} p.attributes[b]=c
    elseif k=="PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS" then p.block=b
    elseif k=="PED::IS_PED_IN_ANY_VEHICLE" then return (p.player and rt.car~=nil) or p.car~=nil
    elseif k=="PED::IS_PED_SITTING_IN_VEHICLE" then return (p.player and rt.car==b) or p.car==b
    elseif k=="VEHICLE::GET_VEHICLE_MAX_NUMBER_OF_PASSENGERS" then return if h==bike then 1 else 3
    elseif k=="VEHICLE::GET_VEHICLE_MODEL_NUMBER_OF_SEATS" then return if h==models.bike then 2 else 4
    elseif k=="VEHICLE::IS_THIS_MODEL_A_BIKE" then return h==models.bike
    elseif k=="VEHICLE::IS_THIS_MODEL_A_CAR" then return h==models.car
    elseif k=="VEHICLE::IS_VEHICLE_SEAT_FREE" then return true
    elseif k=="VEHICLE::GET_PED_IN_VEHICLE_SEAT" then
        assert(b>=0 and b<=(if h==bike then 0 else 2))
        return seats[b] or zero
    elseif k=="VEHICLE::IS_VEHICLE_WINDOW_INTACT" then return glass[b]~=false
    elseif k=="VEHICLE::ROLL_DOWN_WINDOW" or k=="VEHICLE::ROLL_UP_WINDOW" then
        assert(h==car and b>0 and b<=3,"controlled the wrong window")
        local counter=if k=="VEHICLE::ROLL_DOWN_WINDOW" then open else close
        counter[b]=(counter[b] or 0)+1
    elseif k=="TASK::TASK_ENTER_VEHICLE" then
        assert(f==0 and d>=0 and not seats[d] and b==rt.car and not p.player)
        p.enter=d
    elseif k=="PED::SET_PED_INTO_VEHICLE" then assert(c>=0 and b==rt.car) p.enter=c
    elseif k=="TASK::TASK_LEAVE_ANY_VEHICLE" then p.car=nil
    elseif k=="TASK::TASK_STAND_STILL" then p.stops=(p.stops or 0)+1
    elseif k=="TASK::CLEAR_PED_TASKS" then p.clears+=1 p.fight=nil
    elseif k=="TASK::TASK_SET_CROUCH_MOVEMENT" then p.low+=if b then 1 else -1
    elseif k=="TASK::TASK_FOLLOW_TO_OFFSET_OF_ENTITY" or k=="TASK::TASK_GO_TO_ENTITY" then
        assert(not p.player and b==rt.me) p.walk+=1
    elseif k=="VEHICLE::SET_VEHICLE_ENGINE_ON" then error("tampered with the player's vehicle")
    end
    return false
end
local g=Bodyguard(C,S,w,rt,call,exists,dead,pos,NPC,people,inert,inert,nil,{})
S.guard=g
local function tick(n)
    for _=1,n or 1 do
        w.t+=.25 g.tick(.25)
        assert(rt.guard==rt.guards[1] and #rt.guards<=2)
        if #rt.guards==2 then assert(rt.guards[1].h~=rt.guards[2].h) end
    end
end
local function actor(p) return assert(g.actor(p.uid)) end
local boost={sbGod=true,sbAmmo=true,sbAim=true}
w.options=boost
-- Equal models, independent asynchronous calls, first guard down. No cross-aid.
delay=3
assert(g.request(first))
tick(3)
local a=actor(first)
local u=world[a.h]
assert(u.damage==false and u.accuracy==100 and u.freeAmmo and u.clip)
w.options={} tick()
assert(u.damage and u.accuracy==60 and not u.freeAmmo and not u.clip)
first.guardReturn=true
u.down,u.hp=true,23
tick()
assert(not first.guardReturn and g.condition(first.uid)=="down")
second.trait="Resourceful"
assert(g.request(second) and g.pending(second.uid) and g.polling())
assert(not g.request(third) and g.count()==2 and #g.ids()==2)
assert(not g.request(second,true))
tick(3)
local b=actor(second)
local v=world[b.h]
assert(not g.pending() and #rt.guards==2 and a.ID==first.uid and b.ID==second.uid)
assert(not g.condition(second.uid) and g.active(second.uid)==second.uid and not g.active(third.uid))
assert(not g.request(first,false) and not g.request(second,true))
u.unreadable=true
assert(not g.request(first) and not g.request(first,true) and actor(first)==a)
u.unreadable=nil
assert(g.request(first,true) and not g.request(first,true))
assert(not g.request(first) and g.condition(first.uid)=="treating","cannot dismiss during aid")
tick()
assert(u.tries==1 and u.hp==50 and v.tries==0 and v.hp==100 and not g.condition(first.uid))
u.down=true tick()
assert(g.condition(first.uid)=="spent" and not g.command(first.uid,"wait"))
assert(not g.request(first,true) and not g.request(first,false) and u.tries==1)
u.missing=true
assert(not g.request(first) and not g.request(first,true) and g.active(first.uid))
u.missing=nil
u.down=false tick()
w.options=boost g.assists()
assert(u.damage==false and v.damage==false and u.freeAmmo and v.freeAmmo and u.clip and v.clip)
assert(u.accuracy==100 and v.accuracy==100 and u.hp==50 and v.hp==100)
local writes=u.writes tick(4) assert(u.writes==writes,"no redundant native writes")
w.options={} g.assists()
assert(u.damage and v.damage and u.accuracy==60 and v.accuracy==60)
assert(not u.freeAmmo and v.freeAmmo and not u.clip and v.clip,"Resourceful perk survives reset")
print("PASS two active guards, immediate join, independent health, ammo, aim and reversal")
w.jobs+=1 g.onContract() g.onContract()
assert(first.trust==2 and second.trust==2,"each nearby healthy guard earns Trust once")
print("PASS second call while first needs aid, shared cap, independent first aid, Trust and duty flags")

-- A tag change without harm is recoverable. Real player damage is not.
local function salon(rel)
    world[rt.me].rel=rel
    u.fight,v.fight=rt.me,rt.me
    tick(5)
end
grudge[second.uid]=true
local savedTags=v.tags
salon(202)
assert(u.rel==202 and u.clears==1 and u.hp==50 and v.rel==101 and v.clears==0 and v.tags==savedTags)
grudge[second.uid]=nil
v.hurtBy=me
salon(303)
assert(u.rel==303 and v.rel==101 and v.clears==0 and v.tags==savedTags)
local old=rt.me
local replacement=handle("r")
world[replacement]={player=true,group=party,model="0x8999",x=0,rel=404}
assert(not g.rebind(replacement) and actor(first)==a)
world[replacement].model=models.player
world[replacement].player=false
assert(not g.rebind(replacement),"replacement must be a controlled player")
world[replacement].player=true
assert(not g.rebind(a.h))
assert(g.rebind(replacement))
rt.me=replacement
u.fight,v.fight=replacement,replacement
tick(5)
assert(v.fight==replacement and v.tags==savedTags and u.rel==404 and not u.fight)
v.x=75 tick(14)
assert(v.fight==replacement and not v.hops,"hostile guard was recalled after player replacement")
assert(not g.command(second.uid,"wait") and not g.request(second))
assert(not g.request({uid=first.uid,name="stale"}))
assert(u.hp==50 and a.usedAid and actor(first)==a and calls==2)
sabotage=a.h
local cleared=u.clears
salon(505)
assert(u.fight==rt.me and u.clears==cleared,"ignored harm between affinity and cleanup")
sabotage=nil
u.fight,v.fight=nil,nil
first.guardReturn=true
assert(g.request(first))
assert(rt.guard==b and not first.guardReturn and #rt.guards==1 and not world[a.h] and world[b.h])
assert(g.request(second))
assert(g.count()==0 and not g.rebind(old))
print("PASS salon tag and player changes preserve identity, health, aid, player damage and hostility")

-- Two simultaneous pending directors must never claim the same arrival.
assert(g.request(first) and g.request(second))
tick(2)
assert(pending==1 and g.pending(first.uid) and g.pending(second.uid))
tick(5)
a,b=actor(first),actor(second)
u,v=world[a.h],world[b.h]
assert(u.attributes[19]==false and u.attributes[115]==false and u.attributes[116]==false)
tick(2)
standing=1.04
u.x,v.x=6,-6
tick(6)
assert(u.low>0 and v.low>0 and u.walk>0 and v.walk>0 and a.sneak and b.sneak)
assert(g.command(first.uid,"wait") and a.waiting and not a.sneak and not u.tele and not u.buddy)
local walked=u.walk
u.x=71
tick(18)
standing=1.69
tick(15)
assert(u.walk==walked and not u.hops and not u.buddy and u.stops and a.waiting and not b.sneak)
assert(g.command(first.uid,"follow") and u.buddy and u.tele)
tick(14)
assert(u.hops==1 and not a.waiting)
assert(g.command(second.uid,"defensive") and b.defensive and not a.defensive)
v.fight=handle("x")
tick(4)
assert(not v.fight and v.buddy,"defensive mode left native attacks running")
v.fight=handle("x") b.guardFight=v.fight b.strictFight=v.fight b.intercept={h=v.fight} v.buddy=false
tick(4)
assert(v.fight and b.guardFight==v.fight and not v.buddy,"strict orders canceled a confirmed threat")
assert(g.command(second.uid,"hold") and b.holdFire and not b.guardFight and not b.intercept and not v.fight)
assert(v.buddy and not b.strictFight and v.block and not a.holdFire and g.command(second.uid,"hold") and b.defensive)
print("PASS concurrent calls, Wait cancels sneak recovery, Follow catches up, per-guard hold and defensive commands")

-- Neither a seat reservation nor a lowered window belongs to the other actor.
rt.car=car
tick(2)
assert(u.enter==0 and v.enter==1,"pending passenger seats overlapped")
u.car,v.car=car,car
seats[0],seats[1]=a.h,b.h
tick(2)
assert(a.ride.seat==0 and b.ride.seat==1 and a.ride.aboard and b.ride.aboard)
assert(g.window(first.uid)==false and g.window(second.uid)==false)
glass[2]=false
assert(not g.command(second.uid,"window") and not open[2])
glass[2]=true
assert(g.command(first.uid,"window") and g.window(first.uid))
b.passengerTarget=handle("t")
v.driveby=true
tick(4)
assert(v.driveby,"passenger suppressor canceled a confirmed target")
assert(open[1]==1 and open[2]==1 and g.window(second.uid))
assert(g.command(second.uid,"window") and close[2]==1 and not close[1])
tick(10)
assert(open[2]==1 and g.window(first.uid),"manually raised window reopened or manual setting expired")
b.passengerTarget=nil tick()
b.passengerTarget=handle("s") tick()
assert(open[2]==2 and g.command(second.uid,"hold") and close[2]==2)
v.driveby=true
tick(5)
assert(not v.driveby and v.secondary and v.secondary>=2,"independent drive-by survived hold")
assert(g.command(second.uid,"hold"))
assert(g.request(first) and close[1]==1 and not world[a.h])
seats[0]=nil
assert(g.command(second.uid,"window"))
rt.car=nil tick()
assert(close[2]==3,"exit did not restore the passenger window")
tick(3)
assert(g.request(second))
table.clear(seats)
print("PASS passenger seat coordination, verified windows, manual overrides and cleanup on hold, dismissal and exit")

-- A bike has one pillion. Release the reservation as soon as its guard leaves.
delay=1
assert(g.request(first) and g.request(second))
tick(3)
a,b=actor(first),actor(second)
u,v=world[a.h],world[b.h]
rt.car=bike
tick(5)
assert(u.enter==0 and not v.enter)
u.car=bike seats[0]=a.h
tick(3)
assert(g.window(first.uid)==nil and not g.command(first.uid,"window"))
assert(g.request(first))
seats[0]=nil
tick(4)
assert(v.enter==0)
rt.car=car tick(5)
v.car=car seats[0]=b.h tick(2)
assert(g.command(second.uid,"window"))
v.dead=true tick()
assert(close[1]==2 and seenDeath==second.uid and not g.active() and world[b.h])
table.clear(seats) rt.car=nil
print("PASS one bike passenger, no bike windows, death records and passenger cleanup")

-- A visible reserve can be reused at any distance. Don't replace, delete or
-- re-arm an ambient person. A posted hire, guest or unreadable ped stays put.
local person=add(70)
local h=world[person]
h.hp=54 h.defaultRel=84 h.accuracy=37 third.trait="Resourceful"
transient={h=person,model=skin,identity=third,crewSite=0,owner="Crew"}
local original=transient
local before=calls
assigned=third.uid
assert(not g.request(third))
assigned=nil
h.group=handle("y")
assert(not g.request(third))
h.group=zero
h.foreign=true
assert(not g.request(third))
h.foreign=false
h.noBlockRead=true
assert(not g.request(third))
h.noBlockRead=nil h.block=true
assert(not g.request(third))
h.block=false h.mission=true
assert(not g.request(third))
h.mission=false
assert(g.request(third))
h.mission=true tick()
assert(not g.active() and transient==original and h.rel==48 and not h.buddy)
h.mission=false
assert(g.request(third))
assert(g.request(third))
assert(h.rel==48 and not h.buddy,"canceled before adoption")
assert(g.request(third))
tick(12)
assert(not transient and actor(third).h==person and calls==before and h.hp==54 and h.hops==1)
w.options=boost tick()
assert(h.accuracy==100 and h.damage==false and h.freeAmmo and h.clip,"borrowed guards without a native perk also get the assist")
assert(h.link==rt.me and h.buddy and not h.block)
assert(g.command(third.uid,"wait") and not h.buddy and h.block)
assert(g.command(third.uid,"hold") and h.block)
assert(g.command(third.uid,"follow") and h.block and h.buddy)
assert(g.request(third) and not h.link and not h.block)
assert(h.damage and h.accuracy==37 and not h.freeAmmo,"restore borrowed hire on dismissal")
w.options={}
assert(world[person]==h and transient==original and h.group==zero and calls==before)
assert(h.rel==48 and h.defaultRel==84 and not h.buddy and not h.block and not h.config and not h.robbery)
assert(h.hp==54 and h.accuracy==37 and not h.attributes and not h.freeAmmo,"borrowed actors keep native stats")
-- A player replacement can race a dismissal before the next actor update.
assert(g.request(third)) tick()
assert(h.link==rt.me and g.rebind(old))
rt.me=old
assert(g.request(third) and not h.link and not h.buddy and h.rel==48)
assert(g.request(third)) tick()
h.block=true h.rel=81
assert(g.request(third) and h.block and h.rel==81,"changed another script's blocking or relationship")
h.block=false h.rel=48
assert(g.request(third)) tick()
h.link=handle("z") h.block=true h.rel=82
assert(not g.command(third.uid,"hold") and not g.request(third))
tick()
assert(not g.active() and transient==original and h.rel==82 and h.block and h.buddy and h.link==handle("z"))
h.link=nil h.buddy=false h.block=false h.rel=48
assert(g.request(third))
tick()
local borrowed=actor(third)
assert(borrowed.h==person and h.buddy)
h.mission=true
h.buddy=false
h.rel=90
local beforeTags=h.tags
assert(not g.command(third.uid,"wait") and not g.request(third))
tick()
assert(not g.active() and world[person]==h and transient==original and h.rel==90 and h.tags==beforeTags)
h.mission=false
print("PASS live reserve reuse, posted hire and foreign party exclusions, same-ped recall and mission handoff")

-- Cancel an accepted spawn. A second tap or duplicate cannot create a second
-- director during cleanup. A wait until drained must be short and bounded.
delay=4
assert(g.request(first)) tick()
assert(g.request(first))
assert(not g.request(first))
tick(4)
assert(not g.active() and pending==0)
assert(g.request(second)) tick(4)
second.guardReturn=true
g.clear()
assert(not g.active() and second.guardReturn and not rt.guard and #rt.guards==0)
print("PASS pending cancellation, duplicate protection and clean load with return preference preserved")

-- Only the stance of a successfully assigned returning guard survives.
second.guardStance=3
assert(g.request(second))
tick(5)
b=actor(second)
assert(b.holdFire and b.defensive and not b.waiting and not b.ride and world[b.h].block)
assert(g.command(second.uid,"hold") and second.guardStance==2 and rt.dirtyAt==w.t)
assert(g.command(second.uid,"defensive") and second.guardStance==0 and not world[b.h].block)
assert(g.command(second.uid,"hold") and second.guardStance==1)
v=world[b.h] v.down=true tick()
assert(not second.guardReturn and not second.guardStance and not g.request(second))
v.down=false tick()
assert(g.request(second) and not second.guardReturn)
first.guardReturn=true first.guardStance=3
assert(g.request(first)) tick()
assert(g.request(first) and not first.guardReturn and not first.guardStance)
tick(5)
assert(not g.pending())
print("PASS persisted stance, independent load flags, cancellation and incapacity retirement")

-- A hostile contact cannot be recalled from cold storage, kept on duty
-- by a pending call, or become a duplicate by reloading a stored stance.
grudge[second.uid]=true
local oldCalls=calls
assert(not g.request(second) and calls==oldCalls and g.count()==0)
grudge[second.uid]=nil
delay=4
second.guardReturn=true second.guardStance=3
assert(g.request(second)) tick()
assert(pending==1)
grudge[second.uid]=true
tick(5)
assert(not g.active() and pending==0 and not second.guardReturn and not second.guardStance)
grudge[second.uid]=nil
second.guardStance=3
assert(g.request(second)) tick(4)
b=actor(second)
assert(not b.holdFire and not b.defensive and g.request(second))
assert(not second.guardStance)
second.guardReturn=true second.guardStance=17
assert(g.request(second)) tick(4)
b=actor(second)
assert(not b.holdFire and not b.defensive and g.request(second))
print("PASS real grudge before and during call blocks deployment; stale and invalid stance ignored")

-- A recycled handle with a different model cannot inherit an old task or
-- a late request to raise a window in an unrelated replacement vehicle.
delay=1
assert(g.request(first)) tick()
a=actor(first) u=world[a.h]
rt.car=car
u.car=car seats[0]=a.h
tick(2)
assert(g.command(first.uid,"window"))
local previous=close[1]
world[car].model="0x0000999999999999"
u.model="0xffffffffffffffff"
tick()
assert(world[a.h] and not g.active() and close[1]==previous)
rt.car=nil
world[car].model=models.car
table.clear(seats)
print("PASS no stale window or cleanup mutation after actor and car handle reuse")

-- Two far guards must not combine ten full collision sweeps in one update.
-- Never use a stale position. Once nearby foot traffic clears, both join.
do
    assert(g.request(first) and g.request(second))
    tick(3)
    local x,y=actor(first),actor(second)
    local l,r=world[x.h],world[y.h]
    l.x,r.x=70,-70
    profile={blocked=true,near=0,capacity=0}
    local rounds=0
    for _=1,30 do
        profile.near=0
        tick()
        if profile.near>0 then
            assert(profile.near==5,"combined or truncated guard placement probes")
            rounds+=1
        end
    end
    assert(rounds>=8 and not l.hops and not r.hops,"guard skipped a retry or moved through traffic")
    profile.blocked=false
    tick(6)
    assert(l.hops==1 and r.hops==1,"one guard lost the recall slot")
    rt.car=car
    tick(2)
    l.car,r.car=car,car
    seats[0],seats[1]=x.h,y.h
    tick(2)
    profile.capacity=0
    tick(12)
    assert(profile.capacity==0,"rescanned all passenger seats for stable riders")
    seats[0],seats[1]=y.h,x.h
    tick(5)
    assert(profile.capacity>=2 and x.ride.seat==1 and y.ride.seat==0,"did not verify a passenger seat swap")
    profile=nil
    g.clear()
end
print("PASS staggered blocked recalls, fresh placements, stable seat and passenger swaps")
