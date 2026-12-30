-- Standalone Luau CLI. No game, persisted campaign, rendering plug-in or input.
local F=require("../src/figure")
local species=require("../src/species")
local function sample(name,record,yaw,zoom,w,h)
    w,h=w or 720,h or 565
    local n,shape,colored,centers,cy=0,0,0,{},0
    local function inside(x,y)
        assert(x>=0 and y>=0 and x<=w and y<=h,tostring(name).." outside viewport")
    end
    local function drawLine(x,y,a,b,c)
        inside(x,y) inside(a,b)
        if c[1]>c[2] then colored+=1 cy+=(y+b)*.5 end
        n+=1 shape+=(x*b-y*a)*n
    end
    local function dot(x,y)
        inside(x,y)
        table.insert(centers,{x,y})
    end
    local mode,bearing,located,estimated=F.draw(drawLine,dot,function() end,0,0,w,h,record,name,false,yaw or .38,zoom or 1)
    return {mode=mode,located=located,bearing=bearing,estimated=estimated,n=n,shape=math.floor(shape),colored=colored,hits=centers,cy=cy/math.max(1,colored)}
end
local kinds,models={},0
for _,name in pairs(species) do
    models+=1
    assert(F.supports(name.." #101"),name)
    if not kinds[name] then
        for _,yaw in ipairs({.38,1.5,3.4,5.1}) do
            local r=sample(name.." #101",{},yaw)
            assert(r.mode=="Reference pose" and not r.located and not r.bearing and #r.hits==0 and r.colored==0)
            assert(r.n>64 and r.n<1400,name.." / "..r.n)
            local preview=sample(name,{},yaw,1,246,240)
            assert(preview.n<=r.n)
            kinds[name]=r.shape
        end
        local ref=sample(name,{region="Head",bone=31086},.38,1)
        assert(not ref.located and not ref.bearing and #ref.hits==0)
    end
end
local seen={}
for _,name in ipairs({"Dog","Cattle","Deer","Squirrel","Armadillo","Crab","Frog","Alligator","Iguana","Turtle",
    "Ray","Dolphin","Shark","Manatee","Whale","Swordfish","Bass","Eel","Snake","Bat","Mockingbird","Jellyfish"}) do
    assert(kinds[name] and not seen[kinds[name]],name)
    seen[kinds[name]]=true
end
assert(not F.supports("Animal #101") and not sample("Animal #101",{}).mode)
assert(F.supports("Rottweiler") and F.species("German Shepherd")=="Dog")
assert(F.species("Rottweiler, Stray (Female) #802")=="Dog")
assert(F.species("American Alligator 2")=="Alligator" and F.species("Hammerhead Shark")=="Shark")
assert(F.species("Great Hammerhead Shark")=="Shark" and F.species("Cane Toad")=="Toad")
assert(not F.species("Buddy") and not F.species("John Dog") and not F.species("northern dogfish"))
for label,kind in pairs({Bombay="Cat",["House Sparrow"]="Sparrow",["Leonida Wild Tom"]="Turkey",["Gopher Tortoise"]="Tortoise"}) do
    local r=sample(label,{})
    assert(F.species(label)==kind and r.mode=="Reference pose" and r.n<1400 and not r.located)
    assert(not seen[r.shape],label.." shares a silhouette")
    seen[r.shape]=true
end
print("PASS",models,"catalog models, 26 distinct silhouette checks, four camera angles, preview, bounds and no fake wound")

local pose={[11816]={0,0,0},[24816]={.14,.05,0},[24818]={.45,.05,0},[31086]={.73,.22,0},
    [45509]={.41,.04,.08},[61163]={.4,-.17,.09},[18905]={.39,-.36,.08},
    [40269]={.49,.04,-.08},[28252]={.52,-.17,-.09},[57005]={.57,-.36,-.09},
    [0x405767FB]={-.1,.01,0},[0x113109AF]={-.21,.01,.06},[0x501587A3]={-.34,-.05,.09},
    [64729]={.42,.04,.05}}
local function native(method,sig,h,id)
    local pos=pose[id]
    if method=="PED::GET_PED_BONE_INDEX" then return if pos then id%4096 else -1 end
    assert(method=="PED::GET_PED_BONE_COORDS" and pos)
    return 30+pos[1],60-pos[3],7+pos[2]
end
local function capture(id)
    return assert(F.capture(native,1,true,{26,69,9,id},30,60,7,id))
end
local record={}
for k,id in ipairs({31086,45509,61163,18905,0x113109AF,64729}) do
    F.append(record,if k==1 then "Head" elseif k==5 then "Tail" else "Left arm",id,capture(id),10+k,nil,false,(k-1)%4+1)
end
local latest=F.details(record,"Dog #8")
assert(#latest.frames==5 and latest.part=="Left foreleg" and latest.joint==23 and latest.severity==2)
assert(latest.frames[2].part=="Tail" and latest.frames[3].severity==4)
assert(F.details(record,"Mockingbird #7").part=="Left wing")
assert(F.details(record,false).part=="Left clavicle")
local points={}
for i,frame in ipairs(latest.frames) do
    local r=sample("Dog #8",frame)
    assert(r.mode=="Partial pose" and r.bearing and r.located and #r.hits==3)
    local key=math.round(r.hits[1][1])..","..math.round(r.hits[1][2])
    assert(not points[key],"duplicate marker "..key)
    points[key]=i
    local z=sample("Dog #8",frame,2.4,2.25)
    assert(math.abs(z.hits[1][1]-360)<.001 and math.abs(z.hits[1][2]-282.5)<.001)
end
local missing=sample("Dog #8",{region="Right leg",bone=36864,pose=capture(36864)})
assert(missing.mode=="Partial pose" and not missing.located and missing.bearing and missing.estimated and #missing.hits==0)
-- This rig's paired forelimbs have the reverse lateral sign. With no measured
-- hind legs, both rear feet must still point down from the pelvis.
for _,region in ipairs({"Left leg","Right leg"}) do
    local mesh=sample("Dog",{region=region,pose=capture(36864):gsub("22,[%d,%-]+","")},0)
    assert(mesh.colored>0 and mesh.cy>565/2 and not mesh.estimated,"inverted partial animal rig")
end
local old=F.details({track="Head/31086/1/|Right arm/40269/0/"})
assert(old.part=="Head" and old.frames[2].part=="Right upper arm" and not old.severity)
local ref=sample(false,old)
assert(ref.mode=="Reference pose" and ref.colored>0 and #ref.hits==0)
local none=sample(false,{bone=31086})
assert(not none.located and none.colored==0)
print("PASS newest five frames, per-hit severity, exact joints and source, camera focus, old saves and missing observations")

-- Test shape separately from the name catalog. An airborne bird rig has
-- short trailing feet, and cannot stand in for a chicken or a wading bird.
local shapes={}
for _,name in ipairs({"Chicken","Leonida Wild Hen","Leonida Wild Tom","Flamingo","Heron","Duck","Pelican",
    "Juvenile American Alligator","Crocodile","Caiman","Iguana","Monitor","Manatee","Whale"}) do
    local view=sample(name,{},F.openAngle({},name))
    assert(view.mode=="Reference pose" and view.n<1400 and not shapes[view.shape],name)
    shapes[view.shape]=true
    local head=sample(name,{region="Head"},0)
    local tail=sample(name,{region="Tail"},0)
    assert(head.colored>0 and tail.colored>0 and not head.located and not tail.located,name)
    local frame=sample(name,latest.frames[1],.86,2.25)
    local expected=if name=="Manatee" or name=="Whale" then "Recorded pose" else "Partial pose"
    assert(frame.mode==expected and frame.bearing and frame.located and #frame.hits==3,name)
    assert(math.abs(frame.hits[1][1]-360)<.001 and math.abs(frame.hits[1][2]-282.5)<.001,name)
end
for _,bird in ipairs({"Chicken","Leonida Wild Hen","Leonida Wild Tom","Heron","Duck","Pelican","Flamingo"}) do
    local head=sample(bird,{region="Head"},0)
    local wing=sample(bird,{region="Right arm"},0)
    local foot=sample(bird,{region="Right leg"},0)
    assert(head.cy+80<wing.cy and wing.cy+28<foot.cy,bird.." ground stance")
end
local hen=sample("Leonida Wild Hen",{region="Tail"},0)
local tom=sample("Leonida Wild Tom",{region="Tail"},0)
assert(hen.cy>tom.cy+50,"turkey hen should carry a closed, lowered tail")
print("PASS folded wings, standing silhouettes, distinct tails and legacy partial hits on 14 wildlife profiles")
