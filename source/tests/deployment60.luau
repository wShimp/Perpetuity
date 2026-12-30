-- The six authored-footprint anchors are deterministic. Check the actual
-- packed resolver used for officers, guards and both sides of the raid.
local factory=require("../release/Perpetuity/scripts/lib/inperpetuity_people").deployment
local C=require("../src/catalog")
local function gap(a,b)
    return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2)
end
local rt={x=90000,y=-90000,actors={}}
local snap,denied,closed=nil,false,false
local function walk(x,y,z,site)
    if denied then return end
    if snap then return table.clone(snap) end
    return {x=x,y=y,z=z,interior=if closed then 45 else nil}
end
local function coord(name,_,h)
    assert(name=="ENTITY::GET_ENTITY_COORDS")
    return h.x,h.y,h.z
end
local function exists() return true end
local D=factory(rt,walk,coord,exists)
local counted=0
for i,site in ipairs(C.sites) do
    if site.retired then continue end
    local s={i=i,center=site}
    local plan=D.plan(s)
    local fresh=factory({x=0,y=0},walk,coord,exists).plan(s)
    for _,home in ipairs({true,false}) do
        local side=plan[home]
        assert(#side==3 and side.next==1)
        for k=1,3 do
            local p=assert(D.pick(s,home))
            assert(p.lane==k and side.next==k and p.home==home)
            assert(gap(p,side[k])<.01 and gap(p,fresh[home][k])<.01)
            for _,q in ipairs(s.positions or {}) do
                assert(gap(p,q)>=(if home==q.home then 3.5 else 10))
            end
            D.accept(s,p,k)
            assert(side.next==k%3+1)
        end
    end
    assert(#s.positions==6)
    counted+=1
end
assert(counted==38)
print("PASS 38 sites / 228 deterministic anchors / independent successful rotations / cross-team separation")

local scene={i=8,center=C.sites[8]}
local lane=D.plan(scene)[true]
local first=assert(D.pick(scene,true,"officer"))
assert(first.lane==1)
D.retry(scene,first)
local other=assert(D.pick(scene,true,"officer"))
assert(lane.next==1 and gap(first,other)>=3.5)
D.accept(scene,other,2)
local nextLane=lane.next
assert(nextLane==other.lane%3+1)
rt.actors={{h=lane[nextLane],role="guard"}}
local open=assert(D.pick(scene,true))
assert(gap(open,lane[nextLane])>=3.5 and lane.next==nextLane)
rt.actors={{h=lane[nextLane],role="raider"}}
assert(gap(assert(D.pick(scene,true)),lane[nextLane])>=10)
rt.actors={}
local companion=assert(D.pick(scene,true,"escort",other))
assert(gap(companion,other)>=4 and gap(companion,other)<=14)
snap=other
assert(not D.pick(scene,true) and not D.pick(scene,false))
snap={x=lane[nextLane].x,y=lane[nextLane].y,z=scene.center.z+9}
assert(not D.pick(scene,true))
snap=nil closed=true
assert(not D.pick(scene,true) and not D.pick(scene,false))
closed=false denied=true
assert(not D.pick(scene,true) and lane.next==nextLane)
denied=false
assert(D.pick(scene,true).lane==nextLane)
print("PASS officer / escort / retry without cursor consumption / existing actors / snapped posts / floor and sealed block")
-- Closed doors. Verify the approach is a last resort and does not expand
-- the visit to cover an adjacent building, a wrong floor or the player.
do
    local calls,deny=0,true
    local function outside(x,y,z,site)
        calls+=1
        local p={x=x,y=y,z=z}
        if gap(p,site)<=35 then return end
        if deny then p.interior=45 end
        return p
    end
    local block={i=8,center=C.sites[8]}
    local E=factory(rt,outside,coord,exists)
    for k=1,2 do
        calls=0
        assert(not E.pick(block,true,"officer") and calls==18)
    end
    deny=false
    assert(not E.pick(block,true,"officer"))
    local spot=assert(E.pick(block,true,"officer"))
    assert(gap(spot,block.center)>35 and gap(spot,block.center)<=52)
    rt.x,rt.y=spot.x,spot.y
    local other=assert(E.pick(block,true,"officer"))
    assert(gap(other,spot)>=12 and E.plan(block)[true].next==1)
    E.accept(block,other,1)
    local escort=assert(E.pick(block,true,"escort",other))
    assert(gap(escort,other)>=4 and gap(escort,other)<=14 and gap(escort,block.center)>35)
    print("PASS sealed exterior, delayed fallback, bounded search, player clearance, escort stays near foreman")
end
