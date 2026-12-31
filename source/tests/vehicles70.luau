-- A vehicle number belongs to an issued assignment, including after
-- streaming or a save. A GTA handle never leaves this disposable host.
local V=require("../src/vehicles")
local A=require("../src/archive")
local Vault=require("../src/vault")
local Mail=require("../src/mail")
local me=string.rep("P",16)
local driver=string.rep("D",16)
local boss=string.rep("B",16)
local car=string.rep("V",16)
local rear=string.rep("E",16)
local models={"0xBF0A70C52349C98F","0xAC66DA55BED1EB5F"}
local raw={}
local db={slot="SARC0001",native=true}
local function safe(s)
    for _,handle in ipairs({me,driver,boss,car,rear}) do assert(not s:find(handle,1,true),"serialized handle") end
    return s
end
function db.set(k,v) raw[k]=safe(Vault.encode(v)) return true end
function db.get(k) if raw[k] then return Vault.decode(raw[k]) end end
local w={world=120,t=12,families={Crew={funds=24}},feed={},rng=179,serial=20}
local function reload()
    assert(A.save(w))
    A.saved(w)
    w=Vault.decode(safe(Vault.encode(Mail.snapshot(w))))
    A.bind(w,db)
    assert(w.serial==20 and w.rng==179)
end
local model=models[1]
local seat=driver
local gone,dead=false,false
local rt={me=me}
local function call(k,s,h,i)
    if k=="PED::GET_VEHICLE_PED_IS_USING" then assert(h==driver) return car end
    if k=="VEHICLE::GET_PED_IN_VEHICLE_SEAT" then
        assert(i==-1 and h==car or i==0 and h==rear)
        return seat
    end
    if k=="ENTITY::GET_ENTITY_MODEL" then return if h==rear then models[2] else model end
    error(k)
end
local seen=false
local c={call=call,rt=rt,exists=function() return not gone end,dead=function() return dead end,
    S={mapKnown=function(_,i) assert(i==7) return seen end}}
local function trip(group,boss,place)
    c.w=w
    local v={attack={attacker=group,site=7}}
    local d={target={label=place or "Towing Yard"},cars={},principal=boss and {uid=boss}}
    for i,h in ipairs({car,rear}) do
        local r={car=h,model=V.model(w,group,i,models)}
        d.cars[i]=r
        V.convoy(c,v,d,i,r)
    end
    return d,d.cars[1],d.cars[2]
end
trip("M7")
assert(not w.motorPool and #V.history(w,"family.M7")==0)
A.bind(w,db)
local first,a,b=trip("M7",24)
local id=a.motor.id
assert(id~=b.motor.id and first.recognition:find("#"..id))
assert(not A.fleet(w,24))
local passenger={car=b,seat=0,h=boss,identity={uid=24}}
V.passenger(c,passenger)
assert(not A.fleet(w,24))
seat=boss
V.passenger(c,passenger)
V.passenger(c,passenger)
seat=driver
assert(A.fleet(w,24).id==b.motor.id and A.fleet(w,24).kind=="Convoy passenger")
assert(not first.destination:find("Towing") and not V.history(w,24)[1].text:find("Towing"))
V.hit(w,a)
V.hit(w,a)
assert(#V.unit(w,id)==2 and V.unit(w,id)[1].kind=="hit")
assert(#V.history(w,24)==1)
reload()
seen=true
local nextTrip,c1,c2=trip("M7")
assert(nextTrip.recognition:find("Returning") and nextTrip.destination=="Towing Yard")
assert(c1.motor.id==id and c2.motor.id==b.motor.id)
assert(V.unit(w,id)[1].text=="Stanier G2 #"..id.." / Lead car, trip 2 to Towing Yard")
local _,other=trip("PTT")
assert(other.model==c1.model and other.motor.id~=id)
rt.car=car
-- Passenger, unknown life state, mismatched model, streamed out.
V.lost(c,c1,w)
seat=me dead=nil V.lost(c,c1,w)
dead=false model=models[2] V.lost(c,c1,w)
model=models[1] gone=true V.lost(c,c1,w)
assert(not c1.motor.unit.retired and #V.unit(w,id)==3)
gone=false
V.lost(c,c1,w)
V.lost(c,c1,w)
assert(c1.motor.unit.retired and V.unit(w,id)[1].kind=="taken" and #V.unit(w,id)==4)
rt.car=nil seat=driver
reload()
local previous=w.motorPool.serial
assert(V.model(w,"M7",1,models)==models[2] and w.motorPool.serial==previous)
local change,replacement,escort=trip("M7")
assert(change.recognition:find("New") and replacement.model==models[2] and replacement.motor.id~=id)
assert(escort.motor.id==b.motor.id and escort.model==replacement.model)
model=replacement.model dead=true
V.lost(c,replacement,w)
assert(V.unit(w,replacement.motor.id)[1].kind=="wreck" and V.model(w,"M7",1,models)==models[1])
dead=false
reload()
assert(#V.unit(w,id)==4 and #V.history(w,24)==1)
local long="Chatfield Storage & Logistics"
for _=1,12 do trip("Long",nil,long) end
local lines=V.history(w,"family.Long")
for i=1,2 do
    assert(lines[i].text:find("trip 12 to "..long,1,true) and #lines[i].text<=68)
end
print("PASS convoy recognition, independent same-model units, hidden sites, occupied seats, wrecks and replacement")

-- A new actor using an identical model must get a distinct assignment.
model=models[1]
local function ride()
    local g={world=w,job=w.job,hunt={label="Marina"},lead=driver}
    local d={model=model,car=car}
    g.ride=d rt.visit=g
    V.contract(g,d)
    return d
end
w.job={uid=112}
local d=ride()
local jobId=d.motor.id
assert(jobId~=id and w.job.motorUnit.id==jobId)
V.travel(w,d) V.travel(w,d)
assert(#V.history(w,112)==2)
reload()
local again=ride()
V.travel(w,again)
assert(again.motor.id==jobId and #V.unit(w,jobId)==2)
V.observe(w,112,driver,call,"Main street",rt)
V.observe(w,112,driver,call,"Main street",rt)
assert(#V.unit(w,jobId)==3 and V.history(w,112)[1].id==jobId)
rt.visit=nil
w.job={uid=115}
local fresh=ride()
assert(fresh.motor.id~=jobId and #V.history(w,115)==1)
rt.visit=nil w.job=nil
reload()
assert(V.unit(w,jobId)[1].kind=="sighting" and V.history(w,112)[1].text:find("#"..jobId))
seat=me
V.observe(w,114,driver,call,"Marina",rt)
assert(#V.history(w,114)==0)
seat=driver
V.observe(w,114,driver,call,"Marina",rt)
assert(not A.fleet(w,114).id and not V.history(w,114)[1].id and not V.history(w,114)[1].text:find("#"))
for _=1,40 do
    w.world+=601
    V.observe(w,114,driver,call,string.rep("Marina",15),rt)
end
reload()
local rows,count,offset=V.history(w,114,36,5)
assert(#rows==5 and count==41 and offset==36 and rows[5].place=="Marina")
assert(#rows[1].text<=68 and #V.unit(w,jobId)==3 and #V.unit(w,nil)==0)
assert(not w.job and not w.motorPool.slots[112])
print("PASS contract continuity, driver evidence, no fabricated ambient IDs, frozen pages, handle-free snapshots")

-- Exercise the real bundle boundary: a journal sighting must use the
-- same campaign/session as the vehicle module and survive going on foot.
do
    local E=require("../release/Perpetuity/scripts/lib/inperpetuity_extended")
    local content=require("../release/Perpetuity/scripts/lib/inperpetuity_content")
    local sample={world=100,t=12,families={Crew={funds=12}},news={}}
    E.archive.bind(sample,{native=true,slot="SARC0007",get=function() end})
    local driving=true
    local function native(k,s,h,i)
        if k=="PED::IS_PED_IN_ANY_VEHICLE" then return driving end
        if k=="ENTITY::GET_ENTITY_MODEL" or k=="PED::GET_VEHICLE_PED_IS_USING"
            or k=="VEHICLE::GET_PED_IN_VEHICLE_SEAT" then
            assert(driving)
            return call(k,s,h,i)
        end
        return false
    end
    local desk=content.localNews({},sample,{x=2,y=0,z=0},native)
    seat=me
    desk.spotted(driver,17,0,0,0,"Marina")
    assert(not E.archive.fleet(sample,17))
    seat=driver
    desk.spotted(driver,17,0,0,0,"Marina")
    driving=false
    desk.spotted(driver,17,0,0,0,"Pavement")
    local entries=E.vehicles.history(sample,17)
    assert(#entries==1 and entries[1].place=="Marina" and not entries[1].id)
    assert(desk.notes(17).where=="Pavement" and desk.notes(17).text:find("On foot"))
    print("PASS bundled journal: passenger ignored, observed driver, retained history on foot")
end
