local raid=require("../src/assault")
local w={t=0}
local s={owner="M7",center={x=0,y=0,z=0},roster={}}
local rt={me="player",x=0,y=0,z=0,actors={}}
local positions={a={-3,26,0},b={2,26,0},d={-3,0,0},e={2,0,0},extra={3,6,0},protected={0,4,0},cop={2,4,0},outside={65,0,0},other={5,2,0}}
local function pos(h) return table.unpack(positions[h]) end
local moves,shots,clear={},{},false
local shooting,current,orders,blocked={},{},{},{}
local function call(n,sig,h,k,...)
    if n=="ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY" then return clear and not blocked[k] end
    if n=="PED::IS_PED_IN_COMBAT" then return true end
    if n=="PED::IS_PED_SHOOTING" then return shooting[h] end
    if n=="PED::GET_CURRENT_TARGET_FOR_PED" then return current[h] end
    if n=="TASK::TASK_GO_TO_ENTITY" then
        assert(sig=="h,h,i32,f32,f32->")
        table.insert(moves,{h,k})
    end
    if n=="ENTITY::GET_ENTITY_MODEL" then return if h=="other" then "B" else "M" end
    if n=="PED::IS_PED_HUMAN" then return true end
    if n=="PED::_IS_PED_A_COP" then return h=="cop" end
    if n=="ENTITY::IS_ENTITY_A_MISSION_ENTITY" then return h=="protected" end
    return false
end
local function register(s,h,owner,role)
    local p={h=h,owner=owner,role=role}
    s.roster[h]=p
    table.insert(rt.actors,p)
end
local function engage(p,h)
    if p.against==h and w.t<p.nextTask then return end
    orders[p.h]=(orders[p.h] or 0)+1
    shots[p.h]=h p.against=h p.nextTask=w.t+5
end
for _,h in ipairs({"a","b"}) do register(s,h,"FinalChapter","raider") end
for _,h in ipairs({"d","e"}) do register(s,h,"M7","guard") end
raid.advance(w,s,rt,call,pos,engage)
assert(#moves==2 and moves[1][2]~=moves[2][2],"attackers should approach separate opponents")
w.t=1
raid.advance(w,s,rt,call,pos,engage)
assert(#moves==2,"restarted movement unnecessarily")
clear=true positions.a[2]=10 positions.b[2]=10 w.t=2
raid.advance(w,s,rt,call,pos,engage)
assert(shots.a=="d" and shots.b=="e","failed to engage when in range")
s.roster.d.down=true s.roster.b.prone=true
w.t=3
raid.advance(w,s,rt,call,pos,engage)
assert(shots.a=="e","did not pursue last target")
rt.candidates=function() return {"extra","extra","player","protected","cop","outside","other"} end
local function ownerOf(_,id) return if id=="M" then "M7" else "Kolt" end
raid.discover(w,s,rt,call,function() return true end,function() return false end,pos,nil,ownerOf,register,62)
assert(#rt.actors==5 and s.roster.extra.owner=="M7","late arriving defender or exclusions failed")
print("PASS advance past cover, split targets, engage and retarget, reinforcements and exclusions")

-- At Palmer, both Guardia members have been ordered toward the warehouse.
-- A La Polilla Negra member appears right beside them on the outside flank.
s={owner="Polilla",battle="Guardia",center={x=0,y=0,z=0},roster={}}
rt.actors={}
positions.arturo={42,0,0} positions.peer={41,1,0}
positions.gabriel={43,0,0} positions.far={27,0,0}
positions.bystander={42,1,0} positions.recycled={42,0,0}
register(s,"peer","Guardia","raider")
register(s,"arturo","Guardia","raider")
register(s,"far","Polilla","guard")
register(s,"recycled","Polilla","guard")
s.roster.recycled.model="OLD"
register(s,"other","Kolt","guard") positions.other={42,0,0}
clear=false
w.t=10
raid.advance(w,s,rt,call,pos,engage)
assert(s.roster.arturo.closeAt and s.roster.arturo.objective=="far")
rt.candidates=function(x) return if x>=40 then {"gabriel","bystander","protected","cop","player"} else {} end
local function label(h,id)
    if h=="gabriel" and id=="M" then return "Polilla" end
end
raid.discover(w,s,rt,call,function() return true end,function() return false end,pos,nil,label,register,62)
assert(s.roster.gabriel and not s.roster.bystander and not s.roster.protected and not s.roster.cop)
clear=true w.t=10.5
raid.advance(w,s,rt,call,pos,engage)
assert(shots.arturo=="gabriel" and shots.peer=="gabriel" and shots.gabriel=="arturo","adjacent enemies ignored")
assert(not shots.other and not shots.recycled and not s.roster.arturo.closeAt,"unrelated participant or stale approach")
w.t=11
raid.advance(w,s,rt,call,pos,engage)
assert(orders.arturo==1 and orders.gabriel==1,"churned new task")
w.t=13.25
raid.advance(w,s,rt,call,pos,engage)
assert(orders.arturo==2 and orders.gabriel==2,"stale combat flag stalled the fight")
shooting.arturo=true current.arturo="gabriel"
w.t=16
raid.advance(w,s,rt,call,pos,engage)
assert(orders.arturo==2,"interrupted live firing")
shooting.arturo=false blocked.gabriel=true w.t=17
raid.advance(w,s,rt,call,pos,engage)
assert(shots.arturo=="far","ignored visible enemy while preferred target was obstructed")
print("PASS Palmer flank recognition, close priority, both sides retry stalled orders, active fire, cover, participant checks")

-- A formal Independent raid is still bidirectional when a closer loose
-- member joins the exchange and when the nearer handle later changes.
s={owner="Crew",battle="Independent",center={x=0,y=0,z=0,owner="Independent"},roster={}}
rt.actors={}
table.clear(shots) table.clear(orders) table.clear(blocked)
register(s,"a","Independent","raider")
register(s,"d","Crew","guard")
register(s,"e","Crew","guard")
positions.a={-3,9,0} positions.extra={3,1,0}
s.intruders={extra={h="extra",owner="Independent",model="M",untilTime=25,victim="e"}}
local function active(name,sig,h,...)
    if name=="ENTITY::DOES_ENTITY_EXIST" then return true end
    return call(name,sig,h,...)
end
w.t=20
raid.advance(w,s,rt,active,pos,engage)
assert(shots.a=="d" and shots.d=="a" and shots.e=="extra" and not shots.extra)
assert(not s.roster.extra and #rt.actors==3)
w.t=21
raid.advance(w,s,rt,active,pos,engage)
assert(not orders.extra and orders.e==1,"restarted an active defense")
s.intruders.extra.model="OLD"
w.t=22
raid.advance(w,s,rt,active,pos,engage)
assert(not orders.extra and shots.e=="a","failed to drop a recycled intruder")
s.intruders.extra.model="M"
w.t=26
raid.advance(w,s,rt,active,pos,engage)
assert(not orders.extra and shots.e=="a","expired identity was still eligible")
print("PASS Independent raid, Crew reciprocal support, bounded extra pairing, stale opponents and return to wave")

do
    local scene={owner="Crew",i=11,battle="S4S",roster={}}
    local a={h="a",owner="S4S",role="raider"}
    local guard={h="d",owner="Crew",role="guard",identity={uid=71}}
    scene.roster.a=a scene.roster.d=guard
    local state={actors={a,guard},me="player",x=0,y=0,z=0}
    local war={site=11,uid=15,attacker="S4S"}
    local base={head={uid=15},owner="Crew"}
    local live={t=500,war=war}
    clear=true blocked.a=false positions.a={-3,4,0}
    shooting.d=true current.d="other"
    raid.advance(live,scene,state,call,pos,engage)
    live.t+=1
    raid.advance(live,scene,state,call,pos,engage)
    assert(not guard.foughtFor)
    current.d="a" live.t+=1
    raid.advance(live,scene,state,call,pos,engage)
    assert(guard.foughtFor==war and not a.foughtFor)
    local recorded=0
    local function credit(p,i) assert(p.uid==71 and i==11) recorded+=1 end
    local function finish() raid.remember(scene,war,base,"Crew",function() return true end,function() return false end,credit) end
    base.owner="S4S" finish() assert(recorded==0)
    base.owner="Crew" guard.prone=true finish() assert(recorded==0)
    guard.prone=false guard.foughtFor=war guard.identity.uid=72 finish() assert(recorded==0)
    guard.identity.uid=71 guard.foughtFor=war finish() finish() assert(recorded==1)
    print("PASS named defender credit only on confirmed opposition, unchanged owner and surviving identity")
end
