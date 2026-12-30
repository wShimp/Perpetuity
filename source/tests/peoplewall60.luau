-- In-memory People list, hit geometry, colors and the shared wall camera.
local _,_,_,_,Display=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
local Crew=require("../release/Perpetuity/scripts/lib/inperpetuity_crew")
local Pointer=Crew.pointer
local function noop() end
local names={}
local surface={
    viewport_size=function() return 1600,900 end,load_font=function(_,px) return px end,
    measure_text=function(s,f) return utf8.len(s)*(f or 13)*.48 end,
    draw_rect=noop,draw_line=noop,draw_image=function() return true end,
    draw_text=function(x,y,s,r,g,b)
        if s:find("^Ava ") then names[s]={r,g,b} end
    end,push_clip_rect=noop,pop_clip_rect=noop}
local v={open=true,wall=true,tab=5,pointer=Pointer.new(false),wallTime=1,filter=2,first=1,total=10000,
    selected=1,people={},find={enabled=true,labels={"Recent","All families","All ranks"}}}
local function draw()
    table.clear(names)
    local list=Pointer.peopleList(v.find)
    Pointer.peopleRange(list,v.first,v.total)
    v.list=list
    v.people={}
    for i=1,math.min(v.total,list.count) do
        table.insert(v.people,{uid=i,name="Ava "..i,owner=if i%2==0 then "M7" else "Kolt",
            group="Kolt",role="Member",where="Street",age="Now",status="Seen"})
    end
    Display.draw(surface,v,.38)
    local hits={}
    for _,a in ipairs(v.pointer.hits) do
        assert(not hits[a.id] and a.y-a.h>=0 and a.y+a.h<=900)
        hits[a.id]=a
    end
    assert(not hits.less and not hits.more)
    return hits
end
local keys=draw()
assert(names["Ava 1"][1]==.93 and names["Ava 2"][1]==.99 and names["Ava 16"])
assert(keys["person:16"] and keys.filters and keys["people:scroll"])
assert(v.list.thumb==0 and v.list.size>=38)
local cam=Pointer.canvas()
cam.states[5]={pointer=v.pointer}
Pointer.select(cam,5) cam.views[5]=v
cam.x,cam.y=Pointer.regions[5].x,Pointer.regions[5].y
cam.z,cam.goal=1,1
local p=cam.pointer
p.x,p.y=Pointer.screen(cam,5,v.list.x,v.list.y+17)
local function sample(dy)
    p.y+=dy p.drag=true p.dragX,p.dragY=0,dy
    local id=Pointer.navigate(cam,.016,0,0,noop)
    assert(id==5 and cam.x==Pointer.regions[5].x and cam.y==Pointer.regions[5].y)
end
Pointer.navigate(cam,.016,0,0,noop)
sample(5)
assert(cam.dragOwner==5 and v.pointer.peopleFirst==Pointer.scrollPeople(v.list,v.list.y+22,17))
sample(690)
assert(v.pointer.peopleFirst==9985)
sample(-710)
assert(v.pointer.peopleFirst==1)
p.drag=false
Pointer.navigate(cam,.016,0,0,noop)
assert(not cam.dragOwner and not v.pointer.peopleFirst)
p.x,p.y=Pointer.screen(cam,5,keys["person:3"].x,keys["person:3"].y)
p.free,p.zoom=true,-1
Pointer.navigate(cam,.016,0,0,noop)
assert(v.pointer.peopleFirst==2 and cam.z==1)
cam.states[5].first=2 p.zoom=1
Pointer.navigate(cam,.016,0,0,noop)
assert(v.pointer.peopleFirst==1 and cam.z==1)
p.zoom=0
v.find.col=0
keys=draw()
assert(keys["filter:3:+"] and keys["filter:0:-"] and keys["person:12"] and names["Ava 12"])
assert(keys["filter:3:+"].y+keys["filter:3:+"].h<keys["person:1"].y-keys["person:1"].h)
v.find.enabled=false v.filter=3
keys=draw()
assert(not keys["filter:2:+"] and keys["filter:1:-"] and keys["person:14"])
v.total=2
keys=draw()
assert(not keys["people:scroll"] and not keys["person:3"] and keys["person:2"])
print("PASS painted People list, gang colors, 10,000-contact scrollbar, fixed camera, contextual filters and short list")
