-- Standalone injectable-host checks for all curated vehicle plans. Geometry,
-- traffic, native seating and movement are simulated, never live observations.
local vehicles=require("../src/huntvehicles")
local plans=require("../src/huntplans")
local venues=require("../src/venues")
local parking=require("../src/driveby").parking
local zero=string.rep("\0",16)
local auto="TASK::TASK_VEHICLE_DRIVE_TO_COORD"
local boat="TASK::TASK_BOAT_MISSION"
local heli="TASK::TASK_HELI_MISSION"
local function fixture(i,opts)
    local o=opts or {}
    local h=table.clone(venues[i])
    h.index=i
    local plan=plans[i]
    local wet=plan.mode=="boat" or plan.mode=="airboat"
    local air=plan.mode=="heli"
    local s={offers=0,seated=0,orders=0,queries=0,exits=0,deleted=0,released=0,dropped=0,opened=0,closed=0}
    local bank={}
    local actor={}
    local lead=string.rep("L",16)
    local myCar=string.rep("C",16)
    local foreign=string.rep("F",16)
    local neighbor=string.rep("Z",16)
    local rt={x=h.x+128,y=h.y+63,z=h.z,me=string.rep("P",16)}
    local g={hunt=h,actors=actor,lead=lead,ready=true,anchor=h}
    for slot=0,(o.guards or plan.guards) do
        local id=if slot==0 then lead else string.rep(tostring(slot),16)
        local model="test"..slot
        local p=plan.route[1]
        bank[id]={x=h.x+p[1]+7+slot*2,y=h.y+p[2]-2,z=h.z,model=model}
        table.insert(actor,{slot=slot,h=id,model=model,p=bank[id]})
    end
    local count=o.seats or (if plan.mode=="bike" then 2 elseif plan.mode=="airboat" then 1 else 4)
    local c={rt=rt,parking=parking,vise={native={resolve=function(key)
        if key~=o.missing then return key end
        return nil
    end}}}
    c.log=function(message) s.reason=message end
    c.exists=function(id) return bank[id]~=nil end
    c.dead=function(id) return bank[id].dead==true end
    c.pos=function(id)
        local p=bank[id]
        if p then return p.x,p.y,p.z end
        return nil
    end
    local seats={}
    local function addCar(id,p)
        bank[id]={x=p.x,y=p.y,z=p.z,heading=p.heading,model=p.model,speed=0,isCar=true}
    end
    local cars={}
    local function avail(id)
        for _,who in pairs(seats) do if who==id then return true end end
        return false
    end
    local function call(name,sig,...)
        local a,b,z,e,f=...
        if name=="MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD" then
            s.queries+=1
            buffer.writef32(e,0,if wet and not o.shallow then h.z-3 else h.z)
            buffer.writef32(f,8,if o.steep then .5 else 1)
            return not o.noGround
        elseif name=="WATER::GET_WATER_HEIGHT_NO_WAVES" then
            if wet and not o.dry then
                assert(buffer.len(e)>=16)
                buffer.writef32(e,0,h.z-1)
                return true
            end
            return false
        elseif name=="PATH::IS_POINT_ON_ROAD" then return not air and not wet and not o.noRoad
        elseif name=="VEHICLE::GET_CLOSEST_VEHICLE" then return if o.busy then foreign else zero
        elseif name=="CAMERA::IS_SPHERE_VISIBLE" then return o.onScreen==true
        elseif name=="PED::GET_CLOSEST_PED" then return o.crowd==true
        elseif name=="INTERIOR::GET_INTERIOR_AT_COORDS" then return if o.indoors then 7 else 0
        elseif name=="STREAMING::REQUEST_MODEL" then s.model=a
        elseif name=="STREAMING::HAS_MODEL_LOADED" then return not o.unloaded
        elseif name=="STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED" then s.dropped+=1
        elseif name=="VEHICLE::GET_VEHICLE_MODEL_NUMBER_OF_SEATS" then return count
        elseif name:find("IS_THIS_MODEL_A_",1,true) then return not o.wrongClass
        elseif name=="ITEMSETS::CREATE_ITEMSET" then
            s.opened+=1
            return 17
        elseif name=="ITEMSETS::DESTROY_ITEMSET" then s.closed+=1
        elseif name=="ENTITY::_GET_ENTITIES_NEAR_POINT" then
            cars={}
            if o.existing and not bank[neighbor] then
                local p=g.ride.start
                addCar(neighbor,{x=p.x,y=p.y,z=p.z,heading=g.ride.heading,model=s.model})
            end
            for id,q in pairs(bank) do if q.isCar then table.insert(cars,id) end end
            return #cars
        elseif name=="ITEMSETS::GET_ITEMSET_SIZE" then return if o.badSet then -1 else #cars
        elseif name=="ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET" then return a+1
        elseif name=="MISC::_GET_VEHICLE_FROM_INDEXED_ITEM" then return cars[a]
        elseif name=="VISE::_CREATE_VEHICLE" then
            s.offers+=1
            if o.denied then return -1 end
            if o.retry and s.offers<3 then return 0 end
            s.spawn=function()
                local q={x=b,y=z,z=e,heading=f,model=a}
                addCar(myCar,q)
                if o.ambiguous then addCar(foreign,q) end
                if o.occupied then seats[-1]=rt.me end
            end
            if not o.delayed then s.spawn() end
            return 1
        elseif name=="ENTITY::GET_ENTITY_MODEL" then return bank[a].model
        elseif name=="ENTITY::GET_ENTITY_HEADING" then return bank[a].heading
        elseif name=="ENTITY::GET_ENTITY_SPEED" then return bank[a].speed
        elseif name=="VEHICLE::GET_VEHICLE_MAX_NUMBER_OF_PASSENGERS" then return count-1
        elseif name=="VEHICLE::GET_PED_IN_VEHICLE_SEAT" then return seats[b] or zero
        elseif name=="VEHICLE::IS_VEHICLE_SEAT_FREE" then return not seats[b]
        elseif name=="PED::IS_PED_A_PLAYER" then return rt.me==a
        elseif name=="PED::IS_PED_IN_ANY_VEHICLE" then return avail(a)
        elseif name=="PED::IS_PED_INCAPACITATED" then return false
        elseif name=="ENTITY::IS_ENTITY_ON_SCREEN" then return o.visible==true
        elseif name=="ENTITY::SET_ENTITY_AS_MISSION_ENTITY" then assert(a==myCar,"claimed ambient car")
        elseif name=="ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED" then
            assert(buffer.readstring(a,0,16)==myCar,"released ambient car")
            s.released+=1
        elseif name=="ENTITY::DELETE_ENTITY" then
            assert(buffer.readstring(a,0,16)==myCar and not next(seats),"deleted occupied or foreign car")
            bank[myCar]=nil
            s.deleted+=1
        elseif name=="PED::SET_PED_INTO_VEHICLE" or name=="TASK::TASK_ENTER_VEHICLE" then
            assert(a~=rt.me and b==myCar)
            local seat=if name=="TASK::TASK_ENTER_VEHICLE" then e else z
            if name=="TASK::TASK_ENTER_VEHICLE" then s.natural=true end
            assert(seats[seat]==nil and seat<count-1)
            if not o.noSeat and (not o.missGuard or seat==-1) then
                seats[seat]=a
                s.seated+=1
            end
        elseif name=="TASK::TASK_GO_TO_COORD_ANY_MEANS" then
            assert(a~=lead)
            s.shore=true
        elseif name=="VEHICLE::SET_HELI_BLADES_FULL_SPEED" then s.blades=true
        elseif name=="VEHICLE::SET_BOAT_ANCHOR" then
            assert(b==false)
            s.anchor=true
        elseif name=="TASK::TASK_LEAVE_ANY_VEHICLE" then
            assert(not bank[a].dead and a~=rt.me)
            s.exits+=1
        elseif name==auto or name==boat or name==heli then
            assert(a==lead and b==myCar and seats[-1]==lead and s.seated==(if o.missGuard then 1 else #actor))
            assert(name==(if air then heli elseif wet then boat else auto))
            local args={...}
            if air then
                assert(sig=="h,h,h,h,v3,i32,f32,f32,f32,i32,f32,i32,v3,v3->" and #args==20 and s.blades and args[7]>h.z+30)
            elseif wet then assert(sig=="h,h,h,h,v3,i32,f32,u32,f32,i32->" and #args==12 and s.anchor)
            else assert(sig=="h,h,v3,f32,i32,u64,i32,f32,f32->" and #args==11 and args[8]==s.model) end
            local idx=if name==auto then 3 else 5
            s.goal={x=args[idx],y=args[idx+1],z=args[idx+2]}
            assert((s.goal.x-h.x)^2+(s.goal.y-h.y)^2<h.radius^2)
            s.orders+=1
        end
        return nil
    end
    c.call=call
    local d=vehicles(c)
    local function tick(count)
        for n=1,count do
            d.sweep(.1)
            if not d.tick(g,plan,.1) then break end
        end
    end
    local function step()
        local car=bank[myCar]
        car.x,car.y,car.z=s.goal.x,s.goal.y,s.goal.z
        tick(4)
    end
    local function clear()
        table.clear(seats)
        d.clear(g)
        for _=1,40 do d.sweep(.1) end
        assert(s.opened==s.closed)
    end
    s.d,s.g,s.rt,s.bank,s.tick,s.step,s.clear,s.seats,s.car=d,g,rt,bank,tick,step,clear,seats,myCar
    return s
end
local n=0
local models={}
for i,plan in ipairs(plans) do
    if plan.route then
        local s=fixture(i,{existing=true})
        s.tick(18)
        assert(s.g.riding and s.g.seated and s.g.rideLeg==0 and s.orders==1,"No trip "..i.." "..tostring(s.reason))
        for j=1,8 do
            s.step()
            assert(s.g.rideLeg==j and s.orders==j+1)
        end
        models[i]=s.model
        s.clear()
        assert(s.deleted==1 and s.dropped==1 and not s.g.ride)
        n+=1
    end
end
assert(n==13 and models[9]~=models[37] and models[44]=="0x10880FEC5B245C35") -- vise-validate: model-hash
print("PASS",n,"vehicle plans, two laps or shuttles, seat order, departure, identity, class and signature")
for _,t in ipairs({
    {9,{noRoad=true}},{9,{seats=1,guards=1}},{9,{guards=2}},{44,{shallow=true}},{13,{dry=true}},{38,{steep=true}},
    {48,{indoors=true}},{48,{noGround=true}},{37,{noSeat=true}},{37,{occupied=true}},{37,{denied=true}},
    {2,{badSet=true}},{2,{busy=true}},{4,{missing=auto}},{13,{missing=boat}},{38,{missing=heli}},
    {13,{ambiguous=true}},{13,{unloaded=true}},{38,{wrongClass=true}},{38,{crowd=true}}
}) do
    local s=fixture(t[1],t[2])
    s.tick(180)
    assert(s.g.rideFallback and not s.g.riding and not s.g.seated and s.orders==0,"no fallback "..t[1].." "..tostring(next(t[2])))
    s.clear()
    assert(s.offers<=1 and s.dropped<=1)
    if t[2].ambiguous or t[2].occupied then assert(s.deleted==0 and s.released==0) end
end
print("PASS blocked terrain, missing APIs, failed models, cancelled boarding, occupancy conflicts and ambiguous matches")
do
    local s=fixture(9,{visible=true,retry=true})
    s.rt.x+=400
    s.tick(50)
    assert(s.queries==0 and s.orders==0)
    s.rt.x-=400
    s.tick(18)
    assert(s.offers==3 and s.orders==1 and s.natural)
    s.bank[s.car].speed=6
    s.g.world={t=1}
    s.d.interrupt(s.g)
    assert(s.exits==0)
    s.bank[s.car].speed=0
    s.g.world.t=2
    s.d.interrupt(s.g)
    s.g.world.t=3
    s.d.interrupt(s.g)
    assert(s.exits==1)
    s.clear()
end
do
    local s=fixture(13,{missGuard=true})
    s.tick(35)
    assert(s.g.seated and s.orders==1 and s.shore and s.exits==0)
    s.clear()
end
do
    local s=fixture(27,{delayed=true})
    s.tick(10)
    assert(s.offers==1)
    s.d.clear(s.g)
    s.spawn()
    s.d.sweep(.2)
    assert(s.deleted==1 and s.dropped==1 and s.orders==0)
end
do
    local s=fixture(48)
    s.tick(20)
    s.step()
    s.d.interrupt(s.g)
    assert(s.exits==0 and s.g.riding)
    s.d.clear(s.g)
    s.d.sweep(2)
    assert(s.deleted==0 and s.released==1)
end
do
    local s=fixture(4)
    s.tick(15)
    s.rt.car=s.car
    s.seats[-1]=s.rt.me
    s.tick(10)
    assert(s.orders==1 and s.exits==0 and s.released==1 and s.deleted==0)
    s.clear()
    assert(s.deleted==0)
end
print("PASS delayed vehicle cleanup, distant streaming, natural boarding, hijack and combat handoff")
for _,i in ipairs({13,37,38}) do
    local s=fixture(i)
    s.tick(20)
    s.step()
    assert(s.seats[0] and s.seats[-1])
    s.bank[s.g.lead].dead=true
    assert(not s.d.interrupt(s.g))
    assert(s.exits==(if i==37 then 1 else 0))
    s.d.clear(s.g)
    s.d.sweep(1.5)
    assert(s.deleted==0 and s.released==1 and s.bank[s.car] and s.seats[0])
end
do
    local s=fixture(13)
    s.tick(20)
    local d=s.g.ride
    d.shuttle=true
    for _,index in ipairs({1,#d.path}) do
        for _,direction in ipairs({-1,1}) do
            d.direction,d.nextPoint=direction,index
            d.retries,d.progress=1,d.age-10
            local p=d.path[3]
            local car=s.bank[s.car]
            car.x,car.y,car.z=p.x,p.y,p.z
            d.last=p
            s.tick(4)
            assert(math.abs(d.nextPoint-index)==1,"shuttle skipped the bank")
        end
    end
    s.clear()
end
do
    local opts={}
    local s=fixture(38,opts)
    s.tick(2)
    local d=s.g.ride
    assert(d and d.phase=="load")
    s.rt.x,s.rt.y=d.start.x+115,d.start.y
    opts.onScreen=true
    s.tick(8)
    assert(s.offers==0 and s.g.rideFallback,"visible aircraft spawned in front of player")
    s.clear()
end
print("PASS passenger safety after driver death, open-channel recovery, visible helipad rejection")
