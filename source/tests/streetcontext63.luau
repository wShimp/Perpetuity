-- No map collision assumptions. Exercise the context gate independently of
-- native terrain and the event RNG, then through the real spot collector.
local Context=require("../src/streetcontext")
local services=require("../src/services")
local w={t=300,rng=114}
local rt={x=10000,y=12000,z=4}
local function spot(dx,dy,dz,age)
    return {x=rt.x+dx,y=rt.y+dy,z=rt.z+(dz or 0),t=w.t-(age or 0)}
end
local road=function() return false end
local function native(name,sig,...)
    assert(name=="PATH::IS_POINT_ON_ROAD" and sig=="v3->b")
    return road(...)
end
local function open(points)
    rt.civilianSites=points
    return Context.open(rt,w,native)
end
local function collect(block,probe)
    return services.streetSpots(rt,w,false,false,probe,block.safe,error,block)
end
local function walk(x,y,z,_,source)
    assert(source=="roam" or source=="huntGround")
    return {x=x,y=y,z=z}
end
local p=spot(56,0)
for _,points in ipairs({
    {},{p},{p,p,p,p},{p,spot(60,0),spot(65,0,0,91)},
    {p,spot(60,0),spot(65,0,4)},{p,spot(60,0),spot(95,0)},
}) do
    local block=open(points)
    assert(not block.safe(p) and #collect(block,error)==0)
end
local cluster={p,spot(60,0),spot(67,0)}
road=function(_,y) return y==rt.y end
assert(#collect(open(cluster),error)==0,"a lane of drivers is not a street crowd")
road=function() return false end
local block=open(cluster)
assert(block.safe(p) and not block.safe(spot(95,0)))
assert(not block.safe(spot(59,0,5)))
assert(#collect(block,walk)>=3,"inhabited sidewalk lost")
assert(#collect(block,function(_,_,_,_,source)
    assert(source=="roam" or source=="mesh","missing route must not fall back to raw terrain")
end)==0)
assert(#collect(block,function(x,y,z,_,source)
    if source~="roam" then return {x=x,y=y,z=z} end
end)>=3,"verified pedestrian mesh fallback")
assert(#collect(block,function(x,y,z,_,source)
    if source=="mesh" then return {x=x+8,y=y,z=z} end
end)==0,"distant path projection")
assert(#collect(block,function(x,y,z,_,source)
    if source=="roam" then return {x=x,y=y,z=z} end
    return {x=x,y=y,z=z-2}
end)==0,"different deck")
road=function(_,y) return y>rt.y+1 end
assert(not block.safe(p),"narrow shoulder")
road=function(x) return x>rt.x+60 and x<rt.x+64 end
assert(block.safe(p) and block.safe(cluster[3]) and not block.link(p,cluster[3]),"opposite sides of highway")
road=function() return nil end
assert(not block.safe(p),"unknown traffic surface")
road=function() return false end
local dense={}
for i=1,64 do dense[i]=spot(35+i,0) end
local queries=0
road=function() queries+=1 return false end
local busy=open(dense)
assert(queries<=24 and busy.safe(dense[64]) and not busy.safe(dense[1]))
local store={x=-381.3,y=1537.2,z=2.9} -- Perkins Deli
rt.x,rt.y,rt.z=store.x-71,store.y,store.z
local district=open({})
assert(district.safe(store) and #collect(district,walk)>0)
rt.huntZone=store
assert(#collect(district,walk)==0,"no street scenes inside an active search")
assert(w.rng==114 and w.t==300)
print("PASS fields, traffic, stale or duplicate hooks, wrong floors, shoulders, road crossings, storefronts, suppression and no fallback")
