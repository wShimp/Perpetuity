-- Custom map rows, expanded radar, revealed leads and the native phone tile.
local C=require("../src/catalog")
local cfg=require("../src/config")
local S=require("../src/sim")(C,cfg)
local markers=require("../src/markers")
local launcher=require("../src/launcher")
local function noop() end
local function count(t)
    local n=0
    for _ in pairs(t) do n+=1 end
    return n
end
local points,areas,labels,styles,groups={},{},{},{},{}
local serial=0
local function add(list,value)
    serial+=1 list[serial]=value
    return serial
end
local selected,reads,players,checks=nil,0,0,0
local tracker={tick=noop,cleanup=noop}
function tracker:add_coord_blip(x,y,z,opts)
    return add(points,{x=x,y=y,z=z,style=opts.style})
end
function tracker:add_radius_blip(x,y,z,r)
    return add(areas,{x=x,y=y,r=r})
end
function tracker:remove_blip(id)
    assert(id~=selected,"lost a player's route")
    points[id],areas[id]=nil,nil
end
local api={
    style_add=function(_,o) return add(styles,o) end,
    style_remove=function(id) styles[id]=nil return true end,
    row_add=function(_,o) return add(groups,o) end,
    row_remove=function(id) groups[id]=nil return true end,
}
local nav={BlipTracker={new=function()return tracker end},COLORS={RED=5,YELLOW=6}}
local function call(name,_,id,key)
    if name=="MAP::_BLIP_SET_TEXT_BY_HASH" then points[id].key=key
    elseif name=="MAP::GET_BLIP_COORDS" then
        reads+=1
        local p=points[id]
        if p then return p.x,p.y,p.z end
    elseif name=="PLAYER::GET_PLAYER_INDEX" then players+=1 return 3
    elseif name=="MAP::_IS_STORED_ROUTE_TO_BLIP" then checks+=1 return id==3 and selected==key
    end
end
local game={map=api,text_set=function(k,s) labels[k]=s return true end,text_clear=function(k) labels[k]=nil end}
local vise={native={call=call},gameui=game,joaat=function(s)return tonumber(s:match("(%d+)$"))+1 end}
local m=markers(vise,nav,C,noop,S,cfg)
local w=S.new(427)
w.job,w.plan,w.war=nil,nil,nil
w.options={sites=true}
local active,first=0,nil
for i,p in ipairs(C.sites) do
    if not p.retired then
        S.discover(w,i)
        active+=1 first=first or i
    end
end
for _=1,#C.sites do m.update(w) end
assert(count(points)==active and active>10)
for id,p in pairs(points) do
    local child=groups[styles[p.style].category]
    assert(groups[child.parent].label=="Perpetuity" and labels[p.key])
    if p.x==C.sites[first].x then selected=id end
end
assert(selected)
local p=points[selected]
local owner=C.groups[w.bases[first].owner]
local old=owner.label
owner.label="Renamed family"
for _=1,#C.sites do m.update(w) end
assert(points[selected]==p and labels[p.key]:find(owner.label,1,true),"stale caption after rename")
owner.label=old
m.update(w,nil,50000,50000,nil,nil,nil,nil,true)
assert(count(points)==1 and points[selected]==p)
print("Expanded radar / sites, player queries, coordinate reads, GPS checks",active,players,reads,checks)
assert(players==1 and reads==1 and checks==active,"repeated radar queries")
m.update(w)
print("Expanded radar release / distant pins rebuilt in first tick",count(points)-1)
assert(count(points)==9 and count(labels)==9,"unbounded restoration on release")
m.refreshTimers(w)
assert(count(points)==active and points[selected]==p,"opening map mid-restore lost markers")
for cycle=1,3 do
    m.update(w,nil,50000,50000,nil,nil,nil,nil,true)
    assert(count(points)==1 and points[selected]==p)
    m.update(w)
end
for step=1,math.ceil(active/8) do
    local before=count(points)
    m.update(w)
    assert(count(points)-before<=8 and count(points)==count(labels) and points[selected]==p)
end
assert(count(points)==active,"distant pins never returned")
m.update(w,nil,50000,50000,nil,nil,nil,nil,true)
local urgent
for i=#C.sites,1,-1 do
    if not C.sites[i].retired and i~=first then urgent=i break end
end
m.update(w,urgent)
local pinned=false
for _,v in pairs(points) do
    if v.x==C.sites[urgent].x and v.y==C.sites[urgent].y then pinned=true end
end
assert(pinned and points[selected]==p,"tracked pin waited behind distant properties")
selected=nil
m.stop()
assert(not next(points) and not next(groups) and not next(styles) and not next(labels))

-- A pause-map refresh should use exactly the same knowledge as free roam.
w=S.new(428)
w.options={sites=true}
w.job,w.plan=nil,nil
w.war={site=first,ends=w.t+120}
local b=w.bases[first]
assert(not S.mapKnown(w,first))
m.update(w)
m.refreshTimers(w)
assert(not next(points) and not next(areas),"unknown battle revealed by pausing")
w.options.showAllSites=true
m.update(w)
m.refreshTimers(w)
assert(not next(points) and not next(areas),"F3 setting spilled into GTA radar")
w.options.showAllSites=false
b.tipUid=b.head.uid
m.refreshTimers(w)
assert(count(points)==1 and count(areas)==1,"learned lead hidden")
b.tipUid=nil
m.refreshTimers(w)
assert(not next(points) and not next(areas),"lost lead still showing")
-- The moving party stays useful without naming a hidden rival operation.
function tracker:set_blip_coords(id,x,y,z)
    local p=assert(points[id])
    p.x,p.y,p.z=x,y,z
    return true
end
w.war.origin,w.war.attacker=urgent,w.bases[urgent].owner
local from=C.sites[urgent].label
assert(not S.mapKnown(w,urgent))
m.approach(w,12,25,3)
local route,row=next(points)
assert(route and labels[row.key]:find(C.sites[first].label,1,true) and not labels[row.key]:find(from,1,true))
w.t+=1
m.approach(w,18,32,5)
assert(points[route]==row and row.x==18 and row.y==32 and not labels[row.key]:find(from,1,true))
S.discover(w,urgent)
m.refreshTimers(w)
assert(points[route]==row and labels[row.key]:find(" from "..from,1,true),"newly discovered source missing")
w.war=nil
m.refreshTimers(w)
assert(not points[route],"expired approach still visible")
m.stop()

-- Ignore unrevealed losses. Revalidate known services with the live rules.
local queries=0
local oldMemorial=S.memorial
S.memorial=function(...)
    queries+=1
    return oldMemorial(...)
end
w.t=150
local loss={uid=90001,owner=b.owner,name="Morgan",at=1}
w.losses={loss}
for _=1,100 do m.memorials(w) end
assert(queries==0 and not next(points))
loss.revealed=true
m.memorials(w)
assert(queries==1 and count(points)==1)
w.features={funerals=false}
m.memorials(w)
assert(not next(points))
w.features=nil
m.memorials(w)
assert(count(points)==1)
w.losses=nil
m.memorials(w)
assert(not next(points))
S.memorial=oldMemorial
m.stop()

-- Multiple VISE callbacks per GTA frame must consume each app click once.
local load,polls,claims,drops,freed=0,0,0,0,0
local queued,missing,reject,busy
local phone={}
game.phone=phone
function game.picture_load() load+=1 return 80+load end
function game.picture_release() freed+=1 end
function phone.app_add(_,_,key)
    assert(key==80+load)
    if reject then return false,"not_found" end
    return 901
end
function phone.app_poll(id)
    polls+=1
    if missing then missing=nil return false,"not_found" end
    if queued then queued=nil return id end
    return 0
end
function phone.app_remove() return true end
function phone.screen_state() return {home_active=true,native_overlay_busy=busy} end
function phone.overlay_set(id,on)
    assert(id==901)
    if on then claims+=1 else drops+=1 end
    return true
end
local tile=launcher(vise,noop)
for t=0,999 do tile.poll(t,true) end
print("Phone polls / 1000 one-millisecond callbacks",polls)
assert(load==1 and polls==250)
queued=true
assert(tile.poll(1000,true))
tile.claim() tile.finish(true)
assert(claims==1 and drops==0)
tile.finish(false)
assert(drops==1)
busy=true queued=true
assert(not tile.poll(1001,true))
tile.finish(false)
busy=false
tile.poll(1002,true)
queued=true
assert(not tile.poll(1003,true) and tile.poll(1006,true),"queued click lost")
tile.finish(false)
tile.poll(1007,true)
local before=polls
tile.poll(1008,false)
tile.poll(1009,true)
tile.poll(1001,true)
assert(polls==before+3,"readiness change or clock reset ignored")
missing=true
tile.poll(1012,true)
reject=true
tile.poll(2012,true)
assert(load==1 and freed==1)
reject=false queued=true
assert(tile.poll(5012,true) and load==2)
tile.unload()
assert(freed==2)
print("PASS map grouping, radar budget, hidden battles, services, phone polling and icon refresh")
