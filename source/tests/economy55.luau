-- Standalone Luau. Exercise campaign accounting without VISE, disk saves or player money.
local C=require("../src/catalog")
local cfg=table.clone(require("../src/config"))
cfg.wars=false
cfg.encounters=false
cfg.firstText=1e9
local S=require("../src/sim")(C,cfg)
local bank=S.bank
local scene=require("../src/sceneplay")
local connections=require("../src/connections")
local Raid=require("../src/raid")
local ownership=require("../src/ownership")
local parking=require("../src/driveby").parking
local function world()
    local w=S.new(645)
    w.news={}
    w.options={alerts=false}
    return w
end
local function quiet(w)
    assert(S.valid(w))
    assert(w.pending==0 and w.banked==0 and not w.signingFees and not w.wagePeriod,"family activity touched payroll")
end
local function balance(f,amount,label)
    assert(f.funds==amount,`{label or "Balance"} expected {amount}, got {f.funds}`)
    if label then assert(f.reason==label,`expected {label}, got {f.reason}`) end
end

-- Only the amount that cleared is shown in Families. No-op postings preserve the last entry.
assert(bank.familyCap==25000 and bank.cap==1000000)
do
    local f={funds=24995}
    bank.post(f,125,"Takeover")
    assert(f.change==5 and f.funds==25000)
    bank.post(f,10,"Other")
    balance(f,25000,"Takeover")
    bank.post(f,-29000,"Loss")
    assert(f.change==-25000 and f.funds==0)
    for _,pair in ipairs({{0,0},{2499,0},{2500,1},{7499,1},{7500,2},{14999,2},{15000,3},{25000,3}}) do
        f.funds=pair[1]
        assert(bank.tier(f)==pair[2] and bank.power(f)>=0 and bank.power(f)<=9)
    end
end

-- Net projection must match an actual campaign cycle even while replacing losses.
do
    local w=world()
    local owner=w.bases[1].owner
    local f=w.families[owner]
    f.funds=5000
    f.men=35
    f.supply=94
    w.bases[1].head.trait="Resourceful"
    local function cycle()
        local summary={id=owner}
        bank.summary(w,summary)
        local before=f.funds
        S.update(w,cfg.payEvery,0,0)
        balance(f,before+summary.rate)
        quiet(w)
        return summary
    end
    local first=cycle()
    assert(first.siteCount>0 and first.fundsText=="$5,000" and f.funds>5000)
    assert(f.men==36 and f.supply==math.min(100,94+4*first.siteCount))
    local nextCycle=cycle()
    assert(nextCycle.upkeep<first.upkeep and nextCycle.rate>first.rate)
    S.update(w,cfg.payEvery*1000,0,0)
    balance(f,25000)
    quiet(w)
    for _,family in pairs(w.families) do assert(family.funds>=0 and family.funds<=25000) end
end

-- Reserving or cancelling an attack is free. Charge the tier at launch exactly once.
do
    local w=world()
    local owner=w.bases[1].owner
    local f=w.families[owner]
    f.funds=15000
    S.contest(w,owner)
    assert(w.plan and not w.war)
    balance(f,15000)
    w.plan.uid=-1777
    S.update(w,1,0,0)
    assert(not w.plan and not w.war)
    balance(f,15000)
    S.contest(w,owner)
    local when=w.plan.at
    f.funds=7500
    S.update(w,1,0,0,when-1)
    assert(w.plan and not w.war)
    balance(f,7500)
    S.update(w,1,0,0,when)
    assert(not w.plan and w.war.support==2)
    bank.launch(w)
    balance(f,6960,"Raid and reinforcements")
    local info={id=owner}
    bank.summary(w,info)
    assert(info.cashChange=="-$540" and info.cashGain==false and info.fundsText=="$6,960")
    assert(S.resolve(w,false)=="held")
    balance(f,6960)
    quiet(w)
end
do
    local w=world()
    S.contest(w)
    local war=assert(w.war)
    local f=w.families[war.attacker]
    assert(war.support==0)
    balance(f,460,"Raid")
    S.resolve(w,false)
    balance(f,460)
    -- A pre-upgrade active raid never paid at launch. The legacy fee is still due once.
    war.support=nil
    w.war=war
    assert(S.valid(w))
    S.resolve(w,false)
    S.resolve(w,false)
    balance(f,320,"Raid")
    assert(f.change==-140)
    quiet(w)
end

-- Exercise the real wave scheduler while a group is waiting for reinforcements.
for _,war in ipairs({{}, {support=0}, {support=1}, {support=2}, {support=3}}) do
    local rt={dirtyAt=1e9,actors={{},{},{}}}
    local raid=Raid(C,{Director={new=function() return {} end}},rt)
    local w=world()
    war.released=3 war.wave=6 war.posts=3 war.defeated=0 war.lost=0 war.ends=100
    w.war=war w.t=10
    raid(w,{i=1,since=0,raiders=3,sentLeader=true},war,.1,3)
    assert(war.nextPush==35-3*(war.support or 0))
end

-- A visitor reservation can be superseded while its cast is streaming.
do
    local w=world()
    local function reserve()
        local commit=assert(S.event(w,0,0,0,nil,nil,false,true,false,true,true))
        w.event.kind="Patrol"
        return commit,w.event,w.families[w.event.owner]
    end
    local cancelled,old,f=reserve()
    w.event=nil
    local accepted,e,g=reserve()
    local actors={{kind="lead"},{kind="walker"},{kind="contact",civilian=true}}
    cancelled(actors)
    assert(not old.billed)
    balance(f,700)
    accepted(actors)
    accepted(actors)
    assert(e.billed)
    balance(g,620,"Patrol")
    quiet(w)
end
do
    local w=world()
    local id=w.bases[1].owner
    local rival=if C.rivals[1]==id then C.rivals[2] else C.rivals[1]
    local f,g=w.families[id],w.families[rival]
    f.funds=279
    local e={kind="DriveBy",owner=id,rival=rival,visiting=true,party=3}
    bank.plan(w,e)
    assert(e.kind=="Skirmish" and e.party==4)
    bank.deploy(w,e,nil)
    bank.deploy(w,e,{{other=true},{civilian=true}})
    assert(not e.billed)
    balance(f,279)
    balance(g,700)
    bank.deploy(w,e,{{},{},{other=true},{civilian=true,other=true}})
    bank.deploy(w,e,{{},{},{other=true}})
    balance(f,199,"Street clash")
    balance(g,645,"Street clash")
    e={kind="DriveBy",owner=id,rival=rival,visiting=true}
    f.funds=280
    bank.plan(w,e)
    bank.deploy(w,e,{{},{}})
    balance(f,0,"Drive-by")
    e={kind="Patrol",owner=id,visiting=true,party=5}
    bank.plan(w,e)
    assert(e.party==1)
    f.funds=7
    bank.deploy(w,e,{{}})
    assert(f.change==-7)
    balance(f,0,"Patrol")
    for _,ev in ipairs({
        {owner=rival,kind="Patrol",visiting=true,quiet=true},
        {owner=rival,kind="Patrol"},
        {owner=rival,kind="Funeral",visiting=true},
    }) do
        bank.deploy(w,ev,{{}})
        assert(not ev.billed)
    end
    balance(g,645)
    quiet(w)
end

-- Synthetic actors, real story outcomes. Payment requires a successful close.
local function yes() return true end
local function no() return false end
local function encounter(kind,span,interrupt,listen)
    local w=world()
    local mem=connections(C,S,w)
    local b=w.bases[1]
    local e={kind=kind,owner=b.owner,site=1,visiting=true}
    local f=w.families[b.owner]
    local v={lead=1,e=e,actors={{h=1,kind="lead",identity=b.head},{h=2,kind="contact",civilian=true}}}
    local c={S=S,C=C,w=w,people={memory=mem},rt={me=3,x=if listen then 6 else 15,y=0,z=0},
        exists=yes,dead=no,hit=no,inCombat=no,pressed=no,
        NPC={set_scenario=yes,set_flee_from_player=yes,set_ambient_wander=yes}}
    function c.pos(h) return if h==1 then 0 else span,0,0 end
    function c.call(name) return name=="ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY" end
    bank.deploy(w,e,v.actors)
    local cost=if kind=="Deal" then 90 else 55
    balance(f,700-cost)
    scene.start(c,v)
    scene.approach(c,v)
    if interrupt then c.hit=function(h) return h==1 end end
    scene.tick(c,v)
    w.t=if listen then 4 else 19
    scene.tick(c,v)
    assert(v.play.ends)
    local success=not interrupt and span<=3.5
    assert((e.settled==true)==success,`{kind} outcome and payment disagree`)
    if success then
        bank.complete(w,e)
        balance(f,700-cost+(if kind=="Deal" then 185 else 120),if kind=="Deal" then "Deal closed" else "Protection money")
    else balance(f,700-cost) end
    quiet(w)
end
for _,kind in ipairs({"Deal","Extortion"}) do
    encounter(kind,3,false,false)
    encounter(kind,8,false,false)
    encounter(kind,3,true,false)
end
encounter("Deal",3,false,true)

-- Replace only the parking host. A failed spawn is free and repeated visits are throttled.
do
    local w=world()
    local b=w.bases[1]
    local f=w.families[b.owner]
    local s={owner=b.owner,i=1,uid=b.head.uid,center=C.sites[1],since=0}
    local c={w=w,S=S,dt=.1,ui={},rt={ready=true,scene=s,x=s.center.x,y=s.center.y},log=no}
    local prepare,clear=parking.prepare,parking.clear
    parking.clear=no
    local function visit(t,ready)
        w.t=t
        local d={age=0,start=true}
        s.ownership={owner=b.owner,uid=b.head.uid,vehicle=d,quiet=true,check=t+1,nextAt=t+1}
        parking.prepare=function()
            if ready then d.car=1 return "ready" end
            return "failed","No space"
        end
        ownership.tick(c,s)
    end
    visit(5,false) balance(f,700)
    visit(6,true) balance(f,655,"Site vehicle")
    visit(5+cfg.payEvery,true) balance(f,655)
    visit(6+cfg.payEvery,true) balance(f,610,"Site vehicle")
    parking.prepare,parking.clear=prepare,clear
    quiet(w)
end

-- The crew's operating reserve is separate from its payroll, signing fees and pending payout.
do
    local w=world()
    local M=S.crew
    assert(S.change(w,1,C.player,w.bases[1].head.uid,"Dispute"))
    local person=S.identity(w,"Civilian")
    assert(M.hire(w,{uid=person.uid,name=person.name,owner="Civilian",status="Met",role="Local"}))
    local budget=M.budget(w)
    local t={id=C.player}
    bank.summary(w,t,budget)
    assert(t.rate==budget.net and t.upkeep==budget.wages and budget.fees==50)
    local f=w.families[C.player]
    local prior=f.funds
    local e={owner=C.player,visiting=true,kind="Deal"}
    bank.deploy(w,e,{{}})
    bank.complete(w,e)
    bank.vehicle(w,C.player)
    balance(f,prior)
    S.update(w,cfg.payEvery,0,0)
    assert(w.pending==budget.next and w.banked==0 and S.valid(w))
    S.update(w,cfg.payEvery,0,0)
    assert(w.pending==budget.next+budget.net and w.banked==0 and S.valid(w))
end
print("PASS reserves, income, campaign raids, legacy resolution, waves, street deployments, settlements, site vehicles and crew pay")

-- A manual transfer moves whole dollars inside one save. It never writes the
-- story wallet or borrows from a payment that has already been submitted.
do
    local funds=require("../src/funds")
    local w,t,rt=world(),{tab=5,at=1},{}
    local f=w.families[C.player]
    local commits,writeOK=0,true
    local function save()
        commits+=1
        assert(S.valid(w))
        return writeOK
    end
    local function key(dy)
        funds.input(t,w,S,C,rt,dy or 0,dy==nil,save)
    end
    local function inspect()
        local v={team={name="Your crew"}}
        funds.view(v,t,w,S,C,rt)
        return v.team.cash
    end
    w.pending=2250
    key(-1) assert(t.cursor==5) t.cursor=nil
    key() assert(inspect().delta==100)
    key() assert(inspect().confirm)
    assert(funds.back(t) and not inspect().confirm)
    assert(funds.back(t) and not t.funds and not funds.back(t))
    key() key() key()
    assert(commits==1 and f.funds==800 and w.pending==2150 and f.change==100)
    key(1) key()
    while t.funds.index<#t.funds.amounts do key(1) end
    assert(inspect().delta==-800)
    key() key()
    assert(commits==2 and w.pending==2950 and f.funds==0 and w.banked==0)
    key() assert(not t.funds)
    key(-1)
    f.funds=bank.cap-7
    key() assert(inspect().delta==7)
    key() key()
    assert(f.funds==bank.cap and w.pending==2943 and f.change==7)
    key() assert(not t.funds)
    key(1) key() key()
    rt.awaiting=11
    key() assert(not t.funds and commits==3)
    rt.awaiting=nil
    w.transfer={id=11,amount=100}
    key() assert(not t.funds)
    w.transfer=nil
    key() key()
    w.pending+=1
    key() assert(not t.funds and commits==3)
    local last=f.reason
    writeOK=false
    key() key() key()
    assert(commits==4 and f.funds==bank.cap and w.pending==2944 and f.change==7 and f.reason==last)
    assert(w.banked==0 and S.valid(w))
end
print("PASS crew reserves / BuckMe transfers / max / cancellation / settlement lock / save rollback")

-- A pending sum can exceed both the crew reserve cap and the bank cap.
-- Neither balance can absorb the other account's excess.
do
    local funds=require("../src/funds")
    local w,t,rt=world(),{at=1},{}
    local f=w.families[C.player]
    w.lastCalendar=32400 w.payAt=32400
    w.pending=3467821
    w.transfer={id=214,before=-1,amount=415000}
    local sum=w.pending+f.funds
    local function save()
        assert(S.valid(w) and w.pending+w.banked+f.funds==sum)
        return true
    end
    local function selectAction(step)
        funds.input(t,w,S,C,rt,step or 0,not step,save)
    end
    S.finishPayment(w)
    assert(not w.transfer and w.banked==415000)
    selectAction()
    assert(t.funds and t.funds.amounts[#t.funds.amounts]==bank.cap-f.funds)
    selectAction(99) selectAction() selectAction()
    assert(f.funds==bank.cap and w.pending>2000000)
    selectAction(1) selectAction() selectAction(99) selectAction() selectAction()
    assert(f.funds==0 and w.pending==sum-415000)
    selectAction(1) selectAction() selectAction()
    assert(w.internalFunds and not S.requestPayment(w,save) and not w.transfer)
    selectAction() selectAction()
    assert(not w.internalFunds)
    local req=assert(S.requestPayment(w,save,{limit=73,before=1999927}))
    assert(req.id>214 and req.amount==73)
    assert(S.paymentResult(w,{id=req.id,status="paid",before=1999927,after=2000000,amount=73})=="paid")
    assert(w.pending==sum-415073 and w.banked==415073 and save())
    print("PASS large pending total, add, withdraw, hold and resume with only $73 checking room")
end

-- An order is tied to both the current owner and officer. No reservation
-- survives a failed save, and the combat resolution must not rebill a raid.
do
    local orders=require("../src/orders")
    local w,rt=world(),{}
    local i
    for k,site in ipairs(C.sites) do
        if site.label=="La Cascara Motel" then i=k break end
    end
    local b=w.bases[assert(i)]
    local f=w.families[C.player]
    local ui={raidOrder=orders.quote(w,S,C,i)}
    local calls,ok=0,false
    local function save()
        calls+=1
        assert(w.war.site==i and w.war.attacker==C.player and w.war.support==0)
        assert(f.funds==0 and S.valid(w))
        return ok
    end
    local function declined()
        local before=f.funds
        assert(not orders.commit(ui,w,S,C,rt,save))
        assert(f.funds==before and calls==0 and not w.war)
    end
    declined() -- no operating site
    assert(S.change(w,1,C.player,w.bases[1].head.uid,"Dispute"))
    assert(not orders.quote(w,S,C,1))
    local owner,uid=b.owner,b.head.uid
    b.owner=C.player declined() b.owner=owner
    b.head.uid=uid+10000 declined() b.head.uid=uid
    rt.noSave=true declined() rt.noSave=nil
    w.plan={site=i} declined() w.plan=nil
    w.job={site=i} declined() w.job=nil
    w.event={site=i} declined() w.event=nil
    f.funds=239 declined()
    f.funds=240
    local change,reason=f.change,f.reason
    assert(not orders.commit(ui,w,S,C,rt,save))
    assert(calls==1 and not w.war and ui.raidOrder.error)
    assert(f.funds==240 and f.change==change and f.reason==reason)
    ok=true
    assert(orders.commit(ui,w,S,C,rt,save))
    assert(not orders.commit(ui,w,S,C,rt,save) and calls==2)
    assert(not ui.raidOrder and w.war.uid==uid and w.war.ends==w.t+360)
    balance(f,0,"Raid")
    bank.post(f,500,"Next transfer")
    assert(S.resolve(w,false)=="held")
    balance(f,500,"Next transfer")
    quiet(w)
end
print("PASS raid eligibility, owner and leadership checks, failed save rollback, exact balance, one-time deployment")
