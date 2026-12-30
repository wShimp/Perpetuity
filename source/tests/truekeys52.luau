-- Offline only. Simulate keyboard edges, delayed GTA aliases and a real pad.
local Controller=require("../src/controller")
local ControlPass=require("../src/controlpass")
local key,button,alias
local function keyboard(k) return key==k end
local function physical(b) return button==b end
local input={is_down=keyboard,just_pressed=keyboard,pad_is_down=physical,pad_just_pressed=physical}
local blocked={}
local function call(name,_,group,id)
    if name=="0x6A8DA5B50C5DE432" then return alias==id end
    if name=="0xACD84A9C13C36472" then return 0 end
    assert(group==0 or group==2)
    assert(name=="PAD::DISABLE_CONTROL_ACTION" or name=="PAD::SET_INPUT_EXCLUSIVE")
    blocked[id]=true
end
local block,guard=ControlPass({native={call=call},input=input},error)
local function tick(capturing,k)
    key=k
    table.clear(blocked)
    if capturing then block() end
    guard(capturing,.02)
    for _,id in ipairs({0x43DBF61F,0x308588E6,0x37933367,0x22A3B800,0xC7B5340A,0x156F7119,
        0x911CB09E,0x4403F97F,0xAD7FCC5B,0x65F9EC5B,0x1F8EEF84,0x5418D8AB,
        0xCBD5B26E,0x110AD1D2,0xE624C062,0x91E9231C,0xE885EF16,0x17BEC168,0x8CC9CD42}) do
        assert(not blocked[id],"blocked menu navigation")
    end
end
for _,k in ipairs({"E","Q","SPACE","ENTER","BACKSPACE","RIGHT","LEFT","UP","DOWN"}) do
    tick(false,k) assert(not next(blocked),"captured free-roam "..k)
end
for k,id in pairs({Q=0x970EED9E,RIGHT=0x35FE20E3,LEFT=0xCD5E4FF4,UP=0x59E9DC49,DOWN=0x7DBCD016,BACKSPACE=0xF1142FE4}) do
    tick(true,k) assert(blocked[id],"unprotected action on "..k)
    tick(false) assert(not next(blocked),"unnecessary capture after "..k)
end
tick(true,"E")
assert(blocked[0x8FD015D8] and blocked[0x41AC83D1],"missing movement or loot guard")
for n=1,16 do
    tick(false)
    if n<=10 then assert(blocked[0x41AC83D1],"late E loot escaped") end
    assert(not blocked[0x8FD015D8] and not blocked[0x07CE1E61] and not blocked[0xF84FA74F],"movement, fire or aim leaked into release guard")
end
assert(not next(blocked),"E release guard failed to expire")
tick(true,"SPACE") tick(false)
assert(not next(blocked),"Space started an E release guard")

local pad=Controller(input,{padOpen=true},call,function() end)
local function sample(k,id,b)
    key,alias,button=k,id,b
    pad.sample(true,false,.02)
end
local function mirror(k,id,b)
    sample(k)
    assert(not pad.pressed(b))
    sample(nil,id)
    assert(not pad.pressed(b),"delayed GTA alias duplicated "..k)
    sample(nil,id)
    assert(not pad.pressed(b))
    for _=1,16 do sample() end
    sample(nil,nil,b)
    assert(pad.pressed(b),"real pad input lost after "..k)
    sample()
end
mirror("E",0x17BEC168,"RB")
mirror("Q",0xE885EF16,"LB")
mirror("SPACE",0xC7B5340A,"A")
mirror("W",0x911CB09E,"DPAD_UP")
mirror("A",0xAD7FCC5B,"DPAD_LEFT")
mirror("S",0x4403F97F,"DPAD_DOWN")
mirror("D",0x65F9EC5B,"DPAD_RIGHT")
print("PASS TrueKeys capture, E release window, menu controls, E/RB and Space/A aliases, real controller")

-- Use separate keyboard and controller states. A keyboard A moves left,
-- while a physical Xbox A / PlayStation Cross confirms the selected tag.
local axes,held,tap={}, {}, nil
input.pad_axis=function(k) return axes[k] end
input.pad_is_down=function(b) return held[b]==true end
input.pad_just_pressed=function(b) return tap==b end
input.pad_connected=function() return true end
input.pad_type=function() return "dualsense" end
local function frame(lx,ly,ry,aliasId)
    axes.LX,axes.LY,axes.RY=lx,ly,ry
    sample(nil,aliasId)
    tap=nil
end
local function expect(x,y,a,b)
    assert(math.abs(x-a)<.001 and math.abs(y-b)<.001, string.format("Wanted %.2f,%.2f got %.2f,%.2f",x,y,a,b))
end
local function pan(x,y)
    expect(x,y,pad.mapMove())
end
local function step(x,y,dt)
    expect(x,y,pad.move(dt or .02,true,true))
end
assert(pad.hasSticks() and pad.labels().accept=="Cross")
sample("A") assert(not pad.pressed("A"))
held.A=true frame() assert(pad.pressed("A"))
frame() assert(not pad.pressed("A"))
held.A=nil frame()
-- GTA may translate the stick into a second, digital edge on the same tick.
frame(1,.85,nil,0x65F9EC5B)
local dx,dy,radial=pad.point()
assert(radial and dx==1 and dy==-1)
frame(1,.37) expect(0,0,pad.point())
frame(1,.30) expect(1,0,pad.point())
frame(1,.43) expect(0,0,pad.point())
frame(-1,-1) expect(-1,1,pad.point())
frame(-1,-1) expect(0,0,pad.point())
pad.gate()
frame(-1,-1) step(0,0)
frame() step(0,0)
frame(0,-1) step(0,1)
frame(0,-1) step(0,0,.34)
frame(0,-1) step(0,1,.03)
frame(0,-1) step(0,1,.12)
frame(0,1) step(0,-1)
frame(-1,0) step(-1,0)
frame(0,0) step(0,0)
print("PASS independent WASD and pad confirm, radial stick sectors, menu hold, repeat and immediate turn")

frame(.20,.20,.28) pan(0,0) assert(pad.mapZoom(.02)==0)
frame(.65,0,.53) pan(.5,0) assert(pad.mapZoom(.02)==0)
frame(1,1,.7) pan(.707,-.707) assert(pad.mapZoom(.02)==1)
frame(1,1,.46) pan(.707,-.707) assert(pad.mapZoom(.33)==0)
frame(1,1,.51) assert(pad.mapZoom(.04)==1)
frame(1,1,1) assert(pad.mapZoom(.16)==1)
frame(-1,-1,-1) pan(-.707,.707) assert(pad.mapZoom(.02)==-1)
pad.gate()
frame(-1,-1,-1) pan(0,0) assert(pad.mapZoom(1)==0)
frame(1,1,1) pan(0,0) assert(pad.mapZoom(1)==0)
frame(0,0,.25) pan(0,0) assert(pad.mapZoom(.02)==0)
frame(0,-1,-1) pan(0,1) assert(pad.mapZoom(.02)==-1)
frame(0,0,0) pan(0,0) assert(pad.mapZoom(.02)==0)
held.DPAD_UP=true held.DPAD_LEFT=true held.RB=true
frame() pan(-.707,-.707) assert(pad.mapZoom(.02)==1)
frame() pan(-.707,-.707) assert(pad.mapZoom(.02)==0)
pad.gate()
frame() pan(0,0) assert(pad.mapZoom(.5)==0)
table.clear(held)
frame() pan(0,0) assert(pad.mapZoom(.01)==0)
tap="DPAD_RIGHT" frame() pan(1,0)
frame() pan(0,0)
tap="LB" frame() assert(pad.mapZoom(.02)==-1)
frame() assert(pad.mapZoom(.02)==0)
-- The button-only path receives a baseline, followed by a full tap
-- and release between ticks. Its opener must never move or zoom the map.
input.pad_connected=function() return false end
local bridge
local direct=Controller(input,{padOpen=true},call,function() end,{
    on=function(_,f) bridge=f end,emit=function() end,
})
assert(not direct.hasSticks())
direct.listen(true,.02)
local function packet(nav) bridge({down=false,nav=nav}) end
packet(32+4)
direct.sample(true,false,.02)
expect(0,0,direct.mapMove()) assert(direct.mapZoom(.02)==0)
packet(0)
direct.sample(true,false,.02)
packet(32+4) packet(0)
direct.sample(true,false,.02)
expect(0,1,direct.mapMove()) assert(direct.mapZoom(.02)==-1)
direct.sample(true,false,.02)
expect(0,0,direct.mapMove()) assert(direct.mapZoom(.02)==0)
print("PASS map pan, RY zoom, bumper fallback, independent gating and DualSense pulses")
