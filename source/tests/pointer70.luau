local P=require("../src/wallpointer")
local ptr=P.new(true)
ptr.free=true
local v={pointer=ptr,open=true,tabs=true}
local n,created,updated,shown,destroyed=0,0,0,0,0
local function count() n+=1 end
local ui={viewport_size=function() return 1600,900 end,draw_rect=count,draw_line=count}
P.draw(ui,v)
assert(n==34)
ptr.drag=true n=0
P.draw(ui,v)
assert(n==46)
n=0
function ui.canvas_create(w,h)
    assert(w==64 and h==64)
    created+=1
    return 31
end
function ui.canvas_update(handle,rgba)
    assert(handle==31 and buffer.len(rgba)==64*64*4)
    local full,outline=0,0
    for i=0,4095 do
        if buffer.readu8(rgba,i*4+3)>0 then
            if buffer.readu8(rgba,i*4)>200 then full+=1 else outline+=1 end
        end
    end
    assert(full>100 and outline>100)
    updated+=1
    return true
end
function ui.canvas_draw(handle,x,y,w,h,r,g,b,a)
    assert(handle==31 and x==ptr.x-16 and y==ptr.y-16 and w==32 and h==32 and a==1)
    if ptr.drag then assert(g==.93) elseif ptr.hover then assert(b==.34) else assert(b==.91) end
    shown+=1
    return true
end
function ui.canvas_destroy(handle)
    assert(handle==31)
    destroyed+=1
end
for i=1,1000 do
    ptr.drag=i<=500
    ptr.hover=i%2==0
    ptr.x=300+i
    P.draw(ui,v)
end
assert(created==1 and updated==2 and shown==1000 and n==0)
ptr.x=1
P.draw(ui,v)
assert(n>0 and shown==1000)
ptr.x=300
v.canvas={active=true,focus=1}
n=0
P.draw(ui,v)
assert(destroyed==1 and n==34)
v.canvas=nil
ui.canvas_draw=function() return false end
n=0
P.draw(ui,v)
assert(destroyed==2 and n==34)
P.draw(ui,v)
assert(created==2 and n==68)
P.release(ui)
assert(destroyed==2)
print("PASS cursor 34/46 to 1 draw, 1000 frames, hover tint, edge and unsupported renderer fallback")
