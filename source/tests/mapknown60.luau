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
