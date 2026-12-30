-- Family operating cash lives in the simulation. Crew payroll and the player's wallet are separate.
return function(C,cfg)
    local T={cap=1000000,familyCap=25000}
    local function money(n)
        return "$"..tostring(n):reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,","")
    end
    function T.post(f,delta,why,player)
        local before=f.funds
        -- Only explicit player credits can build the larger reserve. A debit
        -- must never discard an existing balance above the old ceiling.
        local ceiling=if player then T.cap else T.familyCap
        f.funds=math.clamp(before+delta,0,math.max(before,ceiling))
        if why and before~=f.funds then f.change=f.funds-before f.reason=why end
    end
    local function overhead(site)
        return 5*math.floor(site.rate/20+.5)
    end
    local function bonus(b)
        return if b.head.trait=="Resourceful" then 25 else 0
    end
    local function replacements(f,n)
        return 20*math.min(n,math.max(0,36-f.men))+3*math.min(n*4,math.max(0,100-f.supply))
    end
    function T.income(f,b,site,amount,n)
        -- Crew revenue is paid once, through payroll. A deposit transfers it
        -- into reserves. Rivals continue to accrue directly to their funds.
        if b.owner~=C.player then
            local cost=n*overhead(site)+replacements(f,n)
            T.post(f,amount+n*bonus(b)-cost)
        end
        f.men=math.min(36,f.men+n)
        f.supply=math.min(100,f.supply+n*4)
    end
    function T.summary(w,t,budget)
        local f=w.families[t.id]
        local gross,cost,count=0,0,0
        for i,b in ipairs(w.bases) do
            local site=C.sites[i]
            if b.owner==t.id and not b.vacantUntil and not b.tasks and not site.retired then
                gross+=site.rate+bonus(b)
                cost+=overhead(site)
                count+=1
            end
        end
        t.members=f.men t.supply=f.supply t.reserve=f.funds t.pressure=f.heat
        t.siteCount=count t.fundsText=money(f.funds)
        t.upkeep=if budget then budget.wages or 0 else cost+replacements(f,count)
        t.rate=if budget then budget.net else gross-t.upkeep
        if type(f.reason)=="string" and type(f.change)=="number" then
            t.cashLabel=f.reason t.cashGain=f.change>0
            t.cashChange=(if t.cashGain then "+" else "-")..money(math.abs(f.change))
        end
    end
    function T.tier(f)
        return if f.funds>=15000 then 3 elseif f.funds>=7500 then 2 elseif f.funds>=2500 then 1 else 0
    end
    function T.power(f)
        return math.min(9,math.sqrt(math.max(0,f.funds)/T.familyCap)*9)
    end
    function T.raidCost(f) return 240+150*T.tier(f) end
    function T.launch(w)
        local a=w.war
        if a.support~=nil then return end
        local f=w.families[a.attacker]
        a.support=T.tier(f)
        T.post(f,-T.raidCost(f),if a.support==0 then "Raid" else "Raid and reinforcements")
    end
    function T.vehicle(w,id)
        local f=w.families[id]
        if not f or id==C.player or (f.carAt and w.t-f.carAt<cfg.payEvery) then return end
        T.post(f,-45,"Site vehicle")
        f.carAt=w.t
    end
    local jobs={Patrol="Patrol",Skirmish="Street clash",DriveBy="Drive-by",Ambush="Ambush",
        Reprisal="Retaliation",Extortion="Collection",Deal="Delivery",Execution="Hit"}
    function T.plan(w,e)
        if not e.visiting or e.quiet or not jobs[e.kind] then return end
        local funds=w.families[e.owner].funds
        if e.kind=="DriveBy" and funds<280 then e.kind="Skirmish" e.party=4 end
        if e.kind=="Patrol" or e.kind=="Reprisal" then
            e.party=math.min(e.party,math.max(1,math.floor((funds-30)/25)))
        end
    end
    function T.deploy(w,e,actors)
        local label=jobs[e.kind]
        if not actors or not label or not e.visiting or e.quiet or e.billed then return end
        local own,other=0,0
        for _,a in ipairs(actors) do
            if a.civilian then continue end
            if a.other then other+=1 else own+=1 end
        end
        if own==0 then return end
        e.billed=true
        if e.owner~=C.player then
            local price=if e.kind=="DriveBy" then 280 elseif e.kind=="Deal" then 90 else 30+25*own
            T.post(w.families[e.owner],-price,label)
        end
        if other>0 and e.rival and e.rival~=C.player then
            T.post(w.families[e.rival],-30-25*other,"Street clash")
        end
    end
    function T.complete(w,e)
        if not e.billed or e.settled or e.owner==C.player then return end
        e.settled=true
        if e.kind=="Deal" then T.post(w.families[e.owner],185,"Deal closed")
        elseif e.kind=="Extortion" then T.post(w.families[e.owner],120,"Protection money") end
    end
    return T
end
