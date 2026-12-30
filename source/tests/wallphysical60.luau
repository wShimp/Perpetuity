-- Use the bundled bridge event contracts without touching a live input device.
local P=require("../release/Perpetuity/scripts/lib/inperpetuity_crew").pointer
local Controller=require("../release/Perpetuity/scripts/lib/inperpetuity_content").controller
local listeners,watch={},{}
local axes,buttons,keys={},{},{}
local connected,clock,renewals=true,100,0
local function noop() end
local function no() return false end
local vise={
    input={
        pad_connected=function() return connected end,
        pad_backend=function() return "gameinput" end,
        pad_type=function() return "generic" end,
        pad_axis=function(k) return axes[k] or 0 end,
        pad_is_down=function(k) return buttons[k] or false end,
        pad_just_pressed=no,
        is_down=function(k) return keys[k] or false end,
        just_pressed=no,
    },
    events={
        on=function(k,f) listeners[k]=f end,
        emit=function(k,v)
            watch[k]=v.active
            if k=="inperpetuity.pad.watch" and v.active then renewals+=1 end
        end,
    },
    perf={now_ms=function() return clock end}
}
local pad=Controller(vise.input,{padOpen=true},noop,noop,vise.events)
local reader=P.open(vise)
local c=P.canvas()
local p=c.pointer
local ui={canvas=c,pointer=p,tabs=false,tab=7}
local function tick(dt)
    clock+=20
    pad.sample(true,false,dt or .02)
    return reader.sample(ui,pad,dt or .02,function(_,b) return pad.pressed(b) end)
end
local function mouse(dx,dy,wheel,x,y,old)
    listeners["inperpetuity.wall.pointer"]({x=x or 640,y=y or 360,w=1280,h=720,
        dx=dx,dy=dy,wheel=wheel,relative=not old})
end
local function packet(x,y,z,nav)
    listeners["inperpetuity.pad.cross"]({down=false,nav=nav or 0,drive=false,lx=x,ly=y,ry=z})
end
tick()
assert(watch["inperpetuity.wall.watch"] and watch["inperpetuity.pad.watch"])
mouse(10,8,1) mouse(6,-16,2)
tick()
assert(p.x==820 and p.y==440 and p.free and p.mouseMoved and not p.stickMoved)
assert(p.zoom==3 and p.wheelMoved and not p.stickZoom)
mouse(0,0,-2,642,370) tick()
assert(p.x==820 and p.y==440 and not p.mouseMoved and p.zoom==-2)
keys.LMB=true
mouse(0,0,0) tick()
assert(not p.click and not p.drag and p.x==820 and p.y==440)
keys.LMB=nil
local _,_,clicked=tick()
assert(clicked and p.click and not p.drag and p.x==820 and p.y==440 and not p.focus)
keys.LMB=true tick()
mouse(16,-8,0) tick()
assert(p.drag and p.dragX==20 and p.dragY==-10 and not p.click)
keys.LMB=nil tick()
assert(not p.click and not p.drag and not p.mouseMoved)
mouse(0,0,0,652,364,true) tick()
local x,y=p.x,p.y
mouse(0,0,0,640,360,true) tick()
assert(p.x==x and p.y==y and not p.mouseMoved,"a legacy cursor recenter moved the wall pointer")
mouse(640,0,0) tick()
assert(p.x==1599,"a canvas region must keep the 1600-wide cursor range")
p.x=800
axes.LX,axes.LY,axes.RY=.8,.8,1
tick()
assert(p.stickMoved and not p.mouseMoved and p.x>800 and p.y<y and p.stickZoom and p.zoom==.12)
pad.gate()
local start=p.x
tick(0)
assert(p.stickMoved and p.x>start and p.zoom==.12 and p.elapsed==.02,"selection or frozen game time stopped analog movement")
axes={}
tick()
assert(p.zoom==0 and not p.stickMoved and not p.stickZoom)
local before=renewals
for _=1,60 do tick(0) end
assert(renewals>=before+2,"frozen game clock expired the controller lease")
packet(-1000,0,-1000,0)
tick()
start=p.x
packet(-1000,0,-1000,1)
local _,_,enter=tick()
assert(p.x<start and p.zoom==-.12 and not enter,"GameInput fallback should supply axes only")
axes.LX,axes.RY=1,1
start=p.x
tick()
assert(p.x>start and p.zoom==.12,"a native fallback overrode an active VISE stick")
axes={}
for _=1,45 do tick() end
assert(not p.stickMoved and p.zoom==0,"a stale stick packet kept moving")
connected=false tick()
packet(0,0,0) tick()
packet(1000,0,1000,1)
local _,_,accept=tick()
assert(accept and p.stickMoved and p.zoom==.12 and pad.hasSticks())
reader.close()
pad.listen(false)
assert(not watch["inperpetuity.wall.watch"] and not watch["inperpetuity.pad.watch"])
mouse(123,32,4)
tick()
assert(not p.mouseMoved and not p.stickMoved and not p.wheelMoved)
print("PASS physical bridge contracts / accumulated first motion, recenter, drag, notches, continuous VISE and DualSense axes, stale input and release")
