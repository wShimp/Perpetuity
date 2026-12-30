-- Compare cached wall geometry with the same brush in design coordinates.
-- Exercise resize, hover, animated glyph changes and a missing brick texture.
local Y=require("../src/yard")
local P=require("../src/wallpointer")
local order={1,3,4,5,6,7}
local function noop() end
local function frame(sw,sh,area,focus,t,fast,missing)
    local k=math.min(sw/1600,sh/900)
    local cam=P.canvas()
    cam.active,cam.focus=area~=0,if area==0 then focus else area
    cam.views[area]={teamWall={t={rosterVisible=true}},explore=true,people={{}},selected=1}
    local calls,wrappers,fills,depth={},0,0,0
    local function record(...) table.insert(calls,{...}) end
    local function image(name) return name~="brick" or not missing end
    local function rect(x,y,w,h,c,r,a) if not a then fills+=1 end end
    local function lineAt(ox,oy)
        return function(x,y,u,v,c,width,opacity)
            wrappers+=1
            record(ox+x*k,oy+y*k,ox+u*k,oy+v*k,c[1],c[2],c[3],opacity or 1,math.max(1,width*k))
        end
    end
    local ui={
        viewport_size=function() error("viewport already known") end,
        draw_line=if fast then record else nil,
        push_clip_rect=function() depth+=1 end,
        pop_clip_rect=function() depth-=1 end,
    }
    local function page(surface,child,_,region)
        assert(depth==1 and region.id==area)
        local ox,oy=sw/2-720*k,sh/2-450*k
        Y.ink(child,area,lineAt(ox,oy),image,surface,ox,oy,k)
    end
    local v={open=true,canvas=cam,wallTime=t}
    Y.canvas(ui,v,0,page,P.regions,P.hub,{},order,rect,noop,lineAt(sw/2-800*k,sh/2-450*k),noop,noop,image,noop,k,sw,sh)
    assert(depth==0 and fills==(if missing then 1 else 0),"overdraw or missing fallback")
    if fast then
        assert(wrappers<=10,"decorations used slow per-stroke conversions")
    else
        assert(wrappers==#calls)
    end
    return calls
end
local function compare(a,b)
    assert(#a==#b,"stroke count")
    for i,p in ipairs(a) do
        for j=1,9 do
            assert(math.abs(p[j]-b[i][j])<.00001,"misplaced or recolored stroke")
        end
    end
end
for _,size in ipairs({{1280,720},{1920,1080},{3440,1440},{3840,2160},{1024,768},{1280,720}}) do
    local w,h=size[1],size[2]
    for _,area in ipairs({0,3,4,5,7}) do
        local f=frame(w,h,area,1,0,false)
        local g=frame(w,h,area,7,1.01,false)
        compare(f,frame(w,h,area,1,0,true))
        compare(g,frame(w,h,area,7,1.01,true,true))
        if area==0 then
            assert(#f==54 and f[2][8]==.95 and g[2][8]==.74,"live hover lost")
        elseif area==7 then
            assert(#f>100 and #g>100 and f[1][2]~=g[1][2],"rain stopped")
        end
    end
end
print("PASS unchanged wall strokes across resizes, live hover, falling letters and opaque background fallback")
