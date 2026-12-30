-- Real paper renderer and its input routing. No game or campaign needed.
local P=require("../src/paperwall")
local printNews=require("../src/broadcast")
local function noop() end
local function face(n) return n end
local function width(s,f) return utf8.len(s)*f*.52 end
local ui={tab=6,feed=1,pointer={free=true}}
local v={open=true,tab=6,total=9,news={},first=1,history=1,wallTime=1,newsScroll={line=0},pointer=ui.pointer}
local rt={view=v}
for i=1,6 do
    v.news[i]={headline="Report "..i,topic="Dispute",age=i.."m ago",place="The yard",body="A report from the yard.",context="Witness "..i.." returned."}
end
v.earlier="First report" v.linkedStory=v.news[1]
local hits,ink,images,seen={},{},{},{}
local previous
function v.hit(id,x,y,w,h)
    assert(not hits[id] and x>0 and y>0 and x+w<=1440 and y+h<=805,id)
    if id:match("^news:%d") then
        assert(not previous or (previous.x==x and previous.w==w and previous.y+previous.h<y),"one column")
        previous={x=x,y=y,h=h,w=w}
    end
    hits[id]=true
end
local function image(id,x,y)
    assert(id~="paper","shared Contracts paper")
    images[id]=y
    return true
end
local function draw()
    table.clear(hits) table.clear(ink) table.clear(images) previous=nil
    printNews(v,noop,noop,noop,function(s,x,y,w,c,f)
        assert(y+f<=753 and c[1]<.1 and width(s,f)<=w,s)
        ink[s]=true
        for id in s:gmatch("slug(%d+)") do seen[tonumber(id)]=true end
    end,face,noop,width,image)
    assert(images.newsprint and images.mast and images.news and images["news-hand"])
    v.wallTime+=.08
    return images["news-hand"]
end
local function click(id)
    assert(hits[id],id)
    ui.pointer.hover=id ui.pointer.click=true
    local _,dy,enter=P.input(ui,{},{view=v},0,0,true)
    ui.pointer.click=nil
    return dy,enter
end
local initial=draw()
assert(hits["news:1"] and hits["news:2"] and hits["news:3"])
assert(not hits["news:up"] and hits["news:down"])
assert(ink["A report from the yard. Witness 1 returned."])
assert(click("news:down")==1 and click("news:3")==2)
local _,link=click("news:person")
assert(link and ui.newsAction)
_,link=click("news:earlier")
assert(link and not ui.newsAction)
v.history=2 ui.feed=2
assert(draw()~=initial,"presenter follows active article")
assert(click("news:up")==-1)
local words={}
for i=1,657 do words[i]="slug"..i end
v.news[2].body=table.concat(words," ")
draw()
assert(v.newsScroll.max>15)
while v.newsScroll.line<v.newsScroll.max do
    assert(hits["news:person"] and hits["news:earlier"] and hits["news:2"])
    assert(click("news:down")==0)
    draw()
end
for i=1,#words do assert(seen[i],i) end
assert(click("news:down")==1)
local _,step=P.input(ui,{},rt,0,-1,false)
assert(step==0 and v.newsScroll.line==v.newsScroll.max-3)
v.news[2].body=string.rep("界",270)
v.newsScroll.line=math.huge
draw()
assert(v.newsScroll.line==0)
v.first=4 v.history=6 ui.feed=9
draw()
assert(not hits["news:down"] and hits["news:9"] and hits["news:8"])
print("PASS single-column newspaper, story clicks, hand animation, archive ends, both links and complete 657-word scrolling copy")
