-- After build.cjs --release. Exercise the exact two-stage ink callbacks
-- with a changing viewport, a low handle budget and a failed stamp upload.
local _,_,_,_,Display,Mail,Ink=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
local crew=require("../release/Perpetuity/scripts/lib/inperpetuity_crew")
local P=crew.modules.paperWall
local function noop() end
local function face(n) return n end
local function width(s,f) return #s*f*.46 end
local function paper(limit,refuse)
    local hooks,live={},{}
    local serial,active,uploads,stamps,stroke,area=0,0,0,0,0,0
    local layout,scale
    local function image(name,x,y,w,h,a,c,l,t,r,b)
        if name=="paper" then
            if l then assert(x<=l and y<=t and r<=x+w and b<=y+h) end
            area+=if l then (r-l)*(b-t) else w*h
        end
        return true
    end
    local ui={
        on_hud=function(f) table.insert(hooks,f) end,
        canvas_create=function(w,h)
            if active>=limit then return end
            serial+=1 active+=1 live[serial]=w*h*4
            return serial
        end,
        canvas_update=function(id,pixels)
            uploads+=1
            assert(buffer.len(pixels)==live[id])
            if live[id]==120*120*4 then
                stamps+=1
                assert(buffer.readu8(pixels,(60*120+60)*4+3)==0,"stamp center")
                assert(buffer.readu8(pixels,(60*120+114)*4+3)>150,"stamp outline")
                return not refuse
            end
            return true
        end,
        canvas_destroy=function(id) assert(live[id]) live[id]=nil active-=1 end,
        canvas_draw=function(id,x,y,w,h)
            assert(live[id])
            if live[id]==120*120*4 then
                assert(math.abs((y+h/2)-(22+715*scale))<.001 and w==60*scale and h==w)
                assert(x+w/2>44+1100*scale and x+w/2<44+1320*scale)
            end
            return true
        end
    }
    P.ink=Ink.bind(ui,function() return layout end)
    local function show(i,z)
        local v={open=true,inbox={},scroll={},row={num=tostring(i)},total=50,
            opening=Mail.read(i*2-1),closing=Mail.read(i*2),amount=1500,count=2,
            enclosure="Visit the old garage. Ask for José, then report back."}
        layout=Display.prepareInk({open=true,canvas={active=true,focus=1,views={v}}})
        scale=z
        for _,run in ipairs(hooks) do run() end
        stroke,area=0,0
        local function line() stroke+=1 end
        P.draw(v,noop,noop,line,noop,face,noop,width,image,{},noop,nil,1,nil,44,22,z)
        assert(P.ink.show(layout,870,80,1),"lost the letter canvas")
        assert(area<2000000,"painted too many obscured paper pixels")
    end
    show(2,1)
    assert(stroke>=69 and stamps==0,"first frame requires readable fallback")
    show(2,.8)
    assert(stamps==1 and (stroke>=69)==refuse,"unexpected warm stamp")
    local count=uploads
    show(2,2.4)
    assert(uploads==count,"reuploaded a warm sheet or stamp")
    show(4,1)
    assert(active<=limit and active>=8)
    if limit==8 then assert(stroke>=69,"imprint should yield its handle to the second letter") end
    P.ink.release()
    assert(active==0 and not next(live),"leaked canvas")
end
paper(16,false)
paper(8,false)
paper(16,true)
P.ink=nil

-- Every click creates a new scroll. Keep line breaks only for identical
-- translated article content with compatible type measurements.
local news=require("../src/broadcast")
local function issue(first,px,revision)
    local count=0
    local v={news={},history=3,first=first,total=40,newsScroll={line=0}}
    for i=first,first+5 do
        table.insert(v.news,{headline="Headline "..i,topic="Story",body="The last of the group went north to the docks to see "..i..revision})
    end
    local function measure(s,f) count+=1 return #s*f*px end
    news(v,noop,noop,noop,noop,face,noop,measure,function() return true end)
    return count
end
local cold=issue(1,.46,".")
assert(issue(2,.46,".")<cold/3,"remeasured the archive on a one-story move")
assert(issue(2,.46," again.")>=cold,"stale news body")
assert(issue(2,.51," again.")>=cold,"stale font metrics")
print("PASS cached stamp, constrained canvases, failed upload, clipped backing sheets and reused News line breaks")
