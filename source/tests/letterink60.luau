-- Exercise the real baked masks with a new view each frame, like camera input.
local _,World,_,_,Display,Mail,Ink=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
local crew=require("../release/Perpetuity/scripts/lib/inperpetuity_crew")
local P=crew.modules.paperWall
local callbacks,live={},{}
local uploads,draws,allocated=0,0,0
local current,peak=0,0
local refuse=false
local ui={
    on_hud=function(f) table.insert(callbacks,f) end,
    canvas_create=function(w,h)
        assert(w<=1024 and h<=1024 and w>0 and h>0)
        allocated+=1 current+=1 peak=math.max(peak,current)
        live[allocated]=w*h*4
        return allocated
    end,
    canvas_update=function(id,pixels)
        assert(live[id]==buffer.len(pixels))
        uploads+=1
        return not refuse
    end,
    canvas_draw=function(id,x,y,w,h)
        assert(live[id] and x>=0 and y>=0 and w>0 and h>0)
        draws+=1 return true
    end,
    canvas_destroy=function(id) assert(live[id]) live[id]=nil current-=1 end
}
local frame={open=true,canvas={active=true,focus=1,views={}}}
local function front() return Display.prepareInk(frame) end
local ink=assert(Ink.bind(ui,front))
local function page(i,closed,amount)
    frame.canvas.views[1]={open=true,inbox={},scroll={},row={num=tostring(i)},total=50,
        opening=Mail.read(i*2-1),closing=closed and Mail.read(i*2) or nil,
        amount=amount,contract=if closed then nil else {base="$1500",tier=2,extras={"+$150 Stay unseen"}},
        enclosure="Visit the old garage. Ask for José, then report back."}
    for _,fn in ipairs(callbacks) do fn() end
    return ink.show(front(),870,80,1)
end
for _,lang in ipairs({"en","es","fr"}) do
    crew.modules.locale.select(lang,World)
    for i=1,50 do
        assert(page(i,false))
        local n=uploads
        assert(page(i,false) and uploads==n)
        assert(page(i,true,1500) and uploads>n)
        n=uploads
        assert(page(i,false) and uploads==n)
        assert(page(i,true,1500) and uploads==n)
        assert(page(i,true,2100) and uploads>n)
    end
end
assert(allocated<=8 and draws>0)
refuse=true
assert(not page(7,false),"failed upload must fall back to readable lines")
local stalled=uploads
refuse=false
for _=1,6 do assert(not page(7,false) and uploads==stalled,"retried a failed canvas while reading") end
frame.open=false
for _,fn in ipairs(callbacks) do fn() end
assert(not next(live) and uploads==stalled,"leaked an invalid ink handle")
frame.open=true
assert(page(7,false) and uploads>stalled,"ink did not recover on re-entry")
local recovered=uploads
assert(page(7,false) and uploads==recovered,"recovered ink was not reused")
ink.release()
assert(not next(live) and current==0 and peak<=8)
print("PASS reusable ink, all 50 jobs and replies in three languages, changed amounts, failed upload, re-entry and cleanup / peak handles",peak)
