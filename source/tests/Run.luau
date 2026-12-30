local Systems,World,Settings,Start,Interface,Mail=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
-- Run with Luau CLI. This test never loads VISE, touches a game save or sends money.
local campaign = Systems
local catalog = World
local config = table.clone(Settings)
config.hunts=false -- Retain coverage of pre-search campaign rules.
local crew = catalog.player
local passed = 0
local function test(name, fn)
    local ok, err = pcall(fn)
    assert(ok, name .. " : " .. tostring(err))
    passed += 1
    print("PASS", name)
end

local function setup(options)
    local cfg = table.clone(config)
    cfg.autoAccept, cfg.wars, cfg.bank = false, false, true
    for k, v in pairs(options or {}) do cfg[k] = v end
    return campaign(catalog, cfg), cfg
end

local siteIndex
for i, site in ipairs(catalog.sites) do if site.label == "Illegal Sneaker Trade" then siteIndex = i end end
local pos = catalog.sites[assert(siteIndex)]
local function step(s, w, dt) s.update(w, dt, pos.x, pos.y) end
-- Only a guard actually encountered at this site belongs in its veteran pool.
local function meetGuard(s,w,i)
    local guard=s.identity(w,w.bases[i].owner)
    s.contact(w,i,guard)
    assert(s.roster(w,i,guard.uid)==guard)
    return guard
end
-- Advance the game calendar independently from combat and banking.
local function reach(s,w,deadline)
    assert(deadline and deadline-w.world>=48*3600 and deadline-w.world<=72*3600)
    local offer=w.offerAt
    w.offerAt=w.t+10
    w.world=deadline-1
    step(s,w,0)
    w.world=deadline
    step(s,w,0)
    w.offerAt=offer
end
local function draw(s, seed)
    local w = s.new(seed)
    s.offer(w, pos.x, pos.y)
    assert(w.job and s.live(w, w.job))
    return w
end

local function leave(s,w,cfg,site)
    assert(w.claim and w.claim.site==site)
    s.secure(w,site,1,cfg.exitRange)
    assert(not w.claim and w.bases[site].owner=="Vacant")
    assert(w.bases[site].vacantUntil==w.world+cfg.vacancy)
end

test("Procedural targets, repeatable seeds and rotating bonus pairs", function()
    local s, cfg = setup()
    local sites, names, bonuses = {}, {}, {}
    for seed = 1, 100 do
        local w = s.new(seed)
        step(s, w, cfg.firstText)
        local j, twin = w.job, draw(s, seed).job
        assert(j.site == twin.site and j.name == twin.name)
        assert(j.name == w.bases[j.site].head.name and not j.active)
        sites[j.site], names[j.name] = true, true
        assert(s.accept(w))
        s.pass(w)
        step(s, w, cfg.betweenJobs)
        assert(w.job.site ~= j.site and w.job.bonuses[1] ~= w.job.bonuses[2])
        for _, k in ipairs(w.job.bonuses) do bonuses[k] = true end
    end
    local function size(t)
        local n=0
        for _ in pairs(t) do n+=1 end
        return n
    end
    assert(size(sites)>1 and size(names)>1 and size(bonuses)>2)
end)

test("Contracts ignore distance, weight the family by heat and grudges and draw a uniform compound",function()
    local s=setup()
    local near,far=catalog.sites[1],catalog.sites[1]
    for _,a in ipairs(catalog.sites) do
        if a.y<near.y then near=a end
        if a.y>far.y then far=a end
    end
    for seed=1,300 do
        local function offerAt(p)
            local w=s.new(seed)
            w.families.S4S.heat=8
            w.bases[3].head.grudge=4
            local total,weights=0,{}
            for i,b in ipairs(w.bases) do
                if not catalog.sites[i].retired then total+=8+18*b.head.grudge+4*w.families[b.owner].heat end
                weights[i]=total
            end
            local first=w.rng*48271%2147483647
            local roll=first%total+1
            local lead=1
            while roll>weights[lead] do lead+=1 end
            local fam=w.bases[lead].owner
            local pool=s.land(w,fam)
            local selected=pool[(first*48271%2147483647)%#pool+1]
            s.offer(w,p.x,p.y)
            local j=w.job
            assert(j.owner==fam and j.site==selected and j.uid==w.bases[selected].head.uid)
            assert(s.accept(w) and w.job.uid==j.uid)
            return j.site
        end
        assert(offerAt(near)==offerAt(far))
    end
end)

-- Find a generated example. Pierre and the site are never forced into production offers.
local sampleSeed
test("An organic Captain Pierre at a built-in San4San operation can be found", function()
    local s = setup()
    for seed = 1, 10000 do
        local j = draw(s, seed).job
        if j.site == siteIndex and j.rank == "Captain" and j.name:match(" Pierre$") then
            sampleSeed = seed
            print("Fixture", seed, j.name, pos.label)
            break
        end
    end
    assert(sampleSeed)
end)

test("Both bonuses pay independently and failed conditions stay failed", function()
    local s,cfg = setup()
    for mask = 0, 3 do
        local w = draw(s, sampleSeed)
        local j = w.job
        assert(s.accept(w) and not s.accept(w))
        s.observe(w, j.site, mask % 2 == 1, mask >= 2, false)
        s.observe(w, j.site, false, false, false)
        local value, n = s.value(j)
        local expected = 2 - mask % 2 - math.floor(mask/2)
        assert(n == expected and value == j.fee + expected * j.reward)
        assert(s.takedown(w, j.site, j.uid))
        assert(w.pending==value-(if j.flags.clean then j.reward else 0) and w.jobs==1 and not w.job)
        assert((w.clean~=nil)==j.flags.clean and w.offerWorld==w.world+cfg.betweenJobs)
        leave(s,w,cfg,j.site)
        assert(w.pending == value and w.jobs == 1 and w.takes == 0 and not w.job)
        assert(not s.change(w, j.site, j.owner, j.uid) and w.pending == value)
    end
end)

test("The on-site clock starts on arrival, separate from transit or wanted status", function()
    local s = setup()
    local w = draw(s, 21)
    assert(s.accept(w))
    step(s, w, 600)
    local j = w.job
    s.observe(w, j.site, false, false, true)
    assert(j.flags.fast and not j.flags.cold)
    step(s, w, 91)
    s.observe(w, j.site, false, false, false)
    assert(not j.flags.fast and not j.flags.cold and j.flags.clean and j.flags.quiet)
end)

test("Direct and contracted exits leave empty turf, then grant equal ownership and income", function()
    -- Shorter pay interval tests that empty sites cannot accrue back pay.
    local s, cfg = setup({payEvery=20, vacancy=60})
    for _, paid in ipairs({false, true}) do
        local w = if paid then draw(s, sampleSeed) else s.new(sampleSeed)
        local old, uid = w.bases[siteIndex].owner, w.bases[siteIndex].head.uid
        if paid then assert(s.accept(w)) end
        local fee = if paid then s.value(w.job) else 0
        local immediate=if paid then fee-w.job.reward else 0
        assert(s.takedown(w,siteIndex,uid))
        assert(w.claim and w.pending==immediate and not s.takedown(w,siteIndex,uid))
        s.secure(w,siteIndex,600,cfg.exitRange-1)
        assert(w.claim and w.bases[siteIndex].owner==old and w.pending==immediate)
        leave(s,w,cfg,siteIndex)
        assert(not table.find(s.land(w,old),siteIndex) and #s.land(w,crew)==0)
        assert(w.pending==fee and w.takes==0 and s.valid(w))
        assert(not s.takedown(w,siteIndex,uid))
        step(s,w,cfg.vacancy-1)
        assert(#s.land(w,crew)==0 and w.pending==fee)
        step(s,w,1)
        local sites, rate = s.land(w,crew)
        assert(#sites == 1 and sites[1] == siteIndex and rate == pos.rate)
        assert(w.pending == fee and not w.claim and w.takes == 1)
        assert(not s.takedown(w,siteIndex,uid))
        step(s,w,cfg.payEvery * 0.5)
        assert(w.pending == fee)
        step(s,w,cfg.payEvery * 2.5)
        assert(w.pending == fee + rate * 3)
        assert(s.change(w,siteIndex,old,w.bases[siteIndex].head.uid))
        step(s,w,cfg.payEvery)
        assert(w.pending == fee + rate * 3)
    end
end)

test("A family without any territory cannot retaliate after a full sweep", function()
    for _,raids in ipairs({true,false}) do
        local s,cfg=setup({allowRaids=raids,safeTime=60})
        local w=s.new(sampleSeed)
        for i,b in ipairs(w.bases) do
            if catalog.sites[i].retired then continue end
            assert(s.takedown(w,i,b.head.uid))
            leave(s,w,cfg,i)
        end
        s.contest(w)
        s.offer(w,pos.x,pos.y)
        s.event(w,pos.x,pos.y,pos.z)
        assert(not w.job and not w.war and not w.event and #s.land(w,crew)==0)
        step(s,w,cfg.vacancy)
        step(s,w,cfg.safeTime-1)
        s.contest(w)
        assert(not w.war and #s.land(w,crew)==catalog.siteCount)
        step(s,w,1)
        s.contest(w)
        assert(not w.war)
        for _,id in ipairs(s.teams) do s.contest(w,id) end
        assert(not w.plan and not w.war and #s.land(w,crew)==catalog.siteCount)
    end
end)

test("Defeating the boss promotes a surviving captain and builds a grudge",function()
    local s,cfg=setup()
    local w=s.new(sampleSeed)
    local family=w.bases[siteIndex].owner
    local boss
    for _,i in ipairs(s.land(w,family)) do if s.rank(w,i)=="Boss" then boss=i end end
    assert(s.rank(w,siteIndex)=="Captain" and boss)
    local leader=w.bases[siteIndex].head
    local before=leader.grudge
    assert(s.takedown(w,boss,w.bases[boss].head.uid))
    leave(s,w,cfg,boss)
    assert(s.rank(w,siteIndex)=="Captain" and leader.rankAt)
    reach(s,w,leader.rankAt)
    assert(s.rank(w,siteIndex)=="Boss" and w.bases[siteIndex].head.uid==leader.uid)
    assert(w.bases[siteIndex].head.grudge>before and w.families[family].revenge==boss)
end)

test("Unaccepted work never earns a fee and unanswered offers have no deadline", function()
    local s, cfg = setup()
    local w = draw(s, sampleSeed)
    local prior=w.job
    step(s,w,20)
    assert(s.takedown(w,siteIndex,w.job.uid))
    leave(s,w,cfg,siteIndex)
    assert(w.jobs==0 and w.pending==0 and w.job and w.job.uid~=prior.uid and not w.job.active)
    assert(w.job.issued==prior.issued and w.job.note==prior.note and w.dogSent==1 and not w.offerWorld)
    local unanswered = draw(s, sampleSeed)
    local offer=unanswered.job
    step(s,unanswered,240)
    assert(unanswered.job==offer and not unanswered.offerWorld)
    s.update(unanswered,0,pos.x,pos.y,unanswered.world)
    unanswered=Mail.storage(unanswered) Mail.restore(unanswered) Mail.init(unanswered) s.resumeTarget(unanswered)
    s.update(unanswered,3600,pos.x,pos.y,unanswered.world+7*86400)
    assert(not unanswered.offerWorld and not unanswered.retired and unanswered.job.uid==offer.uid)
    assert(unanswered.dogSent==1 and not unanswered.job.active and s.accept(unanswered))
end)

test("Dying after payment forfeits a clean exit but never claws back earned pay", function()
    local s = setup()
    local w = draw(s, sampleSeed)
    local j, nextId = w.job, meetGuard(s,w,siteIndex).uid
    assert(s.accept(w) and s.takedown(w,siteIndex,j.uid))
    s.fail(w,siteIndex,"Retreated")
    local b = w.bases[siteIndex]
    assert(not w.job and not w.claim and not s.live(w,j) and w.pending==j.fee+j.reward)
    assert(not w.clean and w.jobs==1 and w.dogSent==2)
    assert(b.head.due and not b.next and s.roster(w,siteIndex,nextId))
    reach(s,w,b.head.due)
    assert(b.head.uid==nextId and #s.line(w,siteIndex)==0 and b.head.grudge>0)
    assert(not s.change(w,siteIndex,crew,j.uid))
    s.successor(w,siteIndex,j.uid)
    assert(b.head.uid==nextId)
end)

test("Rival changes quietly retarget unaccepted work and stale wars cannot pay", function()
    local s = setup()
    local revoked = false
    for seed = 1, 300 do
        local protected = draw(s,seed)
        assert(s.accept(protected))
        s.contest(protected)
        assert(not protected.war or protected.war.site~=protected.job.site)
        local w = draw(s,seed)
        local offer = w.job
        s.contest(w)
        if w.war and w.war.site == offer.site then
            assert(w.job and w.job.site~=offer.site and not w.job.active and w.dogSent==1 and not w.offerWorld)
            local war = w.war
            s.resolve(w,true)
            assert(not w.war and w.bases[war.site].owner==war.attacker and w.pending==0)
            assert(not s.live(w,offer))
            revoked = true
            break
        end
    end
    assert(revoked)
    local w = s.new(sampleSeed)
    s.contest(w)
    local war = w.war
    s.successor(w,war.site,war.uid)
    local newLeader = w.bases[war.site].head.uid
    s.resolve(w,true)
    assert(not w.war and w.bases[war.site].head.uid==newLeader and w.pending==0)
end)

local DAY,MORNING=86400,9*3600
local function clock(s,w,at,dt)
    s.update(w,dt or 0,pos.x,pos.y,at)
end
local function saved() return true end
local function deposit(s,w,expected)
    local tx=s.requestPayment(w,saved)
    assert(tx and tx.amount==expected and not s.requestPayment(w,saved) and s.valid(w))
    assert(s.payTime(w)=="Payment pending")
    local reply={id=tx.id,status="paid",amount=expected,before=0,after=expected}
    assert(s.paymentResult(w,reply)=="paid" and s.paymentResult(w,reply)=="ignored")
    assert(w.receipt.amount==expected and not w.transfer)
end
local function earning()
    local s,cfg = setup({bank=true})
    local w = draw(s,sampleSeed)
    clock(s,w,MORNING-1)
    assert(s.accept(w) and s.takedown(w,siteIndex,w.job.uid))
    leave(s,w,cfg,siteIndex)
    assert(w.pending>0 and w.payAt==MORNING and s.payTime(w)=="9 AM in 0h 01m")
    assert(s.payable(w)==0 and not s.requestPayment(w,saved))
    clock(s,w,MORNING)
    assert(s.payable(w)==w.pending and s.payTime(w)=="Due now")
    return s, w, w.pending
end

test("A refused save restores the due payday and permits a safe retry",function()
    local s,w,due=earning()
    local attempted=false
    assert(not s.requestPayment(w,function()
        assert(w.transfer.amount==due and w.payAt==MORNING+DAY)
        attempted=true
        return false
    end))
    assert(attempted and w.pending==due and not w.transfer and w.banked==0)
    assert(w.payAt==MORNING and s.payable(w)==due)
    deposit(s,w,due)
    assert(w.pending==0 and w.banked==due and w.payAt==MORNING+DAY)
end)
test("Rejections, unavailable bank and full account keep earnings queued",function()
    local s,w,due=earning()
    for index,state in ipairs({"full","rejected","unavailable"}) do
        local q=s.requestPayment(w,saved)
        assert(q and q.id==index and q.amount==due)
        assert(not s.requestPayment(w,saved))
        assert(s.paymentResult(w,{id=q.id,status=state,amount=0})==state)
        assert(not w.transfer and w.pending==due and w.banked==0 and not w.receipt)
        assert(w.payAt==MORNING+index*DAY and not s.requestPayment(w,saved))
        clock(s,w,w.payAt)
    end
    deposit(s,w,due)
    assert(w.banked==due and w.pending==0)
end)
test("Interrupted submissions settle once across reloads, later income and duplicate replies",function()
    for _,r in ipairs({{status="uncertain"},{status="paid",before=10,after=11,amount=500},
            {status="rejected",amount=0,before=25,after=26},{status="uncertain",before=1999999}}) do
        local s,w,due=earning()
        local q=s.requestPayment(w,saved)
        assert(s.paymentResult(w,{id=q.id+1,status="paid",before=0,after=due,amount=due})=="ignored")
        assert(w.transfer and w.pending==due)
        r.id=q.id
        assert(s.paymentResult(w,r)=="sent" and s.review==nil)
        s.finishPayment(w)
        assert(not w.transfer and w.pending==0 and w.banked==due and not w.receipt)
        w=Mail.storage(w) Mail.restore(w)
        assert(s.valid(w) and not w.transfer and w.pending==0 and w.banked==due)
        local duplicate={id=q.id,status="paid",amount=due,before=0,after=due}
        assert(s.paymentResult(w,duplicate)=="ignored" and not s.requestPayment(w,saved))
        w.pending=83
        clock(s,w,MORNING+DAY)
        local later=assert(s.requestPayment(w,saved))
        assert(later.id>q.id and later.amount==83 and s.paymentResult(w,duplicate)=="ignored")
        assert(s.paymentResult(w,{id=later.id,status="paid",amount=83,before=100,after=183})=="paid")
        assert(w.pending==0 and w.banked==due+83 and w.receipt.amount==83)
    end
end)
test("Partial deposit at the cap and later refill are credited exactly once",function()
    local s,w,due=earning()
    local q=s.requestPayment(w,saved)
    local first={id=q.id,status="paid",before=1999950,after=2000000,amount=50}
    assert(s.paymentResult(w,first)=="paid" and w.receipt.amount==50 and w.pending==due-50)
    assert(w.banked==50 and not s.requestPayment(w,saved))
    clock(s,w,MORNING+DAY)
    local rest=s.requestPayment(w,saved)
    assert(rest.id>q.id and rest.amount==due-50)
    assert(s.paymentResult(w,first)=="ignored")
    assert(s.paymentResult(w,{id=rest.id,status="paid",before=100,after=100+rest.amount,amount=rest.amount})=="paid")
    assert(w.banked==due and w.pending==0 and not s.requestPayment(w,saved))
end)
test("A batch above the bank limit carries the remainder into the following morning",function()
    local s,w=earning()
    w.pending=2000100
    deposit(s,w,2000000)
    assert(w.pending==100 and not s.requestPayment(w,saved))
    clock(s,w,MORNING+DAY)
    deposit(s,w,100)
    assert(w.pending==0 and w.banked==2000100)
end)
test("An unavailable game clock cannot turn active time into a payday",function()
    local s=setup()
    local w=s.new(sampleSeed)
    w.pending=75
    clock(s,w,false,DAY)
    assert(not w.payAt and s.payTime(w)=="9 AM" and not s.requestPayment(w,saved))
    clock(s,w,MORNING-1)
    clock(s,w,false,DAY)
    assert(w.payAt==MORNING and s.payable(w)==0 and not s.requestPayment(w,saved))
    clock(s,w,MORNING)
    deposit(s,w,75)
end)
test("An empty payday rolls over and a multi-day sleep posts only one batch",function()
    local s=setup()
    local w=s.new(sampleSeed)
    clock(s,w,MORNING-1)
    clock(s,w,MORNING)
    assert(w.payAt==MORNING+DAY and s.payTime(w)=="9 AM in 24h 00m")
    w.pending=95
    assert(not s.requestPayment(w,saved))
    local wake=MORNING+4*DAY+3600
    clock(s,w,wake)
    assert(w.payAt==MORNING+DAY and s.payable(w)==95)
    deposit(s,w,95)
    assert(w.payAt==MORNING+5*DAY and w.banked==95 and w.pending==0)
    w.pending=35
    clock(s,w,wake)
    assert(not s.requestPayment(w,saved) and w.requestNo==1)
    clock(s,w,MORNING+5*DAY)
    deposit(s,w,35)
    assert(w.banked==130 and w.requestNo==2)
end)
test("Loading an older calendar cannot pay twice on the same morning",function()
    local s,w,due=earning()
    deposit(s,w,due)
    w.pending=30
    w=Mail.storage(w) Mail.restore(w) Mail.init(w)
    clock(s,w,MORNING-3600)
    clock(s,w,MORNING)
    assert(w.payAt==MORNING+DAY and not s.requestPayment(w,saved))
    clock(s,w,MORNING+DAY-1)
    assert(s.payable(w)==0 and w.pending==30 and w.banked==due)
    clock(s,w,MORNING+DAY)
    deposit(s,w,30)
    assert(w.banked==due+30 and w.pending==0)
end)
test("Loading a much older world cannot leave a months-long countdown",function()
    local s=setup()
    local w=s.new(sampleSeed)
    w.lastCalendar=MORNING+112*DAY
    w.pending=80
    clock(s,w,MORNING-60)
    assert(w.payAt==MORNING and s.payTime(w)=="9 AM in 0h 01m")
    clock(s,w,MORNING+60*DAY)
    deposit(s,w,80)
    w.pending=40
    clock(s,w,MORNING-1)
    assert(w.payAt==MORNING and s.payable(w)==0)
    clock(s,w,MORNING)
    deposit(s,w,40)
    assert(w.banked==120 and w.pending==0)
end)
test("Legacy John Dog holds migrate once without adding their amounts a second time",function()
    local s=setup()
    local w=s.new(sampleSeed)
    w.pending=725
    w.lastCalendar=MORNING-30
    w.johnCredits={{amount=400,at=3},{amount=275,at=8}}
    assert(s.valid(w))
    w=Mail.storage(w) Mail.restore(w) Mail.init(w)
    clock(s,w,MORNING+1)
    assert(w.payAt==MORNING and not w.johnCredits and w.pending==725 and s.valid(w))
    w=Mail.storage(w) Mail.restore(w) Mail.init(w)
    clock(s,w,MORNING+2)
    deposit(s,w,725)
    assert(w.banked==725 and w.pending==0 and w.payAt==MORNING+DAY)
end)
test("Weed Grow receipt uses only the payment delta, no partial account figure",function()
    local s,w=earning()
    w.pending=1150
    local q=s.requestPayment(w,saved)
    local r={id=q.id,status="paid",amount=q.amount,before=1969532,after=1970682}
    assert(s.paymentResult(w,r)=="paid" and s.paymentResult(w,r)=="ignored")
    assert(w.receipt.amount==1150 and not w.transfer and w.pending==0)
    assert(not w.feed[1].text:find("70682") and not w.feed[1].text:find("Balance"))
end)
test("Fast-forward campaign keeps ownership, funds, history and save size bounded", function()
    local s,cfg=setup({vacancy=40, wars=true, allowRaids=true, safeTime=12, warGap=15, warWindow=17,
        firstWar=2, firstText=2, payEvery=60, betweenJobs=20})
    local w=s.new(5678)
    local peak, wars, events, replaced = 0,0,0,0
    local function nodes(v, depth)
        assert(depth<=8)
        if type(v)~="table" then
            if type(v)=="string" then assert(#v<=16384) end
            return 1
        end
        local total=1
        for _,child in pairs(v) do total+=nodes(child,depth+1) end
        return total
    end
    for k=1,12000 do
        local a=w.war
        step(s,w,10)
        if a and a~=w.war then
            wars+=1
            if w.bases[a.site].owner==a.attacker then replaced+=1 end
        end
        if w.job and not w.job.active then
            if k%3==0 then s.pass(w) else s.accept(w) end
        end
        if w.job and w.job.active then
            local j=w.job
            s.observe(w,j.site,k%2==0,k%4==0,k%3==0)
            if k%5==0 then
                s.fail(w,j.site,"Lost")
            else
                assert(s.takedown(w,j.site,j.uid))
                leave(s,w,cfg,j.site)
            end
        end
        if not w.event and k%9==0 then
            s.event(w,pos.x,pos.y,pos.z)
            if w.event then events+=1 end
        end
        assert(s.valid(w) and w.rep<=25 and #w.feed<=22 and w.pending>=0)
        local leaders = {}
        for _,b in ipairs(w.bases) do
            assert(not leaders[b.head.uid] and not b.next and b.head.grudge<=5)
            leaders[b.head.uid]=true
        end
        for _,f in pairs(w.families) do assert(f.funds>=0 and f.funds<=25000 and f.heat>=0 and f.heat<=10) end
        peak=math.max(peak,nodes(w,0))
    end
    assert(peak<1024 and wars>0 and replaced>0 and w.jobs>0 and events>0)
    print("Campaign seconds",w.t,"jobs",w.jobs,"disputes",wars,"rival wins",replaced,"encounters",events,"peak save nodes",peak)
end)
test("The calendar, including sleep, controls a full-day vacancy independently of income",function()
    local s,cfg=setup({vacancy=86400})
    local w=s.new(72)
    s.update(w,0,pos.x,pos.y,1000)
    assert(s.takedown(w,siteIndex,w.bases[siteIndex].head.uid))
    s.secure(w,siteIndex,0,cfg.exitRange)
    s.update(w,200,pos.x,pos.y,1000)
    assert(w.world==0 and w.bases[siteIndex].owner=="Vacant")
    s.update(w,2,pos.x,pos.y,87399)
    assert(w.bases[siteIndex].owner=="Vacant" and w.pending==0)
    s.update(w,1,pos.x,pos.y,87400)
    assert(w.bases[siteIndex].owner==crew and w.pending==0)
end)

test("A full-day skip advances crew arrival and one offer while raids and income wait for active time",function()
    local s,cfg=setup({wars=true})
    local w=draw(s,sampleSeed)
    s.update(w,.125,pos.x,pos.y,20000)
    s.pass(w)
    local b=w.bases[siteIndex]
    assert(s.takedown(w,siteIndex,b.head.uid))
    leave(s,w,cfg,siteIndex)
    local i=s.land(w,"M7")[1]
    w.war={site=i,uid=w.bases[i].head.uid,attacker="S4S",ends=w.t+180,defeated=0,lost=0}
    local war=w.war
    local before=w.families.M7.funds
    local sent=w.dogSent
    s.update(w,.125,pos.x,pos.y,106400)
    assert(w.bases[siteIndex].owner==crew and w.takes==1 and w.pending==0)
    assert(w.job and not w.job.active and w.dogSent==sent)
    assert(w.war==war and war.ends-w.t>179 and w.families.M7.funds==before)
    local offer=w.job
    s.update(w,.125,pos.x,pos.y,192800)
    assert(w.job==offer and w.war==war and w.pending==0 and w.takes==1)
end)
test("The crew can win or lose unattended and intervention shifts outcomes",function()
    local s=setup()
    local function fight(seed, losses)
        local w=s.new(seed)
        assert(s.change(w,siteIndex,crew,w.bases[siteIndex].head.uid,"Dispute"))
        w.war={site=siteIndex,uid=w.bases[siteIndex].head.uid,attacker="M7",ends=50,defeated=losses,lost=0}
        s.resolve(w,nil)
        return w.bases[siteIndex].owner==crew and 1 or 0
    end
    local held,helped=0,0
    for k=1,200 do held+=fight(k,0) helped+=fight(k,2) end
    assert(held>0 and held<200 and helped>held)
    print("Defenses held out of 200",held,"with two raiders down",helped)
end)
test("Injured rivals can reappear at a meeting, then lie low",function()
    local s=setup()
    local w=s.new(645)
    local b=w.bases[siteIndex]
    local id=b.head.uid
    s.remember(w,siteIndex,id,"look")
    w.t+=100
    s.event(w,10,12,4,b.owner,"look",true)
    assert(w.event.kind=="Meeting" and w.event.name==b.head.name)
    assert(b.head.metAt==w.t and w.event.person==id and b.head.grudge==1)
    w.event=nil
    w.t+=1
    s.event(w,10,12,4,b.owner,"look",false)
    assert(w.event.kind~="Survivor" and b.head.metAt<w.t)
end)
test("Only a confirmed visit spends the rival, notice and clash cooldowns",function()
    local s,cfg=setup({clashChance=100,clashLine=100})
    local w=s.new(645)
    local b=w.bases[siteIndex]
    s.remember(w,siteIndex,b.head.uid,"look")
    w.t+=100
    local seq,due=w.seq,w.encounterAt
    local lost=s.event(w,10,12,4,nil,nil,true,true,false,true)
    assert(w.event.kind=="Meeting" and not b.head.metAt and seq==w.seq and due==w.encounterAt)
    w.event=nil
    local start=s.event(w,10,12,4,nil,nil,true,true,false,true)
    lost()
    assert(not b.head.metAt and seq==w.seq and due==w.encounterAt)
    w.t+=2 start() start()
    assert(b.head.metAt==w.t and seq+1==w.seq and w.encounterAt>w.t+cfg.eventGap)
    w.event=nil
    local clash=s.event(w,10,12,4,nil,nil,false,true,false,true)
    assert(w.event.kind=="Skirmish" and not w.nextClash)
    w.t+=2 clash()
    assert(w.nextClash==w.t+cfg.clashGap)
end)
test("Random street encounters run at a quarter of the previous cadence and preserve tension in fights",function()
    local s,cfg=setup()
    local w=s.new(1948)
    assert(w.encounterAt==4*120)
    for _=1,480 do s.update(w,1,0,0,false,false,false) end
    assert(w.tension>=w.fire and w.t>=w.encounterAt)
    local held=w.tension
    for _=1,45 do s.update(w,1,0,0,false,true,false) end
    assert(w.tension==held)
    local pending=s.event(w,10,12,4,nil,nil,false,true,false,true)
    w.event=nil pending()
    assert(w.tension==held and w.encounterAt==480)
    s.event(w,10,12,4,nil,nil,false,true)
    local gap=w.encounterAt-w.t
    assert(w.tension==cfg.afterEvent and gap==4*(200+w.event.delay) and gap>=804 and gap<=1080)
    for _=1,1080 do s.update(w,1,0,0,false,false,false) end
    assert(not w.event and w.tension>=w.fire and w.t>=w.encounterAt)
end)
test("A distant war allows the remaining free gang to visit, a local battle does not",function()
    local s=setup()
    local w=s.new(113)
    for i,b in ipairs(w.bases) do if i>2 and not catalog.sites[i].retired then b.owner=crew end end
    local p=catalog.sites[1]
    w.war={site=1,ends=120}
    w.tension=96
    s.event(w,p.x,p.y,p.z,nil,nil,false,true)
    assert(not w.event and w.tension==96)
    s.event(w,p.x+1000,p.y,p.z,nil,nil,false,true)
    assert(w.event and w.event.site==2 and w.event.owner~=crew)
    w.event=nil w.bases[2].head.due=10 w.tension=91
    s.event(w,p.x+1000,p.y,p.z,nil,nil,false,true)
    assert(not w.event and w.tension==91)
end)
test("38 active pins and a stable reserved slot for Backroom",function()
    local s=setup()
    local w=s.new(1)
    local keys={}
    assert(#w.bases==39)
    for i,site in ipairs(catalog.sites) do
        if site.retired then
            assert(i==14 and w.bases[i].owner=="Vacant")
            assert(not s.takedown(w,i,w.bases[i].head.uid))
            continue
        end
        local key=site.x..","..site.y
        assert(not keys[key] and site.label~="Illegal Goods Store" and site.label~="Docks")
        keys[key]=true
        assert(#catalog.groups[site.owner].models>=3 and w.bases[i].owner==site.owner)
        assert(s.takedown(w,i,w.bases[i].head.uid))
        assert(s.secure(w,i,1,300))
    end
    step(s,w,86400)
    assert(#s.land(w,crew)==38 and w.bases[14].owner=="Vacant")
end)
-- Generate genuine old-format sites and letters without changing the live catalog.
do
    local retired=14
    local function beforeRetirement()
        local current,cfg=setup()
        local old=table.clone(catalog)
        old.sites=table.clone(catalog.sites)
        old.sites[retired]=table.clone(catalog.sites[retired])
        old.sites[retired].retired=nil
        old.siteCount=#old.sites
        local prior=campaign(old,cfg)
        return current,prior,prior.new(764)
    end
    local function reload(s,w)
        local value=Mail.storage(w)
        Mail.restore(value)
        assert(s.valid(value))
        s.retireSites(value)
        s.updateNames(value)
        Mail.init(value)
        s.resumeTarget(value)
        assert(s.valid(value) and #value.bases==39)
        assert(value.bases[retired].owner=="Vacant" and value.bases[retired].vacantUntil==0)
        return value
    end
    local function oldOffer(s,w)
        w.options={discovered=true}
        s.discover(w,retired)
        s.offer(w,0,0)
        assert(w.job and w.job.site==retired)
        return table.clone(w.job)
    end
    test("Backroom retirement keeps later names and IDs, archive indices and living Rivals across reloads",function()
        local s,old,w=beforeRetirement()
        local fresh=s.new(764)
        local rival=w.bases[retired].head
        rival.tier=2 rival.hurtAt=17
        w.t=50 w.pending=120 w.banked=3000
        w.seenSites=",13,14,15,39,"
        w.families.S4S.revenge=retired
        w.locals={{site=retired,uid=60},{site=39,uid=61}}
        w.event={site=retired} w.plan={site=retired,at=200}
        w.war={site=retired,attacker="S4S",ends=60}
        old.city.track(w,retired)
        local page=w.sites2
        for _=1,2 do
            w=reload(s,w)
            assert(w.serial==fresh.serial and w.rng==fresh.rng and w.pending==120 and w.banked==3000)
            assert(w.seenSites==",13,15,39," and w.families.S4S.revenge==0)
            assert(#w.locals==1 and w.locals[1].site==39)
            assert(not w.war and not w.plan and not w.event and w.sites2==page)
            assert(#s.city.timeline(w,retired)==0 and not s.city.atlas(w).owners[retired])
            assert(#w.displaced==1 and w.displaced[1].uid==rival.uid and w.displaced[1].name==rival.name)
            assert(w.displaced[1].tier==2 and w.displaced[1].hurtAt==17)
            for i,b in ipairs(w.bases) do
                assert(b.head.name==fresh.bases[i].head.name and b.head.uid==fresh.bases[i].head.uid)
            end
        end
    end)
    test("Retiring an owned HQ returns the assigned manager to reserve exactly once",function()
        local s,old,w=beforeRetirement()
        assert(old.change(w,retired,crew,w.bases[retired].head.uid,"Dispute"))
        local person=old.identity(w,crew)
        person.name="Maya Ruiz" person.originCrew="Civilian" person.trust=4
        w.crew={person}
        assert(old.crew.assign(w,person.uid,retired) and old.crew.home(w,retired))
        local ledger=w.turf
        assert(w.hq==retired and not next(w.crew) and ledger)
        for _=1,2 do
            w=reload(s,w)
            local p,i=s.crew.find(w,person.uid)
            assert(not w.hq and p.name==person.name and p.trust==4 and i==0 and #w.crew==1)
            assert(#s.land(w,crew)==0 and not s.crew.home(w,retired) and not s.crew.assign(w,person.uid,retired))
            assert(w.turf==ledger and s.city.atlas(w).total==1)
        end
        step(s,w,86400)
        assert(not w.hq and w.takes==0 and w.pending==0 and w.bases[retired].owner=="Vacant")
    end)
    test("Backroom letters redirect once with the same chapter, pay and acceptance state",function()
        for _,active in ipairs({true,false}) do
            for _,blocked in ipairs({false,true}) do
                local s,old,w=beforeRetirement()
                local j=oldOffer(old,w)
                if active then assert(old.accept(w)) end
                if not blocked then old.discover(w,39) end
                w=reload(s,w)
                if blocked then
                    assert(not w.job and w.retired.status=="Pending" and not w.retired.site)
                    assert(w.retired.active==active and w.dogSent==1)
                    w=reload(s,w)
                    step(s,w,31)
                    assert(not w.job and w.retired and not w.offerWorld)
                    s.discover(w,39)
                    step(s,w,3)
                end
                local rng=w.rng
                for _=1,2 do
                    local r=assert(w.job)
                    assert(r.site==39 and r.uid==w.bases[39].head.uid and r.name==w.bases[39].head.name and s.live(w,r))
                    assert(r.chapter==j.chapter and r.active==active and r.note==j.note and not w.retired)
                    assert(r.fee==j.fee and r.reward==j.reward and table.concat(r.bonuses)==table.concat(j.bonuses))
                    assert(w.dogSent==1 and Mail.rows(w)==1 and w.rng==rng and w.pending==0 and w.jobs==0)
                    w=reload(s,w)
                end
            end
        end
    end)
    test("A passed Backroom offer waits out its original cooldown before redirection",function()
        local s,old,w=beforeRetirement()
        local j=oldOffer(old,w)
        old.pass(w) old.discover(w,39)
        local due=w.offerWorld
        w=reload(s,reload(s,w))
        step(s,w,due-1)
        assert(not w.job and w.offerWorld==due and w.retired.status=="Passed" and not w.retired.site)
        step(s,w,1)
        assert(w.job.site==39 and w.job.chapter==j.chapter and w.job.fee==j.fee and not w.job.active)
        assert(w.dogSent==1 and not w.retired)
    end)
    test("A confirmed Backroom claim pays once, keeps the receipt and never grants the property",function()
        for _,settled in ipairs({false,true}) do
            local s,old,w=beforeRetirement()
            local j=oldOffer(old,w)
            assert(old.accept(w))
            if settled then assert(old.takedown(w,retired,j.uid) and w.clean)
            else w.claim={site=retired,uid=j.uid} end
            local value=old.value(j)
            for _=1,2 do
                w=reload(s,w)
                assert(not w.job and not w.clean and not w.claim and w.takes==0)
                assert(w.jobs==1 and w.dogSent==2 and w.pending==value and w.rep==2)
                local i,fee,_,_,name=Mail.details(w,j.chapter)
                assert(i==retired and name==j.name and tonumber(fee)==value)
            end
        end
    end)
end
test("Ordinary street events vary in size, activity, route, and duration",function()
    local s=setup()
    local sizes,kinds,stops,stays={},{},{},{}
    for seed=1,500 do
        local w=s.new(seed)
        w.tension=60
        local plan=s.outing(w)
        s.event(w,10,15,5,nil,nil,false,true)
        local e=assert(w.event)
        assert(e.party>=1 and e.party<=6)
        sizes[e.party]=true
        kinds[e.kind]=true
        stops[math.floor(plan.ax)]=true
        stays[plan.stay]=true
    end
    local function sizeOf(set)
        local n=0
        for _ in pairs(set) do n+=1 end
        return n
    end
    assert(sizeOf(sizes)==6 and sizeOf(kinds)>=5 and sizeOf(stops)>30 and sizeOf(stays)>20)
    print("500 samples",sizeOf(sizes),"sizes",sizeOf(kinds),"event kinds",sizeOf(stays),"durations")
end)
test("All named officers have one branch and ranks change with ownership",function()
    local s=setup()
    local w=s.new(645)
    local seen,leaders={},{}
    assert(w.serial==#catalog.sites)
    for _,id in ipairs(s.teams) do
        for k,i in ipairs(s.command(w,id)) do
            local b=w.bases[i]
            assert(b.owner==id and not seen[i] and not b.next and not leaders[b.head.uid])
            leaders[b.head.uid]=true
            seen[i]=true
            assert(s.rank(w,i)==(if k==1 then "Boss" elseif k==2 then "Captain" elseif k<=2+s.lieutenants(#s.command(w,id)) then "Lieutenant" else "Enforcer"))
        end
    end
    for i,site in ipairs(catalog.sites) do assert((seen[i]==true)==not site.retired) end
    local old=s.command(w,"S4S")
    assert(s.change(w,old[1],crew,w.bases[old[1]].head.uid,"Dispute"))
    assert(s.command(w,crew)[1]==old[1] and s.rank(w,old[1])=="Foreman")
    assert(s.rank(w,old[2])=="Captain")
    reach(s,w,w.bases[old[2]].head.rankAt)
    assert(s.command(w,"S4S")[1]==old[2] and s.rank(w,old[2])=="Boss")
end)
test("A 12-site faction has three lieutenants and promotes its senior enforcer on a loss",function()
    local s=setup()
    local w=s.new(45)
    local posts=s.command(w,"Independent")
    assert(#posts==12)
    for k,i in ipairs(posts) do
        assert(s.rank(w,i)==(if k==1 then "Boss" elseif k==2 then "Captain" elseif k<=5 then "Lieutenant" else "Enforcer"))
    end
    local promoted=w.bases[posts[6]].head.uid
    assert(s.change(w,posts[3],crew,w.bases[posts[3]].head.uid,"Dispute"))
    assert(s.rank(w,posts[6])=="Enforcer")
    reach(s,w,w.bases[posts[6]].head.rankAt)
    assert(s.rank(w,posts[6])=="Lieutenant" and w.bases[posts[6]].head.uid==promoted)
end)
test("Known members take command directly at successive vacancies with no extra post",function()
    local s=setup()
    local w=s.new(645)
    w.news={}
    local b=w.bases[3]
    local uid=w.serial
    for i,branch in ipairs(w.bases) do
        assert(not branch.soldiers and not branch.next and not branch.vets and #s.line(w,i)==0 and uid==w.serial)
    end
    local line={meetGuard(s,w,3),meetGuard(s,w,3)}
    s.remember(w,3,line[1].uid,"look")
    local serial=w.serial
    s.successor(w,3,b.head.uid)
    assert(b.head.due and #s.line(w,3)==2 and w.serial==serial)
    reach(s,w,b.head.due)
    assert(b.head.uid==line[1].uid and b.head.name==line[1].name and b.head.hurtAt and b.head.grudge>=2)
    assert(#s.line(w,3)==1 and s.line(w,3)[1].uid==line[2].uid and not b.next)
    s.successor(w,3,b.head.uid)
    reach(s,w,b.head.due)
    assert(b.head.uid==line[2].uid and b.head.name==line[2].name and not s.roster(w,3,line[1].uid))
    assert(w.serial==serial and #s.line(w,3)==0 and not b.next)
    assert(#w.news==5 and w.news[1].who=="Succession")
    for k=1,120 do s.news(w,"Test",tostring(k)) end
    assert(#w.news==100 and w.news[100].text=="21" and #w.feed==3)
end)
test("Crew defense clocks use distance at attack time and stay fixed on the drive",function()
    local s,cfg=setup({wars=true})
    local function own(seed)
        local w=s.new(seed)
        w.offerAt=99999
        assert(s.change(w,siteIndex,crew,w.bases[siteIndex].head.uid,"Dispute"))
        w.warAt=cfg.safeTime
        return w
    end
    for _,check in ipairs({{0,300},{4000,360},{8000,420},{13000,420}}) do
        local w=own(14)
        w.plan={site=siteIndex,uid=w.bases[siteIndex].head.uid,attacker="M7",at=7200}
        s.update(w,0,pos.x,pos.y,7199)
        assert(w.plan and not w.war)
        s.update(w,1,pos.x,pos.y+check[1],7200)
        local due=w.t+check[2]
        assert(w.war.ends==due)
        s.update(w,check[2]-1,pos.x+500,pos.y,7500)
        assert(w.war.ends==due)
        s.update(w,1,pos.x,pos.y,7501,false,false,true)
        assert(w.war.ends==due,"arrival on the deadline must count")
    end
    for seed=1,300 do
        local w=own(seed)
        s.update(w,cfg.safeTime,pos.x+3000,pos.y+4000)
        if w.war and w.war.site==siteIndex then
            assert(w.war.ends-w.t==375)
            return
        end
        assert(not w.war or w.war.ends-w.t==cfg.warWindow)
    end
    error("No spontaneous crew defense sampled")
end)

test("Only an untouched crew defeat raises the default capture threshold to 65",function()
    local function result(seed,fields,rate,ai)
        local s=setup({raidCapture=rate or 50})
        local w=s.new(133)
        if not ai then assert(s.change(w,siteIndex,crew,w.bases[siteIndex].head.uid,"Dispute")) end
        w.war={site=siteIndex,uid=w.bases[siteIndex].head.uid,attacker="M7",lost=0,defeated=0}
        for k,v in pairs(fields or {}) do w.war[k]=v end
        -- After the scheduling draw, these seeds roll <=5 to win the battle.
        w.rng=seed
        return s.resolve(w,nil)
    end
    assert(result(2602)=="taken")  -- capture roll 65
    assert(result(2393)=="repelled") -- 66
    assert(result(574,nil,nil,true)=="taken") -- 50
    assert(result(3333,nil,nil,true)=="repelled") -- 51
    for _,visited in ipairs({{involved=true},{lost=1},{defeated=1},{wave=8},{extended=true},{absent=false}}) do
        assert(result(3333,visited)=="repelled")
    end
    assert(result(992,nil,0)=="repelled") -- 1
    assert(result(2062,nil,100)=="taken") -- 100
    assert(result(2062,{leaderDown=true},0)=="taken")
end)

test("Only unattended victories roll for territory, with the leader still alive",function()
    local s=setup({raidCapture=0})
    local outcomes={}
    for seed=1,100 do
        local w=s.new(seed)
        local b=w.bases[3]
        local function start()
            w.war={site=3,uid=b.head.uid,attacker="M7",ends=50,defeated=0,lost=0}
        end
        start()
        local result=s.resolve(w,nil)
        outcomes[result]=true
        if result=="repelled" then
            assert(w.bases[3]==b and w.families.S4S.supply==59 and w.families.S4S.men==16)
            assert(w.feed[1].text:find("kept",1,true))
        end
        start()
        assert(s.resolve(w,true)=="taken" and w.bases[3].owner=="M7")
    end
    assert(outcomes.held and outcomes.repelled and not outcomes.taken)
end)
test("Existing San4San contracts survive the name update",function()
    local s=setup()
    local w=draw(s,sampleSeed)
    w.rosterVersion=nil
    local b=w.bases[siteIndex]
    b.head.name="Test Officer" w.job.name=b.head.name
    local unseen=w.bases[s.command(w,b.owner)[1]].head
    assert(unseen~=b.head)
    unseen.name="Unseen"
    s.updateNames(w)
    assert(b.head.name=="Test Officer" and unseen.name~="Unseen" and s.live(w,w.job))
    assert(catalog.groups.S4S.label=="San4San" and catalog.sites[12].label=="Sound4Sound Studio")
end)
test("Family labels are never personal names, including older survivor records",function()
    local s=setup()
    local w=s.new(228)
    local b=w.bases[siteIndex]
    local a,c=s.identity(w,"S4S"),s.identity(w,"S4S")
    local x,y=a.name,c.name
    local id,other=a.uid,c.uid
    a.name="San4San" c.name="SAN4SAN" a.grudge=4 c.tier=2
    b.vets={a,c}
    w.links={{uid=id,name="San4San"}}
    b.head.name="Mila Kolt"
    w.crewName="Mila Kolt"
    local serial,rng=w.serial,w.rng
    s.updateNames(w) s.updateNames(w)
    assert(a.uid==id and c.uid==other and a.name==x and c.name==y and x~=y)
    assert(w.links[1].name==x and a.grudge==4 and c.tier==2)
    assert(b.head.name=="Mila Kolt" and w.crewName=="Mila Kolt")
    assert(serial==w.serial and rng==w.rng)
    for _,owner in ipairs(catalog.rivals) do
        assert(s.personalName(id,catalog.groups[owner].label)==s.identity(w,owner,id).name)
    end
    local site=s.land(w,"Kolt")[1]
    local p=s.identity(w,"Kolt")
    local expected=p.name.." of Kolt & Associates survived."
    p.name="Kolt & Associates"
    s.contact(w,site,p)
    s.remember(w,site,p.uid,catalog.groups.Kolt.models[3],nil,true)
    assert(w.feed[1].text==expected,w.feed[1].text)
end)
test("Completing a job does not force the next target into a public sighting",function()
    local s=setup({sightingChance=35})
    local public=0
    for seed=1,64 do
        local w=s.new(seed*953)
        w.jobs=1
        s.offer(w,pos.x,pos.y)
        assert(w.job)
        if w.job.outing then public+=1 end
    end
    assert(public>0 and public<32)
end)
test("The same target in public pays once and leaves the operation for a veteran to run",function()
    local s=setup({sightingChance=100})
    local w=draw(s,sampleSeed)
    local j=w.job
    assert(j.outing and s.accept(w))
    local b=w.bases[j.site]
    local guard=meetGuard(s,w,j.site)
    s.sighting(w,1,2,3)
    local e=w.event
    assert(e and e.person==j.uid and e.name==j.name)
    s.observe(w,j.site,false,true,false)
    local expected=s.value(j)
    assert(s.streetPayment(w,e) and not s.streetPayment(w,e))
    assert(w.pending==expected and w.jobs==1 and not w.claim and not w.job and not w.event)
    assert(b.head.due and s.roster(w,j.site,guard.uid)==guard and not s.roster(w,j.site,b.head.uid))
    reach(s,w,b.head.due)
    assert(b.owner==j.owner and b.head.uid==guard.uid and not b.vacantUntil and w.takes==0)
    assert(not b.next and #s.line(w,j.site)==0)
end)
test("John Dog acknowledges actual terms, with no fee for a failed job", function()
    for n=0,2 do
        local s,cfg=setup()
        local w=draw(s,sampleSeed)
        local j=w.job
        assert(s.accept(w))
        for k,id in ipairs(j.bonuses) do j.flags[id]=k<=n end
        local expected=s.value(j)
        assert(s.takedown(w,j.site,j.uid))
        assert(w.feed[1].who=="John Dog" and w.feed[1].text==w.reply.text)
        leave(s,w,cfg,j.site)
        assert(w.reply.count==n and w.reply.amount==expected and w.pending==expected)
        w.news={}
        w.world=w.offerWorld
        s.offer(w,pos.x,pos.y)
        assert(#w.news==1 and w.news[1].who=="Contracts" and not w.reply)
        assert(w.job.note==Mail.preview(w.job.chapter*2-1))
        s.accept(w)
        s.fail(w,w.job.site,"Contract closed.")
        assert(not w.reply and w.pending==expected and w.jobs==1)
    end
end)
test("Fear gates replies per rival and topic, with a ten-point retry and no free reroll",function()
    local s=setup({wars=true})
    local w=s.new(645)
    local person=s.identity(w,"S4S")
    local r={}
    person.trait="Loyal"
    local seed=w.rng
    assert(not s.question(w,person,"S4S","Officer","orders",45,r))
    local answers,due=s.answers(r)
    assert(answers[1]==55 and answers[2]==0 and due==2.5)
    local saved=table.clone(r)
    local function blocked(topic,score,reason)
        local intel,answer,rng=saved.intel,saved.answer,w.rng
        local odds,why=s.questionChance(w,person,"S4S","Officer",topic,score,saved)
        assert(odds==0 and why==reason and w.rng==rng and saved.intel==intel and saved.answer==answer)
    end
    blocked("boss",100,"wait")
    assert(not s.question(w,person,"S4S","Officer","boss",100,saved))
    assert(w.rng==seed)
    w.t=3
    blocked("orders",54,"repeatAsk")
    blocked("orders",55,"fear")
    assert(not s.question(w,person,"S4S","Officer","orders",54,saved))
    assert(w.rng==seed and not w.plan and r.intel==saved.intel)
    w.rng=100
    assert(s.question(w,person,"S4S","Officer","boss",100,saved))
    assert(not w.plan and s.answers(saved)[2]==-1)
    w.t=6 w.rng=100
    blocked("boss",100,"told")
    assert(s.question(w,person,"S4S","Officer","orders",100,saved))
    assert(s.answers(saved)[1]==-1 and w.plan)
end)
test("Intel previews leave the next roll untouched and match all 100 outcomes for both topics",function()
    local s=setup({wars=true})
    local w=s.new(645)
    local p=s.identity(w,"S4S")
    p.trait="Resourceful"
    local function chances(role,fear,topic)
        topic=topic or "boss"
        local count=0
        local odds,why=s.questionChance(w,p,"S4S",role,topic,fear,{})
        assert(why==(if fear==25 then "fear" else nil))
        -- The first roll for seeds 1 through 100 visits every percentile once.
        for seed=1,100 do
            w.rng=seed
            local r,seq={},w.seq
            assert(s.questionChance(w,p,"S4S",role,topic,fear,r)==odds)
            assert(w.rng==seed and w.seq==seq and not w.plan and not w.war and not next(r))
            local site,_,key=s.question(w,p,"S4S",role,topic,fear,r)
            assert((site~=nil)==(seed*48271%100+1<=odds))
            if site then
                if topic=="boss" then assert(site==s.command(w,"S4S")[1] and key=="name")
                else assert(site==w.plan.site and key=="tip") w.plan=nil end
                count+=1
            else assert(key==topic) end
        end
        assert(count==odds)
        return count
    end
    assert(chances("Member",25)==0 and chances("Member",60)==17)
    assert(chances("Member",99)==39 and chances("Member",100)==40 and chances("Officer",100)==33)
    assert(chances("Member",60,"orders")<chances("Member",100,"orders"))
end)
test("Unavailable intel has zero odds at full fear",function()
    local s,cfg=setup()
    local w=s.new(645)
    local p=s.identity(w,"S4S")
    local function unavailable(topic,reason)
        local rng,plan,r=w.rng,w.plan,{}
        local odds,why=s.questionChance(w,p,"S4S","Member",topic,100,r)
        assert(odds==0 and why==reason and w.rng==rng and w.plan==plan and not next(r))
    end
    unavailable("orders","unknown") -- wars disabled
    cfg.wars=true
    local i=s.land(w,"PTT")[1]
    w.plan={attacker="M7",site=i,uid=w.bases[i].head.uid,at=14400}
    unavailable("orders","unknown") -- neither side is S4S
    w.plan=nil
    for k,b in ipairs(w.bases) do
        if b.owner~="S4S" then s.successor(w,k,b.head.uid) end
    end
    unavailable("orders","unknown") -- no eligible target
    unavailable("successor","noVacancy") -- vacancies in other gangs are irrelevant
    local boss=s.command(w,"S4S")[1]
    s.successor(w,boss,w.bases[boss].head.uid)
    unavailable("boss","vacant")
end)
test("A gang member can reveal a real plan, without stacking raids",function()
    local s,cfg=setup({wars=true})
    local w=s.new(645)
    w.offerAt=10000
    w.rng=100
    local person=s.identity(w,"S4S")
    local note={}
    local site=s.question(w,person,"S4S","Member","orders",100,note)
    assert(site and w.plan and w.plan.site==site and w.plan.attacker=="S4S" and not w.war)
    assert(not s.question(w,person,"S4S","Member","orders",100,note))
    assert(w.plan.at>=3*3600 and w.plan.at<=6*3600 and w.plan.at%3600==0)
    assert(w.feed[1].text:find("at "..s.raidTime(w),1,true))
    w.offerAt=w.plan.at+10
    step(s,w,w.plan.at-1)
    assert(w.plan and not w.war)
    step(s,w,1)
    assert(w.war and w.war.site==site and w.war.attacker=="S4S" and not w.plan)
    w.rng=100
    assert(s.question(w,person,"S4S","Member","orders",100,{})==site and not w.plan)
    assert(w.feed[1].text:find(catalog.sites[site].label,1,true))
    w.news={}
    s.offer(w,pos.x,pos.y)
    assert(#w.news==1 and w.news[1].who=="Contracts")
    assert(w.job.note==Mail.preview(w.job.chapter*2-1))
end)
test("A scheduled raid keeps its hour over midnight and survives a reload",function()
    local s,cfg=setup({wars=true})
    local w=s.new(79)
    local start=21*3600+21*60
    w.offerAt=100000
    s.update(w,0,pos.x,pos.y,start)
    s.contest(w,"S4S")
    local at=w.plan.at
    assert(at-start>=3*3600 and at-start<=6*3600 and at%3600==0)
    assert(s.raidTime(w):find("AM tomorrow",1,true))
    local copy=Mail.snapshot(w)
    Mail.restore(copy)
    assert(s.valid(copy) and copy.plan.at==at)
    s.update(copy,1400,pos.x,pos.y,start)
    assert(copy.plan and not copy.war,"real time started a scheduled raid")
    s.update(copy,1,pos.x,pos.y,at-1)
    assert(copy.plan and not copy.war and not s.raidTime(copy):find("tomorrow"))
    s.update(copy,1,pos.x,pos.y,at)
    assert(copy.war and not copy.plan and copy.war.ends==copy.t+cfg.warWindow)
end)
test("The clock skips to one live raid and the next random fight waits about twenty minutes",function()
    local s,cfg=setup({wars=true})
    local w=s.new(263)
    w.offerAt=99999
    s.update(w,0,pos.x,pos.y,43200)
    s.contest(w,"M7")
    local site=w.plan.site
    w.raidClock=nil
    w.plan.starts=1 w.plan.at=nil
    s.update(w,4,pos.x,pos.y,43200)
    assert(not w.plan.starts and w.plan.at>43200 and w.plan.site==site)
    s.update(w,1,pos.x,pos.y,4*86400)
    assert(not w.plan and w.war.site==site and w.war.ends==w.t+cfg.warWindow)
    s.resolve(w,false)
    local gap=w.warAt-w.t
    assert(gap>=18*60 and gap<=22*60)
    s.update(w,gap-1,pos.x,pos.y,5*86400)
    assert(not w.war and not w.plan)
    s.update(w,1,pos.x,pos.y,5*86400)
    assert(w.war and not w.plan)
end)
test("A change of control cancels a scheduled raid without immediately replacing it",function()
    local s,cfg=setup({wars=true})
    local w=s.new(341)
    w.offerAt=99999
    s.contest(w,"S4S")
    w.bases[w.plan.site].head.uid+=100
    w.warAt=0
    step(s,w,1)
    assert(not w.plan and not w.war and w.warAt==w.t+cfg.warGap)
end)
test("A prior Kingpin remark cannot replace the Cigar Import brief on resume",function()
    local s=setup()
    local job={site=2,chapter=2,note="It's quiet at Kingpin Bowling. It won't stay that way.",active=true}
    local w={job=job,news={},t=1}
    s.brief(w,job)
    s.brief(w,job)
    assert(#w.news==1 and w.news[1].text:find("Kingpin Bowling",1,true))
    assert(w.job.active and w.job.note==Mail.preview(3) and catalog.sites[job.site].storefront=="Palmis Liquor")
end)
test("All 100 letters have distinct signatures and only the 49th reply goes out",function()
    local seen={}
    for key=1,100 do
        local letter=Mail.read(key)
        for i=1,4 do assert(type(letter[i])=="string" and letter[i]:find("%S"),"Missing text in letter "..key) end
        assert(not seen[letter[4]],"Repeated signature in letter "..key)
        seen[letter[4]]=true
        if key==98 then
            assert(letter.outgoing==true and letter.echo=="John Dog")
            assert(Mail.preview(key)=="John emerges from John.")
            assert(letter[4]=="I,\nWe,\nJohn,\nwill be here waiting.")
        else assert(not letter.outgoing and not letter.echo) end
    end
end)

test("Old saves start at chapter one and retain accepted work and earnings",function()
    local s,cfg=setup()
    for _,active in ipairs({false,true}) do
        local w=s.new(161)
        if active then
            s.offer(w,pos.x,pos.y)
            assert(s.accept(w))
            w.job.chapter=nil
        end
        w.dogVersion,w.letters,w.jobs,w.pending=nil,{1801,305},37,1150
        Mail.init(w)
        Mail.init(w)
        assert(Mail.count(w)==(if active then 3 else 2) and Mail.at(w,Mail.count(w))==305 and Mail.read(1801)[4])
        assert(w.dogVersion==1 and w.jobs==37 and w.pending==1150)
        if not active then
            assert(#w.letters==0)
            s.offer(w,pos.x,pos.y)
            assert(s.accept(w))
        end
        local j=w.job
        assert(j.active and j.chapter==1 and #w.letters==1 and w.letters[1]==1)
        assert(s.takedown(w,j.site,j.uid))
        leave(s,w,cfg,j.site)
        assert(w.jobs==38 and w.pending==1150+s.value(j) and w.reply.chapter==1)
        assert(#w.letters==2 and w.letters[1]==2 and w.letters[2]==1)
    end
end)

test("Passing and failing leave the same opening in the inbox",function()
    local s,cfg=setup()
    local w=draw(s,161)
    for _,reason in ipairs({"pass","fail"}) do
        s.offer(w,pos.x,pos.y)
        local j=w.job
        assert(j.chapter==1 and #w.letters==1 and w.letters[1]==1)
        if reason=="pass" then s.pass(w)
        elseif reason=="fail" then
            assert(s.accept(w))
            s.fail(w,j.site,"Lost")
        end
        assert(not w.job and not w.reply and w.jobs==0 and w.pending==0)
        Mail.init(w)
        step(s,w,cfg.betweenJobs)
        assert(w.job.chapter==1 and #w.letters==1 and w.letters[1]==1)
    end
end)

test("Street and base completions advance once across two cycles and reloads",function()
    local s,cfg=setup({sightingChance=100,payEvery=99999})
    local w=s.new(161)
    w.banked,w.families[crew].funds=1150,1345
    local earned=0
    local function history(total)
        assert(#w.letters==math.min(total,100))
        for i,key in ipairs(w.letters) do assert(key==(total-i)%100+1,"Mail order at letter "..total) end
    end
    for n=1,101 do
        local chapter=(n-1)%50+1
        w.world=math.max(w.world+4*3600,w.offerWorld or 0)
        step(s,w,cfg.firstText)
        s.offer(w,pos.x,pos.y)
        if chapter==49 then
            s.pass(w)
            Mail.init(w)
            w.world=w.offerWorld
            s.offer(w,pos.x,pos.y)
        end
        local j=w.job
        assert(j.chapter==chapter and s.accept(w))
        Mail.init(w)
        history(2*n-1)
        earned+=s.value(j)
        if chapter%10==0 then
            assert(s.takedown(w,j.site,j.uid))
            leave(s,w,cfg,j.site)
            assert(not s.change(w,j.site,crew,j.uid,"Takeover"))
        else
            s.sighting(w,1,2,3)
            local e=w.event
            assert(s.streetPayment(w,e) and not s.streetPayment(w,e))
        end
        w=Mail.snapshot(w)
        assert(not w.letters)
        Mail.init(w)
        local site,amount,_,street,name=Mail.details(w,chapter)
        assert(site==j.site and name==j.name and tonumber(amount)==s.value(j) and street==(chapter%10~=0))
        assert(w.reply.chapter==chapter and w.jobs==n and w.pending==earned)
        assert(w.banked==1150 and w.families[crew].funds==1345 and s.valid(w))
        history(2*n)
    end
end)

test("Discovered-only filters future offers without consuming mail or interrupting accepted work",function()
    local s,cfg=setup()
    local w=s.new(645)
    w.options={}
    s.offer(w,pos.x,pos.y)
    local original=w.job
    s.filterOffers(w,true)
    s.offer(w,pos.x,pos.y)
    assert(w.job==original and w.dogSent==1 and not w.offerWorld)
    assert(s.accept(w))
    s.pass(w)
    s.discover(w,13) s.discover(w,13)
    assert(w.seenSites==",13," and not s.discovered(w,3))
    w=Mail.snapshot(w) Mail.init(w)
    assert(w.offerWorld and w.offerWorld>w.world)
    w.world=w.offerWorld
    s.offer(w,pos.x,pos.y)
    assert(w.job.site==13 and w.job.chapter==1 and w.dogSent==1)
    s.filterOffers(w,false)
    assert(s.accept(w))
    w.seenSites=nil
    s.filterOffers(w,true)
    assert(w.job and w.job.active and w.job.site==13)
end)
test("Civilian recruitment keeps the name and the same ID through succession",function()
    local s=setup()
    local w=s.new(645)
    local i=siteIndex
    local b=w.bases[i]
    local p=s.identity(w,"Civilian")
    s.localSurvivor(w,p,pos.x,pos.y)
    assert(w.locals[1].site==i)
    w.t+=92
    w=Mail.snapshot(w)
    b=w.bases[i]
    local serial=w.serial
    s.successor(w,i,b.head.uid)
    assert(b.head.due and w.locals[1].uid==p.uid and w.serial==serial)
    w.rng=3
    reach(s,w,b.head.due)
    local row=b.head
    assert(row.uid==p.uid and row.name==p.name and row.grudge>=2 and row.recruited)
    assert(not w.locals and w.serial==serial and not b.next and #s.line(w,i)==0)
    s.event(w,1,2,3,b.owner,nil,false,true)
    assert(w.event.person==p.uid and w.event.uid==p.uid)
    w.event=nil
    w=Mail.storage(w) Mail.restore(w)
    b=w.bases[i]
    assert(b.head.name==p.name and b.head.grudge>=2 and b.head.uid==p.uid and s.valid(w))
end)
test("Member grudges survive reloads and a deceased member cannot return",function()
    local s=setup()
    local w=s.new(700)
    local b=w.bases[siteIndex]
    local p=s.identity(w,b.owner)
    s.contact(w,siteIndex,p)
    s.remember(w,siteIndex,p.uid,"look")
    s.remember(w,siteIndex,p.uid,"look")
    assert(#b.vets==1 and b.vets[1].grudge==1)
    w.t+=92
    w=Mail.snapshot(w)
    s.event(w,1,2,3,b.owner,"look",true)
    assert(w.event.person==p.uid and w.event.kind=="Meeting")
    s.replace(w,siteIndex,p.uid)
    assert(not s.roster(w,siteIndex,p.uid))
end)
test("A returning street rival retains the journal ID and stops appearing after death",function()
    local s=setup()
    local w=s.new(51)
    local group=w.bases[siteIndex].owner
    local person=s.identity(w,group)
    assert(s.streetSurvivor(w,group,person,"look",pos.x,pos.y)==siteIndex)
    w.t+=100
    s.event(w,1,2,3,group,"look",true)
    assert(w.event.person==person.uid and w.event.name==person.name)
    w.event=nil
    s.replace(w,siteIndex,person.uid)
    assert(not s.roster(w,siteIndex,person.uid))
end)
test("One fixed roll yields 50, 67, 83 or 100 wins out of 100 at a four-person site",function()
    local s,cfg=setup()
    for cleared,expected in ipairs({50,67,83,100}) do
        local wins=0
        for roll=1,100 do
            local w=s.new(321)
            local b=w.bases[siteIndex]
            local guards={}
            for k=1,3 do guards[k]={uid=s.identity(w,b.owner).uid,dead=cleared>k} end
            assert(s.takedown(w,siteIndex,b.head.uid,guards))
            w.claim.roll=roll
            assert(not s.secure(w,siteIndex,1,cfg.exitRange-1))
            local done,won=s.secure(w,siteIndex,1,cfg.exitRange)
            assert(done and not w.claim and w.pending==0 and w.jobs==0)
            if won then wins+=1 assert(b.vacantUntil==cfg.vacancy)
            else assert(b.owner==pos.owner and not b.vacantUntil) end
            assert(not s.secure(w,siteIndex,1,300))
        end
        assert(wins==expected)
    end
end)
test("Clean contract pays once and advances the story on a failed takeover",function()
    local s,cfg=setup()
    local w=draw(s,sampleSeed)
    local j=w.job
    local b=w.bases[j.site]
    local guard=meetGuard(s,w,j.site).uid
    assert(s.accept(w) and s.takedown(w,j.site,j.uid,{{uid=guard}}))
    w.claim.roll=51
    w=Mail.snapshot(w) Mail.init(w)
    assert(s.valid(w) and w.claim.roll==51)
    local done,won=s.secure(w,j.site,1,200)
    b=w.bases[j.site]
    assert(done and not won and not w.claim and not w.job and b.owner==j.owner and b.head.due and s.roster(w,j.site,guard))
    assert(not w.reply.held and not w.reply.street and not w.firstSighting and w.reply.count==2)
    assert(w.dogSent==2 and w.pending==j.fee+2*j.reward and w.jobs==1 and not b.vacantUntil)
    assert(not s.secure(w,j.site,1,220) and not s.change(w,j.site,crew,j.uid))
    reach(s,w,b.head.due)
    assert(b.head.uid==guard and not b.next and #s.line(w,j.site)==0)
    step(s,w,cfg.vacancy+1)
    assert(w.takes==0 and w.bases[j.site].owner==j.owner and w.pending==s.value(j))
end)
test("A downed defender survives a takeover and returns with the original identity",function()
    local s,cfg=setup()
    local w=s.new(14)
    local b=w.bases[siteIndex]
    local person=meetGuard(s,w,siteIndex)
    local group=b.owner
    local original=person.name
    assert(s.takedown(w,siteIndex,b.head.uid,{{uid=person.uid,down=true,look="oldModel"},{uid=s.identity(w,group).uid,dead=true}}))
    assert(s.odds(w.claim)==100 and s.secure(w,siteIndex,0,200))
    step(s,w,cfg.vacancy)
    assert(#w.displaced==1 and w.displaced[1].grudge==1 and w.bases[siteIndex].owner==crew)
    w=Mail.snapshot(w) Mail.init(w)
    w.event=nil
    s.event(w,0,0,0,group,"oldModel",true)
    local e=w.event
    assert(e and e.person==person.uid and e.name==original and e.site~=siteIndex and e.owner==group)
    assert(s.roster(w,e.site,person.uid).family==group)
    s.replace(w,e.site,person.uid)
    assert(not w.displaced and not s.roster(w,e.site,person.uid))
end)
test("Old pending takeovers and genuinely solo leaders keep guaranteed ownership",function()
    local s=setup()
    local w=s.new(12)
    local b=w.bases[siteIndex]
    w.claim={site=siteIndex,uid=b.head.uid}
    assert(s.valid(w) and s.odds(w.claim)==100 and s.secure(w,siteIndex,1,200))
    assert(b.owner=="Vacant")
end)
test("No defers the same target, letter, location, fee and conditions for exactly two game hours",function()
    local s=setup()
    local w=draw(s,sampleSeed)
    local j=table.clone(w.job)
    local terms=table.concat(j.bonuses,",")
    s.update(w,0,pos.x,pos.y,0)
    w.options={}
    for n=1,2 do
        s.pass(w)
        s.filterOffers(w,true)
        assert(not w.job and w.offerWorld==w.world+7200)
        w=Mail.storage(w) Mail.restore(w) Mail.init(w) s.resumeTarget(w)
        local due=w.offerWorld
        s.update(w,1,pos.x,pos.y,due-1)
        assert(not w.job and w.retired.status=="Passed" and not w.reply)
        s.update(w,1,pos.x,pos.y,due)
        local r=w.job
        assert(r and not r.active and not r.status and not w.offerWorld and not w.retired)
        assert(r.uid==j.uid and r.site==j.site and r.name==j.name and r.owner==j.owner)
        assert(r.fee==j.fee and r.reward==j.reward and table.concat(r.bonuses,",")==terms)
        assert(r.note==j.note and r.outing==j.outing and r.chapter==j.chapter and w.feed[1].letter=="offer")
        assert(w.dogSent==1 and Mail.rows(w)==1 and w.jobs==0 and w.pending==0)
    end
    assert(s.accept(w) and s.takedown(w,j.site,j.uid))
    assert(w.jobs==1 and w.dogSent==2 and w.offerWorld==w.world+7200)
end)
test("A pass waits two game hours and replaces an unavailable target after a takeover",function()
    local s,cfg=setup()
    assert(cfg.betweenJobs==7200)
    local w=draw(s,sampleSeed)
    s.update(w,1,pos.x,pos.y,9000)
    s.pass(w)
    local due=w.offerWorld
    assert(due==w.world+7200)
    w=Mail.snapshot(w) Mail.init(w) s.resumeTarget(w)
    s.update(w,2,pos.x,pos.y,9600)
    assert(s.takedown(w,siteIndex,w.bases[siteIndex].head.uid))
    leave(s,w,cfg,siteIndex)
    w.options={discovered=false}
    s.discover(w,10) s.filterOffers(w,false)
    s.update(w,1,pos.x,pos.y,16199)
    s.offer(w,pos.x,pos.y)
    assert(not w.job and w.offerWorld==due and w.dogSent==1 and w.jobs==0 and w.pending==0)
    s.update(w,1,pos.x,pos.y,16200)
    assert(w.job and w.job.chapter==1 and w.job.site~=siteIndex and not w.offerWorld)
end)
test("An old automatic timeout reopens once without consuming a chapter or a pass",function()
    local s=setup()
    local w=draw(s,sampleSeed)
    local j=w.job
    w.retired={name=j.name,site=j.site,status="Expired"}
    w.job=nil w.offerWorld=w.world+6000 w.offerInterval=7200
    s.resumeTarget(w) step(s,w,0)
    assert(w.job and w.job.uid==j.uid and w.job.chapter==j.chapter and not w.offerWorld)
    assert(not w.retired and w.dogSent==1 and w.pending==0)
    s.pass(w) s.resumeTarget(w) step(s,w,1)
    assert(not w.job and w.offerWorld==7200 and w.retired.status=="Passed")
end)
test("Existing four-hour waits keep elapsed time on portable upgrade and restart",function()
    local s=setup()
    local w=draw(s,sampleSeed)
    s.pass(w)
    w.offerInterval=nil w.offerWorld=w.world+4*3600
    w.world+=600
    s.resumeTarget(w)
    assert(w.offerWorld==w.world+6600)
    s.resumeTarget(w)
    step(s,w,6599)
    assert(not w.job)
    step(s,w,1)
    assert(w.job and not w.offerWorld and not w.offerInterval)
end)
test("A different operation never touches an accepted assignment or its conditions",function()
    local s,cfg=setup()
    local w=draw(s,sampleSeed)
    local j=w.job
    assert(s.accept(w))
    local i=if j.site==1 then 2 else 1
    local b=w.bases[i]
    s.observe(w,i,true,true,true)
    assert(s.takedown(w,i,b.head.uid,{{uid=s.identity(w,b.owner).uid,dead=true}}))
    leave(s,w,cfg,i)
    assert(w.job==j and j.active and j.flags.clean and j.flags.quiet and not j.arrived)
    assert(w.jobs==0 and w.dogSent==1 and not w.reply and not w.offerWorld and w.pending==0)
    assert(s.takedown(w,j.site,j.uid))
    assert(w.letters[1]==2 and w.jobs==1 and w.clean)
end)
test("Only player harm can lose the deferred bonus, regardless of who wins the base",function()
    local s,cfg=setup()
    for _,harm in ipairs({true,false}) do
        for _,win in ipairs({true,false}) do
            local w=draw(s,sampleSeed)
            local j=w.job
            local guard={uid=meetGuard(s,w,j.site).uid}
            assert(s.accept(w))
            s.observe(w,j.site,false,false,false)
            assert(s.takedown(w,j.site,j.uid,{guard}))
            local instant=j.fee+j.reward
            local due=w.offerWorld
            assert(w.clean and w.pending==instant and w.rep==1 and not w.job)
            assert(w.reply.amount==instant and w.jobs==1 and w.dogSent==2)
            w.claim.roll=100
            w=Mail.snapshot(w) Mail.init(w) s.resumeTarget(w)
            assert(s.valid(w) and w.pending==instant)
            step(s,w,100)
            s.observe(w,j.site,true,harm,true)
            w.claim.guards[1].down=win
            assert((w.clean~=nil)==not harm)
            assert(not s.secure(w,j.site,0,cfg.exitRange-1) and w.pending==instant)
            local done,taken=s.secure(w,j.site,0,cfg.exitRange)
            assert(done and taken==win and not w.clean and w.offerWorld==due)
            local expected=instant+(if harm then 0 else j.reward)
            local _,amount,count,street,name=Mail.details(w,j.chapter)
            assert(tonumber(amount)==expected and not street and name==j.name and tonumber(count)==(if harm then 1 else 2))
            assert(w.reply.amount==expected and w.pending==expected and w.rep==tonumber(count))
            assert(not s.secure(w,j.site,0,999) and w.pending==expected and w.dogSent==2 and w.jobs==1)
        end
    end
end)
test("The next offer can arrive and be accepted before a clean exit",function()
    local s,cfg=setup()
    local w=draw(s,sampleSeed)
    local j=w.job
    assert(s.accept(w))
    step(s,w,30)
    assert(s.takedown(w,j.site,j.uid))
    assert(w.offerWorld==w.world+7200 and w.clean)
    step(s,w,7199)
    assert(not w.job and w.clean and w.claim)
    step(s,w,1)
    local nextJob=w.job
    assert(nextJob and nextJob.site~=j.site and nextJob.chapter==2 and s.accept(w))
    leave(s,w,cfg,j.site)
    local _,fee,n=Mail.details(w,1)
    assert(w.job==nextJob and nextJob.active and w.dogSent==3 and not w.reply and not w.offerWorld)
    assert(tonumber(fee)==s.value(j) and n=="2" and w.pending==s.value(j))
end)
test("Legacy exit saves settle once and never replay the initial fee",function()
    local s,cfg=setup()
    local w=draw(s,sampleSeed)
    local j=w.job
    assert(s.accept(w))
    w.claim={site=j.site,uid=j.uid}
    s.resumeTarget(w)
    local first=w.pending
    assert(first==j.fee+j.reward and w.jobs==1 and w.clean)
    clock(s,w,MORNING-1)
    assert(not s.requestPayment(w,saved))
    clock(s,w,MORNING)
    local tx=s.requestPayment(w,saved)
    w=Mail.snapshot(w) Mail.init(w) s.resumeTarget(w)
    assert(tx and s.valid(w) and w.pending==first and w.jobs==1 and w.dogSent==2)
    assert(w.payAt==MORNING+DAY and w.transfer.id==tx.id and not s.requestPayment(w,saved))
    leave(s,w,cfg,j.site)
    assert(s.paymentResult(w,{id=tx.id,amount=first,status="paid",before=0,after=first})=="paid")
    assert(w.pending==j.reward and w.banked==first and w.dogSent==2)
    assert(not s.requestPayment(w,saved))
    clock(s,w,MORNING+DAY)
    deposit(s,w,j.reward)
    assert(w.pending==0 and w.banked==first+j.reward)
end)
test("Jobs without the clean condition record all earnings on completion",function()
    local s,cfg=setup()
    local w=draw(s,sampleSeed)
    local j=w.job
    j.bonuses={"fast","cold"}
    assert(s.accept(w))
    s.observe(w,j.site,true,true,false)
    assert(s.takedown(w,j.site,j.uid))
    assert(not w.clean and not w.job and w.pending==j.fee+2*j.reward and w.reply.count==2)
    step(s,w,110)
    s.observe(w,j.site,true,true,true)
    leave(s,w,cfg,j.site)
    assert(w.pending==j.fee+2*j.reward and w.reply.count==2)
end)
test("A crowded save restores every defender, veteran and outstanding bonus",function()
    local s,cfg=setup()
    local w=draw(s,sampleSeed)
    local j=w.job
    assert(s.accept(w))
    for i,b in ipairs(w.bases) do
        if catalog.sites[i].retired then continue end
        b.vets={s.identity(w,b.owner),s.identity(w,b.owner)}
        b.vets[1].recruited=true
        b.localMember=s.identity(w,b.owner)
        b.localMember.name="Lee ~ Lane | 100% = %7C"
        b.head.hurtAt=12.25 b.vets[2].grudge=3
    end
    local g={}
    for i=1,17 do g[i]={uid=5000+i,down=i%2==0,dead=i==1,look="0x123F"} end
    assert(s.takedown(w,j.site,j.uid,g))
    local saved=Mail.storage(w)
    assert(saved.memory18 and not saved.claim.guards and #w.claim.guards==17)
    local function count(v)
        local n=1
        for _,item in pairs(v) do n+=if type(item)=="table" then count(item) else 1 end
        return n
    end
    assert(count(saved)<=1024)
    Mail.restore(saved) Mail.init(saved) s.resumeTarget(saved)
    assert(s.valid(saved) and saved.pending==w.pending and saved.dogSent==2 and saved.clean)
    for i,b in ipairs(saved.bases) do
        if catalog.sites[i].retired then continue end
        assert(b.head.hurtAt==12.25 and not b.next and b.vets[2].grudge==3 and b.localMember.name==w.bases[i].localMember.name)
        assert(b.vets[1].recruited and b.vets[2].uid==w.bases[i].vets[2].uid)
    end
    for i,p in ipairs(g) do
        local a=saved.claim.guards[i]
        assert(p.uid==a.uid and p.down==a.down and p.dead==a.dead and p.look==a.look)
    end
    assert(s.secure(saved,j.site,1,cfg.exitRange) and saved.pending==s.value(j))
end)
test("Only known contacts survive retirement of the preassigned slots",function()
    local s=setup()
    local w=s.new(10)
    local i=siteIndex
    local b=w.bases[i]
    local remembered=s.identity(w,b.owner)
    local unseen=s.identity(w,b.owner)
    b.soldiers=remembered.uid..":"..unseen.uid
    b.localMember=s.identity(w,b.owner)
    local prior=b.localMember.uid
    local serial=w.serial
    local known={[remembered.uid]=true}
    s.upgradeMembers(w,known)
    s.upgradeMembers(w,known)
    assert(w.serial==serial and not b.soldiers and not b.localMember)
    assert(s.roster(w,i,remembered.uid).name==remembered.name and not s.roster(w,i,unseen.uid))
    assert(s.roster(w,i,prior) and #s.line(w,i)==2 and not b.next)
end)
test("A packed legacy roster keeps real contacts once and discards unused or empty backup posts",function()
    local s=setup()
    local w=s.new(42)
    local known={}
    for i,b in ipairs(w.bases) do
        if catalog.sites[i].retired then continue end
        b.next=s.identity(w,b.owner)
        for _=1,2 do meetGuard(s,w,i) end
    end
    local met=w.bases[1].next
    local unseen=w.bases[2].next
    local rival=w.bases[3].next
    known[met.uid]=true
    rival.tier=2 rival.hurtAt=19.25 rival.nickname="Double Down"
    w.bases[4].next={uid=-9,name="Vacant",trait="",wins=0,grudge=0,due=5400}
    local dead=w.bases[5].next
    known[dead.uid]=true
    w.links={{uid=dead.uid,dead=true}}
    local guard=w.bases[6].next
    assert(s.takedown(w,6,w.bases[6].head.uid,{{uid=guard.uid}}))
    local serial=w.serial
    w=Mail.storage(w)
    assert(w.memory18)
    Mail.restore(w)
    assert(s.valid(w))
    s.upgradeMembers(w,known) s.upgradeMembers(w,known)
    assert(s.valid(w) and w.serial==serial)
    for i,b in ipairs(w.bases) do
        if catalog.sites[i].retired then continue end
        local kept=i==1 or i==3 or i==6
        assert(not b.next and #b.vets==(if kept then 3 else 2))
    end
    assert(s.roster(w,1,met.uid).name==met.name and not s.roster(w,2,unseen.uid))
    local veteran=s.roster(w,3,rival.uid)
    assert(veteran.nickname==rival.nickname and veteran.tier==2 and veteran.hurtAt==19.25)
    assert(not s.roster(w,5,dead.uid) and s.roster(w,6,guard.uid).name==guard.name)
    assert(#s.line(w,6)==1 and s.line(w,6)[1].uid==guard.uid and s.odds(w.claim)==50)
end)
test("A surviving rival can take command of a new operation after a raid",function()
    local s=setup()
    local w=s.new(30)
    local i=siteIndex
    local b=w.bases[i]
    local p=s.identity(w,b.owner)
    s.contact(w,i,s.identity(w,b.owner))
    s.contact(w,i,p)
    s.remember(w,i,p.uid,"original")
    local target=1
    while w.bases[target].owner==b.owner do target+=1 end
    local promoted
    s.onPromotion=function(site,person,role) if site==target then promoted=person.uid end end
    w.war={attacker=b.owner,site=target,uid=w.bases[target].head.uid,lost=1,defeated=0}
    assert(s.resolve(w,true)=="taken" and not promoted)
    reach(s,w,w.bases[target].head.due)
    assert(promoted==p.uid)
    local officer=w.bases[target].head
    assert(officer.uid==p.uid and officer.name==p.name and officer.hurtAt and officer.grudge==1 and officer.wins==1)
    assert(not s.roster(w,i,p.uid) and not w.bases[target].next and #s.line(w,target)==0)
end)
test("Reloading during a takeover keeps the original living defenders with no duplicate posts",function()
    local s=setup()
    local w=s.new(645)
    local b=w.bases[siteIndex]
    local p=s.identity(w,b.owner)
    local dead=s.identity(w,b.owner)
    local unknown=s.identity(w,b.owner)
    s.contact(w,siteIndex,p)
    assert(s.takedown(w,siteIndex,b.head.uid,{{uid=unknown.uid},{uid=p.uid,down=true},{uid=dead.uid,dead=true}}))
    w=Mail.storage(w) Mail.restore(w)
    local roster=s.line(w,siteIndex)
    assert(#roster==2 and roster[1].uid==unknown.uid and roster[2].uid==p.uid)
    assert(#w.bases[siteIndex].vets==1 and not s.roster(w,siteIndex,unknown.uid))
    assert(s.odds(w.claim)==83)
end)
test("Contracts show one record per chapter and keep the last cycle separate",function()
    local s=setup()
    local w=s.new(247)
    Mail.init(w)
    w.oldMail={305}
    for n=1,102 do
        local j={chapter=Mail.open(w),name="Officer "..n,site=3}
        local key,closed=Mail.thread(w,1)
        assert(not closed and key==j.chapter*2-1)
        assert(Mail.rows(w)==math.min(n-1,50)+2)
        if n>50 then
            local past,done=Mail.thread(w,51)
            assert(done and key==past)
            local _,_,_,_,name=Mail.details(w,j.chapter)
            assert(name=="Officer "..(n-50))
        end
        assert(Mail.finish(w,j,n+1200,1,false)==j.chapter)
        local k,finished=Mail.thread(w,1)
        assert(k==key and finished and Mail.read(k+1)[4])
        assert(Mail.rows(w)==math.min(n,50)+1 and Mail.thread(w,Mail.rows(w))==305)
        local snap=Mail.storage(w)
        Mail.restore(snap) Mail.init(snap)
        assert(Mail.rows(snap)==Mail.rows(w) and Mail.thread(snap,1)==key)
    end
end)
test("Passing a contract keeps its opening and never creates a completion",function()
    local s,cfg=setup()
    local w=draw(s,1132)
    local name=w.job.name
    s.pass(w)
    local key,done=Mail.thread(w,1)
    assert(not done and key==1 and w.retired.name==name and w.retired.status=="Passed")
    w.world+=cfg.betweenJobs
    s.offer(w,pos.x,pos.y)
    assert(w.job and w.job.chapter==1 and not w.retired and Mail.rows(w)==1)
    s.accept(w) s.pass(w)
    assert(w.retired.status=="Abandoned" and w.jobs==0 and w.pending==0)
end)
test("News separates world stories from private notices and keeps the original names",function()
    local s=setup()
    local w=s.new(702)
    w.news={}
    for _,sender in ipairs({"Contracts","John Dog","Contract","Ledger","BuckMe","Questioning"}) do
        s.news(w,sender,"Private")
    end
    assert(#s.stories(w)==1 and s.stories(w)[1].who=="Territory")
    local b=w.bases[siteIndex]
    local head=b.head.name
    s.news(w,"Dispute","San4San took "..pos.label.." from Kingfishers.",siteIndex)
    b.owner="M7" b.head.name="Replacement"
    local stories=s.stories(w)
    local e=stories[1]
    assert(#stories==1 and e.place==pos.label and e.headline==pos.label.." changes hands")
    assert(e.context:find(head,1,true) and e.context:find("San4San") and not e.context:find("Replacement"))
    assert(not e.context:lower():find("second") and not e.context:lower():find("deputy"))
end)
test("Territory changes unattended combat odds by two points per site, capped in both directions",function()
    local s=setup()
    local w=s.new(172)
    local function raid(attacker,defender)
        local i=s.land(w,defender)[1]
        return {attacker=attacker,site=i,uid=w.bases[i].head.uid,lost=0,defeated=0}
    end
    local a=raid("M7","S4S")
    assert(s.territoryEdge(w,a)==6 and s.territoryEdge(w,raid("S4S","M7"))==-6)
    assert(s.territoryEdge(w,raid("M7","PTT"))==0)
    assert(s.territoryEdge(w,raid("Independent","M7"))==-15)
    assert(s.territoryEdge(w,raid("M7","Independent"))==15)
    for _,k in ipairs({"involved","leaderDown","defeated","lost"}) do
        local active=table.clone(a)
        active[k]=if k=="defeated" or k=="lost" then 1 else true
        assert(s.territoryEdge(w,active)==0)
    end
    assert(s.change(w,a.site,crew,a.uid,"Dispute"))
    assert(s.territoryEdge(w,raid(crew,"M7"))==2 and s.territoryEdge(w,raid("M7",crew))==-2)
    assert(s.territoryEdge(w,raid("M7","S4S"))==4)
    w.war=raid("Independent",crew)
    assert(s.resolve(w,true)=="taken")
    w.war=raid("M7","Independent")
    assert(s.resolve(w,false)=="held")
end)
test("Only the unattended combat roll changes, with no reroll for a player intervention",function()
    local s,cfg=setup({raidCapture=100})
    local function fight(step,involved,seed)
        cfg.territoryStep=step
        local w=s.new(seed)
        local i=s.land(w,"Independent")[1]
        w.war={site=i,uid=w.bases[i].head.uid,attacker="M7",defeated=0,lost=0,involved=involved}
        return s.resolve(w,nil)
    end
    local shifted=0
    for seed=1,150 do
        local orig=fight(0,false,seed)
        assert(fight(2,true,seed)==orig)
        local tuned=fight(2,false,seed)
        if orig~=tuned then assert(tuned=="taken") shifted+=1 end
    end
    assert(shifted>0 and shifted<150)
end)
test("A family stays leaderless until its first appointment, even across a packed reload",function()
    local s=setup()
    local w=s.new(517)
    local sites=s.command(w,"S4S")
    local first,at
    local ids={}
    s.update(w,0,0,0,86390)
    for _,i in ipairs(sites) do
        local b=w.bases[i]
        local guard=meetGuard(s,w,i)
        guard.wins=1
        ids[i]=guard.uid
        local dead=b.head.uid
        s.successor(w,i,dead)
        assert(not s.roster(w,i,dead) and not s.roster(w,i,b.head.uid))
        assert(b.head.due>=48*3600 and b.head.due<=72*3600)
        if not at or b.head.due<at then first,at=i,b.head.due end
        assert(not s.takedown(w,i,b.head.uid))
        assert(not s.live(w,{site=i,uid=b.head.uid,owner=b.owner}))
        s.discover(w,i)
    end
    w.options={discovered=true}
    for i in ipairs(w.bases) do
        if catalog.sites[i].retired then continue end
        for _=1,3 do meetGuard(s,w,i) end
    end
    w=Mail.storage(w)
    assert(w.memory18)
    Mail.restore(w) Mail.init(w)
    assert(s.valid(w) and w.bases[first].head.due==at)
    s.update(w,1,0,0,86390+at-1)
    s.contest(w,"S4S") s.event(w,0,0,0,"S4S")
    assert(not w.job and not w.plan and not w.event and not w.war)
    for _,i in ipairs(sites) do
        assert(w.bases[i].head.due and not w.bases[i].next and s.roster(w,i,ids[i]).wins==1)
    end
    s.update(w,1,0,0,2300)
    assert(w.bases[first].head.due and w.world==at-1)
    s.update(w,1,0,0,2301)
    assert(w.bases[first].head.uid==ids[first] and not w.bases[first].head.due)
    s.contest(w,"S4S")
    assert(w.plan and w.plan.attacker=="S4S")
end)
test("A fallen leader and the last guard leave one vacancy until a new hire arrives",function()
    local s=setup()
    for _,leaderFirst in ipairs({true,false}) do
        local w=s.new(229)
        local b=w.bases[3]
        local head,guard=b.head.uid,meetGuard(s,w,3).uid
        local serial=w.serial
        if leaderFirst then s.successor(w,3,head) else s.replace(w,3,guard) end
        local appointment=b.head.due
        assert((appointment~=nil)==leaderFirst)
        w.world+=30*3600
        if leaderFirst then s.replace(w,3,guard) else s.successor(w,3,head) end
        local due=b.head.due
        if leaderFirst then assert(due==appointment) else assert(due>=w.world+48*3600) end
        w.world=due-1 step(s,w,0)
        assert(b.head.due==due and not b.next and #s.line(w,3)==0 and w.serial==serial)
        w.world=due step(s,w,0) step(s,w,0)
        assert(not b.head.due and b.head.uid==serial+1 and w.serial==serial+1 and not b.next)
        assert(#s.line(w,3)==0 and not s.roster(w,3,head) and not s.roster(w,3,guard))
    end
end)
test("Regaining a lost branch cancels a promotion that no longer fits",function()
    local s=setup()
    local w=s.new(296)
    local order=s.command(w,"S4S")
    local a,b=order[1],order[2]
    assert(s.change(w,a,crew,w.bases[a].head.uid,"Dispute"))
    local deadline=w.bases[b].head.rankAt
    assert(deadline and s.rank(w,b)=="Captain")
    assert(s.change(w,a,"S4S",w.bases[a].head.uid,"Dispute"))
    assert(not w.bases[b].head.rankAt)
    w.world=deadline step(s,w,0)
    assert(s.rank(w,b)=="Captain" and s.valid(w))
end)
test("Site income, the contract and a later clean exit share one 9 AM deposit after reload",function()
    local s,cfg=setup()
    local w=draw(s,sampleSeed)
    local j=w.job
    local other=if j.site==1 then 2 else 1
    assert(s.change(w,other,crew,w.bases[other].head.uid,"Dispute"))
    w.t=cfg.payEvery-1
    assert(s.accept(w) and s.takedown(w,j.site,j.uid))
    local first=w.pending
    local rate=catalog.sites[other].rate
    assert(w.clean and first==j.fee+j.reward and not s.requestPayment(w,saved))
    clock(s,w,MORNING-60,1)
    assert(w.pending==first+rate and not s.requestPayment(w,saved))
    clock(s,w,MORNING-30,12)
    leave(s,w,cfg,j.site)
    w=Mail.storage(w) Mail.restore(w) Mail.init(w) s.resumeTarget(w)
    local total=first+rate+j.reward
    assert(s.valid(w) and not w.johnCredits and w.payAt==MORNING and w.pending==total)
    clock(s,w,MORNING-1,12)
    assert(not s.requestPayment(w,saved) and w.banked==0)
    clock(s,w,MORNING)
    deposit(s,w,total)
    assert(w.pending==0 and w.banked==total and w.requestNo==1 and s.valid(w))
end)
test("A half-hour save upgrades once, counting elapsed minutes and leaving due offers alone",function()
    local s=setup()
    local w=draw(s,sampleSeed)
    s.pass(w)
    w.offerWorld,w.offerInterval,w.world=1800,1800,900
    s.resumeTarget(w) s.resumeTarget(w)
    assert(w.offerWorld==7200 and w.offerInterval==7200)
    w.offerWorld,w.offerInterval,w.world=1800,1800,2000
    s.resumeTarget(w)
    assert(w.offerWorld<=w.world)
    step(s,w,0)
    assert(w.job)
end)
test("A rival must survive two separate encounters or personally beat you",function()
    local s=setup()
    local w=s.new(87)
    local b=w.bases[siteIndex]
    local p=meetGuard(s,w,siteIndex)
    s.fail(w,siteIndex,"unattributed")
    assert(not b.head.tier)
    s.remember(w,siteIndex,b.head.uid,"unrelated",nil,false)
    assert(not b.head.escaped)
    s.remember(w,siteIndex,p.uid,"actor")
    s.remember(w,siteIndex,p.uid,"actor")
    assert(p.escaped==1 and not p.tier)
    w.t+=90
    s.remember(w,siteIndex,p.uid,"actor")
    assert(p.escaped==2 and p.tier==1 and w.feed[1].who=="Rival")
    for _=1,4 do w.t+=100 s.victory(w,siteIndex,p,"actor",siteIndex) end
    assert(p.beat==4 and p.tier==3 and p.grudge==5)
    local id=b.head.uid
    local wins=b.head.wins
    local winner=s.victory(w,siteIndex,b.head,"other",siteIndex)
    s.fail(w,siteIndex,"lost",winner)
    assert(winner==id and b.head.wins==wins+1 and b.head.beat==1 and b.head.tier==1)
    local saved=Mail.storage(w)
    Mail.restore(saved)
    assert(s.valid(saved) and s.roster(saved,siteIndex,p.uid).tier==3 and not saved.bases[siteIndex].next)
end)
test("A guard can rise to command directly, retaining a rivalry after a compact save",function()
    local s=setup()
    local w=s.new(19)
    local b=w.bases[siteIndex]
    local guard=s.identity(w,b.owner)
    local id=s.victory(w,siteIndex,guard,"guard",siteIndex)
    for i,base in ipairs(w.bases) do
        if catalog.sites[i].retired then continue end
        for _=1,10 do s.contact(w,i,s.identity(w,base.owner)) end
    end
    assert(#b.vets==8 and s.roster(w,siteIndex,id)==guard)
    w=Mail.storage(w) assert(w.memory18)
    Mail.restore(w)
    b=w.bases[siteIndex]
    assert(not b.next and s.line(w,siteIndex)[1].uid==id)
    local serial=w.serial
    s.successor(w,siteIndex,b.head.uid)
    reach(s,w,b.head.due)
    assert(b.head.uid==id and b.head.beat==1 and b.head.name==guard.name)
    assert(b.head.tier==1 and b.head.originWin and s.valid(w) and #b.vets==7)
    assert(not b.next and w.serial==serial and not table.find(b.vets,b.head))
    s.successor(w,siteIndex,id)
    assert(not s.roster(w,siteIndex,id))
end)
test("A post keeps its own command history and a dated report after succession and a change of hands",function()
    local s=setup()
    local w=s.new(51)
    w.news={} w.world=1200 w.recordFrom=900
    local first=w.bases[siteIndex]
    local leader,guard=first.head,meetGuard(s,w,siteIndex)
    assert(s.city.timeline(w,siteIndex)[1].at==900 and not w.sites1)
    s.successor(w,siteIndex,leader.uid)
    local opening=w.news[1]
    assert(opening.copy:find(leader.name,1,true) and opening.copy:find(pos.label,1,true))
    assert(not (opening.context or ""):find(guard.name,1,true))
    reach(s,w,first.head.due)
    local edition=w.news[1]
    assert(edition.actor==guard.uid and edition.copy:find(leader.name,1,true))
    assert(edition.copy:find(guard.name,1,true))
    assert(s.change(w,siteIndex,"M7",first.head.uid,"Dispute"))
    local captured=w.news[1]
    assert(captured.copy:find(guard.name,1,true) and captured.copy:find("M7",1,true))
    assert(s.city.age(w.world-opening.world):find("d ago"))
    reach(s,w,w.bases[siteIndex].head.due)
    local saved=Mail.storage(w)
    Mail.restore(saved)
    local list=s.city.timeline(saved,siteIndex)
    assert(#list==5 and list[1].name==w.bases[siteIndex].head.name and list[1].owner=="M7")
    assert(list[2].owner=="M7" and not list[2].name and list[3].name==guard.name)
    assert(not list[4].name and list[5].name==leader.name and list[5].at==900)
    assert(edition.copy:find(guard.name,1,true) and not edition.copy:find("M7",1,true))
    assert(s.change(saved,siteIndex,crew,saved.bases[siteIndex].head.uid,"Turf"))
    saved.world=saved.bases[siteIndex].vacantUntil
    step(s,saved,0)
    list=s.city.timeline(saved,siteIndex)
    assert(#list==6 and list[1].owner==crew and list[2].owner=="Vacant" and not list[2].name)
    assert(#s.city.timeline(w,siteIndex)==5)
end)
test("Full city ledger and 100 full reports fit the VISE value limits",function()
    local s=setup()
    local w=s.new(51)
    w.news={}
    for i,b in ipairs(w.bases) do
        if catalog.sites[i].retired then continue end
        for n=1,12 do
            w.world+=7200
            b.head.uid+=1000
            b.head.name="Sample Longname-Overton "..n
            s.city.track(w,i)
            s.news(w,"Injury",b.head.name.." was wounded.",i,"Local report.",{person=b.head})
        end
        assert(#s.city.timeline(w,i)==6)
    end
    local function size(v)
        if type(v)=="string" then assert(#v<=16384) end
        local n=1
        if type(v)=="table" then for _,item in pairs(v) do n+=size(item) end end
        return n
    end
    local saved=Mail.storage(w)
    assert(size(saved)<1024 and #w.news==100 and size(w.news)<1024)
    Mail.restore(saved)
    for i,b in ipairs(saved.bases) do
        if not catalog.sites[i].retired then assert(s.city.timeline(saved,i)[1].uid==b.head.uid) end
    end
end)
test("Interviews remember all three answers and an old two-topic refusal after reload",function()
    local s=setup({wars=true})
    local w=s.new(645)
    local b=w.bases[siteIndex]
    local p=s.identity(w,b.owner)
    p.trait="Resourceful"
    local r={intel="41,0,12"}
    local a,due=s.answers(r)
    assert(a[1]==41 and a[2]==0 and a[3]==0 and due==1.2)
    local home=s.command(w,b.owner)[2]
    local empty=w.bases[home]
    s.successor(w,home,empty.head.uid)
    local place=catalog.sites[home].label
    local wait="about "..math.ceil((empty.head.due-w.world)/3600).." hours"
    local seed=w.rng
    w.t=2
    local odds,_,_,i=s.questionChance(w,p,b.owner,"Member","successor",100,r)
    assert(i==home and odds==40 and w.rng==seed)
    for _,key in ipairs({"successor","boss","orders"}) do
        w.rng=100
        local site,tip=s.question(w,p,b.owner,"Member",key,100,r)
        assert(site and tip,key)
        if key=="successor" then
            assert(site==home and tip:find(place,1,true) and tip:find(wait,1,true))
            assert(r.answer=="Vacancy / "..place.." / "..wait)
        end
        r=table.clone(r)
        w.t+=3
    end
    assert(#string.split(r.answer,"\n")==3 and r.answer:find("Vacancy / "..place.." / "..wait,1,true))
    for _,value in ipairs(s.answers(r)) do assert(value==-1) end
    reach(s,w,empty.head.due)
    local fresh={}
    local before=w.rng
    local n,why=s.questionChance(w,p,b.owner,"Member","successor",100,fresh)
    local site,_,reason=s.question(w,p,b.owner,"Member","successor",100,fresh)
    assert(n==0 and why=="noVacancy" and not site and reason==why and before==w.rng and not next(fresh))
    p.grudge=4
    local trust,loyalty=s.attitude(p,"Officer")
    assert(trust==-8 and loyalty==21)
    s.peaceful=function() return "Ally" end
    assert(s.attitude(p,"Officer")==16)
end)
test("John Dog freezes a personal aside on the letter and clears it on the next cycle",function()
    local s=setup()
    local w=s.new(15)
    Mail.init(w)
    w.dogSent=2
    local b=w.bases[siteIndex]
    w.options={discovered=true}
    s.discover(w,siteIndex)
    b.head.beat=1
    s.offer(w,0,0)
    local j=w.job
    assert(j.aside and j.aside:find(b.head.name,1,true) and j.chapter==2)
    local function done()
        assert(Mail.finish(w,j,200,0,false)==2)
        w=Mail.storage(w) Mail.restore(w)
    end
    done()
    assert(w.dogNotes:find(j.aside,1,true))
    j.aside=nil w.dogSent=103 Mail.init(w)
    done()
    assert(not w.dogNotes)
    for _,n in ipairs({1,39,49,50}) do assert(not s.city.remark(w,{chapter=n},b)) end
    b.head.beat=nil
    w.world+=4*86400
    assert(s.city.remark(w,{chapter=8},b):find("4 days",1,true))
    w.lastReceipt=w.world
    assert(not s.city.remark(w,{chapter=8},b))
    local last=b.head.name
    s.successor(w,siteIndex,b.head.uid)
    reach(s,w,b.head.due)
    local note=s.city.remark(w,{chapter=6,site=siteIndex},b)
    assert(note and note:find(last,1,true))
end)
test("Earlier coverage follows one rival across sites but never links a stranger with the same name",function()
    local s=setup()
    local w=s.new(751)
    w.news={}
    local a,b=w.bases[1].head,w.bases[2].head
    b.name=a.name
    s.news(w,"Injury",a.name.." was hurt.",1,nil,{person=a})
    w.world+=7200
    s.news(w,"Survivor",a.name.." survived.",1,nil,{person=a})
    assert(w.news[1].copy:find("2 hours",1,true))
    s.news(w,"Injury",b.name.." was hurt.",2,nil,{person=b})
    s.news(w,"Contracts","Private")
    s.news(w,"Death",a.name.." died.",2,nil,{person=a})
    local visible=s.stories(w)
    assert(#visible==4 and s.city.related(visible,1)==3 and s.city.related(visible,3)==4)
    assert(not s.city.related(visible,2) and not s.city.related(visible,4))
end)
test("A raid makes one lead and keeps the contacts, casualties and staffing records",function()
    local s=setup()
    local w=s.new(223)
    w.news={}
    local b=w.bases[siteIndex]
    local guard=meetGuard(s,w,siteIndex)
    local rival=b.head
    s.news(w,"Reunion","An uneventful reunion.",siteIndex,nil,{person=guard,reunion=true})
    s.news(w,"Wire","Talks ended.",siteIndex,nil,{meeting=guard.name})
    s.news(w,"Recruit","A guard joined.",siteIndex,nil,{person=guard})
    s.news(w,"Dispute","M7 moving on "..pos.label..".",siteIndex)
    s.news(w,"Injury","A guard was injured.",siteIndex,nil,{person=guard})
    s.news(w,"Survivor","A guard survived.",siteIndex,nil,{person=guard})
    assert(#w.news==6 and s.stories(w)[1].who=="Territory")
    s.news(w,"Injury","The leader was injured.",siteIndex,nil,{person=rival})
    s.news(w,"Death","The leader died.",siteIndex,nil,{person=rival})
    s.successor(w,siteIndex,rival.uid)
    local paper=s.stories(w)
    assert(#w.news==9 and #paper==1 and paper[1].who=="Succession")
    assert(paper[1].copy:find("death of "..rival.name,1,true))
    guard.tier=1 guard.escaped=2
    reach(s,w,b.head.due)
    paper=s.stories(w)
    assert(#paper==2 and paper[1].headline=="Twice a survivor, now in charge" and s.city.related(paper,1)==2)
    assert(paper[1].actor==guard.uid and paper[1].copy:find(pos.label,1,true))
end)
test("The last address takes precedence over the ordinary territory change",function()
    local s=setup()
    local w=s.new(789)
    w.news={}
    local owner=w.bases[siteIndex].owner
    for i,b in ipairs(w.bases) do if b.owner==owner and i~=siteIndex then b.owner="M7" end end
    assert(s.change(w,siteIndex,"M7",w.bases[siteIndex].head.uid,"Dispute"))
    local paper=s.stories(w)
    assert(#paper==1 and paper[1].headline:find("last address") and paper[1].context:find("M7"))
end)
test("A fallen foreman cannot come back when the invading family loses its last post",function()
    local s=setup()
    local w=s.new(516)
    local b=w.bases[28]
    local person=s.identity(w,"Crew")
    person.originCrew="Civilian" person.fallen=true
    b.owner="Crew" b.head=person
    for _,q in ipairs(w.bases) do if q.owner=="Kolt" then q.owner="M7" end end
    w.war={site=28,uid=person.uid,attacker="Kolt",ends=w.t,leaderDown=true,lost=1,defeated=0}
    s.resolve(w,nil)
    assert(not w.war and b.owner=="Crew" and b.head.due>w.world and b.head.uid~=person.uid)
    assert(not s.crew.find(w,person.uid) and s.valid(w))
end)
print("All campaign tests passed",passed)

