-- Render every real site with and without the painted background.
local C=require("../src/catalog")
local M=require("../src/paintmap")
local geo=require("../src/siteview")
local emblems=require("../src/emblems")
local a={owners={},labels={},counts={},starting={},order={"Crew"},moves={},transfers=0,touched=0,peak=0}
for _,id in ipairs(C.rivals) do table.insert(a.order,id) end
table.insert(a.order,"Vacant")
local colors,points={},{}
for _,id in ipairs(a.order) do
    colors[id]={.8,.7,.6}
    a.labels[id]=C.groups[id].label
    a.counts[id]=0 a.starting[id]=0
end
for i,s in ipairs(C.sites) do
    if s.retired then continue end
    local x,y=M.point(s,geo)
    local u,z=geo.project(s)
    assert(math.abs(x-193-1.70*u)<.001 and math.abs(y-124-1.70*z)<.001)
    assert(math.abs(u-152-(s.x+2722)*.01925)<.001)
    assert(math.abs(z-190-(1084-s.y)*.01925)<.001)
    table.insert(points,{x=x,y=y,id=i})
    a.owners[i]=s.owner a.moves[i]=0
    a.counts[s.owner]+=1 a.starting[s.owner]+=1
end
assert(#points==38)
a.sites=#points
local v={atlas=a,sites=C.sites,mapPlayer={x=0,y=0}}
local x0,y0=M.point({x=0,y=0},geo)
local x1,y1=M.point({x=2000,y=2000},geo)
assert(math.abs(x1-x0-65.45)<.0001 and math.abs(y0-y1-65.45)<.0001)
local project=geo.locator(nil,function() end,function() end,function() end,nil,0,0,304,380,1,function() return true end)

local function check(x,y)
    assert(x>=0 and y>=108 and x<=1440 and y<=787,tostring(x).."/"..tostring(y))
end
local function rect(x,y,w,h,c)
    assert(type(c)=="table" and w>0 and h>0)
    check(x,y) check(x+w,y+h)
end
local function dot(x,y,r,c) rect(x-r,y-r,r*2,r*2,c) end
local function line(x,y,u,b,c) check(x,y) check(u,b) assert(c) end
local printed={}
local function label(s,x,y,w,c,f)
    assert(type(s)=="string") printed[s]=true
    rect(x,y,w,f,c)
end
local function font(size) return size end
local function width(s,f) return #s*f*.55 end
local function run(painted)
    table.clear(printed)
    local function image(name,x,y,w,h)
        assert(name=="map" or name=="terrain")
        check(x,y) check(x+w,y+h)
        return painted
    end
    assert(M.draw(v,rect,dot,line,label,font,label,width,image,colors,nil,emblems,geo))
    assert(printed["38 operations"] and printed.START and printed.NOW and printed.NET)
    if a.selectedSite then assert(printed[C.sites[a.selectedSite].label]) end
end
for _,painted in ipairs({true,false}) do
    for _,q in ipairs(points) do
        v.mapPlayer=C.sites[q.id]
        local u,z=project(v.mapPlayer)
        assert(math.abs(u*1.70+193-q.x)<.001 and math.abs(z*1.70+124-q.y)<.001)
        a.selectedSite=q.id
        a.selectedOwner=a.owners[q.id]
        v.conflict={site=q.id,kind="War",time="2:16",place=C.sites[q.id].label}
        run(painted) assert(printed["Turf war"])
    end
    a.selectedSite=nil
    for _,id in ipairs(a.order) do a.selectedOwner=id run(painted) assert(printed[a.labels[id]]) end
end
a.selectedOwner="Crew" a.counts.Crew=1 a.moves[1]=1 a.owners[1]="Crew"
a.counts[C.sites[1].owner]-=1 a.transfers=1 a.touched=1 a.peak=1
v.conflict=nil
run(true)
assert(printed["1 takeover across 1 site"] and printed["+1"])
a.selectedOwner=C.sites[1].owner run(true) assert(printed["-1"])
assert(printed.You)
for _,x in ipairs({-10156,4712}) do
    for _,y in ipairs({-8574,10742}) do
        v.mapPlayer={x=x,y=y}
        v.wallTime=.43
        run(true)
        assert(printed.You)
    end
end
v.mapPlayer=nil run(false) assert(not printed.You)
print("PASS 38 true-scale sites, 2 km, player on every site, raids, texture fallback")

-- Exercise the free cursor using the rendered terrain as a second reference
-- for world position. The title, highlighted pin and site opened must agree.
local function near(x,y) return math.abs(x-y)<.001 end
local bars={[1]="2 km",[2]="1 km",[4]="500 m",[8]="250 m"}
local function explore(cam,t,want,painted)
    local labels,hits={},{}
    local left,top,unit,cx,cy
    local paths,marker=0,false
    local function image(name,x,y,w,h,alpha,tint,l,b,r,d)
        if name=="terrain" then
            assert(l==452 and b==61 and r==1060 and d==821)
            left,top,unit=x,y,w/304
            assert(near(h/380,unit) and unit>0)
            return painted
        end
        return true
    end
    local function mark(x,y,r,c)
        assert(x==x and y==y and r>0 and c)
        cx,cy=x,y
        if want and c==colors[a.owners[want]] then
            local u,z=geo.project(C.sites[want])
            if near(left+unit*u,x) and near(top+unit*z,y) then marker=true end
        end
    end
    local function caption(text) labels[text]=true end
    v.explore=cam v.wallTime=t
    v.hit=function(id,x,y,w,h)
        assert(not hits[id] and x>=0 and y>=0 and x+w<=1440 and y+h<=900)
        hits[id]={x=x,y=y,w=w,h=h}
    end
    v.mapSite=if want then {id=want,site=C.sites[want].label,owner=a.owners[want],label=a.labels[a.owners[want]],distance="100 m",rate=95,status=""} else nil
    M.explore(v,function() end,function() paths+=1 end,mark,image,caption,font,geo,colors,0,0,1440,900,nil,width)
    assert(M.target(cam,geo,C.sites)==want)
    assert(near(cx,left+unit*cam.x) and near(cy,top+unit*cam.y))
    assert(cx>-60 and cx<1500 and cy>20 and cy<880,"cursor clipped")
    assert(labels[cam.z.."x"] and labels[bars[cam.z]])
    assert(labels["Map Key"] and hits["family:Crew"] and not labels["Owners"])
    if want then
        assert(hits["pin:"..want])
        assert(marker and labels[C.sites[want].label] and labels[a.labels[a.owners[want]]])
        if v.conflict then assert(labels["!"]) end
        if v.mapPlayer then assert(labels.You) end
    end
    if not painted then assert(paths>0,"missing terrain fallback") end
    return unit,hits
end
local base
for _,point in ipairs(points) do
    local i=point.id
    v.mapPlayer=C.sites[i]
    v.conflict={site=i,kind="War"}
    local cam=M.open(0,geo,v.mapPlayer)
    local x,y=geo.project(v.mapPlayer)
    for k,z in ipairs({1,2,4,8,8,4,2,1,1}) do
        local step=if k==1 then 0 elseif k<=5 then 1 else -1
        M.navigate(cam,0,0,step,k)
        assert(cam.z==z and near(cam.x,x) and near(cam.y,y))
        explore(cam,k+.07,i,true)
        local scale=explore(cam,k+.4,i,k~=4)
        base=base or scale
        assert(near(scale,base*z))
    end
end
v.mapPlayer=nil v.conflict=nil
local cam=M.open(0,geo)
for _,d in ipairs({-1,1}) do
    for _,h in ipairs({-1,1}) do
        for k=1,3 do M.navigate(cam,0,0,1,k) end
        M.navigate(cam,d*10000,h*10000,0,4)
        assert(cam.x==(if d<0 then 0 else 304) and cam.y==(if h<0 then 0 else 380))
        explore(cam,5,nil,false)
        M.navigate(cam,-d*5,-h*5,0,6)
        assert(cam.x>0 and cam.x<304 and cam.y>0 and cam.y<380)
    end
end
-- A five-pixel nudge must resolve even the closest pair without needing
-- fractional analog input. Check every possible starting site and arrival.
for _,p in ipairs(points) do
    for _,q in ipairs(points) do
        local c=M.open(0,geo,C.sites[p.id])
        local u,z=geo.project(C.sites[q.id])
        local function nudge(delta) return 5*math.round(delta*base/5) end
        M.navigate(c,nudge(u-c.x),nudge(z-c.y),0,.1)
        assert(M.target(c,geo,C.sites)==q.id,C.sites[p.id].label.." to "..C.sites[q.id].label)
    end
end
-- A held opener cannot pan through the next page. Shoulders and the right
-- stick zoom without changing the identity under a stationary reticle.
local keys,axes={},{}
local function idle() return false end
local pad=require("../src/controller")({
    is_down=idle,just_pressed=idle,pad_just_pressed=idle,
    pad_is_down=function(k) return keys[k]==true end,
    pad_axis=function(k) return axes[k] or 0 end,
},{},idle,function() end)
local id=points[1].id
cam=M.open(0,geo,C.sites[id])
local x,y=cam.x,cam.y
local function tick(t)
    pad.sample(true,false,1/60)
    local dx,dy=pad.mapMove()
    M.navigate(cam,dx*5,dy*5,pad.mapZoom(1/60),t)
end
keys.DPAD_RIGHT=true
pad.sample(true,false,1/60) pad.gate()
tick(1) assert(cam.x==x and cam.y==y)
table.clear(keys) tick(2)
keys.DPAD_RIGHT=true tick(3) tick(4)
assert(near((cam.x-x)*base,10))
table.clear(keys) axes.LX=-1 tick(5) tick(6)
assert(near(cam.x,x) and near(cam.y,y))
axes.LX=0 axes.RY=1 tick(7)
v.buttons=pad.labels()
local _,stick=explore(cam,7.5,id,true)
assert(cam.z==2 and stick["pin:"..id])
axes.RY=0 tick(8)
keys.LB=true tick(9)
cam.digital=true
local _,digital=explore(cam,9.5,id,true)
assert(cam.z==1 and digital["pin:"..id])
print("PASS free cursor, all site pairs, zoom, edges, controls and animated pin alignment")

-- Every reachable pin should let a player get back to every other pin,
-- even with no pointer attached. The key remains in one predictable place.
local order=table.clone(a.order)
table.remove(order)
local all={}
for _,q in ipairs(points) do all[q.id]=true end
local function step(c,p,dx,dy,zoom,visible,t)
    M.move(c,p,dx,dy,zoom or 0,t or 3,.02,geo,C.sites,visible or all,a.owners,order)
end
local function connected(visible)
    local graph={}
    for _,point in ipairs(points) do
        if not visible[point.id] then continue end
        local edges={}
        graph[point.id]=edges
        for _,d in ipairs({{0,-1},{0,1},{1,0},{-1,0}}) do
            local c=M.open(0,geo,C.sites[point.id])
            local p={}
            step(c,p,d[1],d[2],0,visible)
            assert(p.x and p.y and not p.free)
            local dest=M.target(c,geo,C.sites,visible)
            if dest then edges[dest]=true end
        end
    end
    for id in pairs(graph) do
        local visited={}
        local function visit(i)
            if visited[i] then return end
            visited[i]=true
            for dest in pairs(graph[i]) do visit(dest) end
        end
        visit(id)
        for i in pairs(graph) do
            assert(visited[i],"unreachable "..id.." -> "..i)
        end
    end
end
connected(all)
local sparse={}
for _,id in ipairs({10,38,18,4,7,25,26,35,32}) do sparse[id]=true end
connected(sparse)
local c=M.open(0,geo,C.sites[1])
local p={free=true,x=78,y=196}
step(c,p,0,0)
assert(c.family=="Crew" and not M.target(c,geo,C.sites,all))
for j,id in ipairs(order) do
    if j>1 then step(c,p,0,1) end
    assert(c.family==id)
    assert(p.y==196+41*(j-1))
end
step(c,p,1,0)
assert(not c.family and M.target(c,geo,C.sites,all))
local only={[1]=true}
local px,py=geo.project(C.sites[1])
p.free=true p.x=452+px*base p.y=61+py*base
step(c,p,0,0,0,only)
assert(M.target(c,geo,C.sites,only)==1)
local oldX,oldY=c.x,c.y
step(c,p,0,0,1,only)
step(c,p,0,0,0,only,3.09)
assert(near(c.x,oldX) and near(c.y,oldY))
local l=c.left
p.x=1059
step(c,p,0,0,0,only,4)
assert(c.left<l,"edge did not pan")
p.x=1220 step(c,p,0,0,0,only,5)
assert(not M.target(c,geo,C.sites,only))
print("PASS family stack, directed pin navigation, pointer zoom and edge pan")

-- Two active pins share the bridge to the first site's popup at 1x.
do
    local a,b=geo.project(C.sites[15])
    local x,y=geo.project(C.sites[19])
    local pop={id=15,px=a*2,py=b*2,x=a*2+26,y=b*2-64,w=255,h=194,head=38,sign=1}
    local pointer={x=x*2,y=y*2,hover="pin:19",free=true,moved=true}
    assert(M.over(pop,pointer),"adjacent pin no longer crosses the bridge")
    for _=1,8 do assert(not M.otherPin(pop,pointer,.03)) end
    pointer.moved=false
    for _=1,3 do assert(not M.otherPin(pop,pointer,.03)) end
    assert(M.otherPin(pop,pointer,.03),"settled hover remained bound to the first pin")
    pointer.moved=true pointer.click=true
    assert(M.otherPin(pop,pointer,.01),"click on adjacent pin was delayed")
    pointer.x,pointer.y=pop.x+1,pop.y+39
    local hold,row=M.over(pop,pointer)
    assert(hold and row==1 and not M.otherPin(pop,pointer,.03),"hidden pin intercepted a command")
end
print("PASS nearby map pins / bridge crossing, dwell, explicit click and action priority")
