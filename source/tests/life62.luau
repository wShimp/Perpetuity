-- Exercise the packaged RC20 integration with simulated actors. Save only
-- scalar facts. No bridge calls target a real GTA instance.
local Systems,C,cfg,_,Display=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
local Life=require("../release/Perpetuity/scripts/lib/inperpetuity_extended").life
local S=Systems(C,cfg)
local w=S.new(69)
local memory=require("../src/connections")(C,S,w,{})
local rt={me=1,x=0,y=0,z=0}
local function no() return false end
local function yes() return true end
local function noop() end
local awake,visible,alive,known,threat=true,true,true,true,false
local walks,guards,poses,probe,idles=0,0,0,0,0
local function call(k,s,h,...)
    if k=="ENTITY::GET_ENTITY_MODEL" then return if known then "0xAA" else "0xBB" end
    if k=="ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY" then return visible end
    if k=="PED::IS_PED_INCAPACITATED" then return not awake end
    if k=="PED::IS_PED_IN_COMBAT" then return threat end
    if k=="TASK::TASK_GO_TO_COORD_ANY_MEANS" then walks+=1 end
    if k=="TASK::TASK_GO_TO_ENTITY" then guards+=1 end
    if k=="ENTITY::GET_ENTITY_SPEED" then return 0 end
    return false
end
local function pos(h)
    return if h==1 then 0 else 2,0,0
end
local function dead(h) return not alive end
local function talk()
    return Life.talk(C,S,w,rt,call,yes,dead,pos,string.upper,memory)
end
local d=talk()
local function ask(t,n)
    assert(t and d.valid(t) and t.items[n] and not t.items[n].leave)
    t.row=n
    d.reply(t)
    assert(t.prompt:find("{",1,true)==nil)
    return t
end
local function checkDraw(t)
    local labels={}
    local ui={viewport_size=function()return 1280,720 end,draw_rect=noop,draw_line=noop,
        load_font=function(_,n)return n end,measure_text=function(s,n)return #s*n*.44 end,
        draw_text=function(x,y,s,_,_,_,_,n)
            assert(x>=-1 and y>=0 and y+n<=721,s)
            table.insert(labels,s)
        end}
    Display.draw(ui,{talk=t},0)
    local text=table.concat(labels," ")
    assert(text:find("Conversation",1,true) and not text:find("Willingness",1,true) and not text:find("Wounded",1,true),text)
end
local guard=S.identity(w,C.player)
guard.trust=1
w.crew={guard}
rt.guard={h=2,identity=guard,owner=C.player,model="0xAA"}
assert(not d.near())
guard.trust=2
local t=assert(d.begin())
checkDraw(t)
assert(t.scene.id=="leak1")
known=false assert(not d.valid(t)) known=true
visible=false assert(not d.near()) visible=true
awake=false assert(not d.valid(t)) awake=true
threat=true assert(not d.near()) threat=false
rt.car=1 assert(not d.near()) rt.car=nil
rt.guard.needsAid=true assert(not d.near()) rt.guard.needsAid=nil
w.features={questions=false} assert(not d.valid(t)) w.features=nil
ask(t,1)
assert(w.life.hours==1 and not d.near() and Life.note(w,guard.uid):find("hour"))
w.world+=86399 assert(not d.near())
w.world+=1
d=talk()
t=d.begin()
assert(t.scene.id=="leak2")
ask(t,1) ask(t,1)
assert(w.life.hours==2 and not d.near())
w.world+=86400
t=d.begin()
assert(t.scene.id=="leak3")
ask(t,1) ask(t,1) ask(t,1)
assert(guard.trust==3 and w.life.hours==3)
w.world+=86400
guard.trait="Bold"
t=d.begin()
assert(t.scene.id=="crewBold")
ask(t,1) ask(t,1)
assert(guard.trust==4)
w.world+=86400
assert(not d.near())
print("PASS three days of crew story, personal dialogue, saved timing, trust and identity gates")
rt.guard=nil
local owner,i
for k,b in ipairs(w.bases) do
    if b.owner~=C.player and w.families[b.owner] and S.findLead(w,b.owner,b.head.uid) then owner,i=b.owner,k break end
end
assert(i)
local lead=w.bases[i].head
lead.trait="Loyal"
local function visit()
    local e={kind="Hangout",site=i,person=lead.uid,uid=lead.uid,owner=owner,approached=true}
    w.event=e
    rt.enc={identity=lead,h=3,owner=owner,model="0xAA"}
    return e
end
local e=visit()
for _,kind in ipairs({"Patrol","Reprisal","Meeting","Skirmish","Funeral"}) do
    e.kind=kind
    assert(not d.near(),kind)
end
e.kind="Hangout"
e.scout=1 assert(not d.near()) e.scout=nil
e.approached=false assert(not d.near()) e.approached=true
local site=S.findLead(w,owner,lead.uid)
w.seek=w.bases[site].head.uid
t=d.begin()
assert(t.scene.id=="calmLoyal")
ask(t,1) ask(t,2)
assert(S.informed(w,site) and not w.seek and Life.note(w,lead.uid):find(C.sites[site].label,1,true))
checkDraw(t)
ask(t,1)
assert(memory.status(lead.uid)=="Truce" and not d.near())
local id=w.bases[site].head.uid
w.bases[site].head.uid+=1
assert(Life.note(w,lead.uid):find("left the post"))
w.bases[site].head.uid=id
w.rep=6
for n=1,3 do
    visit()
    t=d.begin()
    assert(t.scene.id=="out"..n)
    ask(t,1)
    assert(w.life.offer==n)
    if n<3 then
        visit() assert(d.begin().scene.id=="friend")
        w.world+=86400
        w.life=table.clone(w.life)
    end
end
assert(w.life.pact==owner and S.tactics.truce(w,owner,C.player))
assert(not S.tactics.truce(w,owner,owner))
S.tactics.raise(w,owner,S)
assert(w.life.pact==nil and Life.note(w,lead.uid):find("agreement ended"))
w.bases[site].head.due=w.world+800
Life.intel(w,lead,site,"Nobody's running it.","name")
assert(Life.note(w,lead.uid):find("Nobody"))
w.bases[site].head.due=nil
assert(Life.note(w,lead.uid):find("no longer open"))
for i=1,180 do Life.intel(w,{uid=1000+i},nil,"More information about a lead "..i,"tip") end
assert(#w.life.notes<=3200 and Life.note(w,1180):find("180"))
print("PASS gang talks, intel, successor expiry, timed family agreement, pact break and bounded journal")
local party={npc={set_scenario=function(...) poses+=1 return true end,set_ambient_wander=function()idles+=1 end},
    walkable=function(x,y,z) probe+=1 return {x=x,y=y,z=z} end}
local seen=false
local director=Life.hunt(S,rt,party,call,yes,dead,pos,function()return seen end)
local function fresh()
    local h={x=0,y=0,z=0,radius=185,seed=102}
    local j={uid=10000,name="Head",active=true,hunt=h}
    w.job=j
    rt.x,rt.y=36,0
    return {job=j,world=w,lead=4,hunt=h,ready=true,anchor={x=0,y=0,z=0},center={x=0,y=0,z=0},
        actors={{h=4},{h=5},{h=6}}}
end
local g=fresh()
local function step(n)
    for _=1,n do
        w.t+=.25
        local before=probe
        director.tick(g,w,.25,false)
        assert(probe-before<=1)
    end
end
step(240)
assert(poses>0 and walks==0 and not director.status(g))
g.hunt.found=true
local function follow()
    for n=1,220 do if g.life.walking then break end step(1) end
    local p=assert(g.life.walking)
    step(4)
    g.center=p
    rt.x,rt.y=p.x+35,p.y
    step(1)
end
visible=false follow()
assert(g.life.stops==0)
visible=true follow()
assert(g.life.stops==1)
follow()
assert(g.hunt.tailed and Life.note(w,g.job.uid) and director.can(g,w))
visible=false step(1)
assert(not director.can(g,w) and not director.lure(g,w))
visible=true step(1)
assert(director.lure(g,w))
director.tick(g,w,.25,false,true)
assert(not g.life.request and not g.life.lure and not director.can(g,w))
step(1)
local before=guards
assert(director.lure(g,w) and not director.lure(g,w))
step(1)
assert(g.life.lure and guards==before+1)
g.center=g.life.walking rt.x,rt.y=g.center.x+37,g.center.y
step(1)
assert(g.life.quiet and director.status(g):find("120s"))
step(479)
assert(g.life.quiet)
step(1)
assert(not g.life.quiet and g.life.walking==g.anchor and guards==before+3)
g=fresh() g.hunt.found=true rt.x=5 seen=true
step(42)
assert(g.life.stage==3 and not g.alert)
rt.x=36 seen=false step(74)
assert(not g.alert and g.life.stage==0)
rt.x=5 seen=true step(93)
assert(g.alert)
g=fresh() g.hunt.found=true g.anchor.interior=11 seen=false
before=probe
step(200)
assert(probe==before and not g.life.walking)
w.features={routines=false}
step(2) assert(not g.life and idles>0)
w.features=nil
g=fresh() threat=true
step(10) assert(not g.life)
print("PASS verified movement, no pre-identification walks, two observed stops, lure, return, guard warnings, interior and combat guards")
