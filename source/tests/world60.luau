-- Raid travel, two local scouts, once-only casualties and cancellation.
local T=require("../src/transit")
local R=require("../src/radio")
local slots,buttons,db={}, {}, {}
db.PerpetuityBroadcast1={phone=true,wire=true,portraits=true,unrelated=23}
local settings={
    section_add=function(title) assert(title=="Perpetuity") return 72 end,
    row_add=function(id,title,kind,value,change)
        assert(id==72 and kind=="bool" and not value)
        buttons[title]=change
        table.insert(slots,title)
        return #slots
    end,
    row_remove=function(id) buttons[slots[id]]=nil end,
    section_remove=function(id) assert(id==72 and not next(buttons)) end
}
local vise={gameui={settings=settings},storage={get=function(k) return db[k] end,set=function(k,v) db[k]=v return true end}}
local C={sites={{x=0,y=0,z=0,label="Airport"},{x=1800,y=0,z=0,label="Garage"},{x=2500,y=0,z=0,label="Market"}},
    groups={R={label="Rivals",models={"a","b","c"}}},player="Crew"}
local a={site=2,ends=180,defeated=0,attacker="R"}
local w={war=a,bases={{owner="R",head={}},{owner="Crew",head={}},{owner="R",head={due=3}}},t=0,job={}}
assert(T.valid(C,a) and not T.moving(w))
T.depart(C,w)
assert(T.valid(C,a) and a.origin==1 and a.ends==180 and a.arrival==81)
w.t=a.arrival/2
local x,y,z=T.fix(C,w)
assert(x==900 and y==0 and z==0)
local m=R.open(vise,{broker="John Dog",alertLanguage="es"},print)
local r={x=950,y=0,z=0,me="player"}
m.start() m.sync(r)
assert(not m.event and not m.route and not r.phone and db.PerpetuityBroadcast1.phone)
assert(not next(buttons) and #slots==0)
local items=table.create(19,false)
m.rows(items,20)
assert(#items==21 and items[20][1]=="Quiet street reports" and items[21][1]=="Poses and gunshot paths")
assert(items[20][2]=="Off" and items[21][2]=="On" and not r.lightReports)
assert(not m.portrait and db.PerpetuityBroadcast1.portraits and not m.toggle(3,r))
assert(m.toggle(1,r) and m.toggle(2,r))
assert(not db.PerpetuityBroadcast1.phone and not db.PerpetuityBroadcast1.wire and not db.PerpetuityBroadcast1.portraits)
assert(db.PerpetuityBroadcast1.unrelated==23 and db.PerpetuityBroadcast1.light==true)
local reloaded=R.open(vise,{broker="John Dog"},print)
reloaded.start()
local again={}
reloaded.rows(again,1)
assert(#again==2 and again[1][2]=="On" and again[2][2]=="Off" and #slots==0)
m.sync(r)
assert(r.lightReports and r.quiet and r.words[1]=="Nueva carta")
reloaded.sync(r)
assert(r.lightReports and reloaded.toggle(2,r) and not r.lightReports)
assert(db.PerpetuityBroadcast1.light==false and db.PerpetuityBroadcast1.unrelated==23)
for _,stored in ipairs({{}, {light=false}, {light=1}, {light=true}}) do
    local old=R.open({storage={get=function() return stored end}},{},error)
    local rows,probe={},{}
    old.start() old.sync(probe) old.rows(rows,1)
    assert(probe.lightReports==(stored.light==true) and (rows[2][2]=="On")==not probe.lightReports)
end
m.sync(r)
local n,cleared,impacts=0,0,0
local dir={tick=function() end,pending_count=function() return 0 end,
    spawn_async=function(_,opts,done) n+=1 done(n) end}
r.cleanupCast=function(d) assert(d==dir) cleared+=1 end
local lost={}
local c={w=w,C=C,rt=r,dt=.2,S={enabled=function() return true end},
    NPC={Director={new=function() return dir end},set_ambient_wander=function() end},
    call=function(name) if name=="ENTITY::GET_ENTITY_MODEL" then return "model" end return false end,
    hit=function() return false end,exists=function(h) return type(h)=="number" end,dead=function(h) return lost[h] end,
    pos=function() return 900,0,0 end,notify=function(title) if title=="Interception" then impacts+=1 end end}
local function step()
    w.t+=.3
    return T.watch(c,{approach=function() end},function(px,py,pz) return {x=px,y=py,z=pz} end,
        function() return true end,function() end,true,function() return true end,function() return true end)
end
assert(step() and step() and n==2)
lost[1]=true
assert(step() and step() and a.defeated==1)
lost[2]=true
assert(not step() and a.defeated==2 and cleared==1 and impacts==2)
assert(not step() and n==2)
w.t=a.arrival
assert(not step() and not T.moving(w) and not T.fix(C,w))
a.arrival=200
assert(not T.valid(C,a))
local lines=0
c.ui={}
c.inCombat=function() return false end
c.call=function() return true end
c.S.onWatch=function() return true end
c.S.say=function(_,_,line) assert(line:find("Airport")) lines+=1 end
w.job=nil w.war=nil w.bases[1].head.uid=71
local patrol={lead=4,contact=5,e={site=1,owner="R",uid=71,approached=true,ends=w.t+60}}
T.patrol(c,patrol,10)
w.t+=2 T.patrol(c,patrol,14)
w.t+=2 T.patrol(c,patrol,9)
assert(lines==0 and w.bases[1].tipUid==nil)
w.t+=3 T.patrol(c,patrol,9) T.patrol(c,patrol,9)
assert(lines==1 and w.bases[1].tipUid==71)
print("PASS raid origin, transit, scouting losses, retired phone and shutter switches, full injury defaults and saved opt-outs")
