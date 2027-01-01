-- Site visibility must not migrate a save or change contract eligibility.
local C=require("../src/catalog")
local S=require("../src/sim")(C,require("../src/config"))
local w=S.new(88)
local nextOffer,rng=w.offerAt,w.rng
w.bases[1].owner=C.player
w.sites1="#2:42|M7|12|Chris~0|Crew|18|Jo#3:11|Kolt|20|Ann~0|M7|3|Jules"
w.turf,w.turfStart,w.turfSeq="1204Cr1103M7",0,2
w.bases[5].tipUid=w.bases[5].head.uid
w.bases[6].tipUid=w.bases[6].head.uid+1
w.bases[7].owner,w.bases[7].vacantUntil="Vacant",100
w.bases[8].tasks="1/2"
w.claim={site=9,uid=w.bases[9].head.uid}
local known={[1]=true,[2]=true,[4]=true,[5]=true,[7]=true,[8]=true,[9]=true}
for i in ipairs(C.sites) do
    assert(S.mapKnown(w,i)==(known[i]==true),"unexpected site "..i)
    assert(not S.discovered(w,i))
end
assert(w.seenSites==nil and w.offerAt==nextOffer and w.rng==rng)
w.seenSites=",13,14,"
assert(S.mapKnown(w,13) and not S.mapKnown(w,3) and not S.mapKnown(w,14))
w.bases[5].tipUid=nil
assert(not S.mapKnown(w,5))
w.turf="1510Cr"..w.turf
assert(S.mapKnown(w,10))
local other=S.new(99)
for i in ipairs(C.sites) do assert(not S.mapKnown(other,i)) end
assert(S.mapKnown(w,2) and S.mapKnown(w,10) and w.seenSites==",13,14,")
print("PASS partial discovery / ownership and history / valid tips / pending handoffs / slot isolation")
local options=require("../src/options")
local pad={bind=function() return "F3" end}
for _,campaign in ipairs({other,w}) do
    options.load(campaign,pad,C)
    assert(campaign.options.mapFog==true and campaign.options.showAllSites==false)
end
local savedVisits=w.seenSites
local opts=table.clone(w.options)
for _,id in ipairs({30,31}) do
    local ui={option=id}
    local before=w.options
    options.apply(ui,w,S,{}, {},function() return false end,pad,{})
    assert(ui.optionError and w.options==before,"failed save must roll back")
    options.apply(ui,w,S,{}, {},function() return true end,pad,{})
    assert(not ui.optionError)
end
options.load(w,pad,C)
assert(w.options.mapFog==false and w.options.showAllSites==true)
assert(w.seenSites==savedVisits and not S.mapKnown(w,3) and not S.located(w,3))
for i,p in ipairs(C.sites) do
    assert(S.mapVisible(w,i)==(not p.retired))
    assert(not S.mapVisible(other,i))
end
for k,v in pairs(opts) do
    if k~="mapFog" and k~="showAllSites" then assert(w.options[k]==v,k) end
end
print("PASS original map defaults, option rollback, reload, retired sites and per-campaign visibility")
