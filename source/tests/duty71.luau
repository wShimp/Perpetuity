-- Synthetic campaigns only. All player, gun and world handles are test doubles.
local Systems,C,cfg,_,_,Mail=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
local D=require("../release/Perpetuity/scripts/lib/inperpetuity_extended").duty
local S=Systems(C,cfg)
local M,w=S.crew,S.new(715)
local function copy(value)
    if type(value)~="table" then return value end
    local t={}
    for k,v in pairs(value) do t[k]=copy(v) end
    return t
end
local function hire()
    local p=S.identity(w,"Civilian")
    assert(M.hire(w,{uid=p.uid,name=p.name,role="Local",status="Met",owner="Civilian"}))
    return assert(M.find(w,p.uid))
end
local p,q,r=hire(),hire(),hire()
local f=w.families[C.player]
f.funds=5000
local calls=0
local function save(now)
    assert(now and S.valid(w))
    calls+=1
    return true
end
local function fails() return false end
local function fault() error("storage offline") end
local function quote() return M.suppressorQuote(w,p) end
local function buy(key,fn) return M.suppressor(w,p,key or quote().key,fn or save) end
assert(quote().why and not buy())
assert(M.equip(w,p,"arm",4,save))
local price,change,reason=f.funds,f.change,f.reason
assert(quote().price==250 and not quote().selected)
local old=quote().key
for _,fn in ipairs({fails,fault}) do
    assert(not buy(old,fn))
    assert(f.funds==price and f.change==change and f.reason==reason)
    assert(not p.silenced and not p.silencers)
end
f.funds+=1
assert(not buy(old))
f.funds=249
assert(not buy())
f.funds=price
w.transfer={amount=45}
assert(not buy())
w.transfer=nil
assert(buy(old))
assert(f.funds==price-250 and quote().selected and p.silencers==4)
assert(not buy(old) and f.funds==price-250)
assert(not buy(nil,fault) and quote().selected)
assert(buy() and not quote().selected and quote().price==0)
assert(buy() and quote().selected and f.funds==price-250)
assert(M.equip(w,p,"arm",3,save) and not quote().selected and quote().price==250)
assert(M.equip(w,p,"arm",4,save) and quote().selected)
w.crewGear=4
assert(not M.suppressorQuote(w,q).selected and M.suppressorQuote(w,q).price==250)
print("PASS per-hire per-gun ownership, issued kit, stale quotes, failed writes, transfer and no repeat charges")

local a,b={h="first",identity=p,model="ABC",holdFire=true},{h="second",identity=q,defensive=true}
local rt={guard=a,guards={a,b},ready=true}
local on={[p.uid]=a,[q.uid]=b}
S.guard={actor=function(uid) return on[uid] end,
    active=function(uid) if uid==nil then return p.uid end return if on[uid] then uid else nil end}
assert(D.byHandle(rt,"second")==b and D.byHandle(rt,"first")==a)
assert(D.member(rt,b) and not D.member(rt,{h=b.h}))
assert(not D.byHandle(rt,"other") and not D.byHandle(nil,"other"))
assert(not buy() and not M.equip(w,q,"arm",2,save) and not M.release(w,q.uid))
assert(M.postBlock(w,q.uid,0,1)=="Dismiss this bodyguard first.")
assert(not M.persist(w,r,save))
assert(not M.persist(w,p,fault) and not p.guardReturn and not p.guardStance)
assert(M.persist(w,p,save) and M.persist(w,q,save))
assert(p.guardReturn and q.guardReturn and p.guardStance==1 and q.guardStance==2)
assert(not M.persist(w,p,fails) and p.guardReturn and p.guardStance==1)
on[r.uid]={h="third",identity=r}
assert(not M.persist(w,r,save))
on[r.uid]=nil
local raw=copy(Mail.storage(w))
local live=copy(Mail.snapshot(w))
for _,world in ipairs({raw,live}) do
    Mail.restore(world)
    assert(S.valid(world))
    assert(M.find(world,p.uid).guardReturn==true and M.find(world,q.uid).guardStance==2)
    assert(M.find(world,p.uid).silenced==4 and not M.find(world,q.uid).silenced)
    assert(not M.find(world,r.uid).guardReturn and not M.find(world,p.uid).h)
end
a.playerHarm=true
assert(M.persist(w,p,save) and not p.guardReturn and not p.guardStance)
assert(not M.persist(w,p,save) and not p.guardReturn)
a.playerHarm=nil
assert(M.persist(w,p,save))
local independent=S.new(716)
assert(not independent.crew or #independent.crew==0)
print("PASS only active guards can opt in, two seats, per-UID roster locks, separate campaigns and both snapshot formats")

local summoned,failures={},0
local function notify() failures+=1 end
table.clear(on)
S.guard.request=function(person)
    assert(not on[person.uid],"recall toggled an active guard")
    table.insert(summoned,person)
    if person==q then return false,"Blocked call" end
    on[person.uid]=true
    return true
end
w.features={only=true}
D.resume(w,rt,S,notify)
w.features=nil
rt.car="test"
D.resume(w,rt,S,notify)
rt.car=nil
for _,reason in ipairs({"mission or transition","cutscene"}) do
    assert(D.fade(rt,"screen faded out",.15) and not D.fade(rt,reason,.1))
    assert(not rt.guardFade)
end
for i=1,7 do assert(D.fade(rt,"screen faded out",.25)) end
assert(not D.fade(rt,"screen faded out",.25))
assert(not D.fade(rt,nil,.1) and not rt.guardFade)
rt.scene={battle=true}
assert(not D.fade(rt,"screen faded out",.2))
rt.scene=nil
for _,state in ipairs({{1,false},{0,true},{nil,false},{0,nil}}) do
    D.resume(w,rt,S,notify,function(key)
        if key=="PLAYER::GET_PLAYER_WANTED_LEVEL" then return state[1] end
        assert(key=="PED::IS_PED_IN_COMBAT")
        return state[2]
    end)
end
local job=w.job
w.job={active=true}
D.resume(w,rt,S,notify)
w.job=job
assert(#summoned==0 and not rt.returnChecked)
for i=1,60 do D.resume(w,rt,S,notify,function(k) return if k=="PLAYER::GET_PLAYER_WANTED_LEVEL" then 0 else false end) end
assert(#summoned==2 and failures==1 and not q.guardReturn and not q.guardStance)
rt.returnChecked=nil
D.resume(w,rt,S,notify)
assert(#summoned==2)
rt.returnChecked=nil
q.guardReturn,q.guardStance=true,2
local declined=0
local function pinned(uid) assert(uid==q.uid) declined+=1 return true end
for i=1,60 do D.resume(w,rt,S,notify,nil,pinned) end
assert(q.guardReturn and q.guardStance==2 and declined==1 and #summoned==3)
assert(table.remove(summoned)==q)
rt.returnChecked=nil
q.guardReturn=true
S.hostile=function(uid) return uid==q.uid end
D.resume(w,rt,S,notify)
assert(not q.guardReturn and #summoned==2)
S.hostile=nil
rt.returnChecked=nil
q.guardReturn=true
local runs=S.runs
S.runs={busy=function(_,id) return id==q.uid end}
D.resume(w,rt,S,notify)
assert(not q.guardReturn and #summoned==2)
S.runs=runs
M.dead(w,q.uid)
assert(not M.find(w,q.uid))
print("PASS deferred return, failed request once, manual call retained, hostile hire and courier excluded, death respected")

local part,stock=0xF70AEB6B,0x9BA8A4F5
local gun,object=0x298D4E30,"one"
local added,removed,mode,queries=0,0,"success",0
local warnings=0
local function report() warnings+=1 end
local loaded={[stock]=true}
local function native(k,_,h,value)
    queries+=1
    if k=="PED::IS_PED_A_PLAYER" then return false end
    if k=="ENTITY::GET_ENTITY_MODEL" then return "ABC" end
    if k=="WEAPON::GET_CURRENT_PED_WEAPON" then buffer.writeu32(value,0,gun) return true end
    if k=="WEAPON::GET_CURRENT_PED_WEAPON_ENTITY_INDEX" then return object end
    if k=="WEAPON::_IS_PED_CURRENT_WEAPON_SILENCED" then return loaded[part]==true and mode~="loud" end
    assert(h==object)
    if k=="WEAPON::_IS_WEAPON_MOD_ON_WEAPON_OBJECT" then
        if mode=="unreadable" then return nil end
        return loaded[value]==true
    end
    if k=="WEAPON::_REMOVE_WEAPON_OBJECT_COMPONENT" then
        assert(loaded[value])
        removed+=1
        loaded[value]=nil
        return true
    end
    if k=="WEAPON::_ADD_WEAPON_OBJECT_COMPONENTS" then
        assert(buffer.len(value)==44 and buffer.readu32(value,16)==4)
        local id=buffer.readu32(value,40)
        assert(id==part or id==stock)
        added+=1
        if id==part and mode=="refused" then return false end
        loaded[id]=true
        return true
    end
    error(k)
end
local function step()
    w.t+=1
    M.muffle(w,a,native,function() return true end,function() return false end,report)
end
step()
assert(added==1 and removed==1 and loaded[part] and not loaded[stock])
step()
assert(added==1 and removed==1)
gun=0x9B877501
loaded={[stock]=true}
step()
assert(added==1 and removed==1 and loaded[stock])
gun=0x298D4E30
for _,state in ipairs({"refused","loud","unreadable"}) do
    object,mode=state,state
    step()
    assert(loaded[stock] and not loaded[part],"did not restore the original muzzle")
    local cost=added
    step()
    assert(added==cost,"retrying on the same refused object")
end
assert(warnings==1)
mode,object="success","redrawn"
step()
assert(loaded[part] and not loaded[stock])
mode,object="loud","existing part"
a.fitWarn=nil
local modifications=added+removed
step()
assert(a.failedObject==object and warnings==2 and loaded[part] and added+removed==modifications)
local n=queries
a.needsAid=true
step()
a.needsAid=nil
a.supply={}
step()
a.supply=nil
a.playerHarm=true
step()
a.playerHarm=nil
S.hostile=function() return true end
step()
S.hostile=nil
a.borrowed=true
step()
assert(queries==n)
print("PASS authenticated fitting, redraw, wrong gun, refused/ineffective part rollback, no write on unknown state or downed hire")

-- Equip all supported kits on the same person without recharging on reuse.
table.clear(on)
a.borrowed=nil
w.crewGear=nil
for _,spec in ipairs({{2,0x2E40179C,0x153ADEB3},{3,0x9B877501,0xE08CC7D5}}) do
    local index=spec[1]
    gun,part,stock=spec[2],spec[3],nil
    mode,object,loaded="success","gun"..index,{}
    assert(M.equip(w,p,"arm",index,save))
    local balance=f.funds
    assert(quote().price==250 and buy() and f.funds==balance-250)
    local inserts=added
    step()
    assert(added==inserts+1 and loaded[part] and warnings==2)
    assert(buy() and not quote().selected and buy() and quote().selected)
    assert(f.funds==balance-250)
end
assert(p.silencers==7 and p.silenced==7)
for i=2,4 do
    assert(M.equip(w,p,"arm",i,save))
    assert(quote().price==0 and quote().selected)
end
assert(M.suppressorQuote(w,r).selected==false)
print("PASS all three component IDs, ownership on weapon swap, refitting without recharging, no leak to third hire")
