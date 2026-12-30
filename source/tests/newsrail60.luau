-- Newspaper margin indexing, using the same cursor projection as the game.
local wall=require("../src/wallpointer")
local paper=require("../src/paperwall")
local news=require("../src/broadcast")
local c=wall.canvas()
local ui={open=true,tab=6,pointer=wall.new(false),feed=1}
c.states[6]=ui
wall.select(c,6)
local p,q=c.pointer,ui.pointer
local rt={}
local archive={}
for i=1,100 do
    archive[i]={headline="Report "..i,topic="Dispute",place="The yard",age="Now",
        body=string.rep("The crew held their ground during a night raid. ",2)}
end
local function noop() end
local function face(n) return n end
local measured,activeMarks,hoverMarks=0,0,0
local function stroke(x,_,u,_,color)
    if x>325 and x<348 and u<x then
        if color[1]>color[2]*2 then activeMarks+=1 else hoverMarks+=1 end
    end
end
local ink={}
local function width(s,f) measured+=1 return #s*f*.46 end
local function draw(total,lang)
    local v={open=true,tab=6,total=total,news={},history=1,wallTime=1,pointer=q}
    rt.view=v
    ui.feed=math.clamp(ui.feed,1,math.max(total,1))
    v.first=math.clamp(ui.feed-2,1,math.max(1,total-5))
    v.history=ui.feed-v.first+1
    for i=v.first,math.min(v.first+5,total) do table.insert(v.news,archive[i]) end
    local active=v.news[v.history]
    if not ui.newsScroll or ui.newsScroll.story~=active then ui.newsScroll={story=active,line=0} end
    v.newsScroll=ui.newsScroll
    wall.register(v)
    measured,activeMarks,hoverMarks=0,0,0
    table.clear(ink)
    news(v,noop,noop,stroke,function(s,x,y,w,col,f)
        if y<128 then ink[s]=true end
    end,face,noop,width,function() return true end,
        function(s) return if s=="of" and lang then "de" else s end)
    assert(ink[(if total==0 then 0 else ui.feed).." "..(if lang then "de" else "of").." "..total])
    return ui.newsScroll.rail
end
local function pointer(x,y,action,wheel)
    p.x,p.y=wall.screen(c,6,x,y)
    p.free=true p.click=action=="click"
    p.start=action=="press"
    p.grip=p.start or action=="drag"
    p.drag=action=="drag"
    p.zoom=wheel or 0
    local id,_,dx,dy=wall.navigate(c,.03,0,0,noop)
    assert(id==6 and c.active)
    local _,step,enter=paper.input(ui,{},rt,dx,dy,p.click or action=="confirm")
    assert(not enter,"scroll opened a link")
    if step~=0 then ui.feed=math.clamp(ui.feed+step,1,math.max(1,rt.view.total)) end
end
assert(not draw(0))
assert(not draw(1))
local t=assert(draw(100))
local initial=measured
q.free=true q.hover="news:2"
draw(100,true)
assert(activeMarks==2 and hoverMarks==1,"hovering another article duplicated the active ink")
q.hover=nil
assert(measured<=3 and initial>measured*4,"rewrapped an unchanged archive")
assert(t.thumb==t.y and t.range==99)
pointer(t.x,t.y+3,"press")
assert(q.newsGrab==3)
pointer(800,t.y+t.h,"drag")
assert(ui.feed==100 and q.newsGrab==3)
t=draw(100)
assert(math.abs(t.thumb+t.size-t.y-t.h)<.01)
pointer(800,t.y+t.h,"release")
assert(not q.newsGrab)
pointer(t.x,t.y+t.h/2,"click")
assert(ui.feed==51)
t=draw(100)
pointer(t.x,t.y,"confirm")
assert(ui.feed==1)
draw(100)
pointer(400,400,nil,-1)
assert(ui.feed==2)
draw(100)
for i=1,5 do pointer(400,400,nil,-.2) end
assert(ui.feed==3)
draw(100)
pointer(400,400,nil,1)
assert(ui.feed==2)
ui.feed=1
archive[1].body=string.rep("All roads led south. ",200)
t=draw(1)
assert(t and t.range==ui.newsScroll.max and t.range>1)
pointer(t.x,t.y+t.h,"click")
assert(ui.newsScroll.line==t.range and ui.feed==1)
archive[1].body="Short again."
assert(not draw(1))
print("PASS newspaper 0 to 100 stories, localized counter, track click, drag outside, pad selection, wheel, analog stick, long article and cached layout")

