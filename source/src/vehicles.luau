-- The campaign issues its own vehicle numbers. A model alone identifies
-- neither a specific vehicle nor its owner. The two permanent convoy slots
-- per family and current hunt are the only units kept in the hot save.
local loadModule=require
local A=Archive or loadModule("./archive")
local V={}
local zero=string.rep("\0",16)

function V.history(w,who,first,len)
    return A.page(w,"vehicle",who,first,len or 4)
end
function V.unit(w,id,first,len)
    return A.page(w,"vehicle",id and "unit."..id,first,len or 4)
end

local function issue(w,unit,model)
    if not w.motorPool then w.motorPool={serial=0,slots={}} end
    if unit and not unit.retired and unit.model==model then return unit end
    local pool=w.motorPool
    pool.serial+=1
    return {id=tostring(pool.serial),model=model,runs=0}
end
local function note(w,m,kind,action)
    local text=m.label.." / "..action
    if m.place and m.place~="" then text..=" "..m.place end
    if #text>68 then
        local limit=65
        while limit>0 and text:byte(limit+1)>=128 and text:byte(limit+1)<192 do limit-=1 end
        text=text:sub(1,limit).."..."
    end
    local row={at=math.floor(w.world),kind=kind,id=m.id,place=m.place,uid=m.uid,text=text}
    if m.id then A.append(w,"vehicle","unit."..m.id,row) end
    if m.family then A.append(w,"vehicle",m.family,row) end
    if m.uid then A.append(w,"vehicle",m.uid,row) end
end
-- Only the visit carries the link from a verified entity to a unit.
local function board(w,r,unit,family,uid,place,role)
    local row=A.vehicle(w,family or uid,unit.model,role,place,unit.id) or A.fleet(w,family or uid)
    if not row or row.id~=unit.id then return end
    local m={unit=unit,id=unit.id,label=row.label,family=family,uid=uid,place=place}
    r.motor=m
    return m
end

-- Consult the slot before requesting a model. A lost unit changes the
-- next cast, but a failed spawn or partial boarding never spends an ID.
function V.model(w,owner,index,models)
    local unit=w.motorPool and w.motorPool.slots[owner.."."..index]
    if unit and A.enabled(w) then
        local n=table.find(models,unit.model)
        if n then return models[if unit.retired then n%#models+1 else n] end
    end
    return models[index]
end
function V.convoy(c,v,d,index,r)
    local w=c.w
    if not A.enabled(w) or r.motor then return end
    local owner=v.attack.attacker
    local key=owner.."."..index
    local last=w.motorPool and w.motorPool.slots[key]
    local unit=issue(w,last,r.model)
    w.motorPool.slots[key]=unit
    local role=if index==1 then "Lead car" else "Escort"
    if not d.destination then
        d.destination=if c.S.mapKnown and c.S.mapKnown(w,v.attack.site) then d.target.label else "an unknown site"
    end
    local m=board(w,r,unit,"family."..owner,nil,d.destination,role)
    if not m then return end
    unit.runs+=1
    local route=role
    if unit.runs>1 then
        local count=", trip "..unit.runs
        if index==1 and #m.label+#count+#m.place>53 then route="Lead" end
        route..=count
    end
    note(w,m,"convoy",route.." to")
    if index==1 then
        d.recognition=(if unit.runs>1 then " Returning lead: " elseif last then " New lead: " else " Lead: ")..m.label.."."
    end
end
-- A passenger can be staged out of sight. Link their personal record only
-- while a visible boss is still seated in this exact escort. Subsequent
-- vehicle events must not imply that a passenger stayed aboard.
function V.passenger(c,p)
    local r=p.car
    local m=r.motor
    if not m or m.named or r.lost or p.out or p.done or m.unit.retired or not c.exists(r.car) then return end
    local model=c.call("ENTITY::GET_ENTITY_MODEL","h->u64",r.car)
    if type(model)~="string" or model:upper()~=m.unit.model:upper()
        or c.call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",r.car,p.seat)~=p.h then return end
    m.named=true
    local uid=p.identity.uid
    A.vehicle(c.w,uid,m.unit.model,"Convoy passenger",m.place,m.id)
    note(c.w,{id=m.id,uid=uid,label=m.label,place=m.place},"passenger","Passenger on the way to")
end
function V.hit(w,r)
    local m=r.motor
    if not m or m.hit then return end
    m.hit=true
    note(w,m,"hit","Hit en route to")
end

function V.contract(g,d)
    local w,j=g.world,g.job
    if not j or not j.uid or not A.enabled(w) or d.motor then return end
    local unit=issue(w,j.motorUnit,d.model)
    j.motorUnit=unit
    local m=board(w,d,unit,nil,j.uid,g.hunt.label,"Assigned")
    if m and unit.runs==0 then
        unit.runs=1
        note(w,m,"contract","Target aboard at")
    end
end
function V.travel(w,d)
    local m=d.motor
    if not m or m.unit.moved then return end
    m.unit.moved=true
    note(w,m,"route",if d.air then "Flying over" elseif d.water then "Under way at" else "Driving near")
end

-- Only an observed wreck or the player actually at the controls retires
-- an assignment. A vanished handle, a passenger or a failed probe cannot.
function V.lost(c,r,w)
    local m=r.motor
    if not m or m.unit.retired or not r.car or not c.exists(r.car) then return end
    local model=c.call("ENTITY::GET_ENTITY_MODEL","h->u64",r.car)
    if type(model)~="string" or model:upper()~=m.unit.model:upper() then return end
    local dead=c.dead(r.car)
    local rt=c.rt
    if dead==true then
        note(w,m,"wreck",if m.family then "Wrecked en route to" else "Wrecked near")
    elseif dead==false and rt.car==r.car and rt.me and rt.me~=zero
        and c.call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",r.car,-1)==rt.me then
        note(w,m,"taken",if m.family then "You took the wheel en route to" else "You took the wheel near")
    else return end
    m.unit.retired=true
    rt.dirtyAt=math.min(rt.dirtyAt or math.huge,w.t+1)
end

-- Piggyback on a real journal sighting, never scan nearby vehicles.
-- Only the verified target in their own active ride can inherit its ID.
function V.observe(w,uid,h,call,place,rt)
    if not uid or not h or h==zero or not A.enabled(w) then return end
    local car=call("PED::GET_VEHICLE_PED_IS_USING","h,b->h",h,false)
    if type(car)~="string" or #car~=16 or car==zero then return end
    if call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",car,-1)~=h then return end
    local model=call("ENTITY::GET_ENTITY_MODEL","h->u64",car)
    if type(model)~="string" then return end
    local g=rt and rt.visit
    local d=g and g.ride
    local m=d and d.motor
    local id
    if m and not m.unit.retired and d.car==car and m.uid==uid and g.lead==h
        and m.unit.model:upper()==model:upper() then id=m.id end
    local after=A.vehicle(w,uid,model,"Driving",place,id)
    if after then
        note(w,{id=id,label=after.label,uid=uid,place=place},"sighting","Driver seen near")
    end
end
return V
