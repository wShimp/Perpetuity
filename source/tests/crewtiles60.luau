-- Crew owns a single map. Tiles may move only to keep captions legible.
local Systems,C,cfg=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
local W=require("../src/crewwall")
local Geo=require("../src/siteview")
local Pointer=require("../src/wallpointer")
local S=Systems(C,cfg)
local w=S.new(715)
S.crew.identity(w)
local ui={tab=3,pointer=Pointer.new(false),wallTime=0}
local records={index={}}
function records:introductions() return {} end
local function nop() end
local function close(x,y) return math.abs(x-y)<.0001 end
W.open(ui,w,S,C,records,require("../src/team"),{siteView=Geo},require("../src/crewname"),cfg)
local t=ui.crewWall
local function render(n)
    local map,hits,dots=nil,{},{}
    local function image(key,x,y,sx,sy)
        if key=="terrain" then
            assert(not map,"more than one terrain")
            map={x=x,y=y,w=sx,h=sy}
        end
        return true
    end
    local v={pointer=ui.pointer,wallTime=ui.wallTime}
    Pointer.register(v)
    local record=v.hit
    v.hit=function(id,x,y,w,h)
        record(id,x,y,w,h)
        if w>14 then hits[id]=true end
    end
    assert(W.view(v,ui,w,S,C,records,{}))
    assert(W.draw(v,nop,function(x,y) table.insert(dots,{x,y}) end,nop,nop,
        function(size) return size end,nop,function(s,f) return #s*f*.45 end,image,{},nop))
    if n==0 then assert(not map and #t.land==0) return end
    local layout=t.layout
    assert(map and close(map.w/map.h,304/380))
    if n then assert(#layout==n) end
    for j,q in ipairs(layout) do
        assert(w.bases[q.i].owner==C.player and not C.sites[q.i].retired)
        local px,py=Geo.project(C.sites[q.i])
        assert(close(q.px,map.x+map.w*px/304) and close(q.py,map.y+map.h*py/380))
        local marker=false
        for _,d in ipairs(dots) do
            if close(d[1],q.px) and close(d[2],q.py) then marker=true break end
        end
        assert(marker,"missing geographic pin")
        if not t.peek and not t.detail then assert(hits["cw:site"..q.i],"missing tile "..q.i) end
        for k=1,j-1 do
            local b=layout[k]
            assert(math.abs(q.x-b.x)>=(q.w+b.w)/2 or math.abs(q.y-b.y)>=(q.h+b.h)/2,"tile overlap")
        end
    end
end
render(0)
local n=0
for i,site in ipairs(C.sites) do
    if site.retired then continue end
    assert(S.change(w,i,C.player,w.bases[i].head.uid,"Dispute"))
    n+=1
    render(n)
end
local original=t.layout
local pin=original[1]
local p=ui.pointer
p.free,p.x,p.y,p.hover=true,pin.px,pin.py,nil
local function input()
    W.input(ui,w,S,C,records,{},0,0,false,false,nop,nop,.016)
    ui.wallTime+=.25
end
input()
assert(t.peek==pin.i)
render(n)
assert(t.layout==original and t.tip and t.tip.site==pin.i)
p.zoom=1
input()
render()
assert(t.rosterZoom>1 and t.layout~=original)
for _,q in ipairs(t.layout) do
    if q.i==pin.i then assert(close(q.px,p.x) and close(q.py,p.y)) end
end
p.zoom=nil
for _,q in ipairs(original) do
    W.focus(ui,C.player,q.i)
    render()
    assert(t.detail==q.i and t.rosterZoom==t.rosterMax)
end
print("PASS Crew shared terrain, geographic pins, separate selectable tiles, cached hover and local focus",n)

-- Follow the actual cursor and hit list. Zoom from both a displaced title
-- and its dot, including interleaved idle frames while the map glides.
local c=Pointer.canvas()
c.states[3]=ui
Pointer.select(c,3)
local root=c.pointer
local rt={}
local function point(x,y,wheel,click)
    root.x,root.y=Pointer.screen(c,3,x,y)
    root.free,root.zoom,root.click=true,wheel or 0,click
    assert(Pointer.navigate(c,.03,0,0,nop)==3)
    assert(close(p.x,x) and close(p.y,y))
    W.input(ui,w,S,C,records,rt,0,0,click and p.hover~=nil,false,nop,nop,.03)
    ui.wallTime+=.03
    render()
end
for _,site in ipairs(original) do
    for _,pin in ipairs({true,false}) do
        W.focus(ui,C.player)
        p.free=true
        render(n)
        local x,y=if pin then site.px else site.x,if pin then site.py else site.y
        if pin then
            point(x,y,0,true)
            assert(t.detail==site.i and not rt.gpsSite)
            W.focus(ui,C.player)
            render(n)
        end
        point(x,y) point(x,y)
        assert(p.hover=="cw:site"..site.i and t.tip and t.tip.site==site.i)
        local gps
        for _,h in ipairs(p.hits) do if h.id=="cw:gps" then gps=h end end
        assert(gps)
        if pin then assert(math.max(x-t.tip.x-t.tip.w,t.tip.x-x)<=20) end
        for k=1,6 do
            point(x+(gps.x-x)*k/6,y+(gps.y-y)*k/6)
            assert(t.tip and t.tip.site==site.i,"lost the site on the way to GPS")
        end
        assert(not rt.gpsSite and p.hover=="cw:gps")
        point(gps.x,gps.y,0,true)
        assert(rt.gpsSite and rt.gpsSite.id==site.i)
        rt.gpsSite=nil
        W.focus(ui,C.player)
        render(n)
        point(x,y)
        for k=1,7 do point(x,y,1) point(x,y) end
        for k=1,6 do point(x,y) end
        local expanded
        for _,a in ipairs(t.layout) do
            if a.h>=340 then
                expanded=a.i
                assert(close(a.px,site.px) and close(a.py,site.py),"pin moved under zoom")
            end
        end
        assert(expanded==site.i,"expanded the wrong chart for "..site.i)
        assert(c.z==1 and not t.detail and not t.review and not rt.gpsSite)
    end
end
print("PASS tile and pin zoom, overlapping hit tests, direct GPS and pointer anchoring",n)


