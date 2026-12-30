-- Standalone Luau CLI. Run after packaging so both site and street
-- observations use the real People implementation and enemy stat setup.
local C=require("../src/catalog")
local cfg=require("../src/config")
local S=require("../src/sim")(C,cfg)
local People=require("../release/Perpetuity/scripts/lib/inperpetuity_people").people
local w=S.new(81)
local rt={me="player",x=0,y=0,z=0}
local rows,notes={},{}
local journal={index={}}
function journal:detail(uid,write)
    if write and not notes[uid] then notes[uid]={} end
    return notes[uid]
end
local function spawn(id,owner)
    local row={hp=100,max=100,kits=0,writes=0}
    rows[id]=row
    return {h=id,role="head",owner=owner},row
end
local npc={LOADOUTS={POLICE_OFFICER=123}}
function npc.give_loadout(h,key)
    assert(key==123)
    rows[h].kits+=1
end
local function native(k,_,h,a)
    local row=rows[h]
    if k=="PED::IS_PED_HUMAN" then return not row.animal end
    if k=="PED::IS_PED_A_PLAYER" then return if row.unknown then nil else h==rt.me or row.otherPlayer==true end
    if k=="PED::IS_PED_INCAPACITATED" then return row.down==true end
    if k=="PED::GET_PED_MAX_HEALTH" then return row.max end
    if k=="ENTITY::GET_ENTITY_HEALTH" then return row.hp end
    if k=="PED::GET_PED_ACCURACY" then return row.aim end
    if k=="PED::SET_PED_ACCURACY" then row.aim=a end
    if k=="PED::SET_PED_COMBAT_ABILITY" then row.ability=a end
    if k=="PED::SET_PED_MAX_HEALTH" then row.max=a end
    if k=="ENTITY::SET_ENTITY_HEALTH" then row.hp=a row.writes+=1 end
    if k=="PED::_SET_TOTAL_PED_DAMAGE_MODIFIER" then row.resist=a end
    if k=="PED::_SET_STAMINA_DEPLETION_MULTIPLIER" then row.stamina=a end
    assert(k~="PED::SET_PED_RELATIONSHIP_GROUP_HASH")
end
local function none() return false end
local P=People(C,S,w,journal,rt,native,function(h) return rows[h]~=nil end,none,
    function() return 160,0,0 end,none,none,{},string.upper,cfg.leaveRange,npc)
local i=S.command(w,"S4S")[2]
assert(i and S.rank(w,i)~="Boss")
local scene={i=i}
local head=w.bases[i].head
local uid,name,seed=head.uid,head.name,w.rng
local function job(rank)
    return {site=i,uid=uid,owner="S4S",rank=rank,name=name,active=false}
end
local a,row=spawn("officer","S4S")
local function site() P.site(scene,a,false,false) end
local function untouched(q)
    assert(not q.ability and not q.stamina and not q.resist and q.kits==0 and q.writes==0 and q.max==100)
end
-- Same handle and person throughout the offer and acceptance. Seeing the
-- officer in the open world or previewing bonuses must not spend the pass.
site()
for rank,tier in pairs({Boss=3,Captain=2,Lieutenant=1,Enforcer=1}) do
    w.job=job(rank)
    assert(S.targetTier(table.freeze(table.clone(w.job)),table.freeze(table.clone(head)))==tier)
    site()
    untouched(row)
end
w.job=job("Boss")
assert(S.accept(w))
site()
assert(row.hp==400 and row.max==400 and row.ability==2 and row.aim>=70 and row.kits==1 and row.writes==1)
assert(math.abs(row.stamina-.7)<.001 and math.abs(row.resist-.83)<.001)
assert(not head.tier and not head.nickname and not S.rivalRead(uid) and head.name==name and head.uid==uid)
assert(w.rng==seed and a.identity==head)
row.hp=17
site()
-- Another observer for the same handle must not refresh anything.
a={h=a.h,owner="S4S",role="head"}
site()
assert(row.hp==17 and row.writes==1 and row.kits==1)
-- Matching owner alone, matching site alone and a stale UID all fail.
for _,key in ipairs({"owner","site","uid"}) do
    a,row=spawn(key,"S4S")
    local good=w.job[key]
    w.job[key]=if key=="owner" then "Kolt" else good+1
    site()
    untouched(row)
    w.job[key]=good
end
for _,flag in ipairs({"down","animal","otherPlayer","unknown","injured","hitActive","player"}) do
    a,row=spawn(flag,"S4S")
    if flag=="injured" then row.hp=99
    elseif flag=="hitActive" then a.hitActive=true
    else row[flag]=true end
    site()
    untouched(row)
    row.hp=100 row[flag]=nil a.hitActive=nil
    site()
    untouched(row)
end
-- Rival and contract use the higher tier. No change to rival progression.
head.tier=1
a,row=spawn("promoted","S4S")
site()
assert(row.hp==400 and row.writes==1 and head.tier==1)
head.tier=3
w.job=job("Enforcer")
assert(S.targetTier(w.job,head)==3 and S.accept(w))
a,row=spawn("public","S4S")
local street={person=uid,site=i,owner="S4S"}
P.street(street,a,true)
assert(row.hp==400 and row.kits==1 and head.tier==3)
P.street(street,a,true)
assert(row.writes==1 and row.kits==1)
w.job=job("Boss")
head.tier=1
a,row=spawn("already rival","S4S")
site()
untouched(row)
assert(S.accept(w))
site()
assert(row.hp==400 and row.kits==1 and row.writes==1)
head.tier=nil
a,row=spawn("public target","S4S")
P.street(street,a,true)
assert(row.hp==400 and row.kits==1 and not head.tier)
print("PASS contract offers and acceptance, existing and public targets, tier floor, player and injury exclusions, no stacking")
do
    w.job=nil
    local first=S.command(w,"S4S")[1]
    local boss,hp=spawn("boss","S4S")
    P.site({i=first},boss,false,false)
    assert(hp.max==400 and hp.writes==1)
    local scout,unmodified=spawn("ordinary","S4S")
    head.tier=3
    P.site(scene,scout,false,false)
    untouched(unmodified)
    head.tier=nil
    w.job=job("Captain")
    w.job.active=true
    local guard,guardHP=spawn("detail","S4S")
    guard.role="guard" guard.escort=uid guard.identity=S.newMember(w,"S4S")
    P.site(scene,guard,false,false)
    assert(guardHP.max==200 and guardHP.writes==1)
    w.features={tough=false,only=true}
    assert(not S.targetTier(w.job,head))
    local off,offHP=spawn("off","S4S")
    P.site({i=first},off,false,false)
    untouched(offHP)
    w.features=nil
end

-- A revealed raid names its site and points to the right menu on either input.
w.job=nil
w.plan={attacker="S4S",site=1,at=14400}
for _,pad in ipairs({false,true}) do
    local who=spawn(if pad then "controller" else "keyboard","S4S")
    who.identity=S.identity(w,"S4S")
    local t={h=who.h,actor=who,uid=who.identity.uid,owner="S4S",site=i,role="Member",row=1,
        items={{topic="orders"}},chances={},resolve=100}
    w.rng=100
    assert(P.reply(t,pad)==1)
    assert(t.revealed:find(C.sites[1].label,1,true) and t.revealed:find(if pad then "Menu > Map" else "F3 > Map",1,true))
    assert(not P.reply(t,pad) and not t.revealed)
end
print("PASS raid disclosure, keyboard and controller navigation hints, refusal clears the hint")
