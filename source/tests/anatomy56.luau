-- A fresh native impact must agree with the damaged bone to move the
-- wireframe marker. Test persistence and rendering as well as path labels.
local F=require("../src/figure")
local report=require("../src/injuries")
local Reports=require("../src/reports")
local tags={11816,24816,24818,39317,31086,45509,61163,18905,40269,28252,57005,58271,63931,14201,2108,51826,36864,52301,20781}
local pose={{0,0,0},{0,.17,0},{0,.38,-.03},{0,.55,0},{0,.69,0},
    {.197,.49,0},{.27,.205,0},{.35,-.06,0},{-.197,.49,0},{-.27,.205,0},{-.35,-.06,0},
    {.1,-.04,0},{.12,-.46,0},{.16,-.87,0},{.19,-.94,.14},
    {-.1,-.04,0},{-.12,-.46,0},{-.16,-.87,0},{-.19,-.94,.14}}
local function call(name,sig,h,k)
    if name=="PED::GET_PED_BONE_INDEX" then return table.find(tags,k) or -1 end
    if name=="PED::GET_PED_BONE_COORDS" then
        local q=pose[table.find(tags,k)]
        return 10+q[1],20-q[3],2+q[2]
    end
end
local function shot(region,bone,grade,x,y,z,from,animal)
    local raw={}
    local s=F.capture(call,42,false,{from or 10,17,2+y,bone,{10+x,20-z,2+y}},10,20,2,bone)
    F.append(raw,region,bone,s,17,nil,false,grade,true)
    local view=report(F.details(raw,animal),animal)
    local frame=view.frames[1]
    assert(view.path==frame.path and frame.part==view.part and view.region==frame.region)
    assert(frame.bone==bone and not raw.path and frame.projectile)
    return frame
end
local chest=shot("Torso",24818,4,.055,.363,.106)
assert(chest.path=="Upper ribs, Left lung, Heart",chest.path)
local other=shot("Torso",24818,4,-.08,.363,.106)
assert(other.path=="Upper ribs, Right lung",other.path)
local light=shot("Torso",24818,1,.055,.363,.106)
assert(not light.path and light.injury=="Soft tissue wound")
local pelvis=shot("Pelvis",11816,3,-.04,.05,.088)
assert(pelvis.path=="Pelvis, Lower intestine",pelvis.path)
local groin=shot("Left leg",58271,3,.012,-.049,.067)
assert(groin.part=="Groin" and groin.region=="Pelvis" and groin.path:find("Groin"))
local thigh=shot("Left leg",58271,3,.111,-.24,.06)
assert(thigh.part=="Left thigh" and thigh.path=="Left femur")
local stray=shot("Left leg",58271,3,.01,-.05,2)
assert(stray.part=="Left thigh" and not stray.pose:find("28,",1,true))
local dog=shot("Left leg",58271,3,.012,-.049,.067,nil,"German Shepherd")
assert(not dog.path and dog.part=="Left hind leg")
local camera=F.openAngle(groin)
local hitX,hitY
local function dot(x,y) hitX=x hitY=y end
local function skip() end
local _,bearing,located=F.draw(skip,dot,skip,0,0,740,575,groin,nil,true,camera,1)
assert(hitX and hitY and bearing and located)
local a,b=hitX,hitY
F.draw(skip,dot,skip,0,0,740,575,thigh,nil,true,camera,1)
assert((hitX-a)^2+(hitY-b)^2>20^2,"impact marker stayed on hip")
do
    local function segment(record,yaw,pet)
        local dx
        local function line(x,y,u,v,_,width)
            if width~=4.5 then return end
            assert(x>0 and x<427 and u>0 and u<427 and y>0 and y<586 and v>0 and v<586)
            dx=u-x
        end
        local _,_,_,_,inside=F.draw(line,skip,skip,0,0,427,586,record,pet,false,yaw,1)
        assert(inside==(dx~=nil))
        return dx
    end
    local side=math.pi*.5
    assert(segment(chest,side)>24 and segment(chest,-side)<-24,"path did not rotate with pose")
    local stale=table.clone(chest)
    stale.projectile=false
    assert(not segment(stale,side),"gunshot leaked into an identical non-projectile pose")
    stale.projectile=true
    stale.pose=chest.pose:gsub("22,%-?%d+,%-?%d+,%-?%d+","")
    assert(not segment(stale,side),"invented a source")
    stale.pose=nil
    assert(not segment(stale,side) and not segment(dog,side,"German Shepherd"),"invented human anatomy")
    assert(segment(chest,side)>24)
    print("PASS body-clipped shot segment turns in 3D, no melee, missing-pose or missing-source path")
end
local t,raw={t=8},{}
local counter=0
local function native(n,s,h,k,...)
    if n=="PED::GET_PED_LAST_DAMAGE_BONE" then buffer.writeu32(k,0,58271) return true end
    if n=="MISC::_GET_NUMBER_OF_BULLETS_IMPACTED_ENTITY" then return 1 end
    if n=="ENTITY::GET_LAST_ENTITY_TO_DAMAGE_ENTITY" then return 1 end
    if n=="ENTITY::GET_ENTITY_HEALTH" then return 35 end
    if n=="PED::GET_PED_MAX_HEALTH" then return 100 end
    if n=="WEAPON::GET_PED_LAST_WEAPON_IMPACT_COORD" then
        assert(h==1 and s=="h,buf->b")
        counter+=1
        buffer.writef32(k,0,10.008) buffer.writef32(k,4,19.93) buffer.writef32(k,8,1.955)
        return true
    end
    return call(n,s,h,k,...)
end
local api=Reports(t,{detail=function() return raw end},{me=1},native,function(h) return 10,if h==1 then 17 else 20,2 end,skip)
local actor={identity={uid=72},hitHP=100}
api.observe(42,actor,false,true,true)
api.observe(42,actor,false,true,true)
local r=report(F.details(raw))
assert(counter==1 and #r.frames==1 and r.part=="Groin" and r.path)
print("PASS human path, mirrored lungs, organs, limb, groin, off-target rejection, camera, native capture and animal isolation")

do
    local _,catalog,_,_,display=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
    local parts=require("../release/Perpetuity/scripts/lib/inperpetuity_people")
    local locale=require("../release/Perpetuity/scripts/lib/inperpetuity_world").locale
    display.useGroups(catalog.groups)
    local raw={}
    parts.figure.append(raw,chest.region,chest.bone,chest.pose,5,nil,false,4,true)
    local mark=raw.track
    local person={uid=5,name="Jess Moss",owner="Civilian",group="Civilian",role="Local",
        status="Wounded",where="Street",age="Just now",report=parts.injuries(parts.figure.details(raw,false),false)}
    local v={people={person},selected=1,first=1,total=1,tab=5,wall=true,open=true,wallTime=1,
        likeness={uid=5},studio={draw=function()return true end},memory={trait="Bold",bond="Rival"}}
    local labels,tint={},false
    local surface={viewport_size=function() return 1280,720 end,
        draw_rect=skip,draw_image=function()return true end,
        load_font=function(_,n)return n end,measure_text=function(s,f)return #s*f*.46,f end,
        draw_text=function(x,y,s,_,_,_,_,f)
            if x>=815 and y>=115 and y<655 then
                assert(x+#s*f*.46<1202 and (y>=320 or x+#s*f*.46<1032),"text crossed the portrait or edge: "..s)
            end
            table.insert(labels,s)
        end,
        draw_line=function(_,_,_,_,r,g,b)
            if r==1 and g==.36 and b==.12 then tint=true end
        end}
    for _,lang in ipairs({"en","fr","es"}) do
        locale.select(lang)
        table.clear(labels) tint=false
        display.draw(surface,v,math.pi*.5)
        assert(tint and table.find(labels,locale.text("Simulated path")))
        assert(table.concat(labels," "):find(locale.text(chest.path),1,true),table.concat(labels," / "))
    end
    locale.select("en")
    assert(mark==raw.track and not raw.path and not raw.injury)
    print("PASS People wireframe and path on the same wall, portrait clearance, three languages")
end
