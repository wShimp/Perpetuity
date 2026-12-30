-- Only a confirmed tag can open a section. Scrolling on the hub has no effect.
local Pointer=require("../src/wallpointer")
local Camera={}
function Camera.overview(v,listeners,w,h,advance)
    local c=assert(v.canvas)
    local p=c.pointer
    assert(v.tabs and Pointer.home(c) and c.z==1.055)
    assert(p.x==800 and p.y==450 and not c.focus)
    listeners["inperpetuity.wall.pointer"]({w=w,h=h,x=w/2,y=h/2,dx=0,dy=0,wheel=-9,relative=true})
    advance(3)
    assert(Pointer.home(c) and not next(c.views) and c.z==1.055)
    assert(p.x==800 and p.y==450)
end
function Camera.read(v,tap,advance)
    local c=assert(v.canvas)
    local id=assert(c.focus)
    assert(Pointer.home(c) and not next(c.views))
    local x,y=c.pointer.x,c.pointer.y
    tap("ENTER")
    advance(2)
    assert(c.active and c.focus==id and c.z==1)
    assert(c.views[id] and next(c.views)==id and not next(c.views,id))
    if id==1 then
        for _,hit in ipairs(c.states[id].pointer.hits) do
            if not hit.id:find("^paper:action") then continue end
            local u,d=Pointer.screen(c,id,hit.x,hit.y)
            assert(u-hit.w>=0 and d+hit.h<900,"off-screen contract action")
        end
    end
    assert(math.abs(x-c.pointer.x)<.01 and math.abs(y-c.pointer.y)<.01)
end
return Camera
