-- Standalone Contracts and News checks. No live renderer, game or campaign required.
local P=require("../src/paperwall")
local Mail=require("../src/mail")
local letters=require("../src/dispatches")
local hunts=require("../src/hunts")
local news=require("../src/broadcast")
local function noop() end
local function translate(s) return s end
local function face(n) return n end
local function width(s,f) return #s*f*.49 end
local function paragraph(s,x,y,w,c,f,dy,n)
    return y+dy*math.min(n,math.ceil(width(s,f)/w))
end
local hits,drawn={},{}
local function hit(id,x,y,w,h)
    assert(x>=0 and x+w<=1440 and y>0 and y+h<=900,id)
    hits[id]=true
end
local function image(id,x,y,w,h,a,tint,x1,y1,x2,y2)
    if id=="john" then assert(x1<x2 and y1<y2,"invalid stencil clip") end
    return true
end
local function label(s,x,y,w,c,f)
    assert(s and x>=0 and x+w<=1440 and y+f<=805,s)
    assert(s~="WANTED" and s~="Letter")
    drawn[s]=c
end
local ui={pointer={},choice=0,mail=1,tab=1}
local rt={}
local w={dogVersion=1,dogSent=0,letters={},oldMail={},feed={},world=1,t=100}
local v={open=true,tab=1,inbox={},total=1,hit=hit,pointer=ui.pointer,wallTime=0,scroll={}}
local function draw()
    rt.view=v
    P.view(v,ui,w,rt)
    table.clear(hits) table.clear(drawn)
    assert(P.draw(v,noop,noop,noop,label,face,paragraph,width,image,{},noop,translate,1,news))
end
local seed={rng=12345,t=1,dogSent=1,rep=12,serial=50}
for chapter=1,50 do
    v.opening=letters[chapter*2-1]
    v.row={num=string.format("%02d",chapter)}
    v.contract={name="Sam",site="Office",base="$1000",extras={"+$250  Stay unseen","+$250  Harm nobody else until exit"}}
    v.enclosure=hunts.brief(hunts.make(seed,chapter).hunt,chapter)
    v.closing=nil v.primary="Accept" v.secondary="Decline"
    draw()
    assert(drawn.Accept and drawn.Decline and drawn.Complete and hits["paper:action0"] and hits["paper:action1"])
    assert(not hits["paper:action2"] and drawn.Complete[1]>drawn.Accept[1] and drawn.Complete[1]<.5)
    assert(not rt.dogMotion)
    v.primary="GPS area" v.retrySpawn=true v.secondary="Abandon"
    draw()
    assert(drawn["GPS area"] and drawn["Retry spawn"] and drawn.Abandon and not rt.dogMotion)
    v.primary=nil v.retrySpawn=nil v.secondary=nil v.contract=nil
    v.closing=letters[chapter*2]
    v.amount=1500 v.count=2
    draw()
    local rows=v.scroll.layout.rows
    local copy={}
    for _,row in ipairs(rows) do table.insert(copy,row[1]) end
    local original=table.concat(v.opening," ",1,4).." "..v.enclosure.." "..table.concat(v.closing," ",1,4)
    local body=table.concat(copy," "):gsub("%s+"," ")
    assert(body:find(original:gsub("%s+"," "),1,true),"missing authored text "..chapter)
    assert(v.scroll.layout.leading>=17)
    assert(not rt.dogMotion,"old records must not replay")
end
local function finish()
    local chapter=Mail.open(w)
    assert(not w.dogStamps or w.dogStamps:sub(chapter,chapter)~="x")
    local j={chapter=chapter,site=1,name="Sam"}
    assert(Mail.finish(w,j,1500,2,false)==chapter)
    return chapter
end
local first=finish()
w=Mail.snapshot(w)
Mail.init(w)
assert(w.dogStamps:sub(first,first)=="x")
local second=finish()
local pending=w.dogStamps
for t=1,12 do
    P.view({open=false,wallTime=t},ui,w,rt)
    assert(w.dogStamps==pending)
end
v.row.num=tostring(second)
v.closing=letters[4]
v.opening=letters[3]
v.total=2
for t=1,10 do
    v.wallTime=t
    P.view(v,ui,w,rt)
end
assert(w.dogStamps==pending and rt.dogMotion.elapsed==0)
local function animate()
    for _=1,24 do
        v.wallTime+=.04 draw()
    end
    assert(rt.dogMotion and rt.dogMotion.impact and rt.dogMotion.recorded and rt.dirtyAt==w.t)
    P.view({open=false},ui,w,rt)
    draw()
    assert(not rt.dogMotion,"completed stamp replayed")
end
animate()
assert(w.dogStamps:sub(first,first)=="x" and w.dogStamps:sub(second,second)==".")
ui.mail=2 ui.flipAt=v.wallTime ui.flipDir=1 v.row.num=tostring(first)
v.closing=letters[2] v.opening=letters[1]
draw()
assert(rt.paperStack.previous and rt.dogMotion.elapsed==0)
v.wallTime+=.6
-- The renderer can advance while paused GTA ticks reuse the same view.
P.draw(v,noop,noop,noop,label,face,paragraph,width,image,{},noop,translate,1,news)
assert(not rt.paperStack.previous and rt.dogMotion.last==v.wallTime)
animate()
assert(not w.dogStamps)
w.transfer={amount=500}
ui.pointer={free=true,hover="paper:action0",click=true}
v.pointer=ui.pointer v.review="Review  $500" draw()
local _,_,act=P.input(ui,w,rt,0,0,true)
assert(not act and not ui.money and not ui.reviewing and not ui.confirm)
assert(not drawn.Received and not drawn.Retry and not hits["paper:action0"])
assert(drawn.Complete and rt.paperStack.sheet.closed)
v.closing=nil v.row.status="Passed" draw()
assert(rt.paperStack.sheet.declined and not rt.paperStack.sheet.accepted)
assert(not hits["paper:action1"] and drawn.Accept and drawn.Decline)
v.row.status="Active" v.primary="GPS area" v.secondary="Abandon" draw()
assert(rt.paperStack.sheet.accepted and not rt.paperStack.sheet.declined)
ui.feed=1 ui.tab=6
local stories={}
for i=1,6 do
    stories[i]={headline="Report "..i,topic="Dispute",age="Now",place="The yard",body="A report from the yard."}
end
v={open=true,tab=6,news=stories,history=1,total=6,first=1,pointer=ui.pointer,hit=hit,
    wallTime=1,earlier="The first report",linkedStory=stories[1],primary="Earlier report"}
draw()
assert(hits["news:1"] and hits["news:2"] and hits["news:3"] and hits["news:person"] and hits["news:earlier"])
v.history=5 ui.feed=5
draw()
assert(hits["news:4"] and hits["news:5"] and hits["news:6"])
v.history=1 ui.feed=1
draw()
ui.pointer.hover="news:3"
local _,step,link=P.input(ui,w,rt,0,0,true)
assert(step==2 and not link)
ui.pointer.hover="news:person"
_,step,link=P.input(ui,w,rt,0,0,true)
assert(link and ui.newsAction)
print("PASS 50 letters and receipts, signed replies, no payment actions, pending stamp across reload, first visible imprint, News links")
