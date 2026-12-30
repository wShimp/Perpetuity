-- Synthetic campaign. No VISE process or game storage.
local Systems,C,cfg,_,_,Mail=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
local Lib=require("../release/Perpetuity/scripts/lib/inperpetuity_people")
local S=Systems(C,cfg)
local M,w=S.crew,S.new(600)
local journal={index={},record=function() return false end}
local function no() return false end
local function yes() return true end
local function reload()
    local function clone(v)
        if type(v)~="table" then return v end
        local out={}
        for k,a in pairs(v) do out[k]=clone(a) end
        return out
    end
    w=clone(Mail.storage(w))
    Mail.restore(w)
    Lib.people(C,S,w,journal,{},no,no,no,no,no,no,{},string.upper,40)
end
local a,b=S.identity(w,"Civilian"),S.identity(w,"Civilian")
-- Legacy model-only entry and a new record with sex and an outfit preset.
w.metLooks=a.uid..":32EDCFD0174003E8,"..b.uid..":7059B405E39238C3.f.ABBBABBA"
reload()
for _,p in ipairs({a,b}) do
    assert(M.hire(w,{uid=p.uid,name=p.name,role="Local",status="Met",owner="Civilian"}))
end
assert(not w.metLooks)
local original="0x7059B405E39238C3"
assert(M.model(M.find(w,a.uid),Lib.ambient)=="0x32EDCFD0174003E8")
local hire=M.find(w,b.uid)
assert(hire.female and hire.guardOutfit==0xABBBABBA and M.model(hire,Lib.ambient)==original)
local crew=w.families[C.player]
crew.funds=700
local reason,delta=crew.reason,crew.change
assert(not M.equip(w,hire,"arm",4,yes))
assert(not M.equip(w,hire,"arm",3,no))
assert(not M.equip(w,hire,"style",2,no))
assert(not hire.style and not hire.arm and not hire.arsenal and crew.funds==700 and crew.reason==reason and crew.change==delta)
assert(M.equip(w,hire,"arm",3,yes) and crew.funds==100)
assert(M.equip(w,hire,"style",2,yes))
assert(M.model(hire,Lib.ambient)==C.women.Crew[2])
assert(S.change(w,1,C.player,w.bases[1].head.uid,"Dispute"))
local afterTakeover=crew.funds
assert(M.assign(w,b.uid,1))
assert(not M.equip(w,hire,"arm",1,yes))
reload()
assert(M.recall(w,1))
local h=M.find(w,b.uid)
assert(h and h.uid==b.uid and h.name==b.name and h.arm==3 and h.style==2)
assert(M.equip(w,h,"style",1,yes) and M.model(h,Lib.ambient)==original)
assert(M.equip(w,h,"arm",1,yes) and M.equip(w,h,"arm",3,yes))
assert(h.guardOutfit==0xABBBABBA and w.families[C.player].funds==afterTakeover)
print("PASS old and new hire records, preset and model, assignment, recall, gear rollback, repeat charge prevention")

local rt,t={}, {at=3}
local function press(save) Lib.funds.input(t,w,S,C,rt,0,true,save) end
press(yes) press(no)
assert(not w.internalFunds and not t.payoutReview)
press(yes) rt.awaiting=1 press(yes)
assert(not w.internalFunds and not t.payoutReview)
rt.awaiting=nil
press(yes) press(yes)
assert(w.internalFunds)
reload()
assert(w.internalFunds)
press(yes) press(yes)
assert(not w.internalFunds)
print("PASS earnings hold, failed save and in-flight payment, reload and payout resumption")

M.identity(w)
local g=C.groups[C.player]
local old=M.model(M.find(w,b.uid),Lib.ambient)
assert(not M.identityChoice(w,1,3,no) and g.hex==0x5EF5C4 and not w.crewColor)
assert(M.identityChoice(w,1,3,yes) and M.identityChoice(w,2,5,yes))
assert(M.identityChoice(w,3,6,yes) and M.identityChoice(w,4,2,yes))
local man,woman=M.find(w,a.uid),M.find(w,b.uid)
assert(M.model(man,Lib.ambient)==g.outfits[1] and M.model(woman,Lib.ambient)==old)
assert(M.equip(w,woman,"style",#M.styles,yes))
assert(M.model(woman,Lib.ambient)==g.outfits[2] and woman.guardModel==old:upper())
local checked=0
M.dress(woman,"guard",g.outfits[2],function(native)
    assert(native=="PED::_GET_EQUIPPED_OUTFIT_FOR_PED")
    checked+=1 return 711
end,Lib.ambient)
assert(checked==1 and woman.guardOutfit==0xABBBABBA)
for i=2,#M.looks do
    local look=M.looks[i]
    assert(Lib.ambient[look[2]:upper()] and Lib.ambient[look[3]:upper()])
    assert(M.identityChoice(w,3,i,yes))
    assert(M.model(man,Lib.ambient)==look[2] and M.model(woman,Lib.ambient)==look[3])
    assert(M.uniform(C.player,C.women.Crew[1])==look[3] and M.uniform("M7",C.women.Crew[1])==C.women.Crew[1])
end
reload() M.identity(w)
assert(g.hex==M.palette[3][2] and g.crest==M.marks[5][2] and g.uniform==#M.looks)
assert(M.identityChoice(w,3,1,yes))
man,woman=M.find(w,a.uid),M.find(w,b.uid)
assert(M.model(woman,Lib.ambient)==old and not g.outfits and woman.guardOutfit==0xABBBABBA)
print("PASS matching regulars and hires, individual opt-out, original model and outfit, palette and emblem reload")

crew=w.families[C.player]
crew.funds=1600
local quote=M.kitQuote(w,3)
assert(quote.price==600 and quote.buy==1 and #quote.rows==2)
crew.funds+=1
assert(not M.kit(w,3,quote.key,yes) and crew.funds==1601)
crew.funds-=1
assert(not M.kit(w,3,quote.key,no) and crew.funds==1600 and not man.arm and woman.arm==3)
assert(M.kit(w,3,quote.key,yes) and crew.funds==1000 and man.arm==3 and woman.arm==3)
assert(M.kit(w,3,M.kitQuote(w,3).key,yes) and crew.funds==1000)
assert(M.kitQuote(w,4).why)
assert(M.kit(w,1,M.kitQuote(w,1).key,yes) and man.arm==1 and M.cost(man,3)==0)
print("PASS group kits discount owned gear, reject stale price, roll back refusal and retain stored items")
