-- Runner preferences must never be applied to campaign progress.
local Mode=require("../src/interfacemode")
local Hunts=require("../src/hunts")
local key="PerpetuityInterface1"
local stored={SARC0015={pending=7207},SARC0001={pending=19}}
local writes=0
local db={get=function(k) assert(k==key) return stored[k] end,
    set=function(k,v) assert(k==key) writes+=1 stored[k]=v return true end}
local m=Mode.new(db)
assert(not m.read() and writes==0)
m.swap()
assert(m.read() and Mode.new(db).read() and writes==1)
assert(stored.SARC0015.pending==7207 and stored.SARC0001.pending==19)
m.recover()
assert(not m.read() and Mode.new(db).read() and writes==1)
m.swap() m.swap()
assert(not m.read() and not Mode.new(db).read())
db.set=function() return false end
m.swap()
assert(m.problem and m.read() and not Mode.new(db).read())
stored[key]="invalid"
assert(not Mode.new(db).read())
local down={}
local function held(k) return down[k] end
local input={just_pressed=held,is_down=held}
local pad={pressed=held,down=held,labels=function() return {tabs="L1 / R1"} end}
local function fire(k,ui)
    down[k]=true
    local result=m.shortcut(input,pad,ui)
    assert(not m.shortcut(input,pad,ui))
    down[k]=nil
    assert(not m.shortcut(input,pad,ui))
    return result
end
assert(fire(9,{}))
assert(not fire(9,{binding={}}) and not fire(9,{naming={}}) and not fire(9,{crewWall={capture=true}}))
down[18]=true assert(not fire(9,{})) down[18]=nil
pad.key=9
assert(not fire(9,{}) and fire("F2",{}))
assert(m.decorate({},{},pad).switchKey=="F2")
assert(m.decorate({},{gamepad=true},pad).switchKey=="L1+R1")
down.LB=true assert(fire("RB",{})) down.LB=nil
local h={x=0,y=0,radius=100,lastX=500,lastY=200,found=false}
local rt={x=765,y=200}
assert(not Hunts.returnHint(h,rt,false))
h.found=true
table.freeze(h)
assert(Hunts.returnHint(h,rt,false))
rt.x=700 assert(Hunts.returnHint(h,rt,false))
rt.x=640 assert(not Hunts.returnHint(h,rt,false))
rt.x=700 assert(not Hunts.returnHint(h,rt,false))
rt.x=1000 assert(not Hunts.returnHint(h,rt,true))
assert(Hunts.returnHint(h,rt,false))
assert(not Hunts.returnHint(table.clone(h),{},false))
print("PASS runner-only layout, reload, write failure, draw fallback, shortcuts, capture guards and target return hint")
