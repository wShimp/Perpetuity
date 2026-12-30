-- Exercise the Experimental maps with every site staffed and fog changing.
-- Test observable work counts instead of timing the host machine.
local Map=require("../src/paintmap")
local Geo=require("../src/siteview")
local Crew=require("../src/crewwall")
local Pointer=require("../src/wallpointer")
local Systems,C,cfg=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))

local player={x=-2722,y=1084,z=2}
local calls,phase=0,0
local function sample(_,_,x,y)
    calls+=1
    if phase==1 then return false end
    if phase==2 then return true end
    return (x+2450)^2+(y-820)^2<7000^2 or math.sin(x/530)+math.cos(y/1180)>.7
end
local fog
local function survey(adaptive)
    calls=0
    fog=Map.survey(fog,sample,Geo,player,true,adaptive)
    return calls
end
local function check()
    local covered={}
    local runs=Map.runs(fog)
    assert(Map.runs(fog)==runs,"clean fog was recomputed")
    for _,r in ipairs(runs) do
        for j=r[2]/4,(r[2]+r[4])/4-1 do
            for i=r[1]/4,(r[1]+r[3])/4-1 do
                local cell=j*76+i
                assert(not covered[cell] and fog.cells[cell],"terrain leak or overlap")
                covered[cell]=true
            end
        end
    end
    for k,visible in pairs(fog.cells) do assert((covered[k]==true)==visible,"missing revealed cell") end
    return runs
end
for i=1,201 do
    assert(survey(true)==(if i==1 then 45 else 36),"slow initial discovery")
    if i%9==0 then check() end
end
check()
for _=1,30 do survey(true) end
for _=1,10 do assert(survey(true)==6,"stationary menu repeatedly probing the full map") end
assert(survey(false)==36,"Classic survey cadence changed")
phase=1
for _=1,10 do
    if survey(true)==36 then break end
end
assert(calls==36,"local reveal change should resume fast surveying")
for i=1,201 do survey(true) if i%13==0 then check() end end
assert(#check()==0)
for _=1,30 do survey(true) end
assert(survey(true)==6)
player.x+=1000
assert(survey(true)==45,"movement missed local sampling")
phase=2
for i=1,201 do survey(true) if i%13==0 then check() end end
local all=check()
assert(#all==1 and all[1][3]==304 and all[1][4]==380)
print("PASS Experimental map survey cadence, idle wake and exact fog rectangles")

local S=Systems(C,cfg)
local w=S.new(715)
S.crew.identity(w)
local n=0
for i,site in ipairs(C.sites) do
    if site.retired then continue end
    assert(S.change(w,i,C.player,w.bases[i].head.uid,"Dispute"))
    n+=1
    local b=w.bases[i]
    b.vets={{uid=10000+i,name="Veteran "..i,tier=1}}
end
local ui={tab=3,pointer=Pointer.new(false),wallTime=0}
local records={index={}}
function records:introductions() return {} end
Crew.open(ui,w,S,C,records,require("../src/team"),{siteView=Geo},require("../src/crewname"),cfg)
local t=ui.crewWall
local rank,queries=S.rank,0
S.rank=function(...)
    queries+=1
    return rank(...)
end
local function nop() end
local function draw()
    local labels={}
    local v={pointer=ui.pointer,wallTime=ui.wallTime}
    Pointer.register(v)
    assert(Crew.view(v,ui,w,S,C,records,{}))
    assert(Crew.draw(v,nop,nop,nop,function(s) labels[s]=true end,
        function(size) return size end,nop,function(s,f) return #s*f*.45 end,
        function() return true end,{},nop))
    return labels
end
draw()
assert(#t.layout==n and queries==0,"hidden manager ranks evaluated")
for k=1,50 do
    t.rosterZoom=1+k*.006
    draw()
    for j,a in ipairs(t.layout) do
        assert(a.x and a.y)
        for m=1,j-1 do
            local b=t.layout[m]
            assert(math.abs(a.x-b.x)>=(a.w+b.w)/2 or math.abs(a.y-b.y)>=(a.h+b.h)/2,"tile overlap during zoom")
        end
    end
end
assert(queries==0)
local i=t.land[1]
Crew.focus(ui,C.player,i)
local labels=draw()
assert(queries>0 and labels["Veteran "..i],"zoomed chart omitted real personnel")
print("PASS dense Crew zoom with no hidden rank queries and full detail on focus",n)

-- With no active action menu, pin hit testing shares the draw pass.
-- A nearby unknown site must never get a highlight or pointer hit.
local projections,pins,reticle=0,0,0
local geo={unit=Geo.unit}
function geo.project(s)
    projections+=1
    return Geo.project(s)
end
local a={order={},owners={},moves={}}
local known={}
for j,site in ipairs(C.sites) do
    if not site.retired then
        known[j]=true a.owners[j]=C.player a.moves[j]=0
    end
end
local cam=Map.open(0,Geo,C.sites[i])
local v={explore=cam,sites=C.sites,atlas=a,known=known,pointer={}}
local function dot(_,_,radius)
    if radius==1.9 or radius==2.7 then reticle+=1 end
end
function v.hit(id)
    local index=tonumber(id:match("^pin:(%d+)$"))
    if index then assert(known[index]) pins+=1 end
end
local function explore()
    projections,pins,reticle=0,0,0
    Map.explore(v,nop,nop,dot,function() return true end,nop,function(size) return size end,geo,{})
    assert(reticle==(if Map.target(cam,Geo,C.sites,known) then 14 else 0))
end
explore()
assert(projections==n and pins==n and reticle==14)
known[i]=nil
explore()
assert(projections==n-1 and pins==n-1)
table.clear(known)
explore()
assert(projections==0 and pins==0 and reticle==0)
print("PASS one projection per known site, including nearest-marker highlighting")
