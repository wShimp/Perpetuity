-- Packaged HUD, Classic and Experimental. Exercise redraws with the same
-- view content, a changing font, scarce canvases and an interrupted shuffle.
local bundle=require("../release/Perpetuity/scripts/InPerpetuity")
local C,D,Mail,Ink=bundle[2],bundle[5],bundle[6],bundle[7]
local crew=require("../release/Perpetuity/scripts/lib/inperpetuity_crew")
local content=require("../release/Perpetuity/scripts/lib/inperpetuity_content")
local components=require("../release/Perpetuity/scripts/lib/inperpetuity_people")
local classic=crew.modules.gameplay.classic(crew,components,content,D).display
D.useGroups(C.groups)
classic.useGroups(C.groups)
local count,probes,draws,uploads,destroyed=0,0,0,0,0
local size,factor=1,.46
local captions={}
local function reset()
    count,probes,draws=0,0,0
    table.clear(captions)
end
local function mark() draws+=1 end
local ui={
    viewport_size=function() return 1920*size,1080*size end,
    load_font=function(_,n) return n end,
    measure_text=function(s,f)
        if s=="M" then probes+=1 else count+=1 end
        return utf8.len(s)*(f or 13)*factor,f
    end,
    draw_rect=mark,draw_line=mark,
    draw_text=function(x,y,s)
        mark()
        captions[s]=x
    end,
}
local v={contact={name="Pat",disposition="Hostile"},
    siteCard={id="S4S",owner="San4San",action="Turf war",title="Parlor Apartments",
        offense=true,attackers=3,remaining=2,status="Leader down",hint="Clear the defenders"},
    notices={{title="Crew",body="Your crew is defending the garage.",pay="$150"},
        {title="Job",body="Target last seen at the port.",shortcut="Open contracts"}}}
for n=1,4 do
    reset()
    D.draw(ui,v)
    assert(captions.Pat and captions["Parlor Apartments"] and captions["Defenders  2"])
    if n==4 then
        print("Battle HUD width calls, ready checks, draws",count,probes,draws)
        assert(count==0 and probes<=5,"steady site text remeasured")
    end
end
local old=captions.Pat
factor=.41
reset()
D.draw(ui,v)
assert(count>0 and captions.Pat>old,"stale contact width after loading")
v.siteCard.remaining=1
reset()
D.draw(ui,v)
assert(captions["Defenders  1"] and not captions["Defenders  2"])

local r={uid=77,name="Grace",age="Now",where="Downtown",role="Member",group=C.groups.M7.label,owner="M7",status="Met"}
local page={open=true,tab=5,people={r},first=1,total=1,selected=1,filter=1,memoryAt=0,contactCount=6,memories={},eventAges={}}
for i=1,4 do page.memories[i]={text="Event "..i} page.eventAges[i]=i.."h" end
local function paint()
    reset()
    classic.draw(ui,page,0)
    assert(captions.Grace and captions["Event 4"])
    return draws
end
local original=paint()
local fail,lost=false,false
ui.canvas_create=function(w,h) assert(w==420 and h==212) return 8 end
ui.canvas_update=function(id,pixels)
    assert(id==8 and buffer.len(pixels)==420*212*4)
    assert(buffer.readu32(pixels,0)==0 and buffer.readu8(pixels,(30*420+200)*4+3)>0)
    uploads+=1 return not fail
end
ui.canvas_draw=function(id,x,y,w,h)
    if lost then error("Retired overlay") end
    assert(id==8 and math.abs(w-210*1.014*size)<.001 and math.abs(h-106*1.014*size)<.001)
    mark() return true
end
ui.canvas_destroy=function(id) assert(id==8) destroyed+=1 end
local fast=paint()
print("Classic People geometry and text submissions",original,fast)
assert(original-fast==337 and uploads==1)
for _=1,20 do assert(paint()==fast and uploads==1 and count==0) end
size=2
paint()
assert(uploads==1 and count>0)
size=1
classic.release(ui)
fail=true
assert(paint()==original and uploads==2 and destroyed==2)
assert(paint()==original and uploads==2,"refused upload retried")
classic.release(ui)
fail=false
lost=true
assert(paint()==original and uploads==3 and destroyed==3)
lost=false
assert(paint()==original and uploads==3,"invalidated logo retried")
classic.release(ui)
assert(paint()==fast and uploads==4)
classic.release(ui)
assert(destroyed==4)

local function flip(limit)
    local hooks,live={},{}
    local used,serial=0,0
    local c={active=true,focus=1,views={}}
    local view={open=true,canvas=c}
    local function front() return D.prepareInk(view) end
    local ink=Ink.bind({
        on_hud=function(fn) table.insert(hooks,fn) end,
        canvas_create=function(w,h)
            if used>=limit then return nil end
            used+=1 serial+=1 live[serial]=w*h*4 return serial
        end,
        canvas_update=function(id,pixels)
            assert(buffer.len(pixels)==live[id])
            uploads+=1 return true
        end,
        canvas_draw=function(id)
            if lost then error("Retired overlay") end
            assert(live[id]) return true
        end,
        canvas_destroy=function(id) assert(live[id]) live[id]=nil used-=1 end
    },front)
    local function show(i,hidden)
        c.views[1]={open=true,inbox={},scroll={},wallTime=1,stack=if hidden then {previous={},flip=1} else nil,
            opening=Mail.read(i*2-1),closing=Mail.read(i*2),amount=1500,count=2,
            enclosure="Visit the old garage. Ask for José, then report back."}
        uploads=0
        for _,fn in ipairs(hooks) do fn() end
        return ink.show(front(),870,80,1)
    end
    assert(show(1,false) and uploads==4,"first offer must be ready immediately")
    local old=front()
    assert(not show(2,true) and uploads==2,"hidden page should split uploads")
    if limit>=8 then assert(ink.show(old,870,80,1),"lost outgoing page")
    else assert(not ink.show(old,870,80,1),"partial old page reused") end
    assert(show(2,false) and uploads==2,"letter needed beyond the second frame")
    assert(show(2,false) and uploads==0)
    assert(not show(3,true) and uploads==2)
    assert(show(4,false) and uploads==4,"stale page after interrupted flip")
    lost=true
    assert(not show(4,false),"lost ink must use the line renderer")
    lost=false
    assert(not show(4,false) and uploads==0,"invalid ink retried while visible")
    view.open=false
    for _,fn in ipairs(hooks) do fn() end
    assert(used==0 and not next(live))
    view.open=true
    assert(show(4,false) and uploads==4,"ink did not recover on re-entry")
    ink.release()
    assert(used==0 and not next(live))
end
flip(8)
flip(4)
print("PASS font readiness, cached Classic signature, failed canvas and two-frame ink staging")
