-- In-memory bridge only. No game or user campaign paths.
local A=require("../src/archive")
local P=require("../src/circumstances")
local Vault=require("../src/vault")
local C=require("../src/catalog")
local cfg=table.clone(require("../src/config"))
cfg.wars=false
local campaign=require("../src/sim")
local memory=require("../src/connections")
local day=86400
local function setup()
    local S=campaign(C,cfg)
    local w=S.new(781)
    local db={slot="SAVE0009",native=true,reads=0,data={}}
    function db.get(k)
        db.reads+=1
        if db.data[k] then return Vault.decode(db.data[k]) end
    end
    function db.set(k,v)
        db.data[k]=Vault.encode(v)
        return true
    end
    A.bind(w,db)
    w.offerAt=1e8 w.encounterAt=1e8 w.warAt=1e8
    return w,S,memory(C,S,w),db
end
local function reload(w,S,db)
    assert(A.save(w))
    A.saved(w)
    local w2=Vault.decode(Vault.encode(w))
    assert(S.valid(w2))
    A.bind(w2,db)
    return w2,memory(C,S,w2)
end
local function state(w,p)
    return A.page(w,"pocket",p.uid,0,1)[1]
end
local function person(w,S,low)
    local p
    repeat
        p=S.identity(w,"Civilian")
    until (if low then p.uid*17%37<6 else p.uid*17%37>=30)
    return p
end
do
    local w,S,m,db=setup()
    assert(S.change(w,1,C.player,w.bases[1].head.uid,"Dispute"))
    local p=person(w,S,false)
    local rng=w.rng
    assert(not P.summary(w,p.uid))
    m.aid(p,"rescue")
    m.aid(p,"rescue")
    assert(#w.life.favors==1 and state(w,p).due==2*day and P.summary(w,p.uid):find("Remembers"))
    w.families.Crew.supply=83
    local before=state(w,p).cash
    w.world=day*2-1
    S.update(w,0,1,1)
    assert(w.families.Crew.supply==83 and w.rng==rng)
    w,m=reload(w,S,db)
    w.features={only=true}
    w.world+=1
    S.update(w,0,1,1)
    assert(w.families.Crew.supply==83)
    w.features={income=false}
    S.update(w,0,1,1)
    assert(w.families.Crew.supply==83)
    w.world+=3*3600
    w.features=nil
    S.update(w,0,1,1)
    assert(w.families.Crew.supply==89 and state(w,p).cash==before-18 and not w.life.favors)
    assert(w.feed[1].who==p.name and w.feed[1].text:find("execution"))
    assert(A.contacts(w,p.uid,0,1)[1].text:find("six supplies"))
    w,m=reload(w,S,db)
    assert(P.summary(w,p.uid):find("Favor returned"))
    m.aid(p,"rescue")
    w.world+=9*day
    S.update(w,0,1,1)
    assert(not w.life.favors and w.families.Crew.supply==89 and w.pending==0 and w.banked==0)
end
print("PASS delayed restock, disabled features, archive roundtrip, no duplicate or cash payout")
do
    local w,S,m,db=setup()
    local p=person(w,S,true)
    m.aid(p,"aid")
    local offer={uid=p.uid,name=p.name,owner="Civilian",role="Local",status="Met",site=0}
    local reads=db.reads
    for uid=5000,5300 do assert(not P.eager(w,uid)) end
    for _=1,100 do assert(S.crew.offer(w,offer).trust==2) end
    assert(db.reads<=reads+1 and not w.crew and state(w,p).cash==0)
    w.features={income=false}
    assert(S.crew.offer(w,offer).trust==1)
    w.features=nil
    assert(S.crew.hire(w,offer))
    assert(S.crew.find(w,p.uid).trust==2)
    assert(S.crew.settle(w,{[1]=5,[2]=-5})==0)
    assert(state(w,p).cash==5)
    assert(S.crew.settle(w,{[1]=100,[2]=-100})==47)
    assert(state(w,p).cash==8)
    assert(S.crew.settle(w,{[2]=100,[3]=-100})==92)
    assert(state(w,p).cash==16 and P.summary(w,p.uid):find("Getting by"))
    assert(S.crew.settle(w,{[3]=100,[4]=-100})==92)
    assert(S.crew.settle(w,{[4]=100,[5]=-100})==92)
    assert(state(w,p).cash==32 and P.summary(w,p.uid):find("set aside"))
end
print("PASS real pay windows, partial wages, signing fees, recruit interest and read-only previews")
do
    local w,S,m=setup()
    local p=person(w,S,true)
    local family=w.bases[2].owner
    m.aid(p,"escape",family)
    local i=S.findLead(w,family,p.uid)
    assert(i and not S.mapKnown(w,i))
    local old=w.bases[i].head
    w.world=day*2
    P.tick(w,C,S)
    assert(not w.bases[i].tipUid and not S.mapKnown(w,i))
    S.discover(w,i)
    w.seek=old.uid
    w.world+=10800
    P.tick(w,C,S)
    assert(S.located(w,i) and not w.seek and state(w,p).repaid)
    assert(w.feed[1].who==p.name and w.feed[1].text:find(old.name,1,true))
    w.bases[i].head=S.identity(w,family)
    assert(not S.located(w,i))
end
print("PASS hard-up contact passes real intelligence, respects fog and succession")
do
    local w,S,m,db=setup()
    local guard=person(w,S,true)
    local function damagedBy(source)
        return function(native,sig,h)
            assert(native=="ENTITY::GET_LAST_ENTITY_TO_DAMAGE_ENTITY" and sig=="h->h" and h=="guard")
            return source
        end
    end
    for _,source in ipairs({"me","sedan"}) do
        local p=person(w,S,false)
        P.guardDown(w,p.uid,"guard","me","sedan",damagedBy(source))
        m.aid(p)
        assert(state(w,p).closed and not state(w,p).due)
    end
    P.guardDown(w,guard.uid,"guard","me","sedan",damagedBy("rival"))
    P.guardDown(w,guard.uid,"guard","me","sedan",damagedBy(nil))
    m.aid(guard)
    assert(state(w,guard).due and not state(w,guard).closed)
    w.world=day*2
    local knocked=true
    S.guard={active=function() return guard.uid end,condition=function() return knocked and "down" end}
    S.stillHere=function() return true end
    S.discover(w,1)
    P.tick(w,C,S)
    assert(not S.located(w,1))
    knocked=false
    w.world+=10800
    P.tick(w,C,S)
    assert(S.located(w,1) and state(w,guard).repaid)
end
print("PASS active guard scout without a site, injuries and attribution before revival")
do
    local w,S,m=setup()
    local p=person(w,S,true)
    local major=S.findLead(w,w.bases[1].owner,p.uid)
    local i
    for k,b in ipairs(w.bases) do
        if k~=major and b.owner==w.bases[major].owner and not C.sites[k].retired then i=k break end
    end
    assert(i)
    m.aid(p,"rescue",w.bases[major].owner,major)
    S.discover(w,i)
    w.world=day*2
    P.tick(w,C,S)
    assert(not S.mapKnown(w,major) and S.located(w,i))
end
print("PASS hidden high-value site does not block a known lower-value lead")
do
    local w,S,m=setup()
    local a=person(w,S,true)
    local b=person(w,S,false)
    local c=person(w,S,true)
    local d=person(w,S,false)
    local e=person(w,S,false)
    local gang=w.bases[2].owner
    m.aid(a,"shakedown",gang)
    m.aid(b,"rescue")
    m.aid(c,"escape")
    m.aid(d,"rescue")
    m.hurt(e)
    m.peace(e)
    m.aid(e,"aid")
    m.death(b,false)
    m.offend(c)
    S.resent(d,false,2)
    assert(#w.life.favors==1 and w.life.favors[1]==a.uid)
    assert(not S.warning(gang,C.player,1))
    w.world=10*day
    w.features={raids=false}
    assert(not S.warning(gang,C.player,1))
    w.features=nil
    assert(not S.warning("unrelated",C.player,1))
    w.job={uid=a.uid}
    assert(not S.warning(gang,C.player,1))
    w.job=nil
    assert(S.warning(gang,C.player,1)==a.name)
    assert(not S.warning(gang,C.player,1) and not w.life.favors)
    assert(state(w,a).repaid and not state(w,e).due)
end
print("PASS raid eligibility, no farming, death, betrayal, personal harm and current contract exclusions")
do
    -- The director chooses whom to invade. An existing favor can delay a
    -- real attack on the player's turf, never redirect a rival dispute.
    local scheduled=false
    for seed=1,250 do
        local w,S,m=setup()
        assert(S.change(w,1,C.player,w.bases[1].head.uid,"Dispute"))
        local p=person(w,S,true)
        m.aid(p)
        w.rng=seed*7919 w.t=cfg.safeTime+100 w.world=day*3
        S.contest(w,nil,0,0)
        if w.plan then
            assert(w.plan.site==1 and w.plan.attacker~=C.player and w.plan.at>w.world)
            assert(w.feed[1].who==p.name and w.feed[1].signal=="Planned")
            assert(not w.war and state(w,p).repaid and not w.life.favors)
            scheduled=true
            break
        end
        assert(not state(w,p).repaid)
    end
    assert(scheduled)
end
print("PASS real contest selects a crew defense and the owed warning schedules it once")
do
    local w,S,m=setup()
    local scene=require("../src/sceneplay")
    local function shakedown(low,interrupt)
        local b=w.bases[1]
        local p=person(w,S,low)
        local e={site=1,kind="Extortion",owner=b.owner,person=b.head.uid,billed=true}
        local v={e=e,lead="lead",actors={{h="lead",identity=b.head},{h="local",identity=p}},
            play={kind=e.kind,ready=true,start=0,contact="local",name=b.head.name,demand=true}}
        local escaped
        local c={w=w,S=S,rt={me="me",x=0,y=0,z=0},people={memory=m},NPC={}}
        function c.exists() return true end
        function c.dead() return false end
        function c.hit() return false end
        function c.call(k) return k=="ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY" end
        function c.pos() return 1,1,1 end
        function c.pressed() return interrupt end
        function c.NPC.set_flee_from_player(h) if h=="local" then escaped=true end return true end
        function c.NPC.set_ambient_wander() end
        local before=w.families[b.owner].funds
        local rng=w.rng
        w.t=16 w.options={alerts=false}
        scene.tick(c,v)
        assert(w.rng==rng)
        if interrupt then
            assert(escaped and state(w,p).due and not e.settled)
        elseif low then
            assert(escaped and v.outcome=="Shakedown failed" and not e.settled)
            assert(w.families[b.owner].funds==before)
        else
            assert(e.settled and not escaped and state(w,p).cash==0)
            assert(w.families[b.owner].funds==before+120)
        end
    end
    shakedown(true,false)
    shakedown(false,false)
    shakedown(false,true)
end
print("PASS actual shakedown scene chooses flight, payment or protected contact with no RNG shifts")
do
    -- The generated libraries must all share one archive, from visitor
    -- casting and actual scene commits through saving and the world tick.
    local systems,C0,cfg0,_,_,Mail=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
    local extension=require("../release/Perpetuity/scripts/lib/inperpetuity_extended")
    local people=require("../release/Perpetuity/scripts/lib/inperpetuity_people").people
    local E=require("../release/Perpetuity/scripts/lib/inperpetuity_crew").encounters
    local _,_,_,db=setup()
    local S=systems(C0,cfg0)
    local w=S.new(105)
    local book=extension.archive
    book.bind(w,db)
    w.options={alerts=false}
    local function no() return false end
    local function yes() return true end
    local rt={me="player",x=0,y=0,z=0}
    local journal={index={},record=no}
    local function build()
        return people(C0,S,w,journal,rt,no,no,no,no,no,no,{},string.upper,40)
    end
    local c={w=w,S=S,C=C0,rt=rt,people=build(),NPC={set_scenario=yes,set_flee_from_player=yes,set_ambient_wander=no},
        inCombat=no,exists=yes,dead=no,hit=no,pressed=no}
    function c.call(k) return k=="ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY" end
    function c.pos() return 1,1,1 end
    local count,fled,paid,chosen=0,0,0
    for _=1,800 do
        local commit=S.event(w,0,0,0,nil,nil,nil,true,false,true,true)
        local e=w.event
        if e and e.kind=="Extortion" then
            count+=1
            local v={e=e,lead="lead",contact="person",actors={{h="lead",kind="lead"},
                {h="person",kind="contact",civilian=true,p={x=0,y=1}}}}
            assert(E.prepare(c,v)=="ready")
            commit(v.actors)
            assert(e.billed and E.start(c,v))
            E.approach(c,v)
            local p=v.actors[2].identity
            c.pressed=if count==1 then yes else no
            w.t+=16
            E.tick(c,v,true)
            local row=book.page(w,"pocket",p.uid,0,1)[1]
            if count==1 then
                assert(v.outcome=="Extortion stopped" and row.due and not e.settled)
                chosen=p
            elseif v.outcome=="Shakedown failed" then
                assert(not e.settled and row.cash<20)
                fled+=1
            else
                assert(e.settled and row.cash==0)
                paid+=1
            end
            E.clear(c,v)
        end
        w.event=nil
    end
    assert(chosen and fled>0 and paid>0)
    assert(book.save(w))
    book.saved(w)
    w=Vault.decode(Vault.encode(Mail.storage(w)))
    Mail.restore(w)
    book.bind(w,db)
    c.w=w
    c.people=build()
    local row=book.page(w,"pocket",chosen.uid,0,1)[1]
    assert(row and row.due and row.owner)
    local i=S.findLead(w,row.owner,chosen.uid)
    assert(i)
    S.discover(w,i)
    w.world=row.due
    w.warAt=1e8 w.t=0
    S.update(w,0,0,0)
    assert(S.located(w,i) and extension.circumstances.summary(w,chosen.uid):find("returned"))
    print("PASS bundled visitors, directors, People, storage and return favor",count,"shakedowns",fled,"fled",paid,"paid")
    -- A defector is still a real hire, never a synthetic reward. Exercise
    -- their original faction record and willingness to sign for steady work.
    local found=false
    for _=1,800 do
        local commit=S.event(w,0,0,0,nil,nil,nil,true,false,true,true)
        local e=w.event
        if e and e.kind=="Defection" then
            local v={e=e,lead="lead",actors={{h="lead",kind="lead"},{h="pursuer",kind="walker"}}}
            assert(E.prepare(c,v)=="ready")
            commit(v.actors)
            assert(E.start(c,v))
            c.pressed=yes
            E.approach(c,v)
            E.tick(c,v,true)
            w.t+=7
            E.tick(c,v,true)
            local p=v.actors[1].identity
            local r=book.page(w,"pocket",p.uid,0,1)[1]
            assert(p.defected and r and r.due and S.peaceful(p.uid)=="Truce")
            E.clear(c,v)
            w.event=nil
            if r.cash<10 then
                local entry={uid=p.uid,owner=e.owner,role="Defector",status="Met",name=p.name}
                assert(S.crew.offer(w,entry).trust==2)
                assert(S.crew.hire(w,entry))
                assert(S.crew.find(w,p.uid).trust==2)
                local net=S.crew.settle(w,{[1]=100,[2]=-100})
                assert(net==42 and book.page(w,"pocket",p.uid,0,1)[1].cash==r.cash+8)
                found=true
                break
            end
        end
        w.event=nil
    end
    assert(found)
    print("PASS bundled rescued defector, real recruitment and one paid wage")
end
