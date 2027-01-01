-- Exercise the packaged input, draw and alert modules with an in-memory surface.
local _,_,cfg,_,Display,Mail=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
local crew=require("../release/Perpetuity/scripts/lib/inperpetuity_crew")
local content=require("../release/Perpetuity/scripts/lib/inperpetuity_content")
local Pointer,Paper=crew.pointer,crew.modules.paperWall
local function noop() end
local key,held,axis=nil,nil,{}
local events={}
local input={
    is_down=function(k) return k==key end,just_pressed=function(k) return k==key end,
    pad_is_down=function(k) return k==held end,pad_just_pressed=function() return false end,
    pad_axis=function(k) return axis[k] or 0 end}
local vise={input=input,events={emit=noop,on=function(k,f) events[k]=f end}}
local pad=content.controller(input,cfg,noop,noop)
local reader=Pointer.open(vise)
local surface={
    viewport_size=function() return 1280,720 end,load_font=function(_,px) return px end,
    measure_text=function(s,f) return #s*(f or 13)*.48 end,
    draw_text=noop,draw_rect=noop,draw_line=noop,draw_image=function() return true end,
    push_clip_rect=noop,pop_clip_rect=noop}
local p=Pointer.new(true)
local ui={pointer=p,tabs=true,tab=3}
local function sample()
    pad.sample(true,false,.05)
    return reader.sample(ui,pad,.05,function(k,b) return key==k or pad.pressed(b) end)
end
local function mouse(x,y,wheel)
    events["inperpetuity.wall.pointer"]({x=x,y=y,w=1280,h=720,dx=0,dy=0,wheel=wheel})
    return sample()
end
local v={open=true,wall=true,tabs=true,tab=3,aimed=true,pointer=p,wallTime=1}
Display.draw(surface,v,.4)
assert(#p.hits==6)
held="DPAD_DOWN"
local dx,dy=sample()
assert(crew.yard.move(3,dx,dy)==4 and Pointer.snap(p,dx,dy) and p.hover=="hub:4")
for _=1,8 do dx,dy=sample() assert(dx==0 and dy==0) end
held=nil sample()
mouse(640,360,0)
mouse(1038,126,1)
assert(p.free and p.hover=="hub:5" and p.zoom==1)
key="LMB"
local _,_,enter=mouse(1038,338,0)
assert(enter and p.click and p.hover=="hub:6")
key=nil
local x=p.x
axis.LX=-1 axis.RY=-1 sample()
assert(p.x<x and p.free and p.zoom==-1)
axis={}
held="DPAD_LEFT"
dx,dy=sample()
assert(not p.free and Pointer.snap(p,dx,dy) and p.hover=="hub:3")
held=nil sample()
ui.category=1 ui.features=1
held="DPAD_RIGHT"
dx,dy=sample()
crew.wallOptions.input(ui,dx,dy,false)
assert(ui.category==2)
for _=1,5 do dx,dy=sample() crew.wallOptions.input(ui,dx,dy,false) end
assert(ui.category==2)
reader.close()

-- VISE sends mouse look as a virtual right stick when F2 is active.
-- Mouse-like motion must drive dragging, never drive simultaneous zoom.
do
    local device="VISE Virtual Controller"
    input.pad_name=function() return device end
    held=nil key=nil axis={RX=.5,RY=.25}
    ui.canvas=true p.x,p.y=800,450
    sample()
    assert(p.mouseMoved and p.free and p.x==828 and p.y==436 and p.zoom==0 and not p.stickZoom)
    key="LMB" sample()
    assert(p.drag and p.dragX==28 and p.dragY==-14)
    key=nil axis={} sample()
    assert(not p.click and not p.mouseMoved and p.x==856 and p.y==422)
    device="XInput Controller" axis={RX=.75,RY=1} sample()
    assert(p.stickZoom and p.zoom>0 and not p.mouseMoved and p.x==856 and p.y==422)
    device="VISE Virtual Controller"
    events["inperpetuity.wall.pointer"]({x=800,y=450,w=1600,h=900,dx=5,dy=7,wheel=0,relative=true})
    sample()
    assert(p.x==861 and p.y==429 and p.zoom==0)
    sample()
    assert(p.x==861 and p.y==429 and not p.mouseMoved,"late duplicate virtual motion")
    reader.close()
    ui.canvas=nil input.pad_name=nil axis={}
end

-- A tab lights up under the cursor before a click. The selected setting
-- and its value share a single target and painted stroke.
do
    local O=crew.wallOptions
    local q={category=1,features=1,pointer={free=true}}
    local settings={}
    for i=1,31 do settings[i]={"Setting"..i,"Value"..i,"help"} end
    local function inspect()
        local hits,text,lines={},{},{}
        local pane={settings=settings,selected=q.features or q.option,pointer=q.pointer,editing=q.setting}
        O.view(q,pane)
        pane.hit=function(id,x,y,w,h) hits[id]={x=x,y=y,w=w,h=h} end
        local function label(s,x,y,w,tone,font)
            if font~=33 then text[s]={x=x,y=y,w=w,c=tone} end
        end
        local function line(x,y,x2,y2,c,b)
            if x2-x>400 then table.insert(lines,{x=x,y=y,w=x2-x,c=c,b=b}) end
        end
        assert(O.draw(pane,line,label,function(n) return n end,noop,function() return true end,noop))
        return hits,text,lines
    end
    for category,title in ipairs({"Gameplay","Display","Alerts & jobs","System","Sandbox"}) do
        local old=q.category
        q.pointer.hover="cat:"..category
        O.input(q,0,0,false)
        local hits,text=inspect()
        assert(q.category==old and hits[q.pointer.hover] and text[title].c[3]<.4)
        O.input(q,0,0,true)
        assert(q.category==category and q.atTab)
        q.pointer.hover="opt:"..(q.features or q.option)
        O.input(q,0,0,false)
        local rows,copy,bars=inspect()
        assert(not q.atTab and #bars==({18,12,10,7,11})[category])
        if category==2 then
            assert(rows["opt:23"] and rows["opt:23"].y<rows["opt:2"].y)
            assert(rows["opt:2"].y<rows["opt:30"].y and rows["opt:30"].y<rows["opt:31"].y and rows["opt:31"].y<rows["opt:3"].y)
            assert(rows["opt:21"] and rows["opt:21"].y>rows["opt:8"].y)
        elseif category==3 then
            assert(not rows["opt:21"] and rows["opt:12"] and rows["opt:20"])
        end
        local seen=0
        for id,h in pairs(rows) do
            local i=id:match("^opt:(%d+)$")
            if not i then continue end
            local name,value=copy["Setting"..i],copy["Value"..i]
            assert(name.x>=h.x and name.x+name.w<value.x and value.x+value.w<=h.x+h.w)
            assert(value.x<500 and value.y>h.y and value.y+22<h.y+h.h)
            if id==q.pointer.hover then
                assert(name.c==value.c and bars[1].c==name.c and bars[1].b>2 and bars[1].y>value.y+22)
            end
            seen+=1
        end
        assert(seen==#bars)
        if category==2 then
            q.pointer.hover="opt:13"
            O.input(q,0,0,false)
            q.pointer.free=false
            O.input(q,0,1,false)
            assert(q.option==21,"directional navigation skipped the recording switch")
            q.pointer.free=true
            q.pointer.hover="opt:21"
            local _,_,activate=O.input(q,0,0,true)
            assert(activate and q.option==21)
        end
    end
    q.pointer.hover="cat:4"
    O.input(q,0,0,true)
    q.setting={}
    local targets=inspect()
    assert(targets["opt:15"] and targets["opt:16"] and not targets.dec and not targets.inc and not targets.apply)
print("PASS Options / five tab hover colors / 58 row strokes, tighter value alignment and edit targets")
end

-- Reading the offer or zooming during completion cannot consume a stamp.
local w={dogVersion=1,dogSent=0,letters={},oldMail={},feed={},world=1,t=1}
local chapter=Mail.open(w)
local rt={}
ui={tab=1,choice=0,mail=1,pointer=Pointer.new(false)}
v={open=true,wall=true,tab=1,inbox={},total=1,pointer=ui.pointer,wallTime=2,
    row={num="01"},opening=Mail.read(1),primary="Accept",secondary="Decline"}
local function frame()
    v.wallTime+=.05
    rt.view=v
    Paper.view(v,ui,w,rt)
    Display.draw(surface,v,.4)
end
for _=1,10 do frame() end
assert(not v.stamp and #ui.pointer.hits==2)
assert(Mail.finish(w,{chapter=chapter,site=1,name="Test"},1500,2,false))
for _=1,5 do Paper.view({open=false},ui,w,rt) end
assert(w.dogStamps and not rt.dogMotion)
v.primary=nil v.secondary=nil v.closing=Mail.read(2)
for _=1,3 do frame() end
assert(w.dogStamps and not v.stamp.impact)
for _=1,14 do frame() end
assert(v.stamp.recorded and not w.dogStamps)
Paper.view({open=false},ui,w,rt)
frame()
assert(not v.stamp)
local m=crew.modules.radio.open({storage={get=function() return {wire=true,phone=true} end}},cfg,noop)
local rows=table.create(19,false)
m.start() m.sync(rt) m.rows(rows,20)
assert(#rows==21 and not m.portrait and not m.route and not m.event and not rt.phone)
assert(rows[21][1]=="Poses and gunshot paths" and rows[21][2]=="On" and not rt.lightReports)
local options=require("../release/Perpetuity/scripts/lib/inperpetuity_people").options
local restart={option=22}
options.input(restart,0,0,true,nil,nil,error)
assert(restart.restartConfirm and not restart.restart)
options.input(restart,0,0,true,nil,nil,error)
assert(restart.restart and not restart.restartConfirm)
print("PASS packaged wall targets, pad edge, cursor, zoom, settings, deferred stamp and retired phone route")
