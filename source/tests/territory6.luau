-- Direct fixtures only. No game files, director or live entity handles.
local A=require("../src/assault")
local UI=require("../src/siteview")
local C=require("../src/catalog")
local cfg=table.clone(require("../src/config"))
local S=require("../src/sim")(C,cfg)
local w=S.new(783)
w.options={}
local i,j
for k,b in ipairs(w.bases) do
    if b.owner~=C.player and #S.land(w,b.owner)>1 then
        i=k
        for _,other in ipairs(S.land(w,b.owner)) do if other~=i then j=other break end end
        break
    end
end
local b=w.bases[i]
local owner=b.owner
local member=S.newMember(w,owner)
local leader=b.head.uid
local g={uid=member.uid}
assert(S.victory(w,i,member,"M",i)==g.uid)
assert(member.tier==1 and member.promoted=="Senior member" and b.head.uid==leader)
assert(S.victory(w,i,member,"M",i)==g.uid and member.tier==2 and member.promoted=="Squad leader")
assert(S.takedown(w,i,leader,{g}))
assert(S.onWatch(w,j) and not S.onWatch(w,i))
w.world+=21600
assert(not S.onWatch(w,j))
local roll=w.claim.roll
local p={h="g",owner=owner,role="guard",identity=member}
local s={i=i,center={x=0,y=0,z=0,label="Test"},owner=owner,uid=leader,roster={g=p}}
local rt={scene=s,actors={p},x=0,y=0,z=0,me="me"}
local height=4
local function pos(h)
    if h=="g" then return 7,0,height end
    return 4,0,0
end
local limit,aim
local function call(key,sig,h,...)
    assert(not key:find("VISE::_DOOR_",1,true),"combat should never search for doors")
    if key=="ENTITY::GET_ENTITY_MODEL" then return "M" end
    if key=="TASK::TASK_GO_TO_ENTITY" then limit=select(3,...) return end
    if key=="PED::GET_PED_ACCURACY" then return 36 end
    if key=="PED::SET_PED_ACCURACY" then aim=(...) return end
    assert(not key:find("SET_DOOR"))
    return false
end
local function card()
    w.t+=1
    A.survey(w,s,rt,call,pos,w.claim,cfg)
    return UI.card(w,rt,C,S,cfg,20)
end
assert(card().hint:find("above") and card().remaining==1)
height=0
assert(card().hint=="Defender E 7 m")
p.unknown=true
assert(card().hint=="Last seen E 7 m" and card().remaining==1 and card().timing=="1 out of sight")
rt.x=20
assert(card().hint=="Last seen W 13 m" and card().remaining==1)
p.unknown=nil
height=-5
assert(card().hint=="Defender W 13 m / below" and not card().timing)
height=0 rt.x=0
p.unknown=nil
p.down=true
assert(card().remaining==1 and S.odds(w.claim)<100)
p.down=nil
g.down=true p.prone=true
assert(card().remaining==0 and S.odds(w.claim)==100)
g.down=false p.prone=false
assert(card().remaining==1 and S.odds(w.claim)<100)
g.dead=true p.killed=true
assert(card().remaining==0 and S.odds(w.claim)==100 and w.claim.roll==roll)
print("PASS claim, last area, vertical clue, compass bearing, incapacitation, recovery, finishing shot, warning and field promotion")

w.claim=nil
p.killed=nil
local a={wave=4,posts=3,lost=2,defeated=2,attacker="other"}
s.battle=a.attacker s.engaged=true s.defenseSize=3
assert(A.result(a,s,nil,true,1,0,true,false)==true)
assert(A.result(a,s,nil,true,1,0,false,false)==nil)
assert(A.result(a,s,nil,true,1,0,true,true)==nil)
assert(A.result(a,s,nil,true,0,0,true,false)==nil)
assert(A.result(a,s,true,nil,0,1,true,false)==nil)
assert(A.result(a,s,true,nil,0,2,true,false)==false)
assert(a.defeated==2 and a.lost==2)
local foe={h="foe",role="raider",owner=a.attacker}
table.insert(rt.actors,foe) s.roster.foe=foe
A.advance(w,s,rt,call,pos,function() end)
assert(limit and limit<2,"stopped outside a wall")
p.unknown=true
s.raiders=1 s.priorLosses=2
local enemy,standing,incoming=UI.raidCounts(a,s,rt.actors)
assert(enemy==1 and standing==0 and incoming==nil)
do
    a.site=i w.war=a s.unseen=true
    local info=card()
    assert(info.hint=="Last seen E 7 m" and info.remaining==0 and info.attackers==1)
    p.unknown=false s.unseen=nil s.resting=1
    local normal=cfg.countIncapacitated
    cfg.countIncapacitated=false
    assert(card().hint=="Defender E 7 m")
    cfg.countIncapacitated=normal
    w.war=nil s.resting=nil a.site=nil
end
p.unknown=nil
assert(not aim and not A.train,"Raid movement must not independently train ordinary officers")
print("PASS two-way raid settlement, arrivals, unresolved actors, indoor stop distance and non-stacking rank aim")

local target=string.rep("k",16)
local reads=0
local function pool(key,sig,h,...)
    if key=="VISE::_POOL_SNAPSHOT" then return 400 end
    if key=="VISE::_POOL_SNAPSHOT_AT" then reads+=1 return target end
    if key=="PED::IS_PED_HUMAN" then return true end
    return call(key,sig,h,...)
end
local joined=0
local function discover()
    A.discover(w,s,rt,pool,function() return true end,function() return false end,pos,nil,
        function() return owner end,function() joined+=1 end,62)
end
discover()
assert(reads==10 and joined==1)
w.t+=1 discover()
assert(reads==10 and joined==1)
print("PASS bounded VISE snapshot, duplicated hits, cooldown")

local clear=0
local function station(n,_,h)
    if n=="PED::_IS_PED_TARGETTING_ENTITY" then return true end
    return call(n,"",h)
end
local L=require("../src/localspawns")(C,nil,station,function() return true end,function() return false end,pos,nil,string.upper,print)
local staff={h="staff",owner=C.player,station=true,homePost=true,model="M"}
local npc={clear_tasks=function() clear+=1 end}
local function duty(t) L.duty(staff,"me",t,npc,{staff=staff},{},rt) end
duty(1) duty(1.4)
assert(clear==1)
staff.against="foe" duty(4)
staff.against=nil staff.model="DIFFERENT" duty(7)
staff.model="M" staff.resident=true duty(10)
assert(clear==1,"disturbed combat, a recycled handle or legacy post")
print("PASS confirmed friendly aim, rate limit, mission post, real defense and stale exclusions")

local wave,arrival,choice,deleted={},nil,nil,0
function wave:spawn_async(opts,done) arrival=done choice=opts.model end
function wave:peds() return {"late","legacy"} end
function wave:pending_count() return 0 end
function wave:tick() end
function wave:delete(h) assert(h=="late") deleted+=1 end
local function stale(n,_,h)
    if n=="ENTITY::GET_ENTITY_MODEL" then return choice end
    if n=="ENTITY::IS_ENTITY_A_MISSION_ENTITY" then return h=="legacy" end
end
local function yes() return true end
local function no() return false end
local spawns=require("../src/raid")(C,{Director={new=function() return wave end}},rt,
    function(x,y,z) return {x=x,y=y,z=z} end,error,yes,no,print,stale)
local raid={attacker=if owner=="M7" then "Kolt" else "M7",site=i,ends=300,lost=0,defeated=0}
s.since=0 s.raiders=0 s.priorLosses=0 rt.actors={} rt.dirtyAt=math.huge
w.war=raid w.t=12
spawns(w,s,raid,.1,0)
assert(arrival and s.pendingPost)
w.war=nil
arrival("legacy")
arrival("late")
assert(deleted==1 and not s.pendingPost and #rt.actors==0)
print("PASS stale wave callback removes only a matching unclaimed director actor")

local function countdown() return "3h" end
s.battle=nil
w.features={claims=false}
assert(UI.card(w,rt,C,S,cfg,20,countdown).hint=="Site takeovers disabled")
w.features=nil
S.successor(w,i,b.head.uid)
assert(b.head.due and not S.takedown(w,i,b.head.uid,{}))
local empty=UI.card(w,rt,C,S,cfg,20,countdown)
assert(empty.hint=="New leader in 3h" and not empty.action)
b.tasks="2/3"
assert(UI.card(w,rt,C,S,cfg,20,countdown).pending)
b.tasks=nil b.vacantUntil=w.world+86400 b.owner="Vacant" s.owner=C.player s.handoff=b.vacantUntil
assert(UI.card(w,rt,C,S,cfg,20,countdown).timing=="3h")
print("PASS leader vacancy, takeover switch, objectives and handoff clock")

-- The actor director cannot create a true vacancy. The campaign must
-- already have scheduled succession, and every assigned post must be clear.
local Mail=require("../src/mail")
local function vacancy(seed)
    local game=S.new(seed)
    game.offerAt=1e6
    local base=game.bases[i]
    assert(not S.vacantPost(game,i))
    S.successor(game,i,base.head.uid)
    assert(S.vacantPost(game,i))
    return game,base
end
local function hud(game)
    local base=game.bases[i]
    return UI.card(game,{scene={i=i,uid=base.head.uid,owner=base.owner,center=C.sites[i]},actors={}},C,S,cfg,10,countdown)
end
do
    local game,base=vacancy(400)
    local alert={i=i,uid=base.head.uid,owner=base.owner,center=C.sites[i],alert=true,where="Defender NW 23 m / above"}
    local last={owner=base.owner,identity={uid=123},role="guard"}
    local card=UI.card(game,{scene=alert,actors={last}},C,S,cfg,10,countdown)
    assert(card.action=="Clear defenders" and card.hint==alert.where and card.timing=="Leader in 3h")
    local vacancyId=base.head.uid
    local function attempt(g)
        assert(not S.takedown(game,i,vacancyId,g) and not game.claim)
    end
    local dead={uid=game.serial+1,unnamed=true,dead=true}
    attempt(nil)
    attempt({})
    attempt({{uid=dead.uid,unnamed=true}})
    attempt({dead,{uid=dead.uid+1,unknown=true}})
    attempt({{uid=dead.uid,dead=true,unnamed=true,credit=false}})
    attempt({{uid=dead.uid,role="raider",dead=true}})
    attempt({{uid=dead.uid,owner=C.player,dead=true}})
    assert(S.odds({vacant=true,guards={}})==0)
    assert(not S.change(game,i,C.player,vacancyId,"Takeover"))
    base.tasks="1/2" attempt({dead}) base.tasks=nil
    game.features={claims=false} attempt({dead}) game.features=nil
    game.war={site=i} attempt({dead}) game.war=nil
    assert(S.takedown(game,i,vacancyId,{dead},"1/2"))
    assert(hud(game).action=="Takeover 28%")
    game.claim.roll=28
    local done,won=S.secure(game,i,1,cfg.exitRange)
    assert(done and won and base.tasks=="1/2" and not base.vacantUntil)
    assert(not S.vacantPost(game,i) and S.change(game,i,C.player,base.head.uid,"Takeover"))
    assert(not S.vacantPost(game,i) and base.vacantUntil)
end
do
    local wins=0
    for roll=1,100 do
        local game,base=vacancy(401)
        local due=base.head.due
        local def={{uid=901,unnamed=true,dead=true,credit=true},{uid=902,unnamed=true,dead=true},
            {uid=903,unnamed=true,dead=true,credit=false}}
        assert(S.takedown(game,i,base.head.uid,def))
        game.claim.roll=roll
        assert(S.valid(game))
        local odds,n,total=S.odds(game.claim)
        assert(odds==31 and n==3 and total==3 and hud(game).action=="Takeover 31%")
        assert(not S.secure(game,i,1,cfg.exitRange-1))
        local done,won=S.secure(game,i,1,cfg.exitRange)
        assert(done and won==(roll<=odds) and not game.claim and game.jobs==0 and game.pending==0)
        if won then
            assert(base.owner=="Vacant" and base.vacantUntil==game.world+cfg.vacancy)
            wins+=1
        else
            assert(base.head.due==due and S.vacantPost(game,i))
            game.world=due
            S.update(game,0,0,0)
            assert(base.head.uid>0 and not S.vacantPost(game,i))
        end
    end
    assert(wins==31)
    print("PASS vacancy uses real guards only, 31 wins / 100 at displayed 31%, no repeat award, failure keeps succession")
end
do
    local game,base=vacancy(402)
    local guards={{uid=701,dead=true},{uid=702,unnamed=true,dead=true,credit=true},
        {uid=703,unnamed=true,dead=true,credit=false}}
    assert(S.takedown(game,i,base.head.uid,guards) and S.odds(game.claim)==53)
    for k,q in ipairs(game.bases) do
        if not C.sites[k].retired then
            for _=1,3 do S.contact(game,k,S.identity(game,q.owner)) end
        end
    end
    local roll=game.claim.roll
    game=Mail.storage(game)
    assert(game.memory18 and game.memory18.guards)
    Mail.restore(game)
    assert(S.valid(game) and game.claim.roll==roll and S.odds(game.claim)==53)
    game.claim.roll=nil assert(not S.valid(game)) game.claim.roll=roll
    game.claim.vacant=nil assert(not S.valid(game)) game.claim.vacant=true
    game.world=game.bases[i].head.due
    S.update(game,0,0,0)
    assert(S.vacantPost(game,i) and S.valid(game) and hud(game).action=="Takeover 53%")
    for k=1,40 do table.insert(game.claim.guards,{uid=810+k,unnamed=true,dead=true}) end
    assert(S.odds(game.claim)==99 and hud(game).action=="Takeover 99%")
    print("PASS packed guard credit, vacancy roll, vacancy cap and appointment held during takeover")
end
do
    local game=S.new(403)
    local base=game.bases[i]
    local fresh={{uid=801,unnamed=true},{uid=802,unnamed=true},{uid=803,unnamed=true}}
    assert(S.takedown(game,i,base.head.uid,fresh) and S.odds(game.claim)==50)
    fresh[1].down=true
    assert(S.odds(game.claim)==50)
    fresh[1].down=nil fresh[1].dead=true
    assert(S.odds(game.claim)==53)
    table.insert(game.claim.guards,{uid=801,unnamed=true,dead=true})
    assert(S.odds(game.claim)==53 and hud(game).remaining==2)
    fresh[2].dead=true fresh[2].credit=false
    assert(S.odds(game.claim)==53)
    fresh[3].dead=true
    assert(S.odds(game.claim)==100 and hud(game).action=="Takeover 100%")
    game=S.new(404)
    fresh={{uid=601,dead=true},{uid=602},{uid=603,unnamed=true},{uid=604,unnamed=true}}
    assert(S.takedown(game,i,game.bases[i].head.uid,fresh) and S.odds(game.claim)==72)
    fresh[3].dead=true
    assert(S.odds(game.claim)==75)
    table.insert(game.claim.guards,{uid=605,unnamed=true,dead=true,bonus=true})
    assert(S.odds(game.claim)==78)
    print("PASS occupied 50% floor, named credit, exactly three per unique unnamed kill, late defenders, guaranteed full clearance")
end
