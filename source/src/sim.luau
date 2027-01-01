-- The campaign only knows site indices and persistent people. No game handles go to disk.
local function campaign(C, cfg)
    local S = {}
    local travel=Transit or require("./transit")
    S.moving=travel.moving
    S.away=travel.away
    local E=if personnel then personnel.encounters else require("./encounters")
    local enabled=(if components then components.features else require("./features")).on
    S.enabled=enabled
    local tactics=if Extended then Extended.tactics else require("./tactics")
    local pocket=if Extended then Extended.circumstances else require("./circumstances")
    local bonds=if Extended then Extended.bonds else require("./bonds")
    S.tactics=tactics
    -- Keep the original jitter roll and RNG sequence. Only new intervals
    -- are scaled, never a persisted deadline or time already elapsed.
    function S.streetDelay(jitter)
        return (if jitter then cfg.eventGap+jitter else cfg.firstEvent)*(cfg.streetIntervalScale or 1)
    end
    function S.loss(w,...)
        if enabled(w,"funerals") then return E.loss(w,...) end
    end
    function S.memorial(w,...)
        if enabled(w,"funerals") then return E.memorial(w,...) end
    end
    local bank=(if personnel then personnel.economy else require("./economy"))(C,cfg)
    S.bank=bank
    local city=(if content then content.chronicle else require("./chronicle"))(C,S)
    local jobs=(if content then content.contracts else require("./contracts"))(C,cfg,S)
    S.hunts=if content then content.hunts else require("./hunts")
    S.contracts=jobs
    S.city=city
    local crew=(if personnel then personnel.crew else require("./crew"))(C,S)
    S.crew=crew
    S.runs=(if Extended then Extended.runs else require("./runs"))(C,S,cfg,if personnel then personnel.venues else require("./venues"))
    local CREW = C.player
    local teams=table.clone(C.rivals)
    table.insert(teams,CREW)
    S.teams=teams
    local function pair(a,b)
        return if a<b then a.."/"..b else b.."/"..a
    end
    function S.relation(w,a,b)
        return w.relations[pair(a,b)] or -25
    end
    local function feud(w,a,b,change)
        w.relations[pair(a,b)]=math.clamp(S.relation(w,a,b)+change,-100,100)
    end
    local traits = {"Cautious", "Hotheaded", "Resourceful", "Loyal", "Bold"}
    local function pick(w, n)
        w.rng = (w.rng * 48271) % 2147483647
        return (w.rng % n) + 1
    end

    local function rollOfficer(w,owner)
        local g = C.groups[owner]
        local name
        for _ = 1, 20 do
            name = g.first[pick(w,#g.first)] .. " " .. g.last[pick(w,#g.last)]
            local used = false
            for _, b in ipairs(w.bases) do
                if b.head.name == name then used = true end
            end
            if not used then break end
        end
        return name,traits[pick(w,#traits)]
    end

    -- Quiet world news can appear in the journal without interrupting gameplay.
    -- Freeze the facts when a report breaks. Reading it later must not replace
    -- yesterday's family, officer or territory count with today's.
    local topics={Rival="Personal rivalries",Death="Casualties",Injury="Injuries",Survivor="Survivors",Promotion="Promotions",
        Succession="New leadership",Recruit="Recruitment",Dispute="Territory dispute",Turf="Change of hands",
        Raid="Raid",["Raid underway"]="Raid underway",["Defend your turf"]="Raid underway",
        ["Takeover failed"]="Defense",Vacant="Power vacuum",["Crew arrival"]="New ownership",
        Betrayal="Power struggles",Ambush="Ambushes",Funeral="In memoriam",Extortion="Protection rackets",
        Execution="Captives",Deal="Exchanges",Wounded="Survivors",Defection="Defections",Informant="Sources",
        DriveBy="Drive-by shootings",Skirmish="Street clashes",
        Meeting="Meetings",Reprisal="Reprisals",Wire="Street report",Reunion="Familiar faces",
        Weather="Weather",Search="Police",Fire="Fire watch",Wildlife="Wildlife"}
    function S.public(e)
        return topics[e.who] and not e.text:find("Get close",1,true) and not e.text:find("up ahead",1,true)
    end
    function S.topic(e) return topics[e.who] or e.who end
    function S.stories(w)
        local list=city.edition(w.news)
        if #list==0 then
            local top,n,second,m
            for _,id in ipairs(teams) do
                local count=#S.land(w,id)
                if count>(n or 0) then second,m=top,n top,n=id,count
                elseif count>(m or 0) then second,m=id,count end
            end
            if top then
                local i=S.command(w,top)[1]
                local independent=top=="Independent"
                local cover=if independent then "The largest slice of Leonida belongs to no single family. Independent crews account for "..n.." of the "..C.siteCount.." operations we follow."
                    else "Our survey puts "..C.groups[top].label.." at the top of the list with "..n.." of the "..C.siteCount.." operations in Leonida."
                local head=w.bases[i].head
                local detail=if head.due then " The most valuable of those addresses, "..C.sites[i].label..", has no one in charge." else " At the most lucrative of those addresses, "..C.sites[i].label..", "..head.name.." runs the place."
                table.insert(list,{who="Territory",headline=if independent then "Who owns Leonida?" else "The balance of power",place="Leonida",time=w.t,
                    text=cover..detail,
                    context=if second then C.groups[second].label.." holds "..m..(if m==1 then " site" else " sites")..(if m==n then ", tying for the largest share." elseif independent then ", the most of any one family." else ", the next largest share.") else nil})
            end
        end
        return list
    end
    function S.fileReport(w,e)
        if not enabled(w,"news") then return end
        table.insert(w.news,1,e)
        if #w.news>100 then
            local old=table.remove(w.news)
            if Extended and Extended.records then Extended.records.retire(w,old) end
        end
    end
    function S.news(w,from,body,site,context,facts)
        if not w.news or not enabled(w,"news") then return end
        local e={who=from,text=body,time=math.floor(w.t)}
        if site and S.public(e) then
            local b=w.bases[site]
            local gang=C.groups[b.owner].label
            local place=C.sites[site].label
            e.place=place
            if from=="Vacant" then
                e.text=place.." is changing hands. The new management is due tomorrow."
            elseif from=="Crew arrival" then e.text="Your crew has taken charge of "..place.."."
            elseif from=="Dispute" and body:find(" took ",1,true) then e.headline=place.." changes hands"
            elseif from=="Raid" then e.headline="Raiders leave without "..place
            elseif from=="Succession" then e.headline=(if b.head.due then "Vacancy at " else "New leadership at ")..place
            elseif from=="Survivor" then e.headline="A survivor at "..place end
            if not context and b.owner~="Vacant" then
                local n=#S.land(w,b.owner)
                if b.head.due then
                    context=gang.." held "..place.." with no leader."
                elseif from=="Succession" or from=="Recruit" or from=="Promotion" then
                    context=gang.." held "..n..(if n==1 then " operation" else " operations").." at the time."
                elseif from=="Death" or from=="Injury" or from=="Survivor" then
                    context=place.." was one of "..n.." sites held by "..gang.."."
                    if from=="Survivor" then context..=" The encounter left a grudge." end
                else
                    context=b.head.name.." was in charge at "..place.." for "..gang.."."
                end
            end
            e.context=context
        end
        if S.public(e) then
            e.context=context
            city.report(w,e,site,facts)
            if facts and facts.pawn then
                e.context=facts.person.name.." used your alliance to climb the ranks of "..C.groups[w.bases[site].owner].label..". Once the post was theirs, they cut you loose."
            end
        end
        S.fileReport(w,e)
    end
    function S.say(w, from, body,site,context,signal,facts)
        S.news(w,from,body,site,context,facts)
        w.seq += 1
        table.insert(w.feed, 1, {who=from, text=body, time=math.floor(w.t),signal=signal})
        if #w.feed > 22 then table.remove(w.feed) end
    end

    -- Campaign IDs survive despawns. Ordinary members get an ID on encounter.
    -- Names and temperament are deterministic and don't consume the simulation RNG.
    local activeWorld,assign,initNames,assigned,records
    function S.releaseNames()
        activeWorld,assign,assigned,records=nil,nil,nil,nil
    end
    function S.bindNames(w,journal)
        if not initNames then
            initNames=if personnel then Neighborhoods(C,personnel.given)
                else require("./neighborhoods")(C,require("./givennames"))
        end
        activeWorld,records=w,journal
        assign,assigned=initNames(w,journal.names,S.factionLabels)
        if journal.reserve then journal.assigned=assigned end
        journal:members(S.factionLabels,assign)
    end
    function S.identity(w,owner,id,male,x,y,original)
        local fresh=not id
        if not id then w.serial+=1 id=w.serial end
        local g=C.groups[owner]
        local name=original
        if not name and w and w==activeWorld and owner~="Animal" then
            if fresh then name=assign(id,owner,male,x,y)
            elseif records.index[id] then
                local row=records:lookup(id)
                name=row and row.name
            else name=assigned[id] end
        end
        if not name then
            g=if g and g.first then g else C.groups.Crew
            local n=(id*48271)%2147483647
            local first=g.first
            if male==false then
                local pools=if personnel then personnel.given else require("./givennames")
                first=string.split((pools[owner] or pools.General)[1]," ")
            end
            name=first[n%#first+1].." "..g.last[math.floor(n/#first)%#g.last+1]
        end
        return {uid=id,name=name,grudge=0,wins=0,trait=traits[id%#traits+1],female=male==false or nil}
    end
    -- Only new recruits to an open post roll a look. Returning veterans and
    -- promotions retain the name and model attached to their existing UID.
    function S.newMember(w,owner)
        local model=C.pickWoman(owner,w.rng+w.serial+1)
        local p=S.identity(w,owner,nil,not model)
        if model then p.look=model:upper() end
        return p
    end
    -- Discoverable labels sometimes describe the whole faction. Only reserve
    -- the built-in labels, never a player's custom crew name or partial match.
    S.factionLabels={s4s="S4S"}
    for _,id in ipairs(C.rivals) do S.factionLabels[C.groups[id].label:lower()]=id end
    function S.personalName(uid,name)
        local id=type(name)=="string" and S.factionLabels[name:lower()]
        if id and type(uid)=="number" and uid>0 then return S.identity(nil,id,uid).name end
        return name
    end
    local function repair(p,w)
        if type(p)~="table" or not p.uid or not p.name then return end
        local family=S.factionLabels[p.name:lower()]
        if not family then return end
        local row=w==activeWorld and records:lookup(p.uid)
        p.name=if row then row.name elseif w==activeWorld then assign(p.uid,family,not C.isWoman(p)) else S.personalName(p.uid,p.name)
    end
    function S.updateNames(w)
        -- Use the original UID even after a transfer. No rerolls, new IDs or
        -- edits to historical prose, payment records or the crew label.
        for _,b in ipairs(w.bases) do
            repair(b.head,w) repair(b.next,w) repair(b.localMember,w)
            for _,p in ipairs(b.vets or {}) do repair(p,w) end
        end
        for _,list in ipairs({w.links or {},w.locals or {},w.displaced or {},w.crew or {}}) do
            for _,p in ipairs(list) do repair(p,w) end
        end
        repair(w.job,w) repair(w.retired,w) repair(w.reply,w)
        S.hunts.restoreRadius(w.job)
        S.hunts.restoreRadius(w.reply)
        S.hunts.restoreRadius(w.retired)
        -- Upgrade only unused 0.1.1 names. Keep contract targets, past contacts and published names.
        if w.rosterVersion then return end
        for i,b in ipairs(w.bases) do
            if b.owner~="S4S" or (w.claim and w.claim.site==i) then continue end
            for _,p in ipairs({b.head,b.next}) do
                if p.due or p.hurtAt or p.metAt or p.grudge>0 or p.wins>0 or (w.job and w.job.uid==p.uid) then continue end
                local known=false
                for _,e in ipairs(w.feed) do if e.text:find(p.name,1,true) then known=true break end end
                if not known then p.name=S.identity(w,b.owner,p.uid).name end
            end
        end
        w.rosterVersion=2
    end
    local function veteran(b,id)
        if b.vets then
            for _,p in ipairs(b.vets) do if p.uid==id then return p end end
        end
    end
    function S.roster(w,i,id,posted)
        local b=w.bases[i]
        if not id or id<=0 then return end
        if id==b.head.uid then return b.head end
        if b.localMember and b.localMember.uid==id then return b.localMember end
        for _,p in ipairs(w.displaced or {}) do
            if p.uid==id and p.family==b.owner then return p end
        end
        -- A street casting has an identity before anyone actually sees it.
        -- Do not fill the permanent roster when a cast fails or goes unseen.
        local e=w.event
        if not posted and e and e.site==i and e.member and e.member.uid==id then return e.member end
        return veteran(b,id)
    end
    -- No pre-filled posts below the officer. Retain real contacts, preferentially
    -- keeping those with history when the active encounter pool fills up.
    local function merit(p)
        return p.wins*4+p.grudge+(if p.hurtAt then 3 else 0)+(p.tier or 0)*6
    end
    function S.contact(w,i,p)
        local b=w.bases[i]
        if b.vacantUntil or S.roster(w,i,p.uid,true) then return end
        b.vets=b.vets or {}
        if #b.vets>=8 then
            local worst=1
            for n,q in ipairs(b.vets) do
                local r=b.vets[worst]
                if (r.tier and not q.tier) or ((not r.tier)==(not q.tier) and merit(q)<merit(r)) then worst=n end
            end
            if not p.tier and (b.vets[worst].tier or merit(p)<merit(b.vets[worst])) then return end
            local old=table.remove(b.vets,worst)
            if old.tier and S.retireRival then S.retireRival(old) end
        end
        table.insert(b.vets,p)
    end
    function S.upgradeMembers(w,known)
        -- Old campaigns kept a backup officer at every site. Only carry an
        -- actual contact forward, without changing their UID or evicting a
        -- veteran to make room. The journal and all past reports stay intact.
        local function keep(p)
            local id=p.uid
            if p.due or p.fallen then return false end
            local row=w==activeWorld and known[id] and records:lookup(id)
            if row and row.status=="Dead" then return false end
            local seen=known[id] or p.tier or p.recruited or p.metAt or p.hurtAt or p.escaped or p.beat or p.grudge>0 or (p.wins or 0)>0
            for _,r in ipairs(w.links or {}) do
                if r.uid==id then
                    if r.dead then return false end
                    seen=true
                elseif r.friend==id then seen=true end
            end
            if w.event and (w.event.person==id or w.event.friend==id) then seen=true end
            for _,g in ipairs(w.claim and w.claim.guards or {}) do
                if g.uid==id then return not g.dead end
            end
            return seen
        end
        for i,b in ipairs(w.bases) do
            local old=b.next
            b.next=nil
            if old and not b.vacantUntil and keep(old) and not S.roster(w,i,old.uid) then
                b.vets=b.vets or {}
                table.insert(b.vets,old)
            end
            if b.soldiers then
                for id in b.soldiers:gmatch("%d+") do
                    local uid=tonumber(id)
                    if known[uid] then S.contact(w,i,S.identity(w,b.owner,uid)) end
                end
                b.soldiers=nil
            end
            if b.localMember then
                local p=b.localMember
                b.localMember=nil
                S.contact(w,i,p)
            end
        end
    end
    -- Reuse living defenders by ID when returning to a streamed operation.
    function S.line(w,i)
        local b=w.bases[i]
        local list={}
        if w.claim and w.claim.site==i then
            for _,g in ipairs(w.claim.guards or {}) do
                if not g.dead then table.insert(list,S.roster(w,i,g.uid) or S.identity(w,b.owner,g.uid)) end
            end
        else
            for _,p in ipairs(b.vets or {}) do if p.tier then table.insert(list,p) end end
            for _,p in ipairs(b.vets or {}) do if not p.tier then table.insert(list,p) end end
        end
        return list
    end
    -- A survivor can fill a future vacancy close to where they were hurt.
    function S.localSurvivor(w,person,x,y,model)
        local site,best=nil,2500^2
        for i,b in ipairs(w.bases) do
            if b.owner~=CREW and not b.vacantUntil then
                local p=C.sites[i]
                local d=(p.x-x)^2+(p.y-y)^2
                if d<best then best=d site=i end
            end
        end
        if not site then return end
        S.forgetLocal(w,person.uid)
        w.locals=w.locals or {}
        table.insert(w.locals,{uid=person.uid,name=person.name,look=model,site=site,owner=w.bases[site].owner,t=math.floor(w.t)})
        if #w.locals>12 then table.remove(w.locals,1) end
    end
    function S.forgetLocal(w,id)
        if not w.locals then return end
        for n,p in ipairs(w.locals) do if p.uid==id then table.remove(w.locals,n) break end end
        if #w.locals==0 then w.locals=nil end
    end
    local function hire(w,b,i)
        if w.locals and b.owner~=CREW then
            for n=#w.locals,1,-1 do
                local p=w.locals[n]
                if w.bases[p.site].owner~=p.owner then table.remove(w.locals,n)
                elseif p.owner==b.owner and w.t-p.t>=90 and (not S.stillHere or not S.stillHere(p.uid)) then
                    if pick(w,100)<=35 then
                        S.forgetLocal(w,p.uid)
                        local a=S.identity(w,"Civilian",p.uid)
                        a.name=p.name or a.name
                        a.look=p.look
                        a.grudge=2 a.hurtAt=p.t a.recruited=true a.escaped=1
                        if S.onRecruit then S.onRecruit(i,a) end
                        return a
                    end
                    break
                end
            end
        end
        return S.newMember(w,b.owner)
    end
    local function candidate(w,i,owner)
        local best,source,index,score
        local function consider(pool,localSite)
            for n,p in ipairs(pool or {}) do
                if p.defected or p.due or p.fallen or p.family and p.family~=owner or w.event and (w.event.person==p.uid or w.event.friend==p.uid) then continue end
                if not localSite and S.stillHere and S.stillHere(p.uid) then continue end
                local value=merit(p)+(if localSite then 2 else 0)
                if not best or value>score then best,source,index,score=p,pool,n,value end
            end
        end
        consider(w.displaced,false)
        for k,b in ipairs(w.bases) do
            if b.owner==owner and (k==i or not i) and not (w.claim and w.claim.site==k) then
                consider(b.vets,k==i)
            end
        end
        if best then
            table.remove(source,index)
            if source==w.displaced and #source==0 then w.displaced=nil end
            best.family=nil best.origin=nil
        end
        return best
    end
    -- Vacancies live on the post, never in the roster. A change of owner
    -- discards the old appointments along with the old garrison.
    local function appointment(w)
        return w.world+3600*(cfg.promotionMin+pick(w,cfg.promotionMax-cfg.promotionMin+1)-1)
    end
    local function emptyPost(w,i)
        return {uid=-2*i,name="Vacant",trait="",grudge=0,wins=0,due=appointment(w)}
    end
    function S.replace(w,i,uid)
        local b=w.bases[i]
        if b.vacantUntil or uid<=0 then return end
        if S.retireRival then S.retireRival({uid=uid}) end
        for n,p in ipairs(w.displaced or {}) do
            if p.uid==uid then
                table.remove(w.displaced,n)
                if #w.displaced==0 then w.displaced=nil end
                return
            end
        end
        if b.localMember and b.localMember.uid==uid then b.localMember=nil return end
        for n,p in ipairs(b.vets or {}) do
            if p.uid==uid then table.remove(b.vets,n) break end
        end
    end

    local function post(w,i,owner,initial)
        -- Keep the starting cast and the exact campaign draw sequence.
        local name,trait=rollOfficer(w,owner)
        local model=not initial and C.pickWoman(owner,w.rng+w.serial+1)
        local head=S.identity(w,owner,nil,not model,nil,nil,if model then nil else name)
        head.trait=trait
        if model then head.look=model:upper() end
        w.bases[i]={owner=owner,head=head,paidAt=w.t,since=w.t}
    end

    function S.new(seed)
        local w = {version=1, rosterVersion=2, rng=math.floor(math.abs(seed)) % 2147483646 + 1,
            t=0, serial=0, bases={}, families={}, feed={}, seq=0, pending=0, banked=0,
            jobs=0, takes=0, rep=0, offerAt=cfg.firstText, warAt=cfg.firstWar, raidClock=1,
            encounterAt=S.streetDelay(), lastOffer=0, world=0, relations={}, tension=25,fire=cfg.fireMin}
        for _, id in ipairs(teams) do
            w.families[id]={funds=700, heat=0, loss=0, wins=0, revenge=0,men=18,supply=65}
        end
        for i, site in ipairs(C.sites) do post(w,i,site.owner,true) end
        S.retireSites(w)
        return w
    end

    local ranks={Boss=4,Captain=3,Lieutenant=2,Enforcer=1}
    -- Only a real unfilled appointment is leaderless. A missing entity,
    -- a site awaiting GTA objectives and the crew handoff are unrelated.
    function S.vacantPost(w,i)
        local b=w.bases[i]
        return b~=nil and not C.sites[i].retired and b.owner~=CREW and w.families[b.owner]~=nil
            and not b.vacantUntil and not b.tasks and not (w.war and w.war.site==i)
            and b.head.uid==-2*i and type(b.head.due)=="number" and b.head.due>0
    end
    function S.valid(w)
        if type(w)~="table" or w.version~=1 or type(w.bases)~="table" or #w.bases~=#C.sites
            or type(w.feed)~="table" or type(w.families)~="table" then return false end
        if not crew.upgrades.valid(w) then return false end
        if type(w.relations)~="table" or (w.offerWorld~=nil and type(w.offerWorld)~="number") then return false end
        for _, key in ipairs({"t","serial","rng","pending","banked","seq","world","tension","fire","warAt","encounterAt",
            "lastOffer","rep","jobs","takes","offerAt"}) do
            if type(w[key])~="number" or w[key]<0 then return false end
        end
        for _,key in ipairs({"wagePeriod","wageLeft","signingFees"}) do
            local v=w[key]
            if v~=nil and (type(v)~="number" or v<0 or v%1~=0) then return false end
        end
        for _,id in ipairs(teams) do
            local f=w.families[id]
            if type(f)~="table" then return false end
            for _,key in ipairs({"funds","heat","men","supply","revenge","loss","wins"}) do
                if type(f[key])~="number" then return false end
            end
        end
        for i,b in ipairs(w.bases) do
            if type(b)~="table" or not C.groups[b.owner] or type(b.paidAt)~="number" then return false end
            if modules and not modules.gameplay.home.valid(b) then return false end
            if b.tasks and (type(b.tasks)~="string" or not b.tasks:match("^%d+/%d+$") or b.vacantUntil or b.owner==CREW) then return false end
            for _,k in ipairs({"head","next"}) do
                local p=b[k]
                if k=="next" and p==nil then continue end -- old save format only
                if type(p)~="table" or type(p.uid)~="number" or type(p.name)~="string" or
                    type(p.grudge)~="number" or type(p.trait)~="string" then return false end
                if p.due~=nil or p.uid<=0 then
                    if type(p.due)~="number" or p.due<0 or p.uid~=-2*i-(if k=="next" then 1 else 0) then return false end
                end
                if (p.rankAt~=nil or p.oldRank~=nil) and (k~="head" or p.due or b.owner==CREW or type(p.rankAt)~="number" or not ranks[p.oldRank]) then return false end
            end
        end
        if w.job and (type(w.job)~="table" or (not w.bases[w.job.site] and not S.hunts.valid(w.job)) or type(w.job.fee)~="number"
            or type(w.job.bonuses)~="table" or type(w.job.flags)~="table") then return false end
        if w.war and (type(w.war)~="table" or not w.bases[w.war.site] or not w.families[w.war.attacker] or type(w.war.ends)~="number") then return false end
        if w.war and not travel.valid(C,w.war) then return false end
        if w.war and w.war.wave~=nil and (type(w.war.wave)~="number" or w.war.wave<3 or w.war.wave>12 or w.war.wave%1~=0) then return false end
        if w.war and w.war.released~=nil then
            local r=w.war
            if not r.wave or type(r.released)~="number" or r.released<1 or r.released>r.wave or r.released%1~=0 then return false end
            for _,k in ipairs({"nextPush","pushPosts","pushLoss"}) do
                if r[k]~=nil and (type(r[k])~="number" or r[k]<0) then return false end
            end
        end
        if not tactics.valid(w) then return false end
        if w.claim and (type(w.claim)~="table" or not w.bases[w.claim.site] or w.bases[w.claim.site].head.uid~=w.claim.uid) then return false end
        if w.claim and (w.claim.vacant or w.bases[w.claim.site].head.due) then
            local cl=w.claim
            if cl.vacant~=true or not S.vacantPost(w,cl.site) or type(cl.roll)~="number" or cl.roll%1~=0
                or cl.roll<1 or cl.roll>100 or type(cl.guards)~="table" or #cl.guards==0 then return false end
            for _,g in ipairs(cl.guards) do
                if type(g)~="table" or type(g.uid)~="number" or g.uid<=0 or g.uid%1~=0 then return false end
            end
        end
        if w.clean and (type(w.clean)~="table" or not w.claim or w.clean.site~=w.claim.site or w.clean.uid~=w.claim.uid
            or type(w.clean.chapter)~="number" or type(w.clean.reward)~="number" or w.clean.reward<=0) then return false end
        if w.transfer and (type(w.transfer)~="table" or type(w.transfer.amount)~="number" or type(w.transfer.before)~="number"
            or w.transfer.amount<1 or w.transfer.amount>w.pending) then return false end
        if w.payAt~=nil and (type(w.payAt)~="number" or w.payAt<0 or w.payAt%1~=0) then return false end
        if w.homeMoveAt~=nil and (type(w.homeMoveAt)~="number" or not (w.homeMoveAt>=0 and w.homeMoveAt<math.huge)) then return false end
        if w.johnCredits~=nil then
            if type(w.johnCredits)~="table" then return false end
            local credits=if w.transfer then w.transfer.amount else 0
            for _,c in ipairs(w.johnCredits) do
                if type(c)~="table" or type(c.amount)~="number" or c.amount<=0 or type(c.at)~="number" then return false end
                credits+=c.amount
            end
            if credits>w.pending then return false end
        end
        return true
    end

    function S.land(w, id)
        local list, rate = {},0
        for i,b in ipairs(w.bases) do
            if b.owner==id and not C.sites[i].retired then table.insert(list,i) rate+=if id==CREW then crew.rate(w,i) else C.sites[i].rate end
        end
        return list,rate
    end

    -- A site is the stable branch identifier, even after a succession.
    function S.command(w,id)
        local list=S.land(w,id)
        table.sort(list,function(i,j)
            local a,b=C.sites[i].rate,C.sites[j].rate
            return if a==b then i<j else a>b
        end)
        return list
    end

    function S.lieutenants(n)
        return math.clamp(math.ceil((n-2)/4),0,6)
    end
    local function naturalRank(w,i)
        local b=w.bases[i]
        if b.owner==CREW then return if b.head.originCrew then "Manager" else "Foreman" end
        local above,total=0,0
        for j,other in ipairs(w.bases) do
            if other.owner==b.owner then total+=1 end
            if other.owner==b.owner and (C.sites[j].rate>C.sites[i].rate or
                (C.sites[j].rate==C.sites[i].rate and j<i)) then above += 1 end
        end
        return if above==0 then "Boss" elseif above==1 then "Captain"
            elseif above<2+S.lieutenants(total) then "Lieutenant" else "Enforcer"
    end

    function S.rank(w,i)
        local p=w.bases[i].head
        return if p.rankAt then p.oldRank else naturalRank(w,i)
    end
    local function activeSite(w,id)
        local best
        for i,b in ipairs(w.bases) do
            if b.owner==id and not b.head.due and not (w.claim and w.claim.site==i)
                and (not best or C.sites[i].rate>C.sites[best].rate) then best=i end
        end
        return best
    end

    function S.live(w,j)
        if not j then return false end
        if j.hunt then return S.hunts.valid(j) end
        local b=w.bases[j.site]
        return b~=nil and not b.vacantUntil and not b.head.due and b.head.uid==j.uid and (j==w.job or b.owner==j.owner)
    end

    local function nextOffer(w)
        w.offerAt=w.t
        w.offerInterval=cfg.betweenJobs
        w.offerWorld=w.world+cfg.betweenJobs
    end
    local function retire(w,why,status)
        local j=w.job
        -- A pass defers this exact set of terms. Closed contracts never resume.
        w.retired=if status=="Passed" then j else {name=j.name,site=j.site,aside=j.aside,hunt=j.hunt}
        w.retired.status=status or "Closed"
        w.job=nil
        nextOffer(w)
        S.say(w,"Contracts",why)
    end

    function S.pass(w)
        if not w.job or (not w.job.active and not enabled(w,"contracts")) then return end
        local j=w.job
        if not j.hunt and not j.active and S.contractChoice and S.live(w,j) then S.contractChoice(w.bases[j.site].head,j.site,"pass") end
        retire(w, if j.active then "Contract closed." else "I'll check back in two hours.",if j.active then "Abandoned" else "Passed")
    end
    function S.canSpare(w,uid)
        local j=w.job
        return j and not j.hunt and j.active and j.uid==uid and S.live(w,j) and not w.claim and not (w.war and w.war.site==j.site)
            and not (w.event and w.event.field) and w.bases[j.site].owner==j.owner
            and j.owner~=CREW and not w.bases[j.site].head.fallen and S.contractChoice~=nil
    end
    function S.spare(w,uid)
        if not S.canSpare(w,uid) then return false end
        local j=w.job
        local p=w.bases[j.site].head
        S.contractChoice(p,j.site,"mercy")
        jobs.record(w,j,"mercy")
        retire(w,"You let "..j.name.." walk. Truce agreed. No payment.","Spared")
        return true
    end

    local function choose(w, eligible, weight)
        local total, rows=0,{}
        for i,b in ipairs(w.bases) do
            if eligible(i,b) then
                total+=math.max(1,math.floor(weight(i,b)))
                table.insert(rows,{i,total})
            end
        end
        if total==0 then return nil end
        local roll=pick(w,total)
        for _,row in ipairs(rows) do if roll<=row[2] then return row[1] end end
        return nil
    end

    local titles={quiet="Stay unseen",clean="Harm nobody else",cold="No wanted stars",fast="Finish within 90s of contact"}
    titles.identify="Identify before the first hit"
    titles.study="Watch unseen 5s at 18–85 m"
    titles.public="Complete at a street sighting"
    titles.solo="No bodyguard during contact"
    S.titles=titles
    -- Older campaigns stored a remark about the last operation on the next job.
    function S.brief(w,j)
        local current=Mail.preview(2*j.chapter-1)
        if j.note and j.note~=current then S.news(w,cfg.broker.." / Aftermath",j.note) end
        j.note=current
    end
    function S.discovered(w,i)
        return string.find(w.seenSites or "",","..i..",",1,true)~=nil
    end
    function S.discover(w,i)
        if not C.sites[i] or C.sites[i].retired or S.discovered(w,i) then return end
        w.seenSites=(w.seenSites or ",")..i..","
        if w.options and w.options.discovered and not w.job then w.offerAt=math.min(w.offerAt,w.t+2) end
    end
    function S.filterOffers(w,enabled)
        w.options.discovered=enabled
        if not w.job then w.offerAt=math.min(w.offerAt,w.t+2) end
    end
    local function publish(w,j,silent)
        w.retired=nil
        w.job=j
        w.lastOffer=j.site
        if silent then return end
        S.say(w,"Contracts",if j.hunt then j.name.." / "..j.hunt.label..". $"..j.fee.." plus extras." else j.rank.." "..j.name.." at "..C.sites[j.site].label..". $"..j.fee.." plus extras.")
        w.feed[1].letter="offer"
        if cfg.autoAccept then S.accept(w) end
    end
    function S.offer(w, _x, _y,prior)
        if not enabled(w,"contracts") or w.job or (w.offerWorld and w.world<w.offerWorld) then return end
        w.offerWorld=nil w.offerInterval=nil
        if cfg.hunts then
            local j=w.retired
            if j and j.status=="Passed" and S.hunts.valid(j) then j.status=nil
            else
                local held=j and j.status=="Passed" and j.bonuses and j or nil
                j=S.hunts.make(w,Mail.open(w),held,S.storyApi)
            end
            w.reply=nil
            S.brief(w,j)
            publish(w,j,false)
            return
        end
        local function allowed(i,b,returning)
            if not returning and w.options and w.options.discovered and not S.discovered(w,i) then return false end
            return not b.vacantUntil and not b.head.due and b.owner~=CREW and (not w.war or w.war.site~=i) and (not w.claim or w.claim.site~=i) and (not w.plan or w.plan.site~=i)
        end
        -- Older saves only recorded a name and site on a pass. Never attach
        -- old terms to a different officer if the territory changed hands.
        local held=w.retired
        -- A withdrawn address keeps the original terms until a new site qualifies.
        if held and not held.site and held.bonuses then prior=held end
        if not prior and held and held.status=="Passed" and held.uid and S.live(w,held)
            and allowed(held.site,w.bases[held.site],true) then
            held.status=nil
            held.rank=S.rank(w,held.site)
            publish(w,held,false)
            return
        end
        local function weight(_,b)
            return 8+b.head.grudge*18+w.families[b.owner].heat*4
        end
        -- The old draw picks the family. Its compounds get an even second draw.
        local function fresh(k,b) return k~=w.lastOffer and allowed(k,b) and not jobs.cool(w,b.head) end
        local i
        if not prior and held and not held.uid and (held.status=="Passed" or held.status=="Pending") then
            local base=w.bases[held.site]
            if base and base.head.name==held.name and allowed(held.site,base,true) then i=held.site end
        end
        if not i and not prior then i=jobs.personal(w,fresh) end
        if not i then
            local draw=choose(w,fresh,weight)
            if not draw and w.bases[w.lastOffer] and allowed(w.lastOffer,w.bases[w.lastOffer]) and not jobs.cool(w,w.bases[w.lastOffer].head) then draw=w.lastOffer end
            -- A single discovered operation must not strand the campaign.
            if not draw then draw=choose(w,allowed,weight) end
            if not draw then w.offerAt=w.t+30 return end
            local sites={}
            for k,base in ipairs(w.bases) do
                if base.owner==w.bases[draw].owner and fresh(k,base) then table.insert(sites,k) end
            end
            i=if #sites>1 then sites[pick(w,#sites)] else draw
        end
        local b=w.bases[i]
        local rank=S.rank(w,i)
        local fee=math.floor((C.sites[i].rate*5 + (if rank=="Boss" then 850 elseif rank=="Captain" then 450 elseif rank=="Lieutenant" then 325 else 250)
            + w.rep*10 + b.head.grudge*50)/25)*25
        local pool={"quiet","clean","cold","fast"}
        local a=table.remove(pool,pick(w,#pool))
        local c=table.remove(pool,pick(w,#pool))
        local first=w.lastOffer==0
        if first then a,c="quiet","clean" end
        local j={site=i, uid=b.head.uid, name=b.head.name, owner=b.owner, rank=rank, fee=fee,
            bonuses={a,c}, reward=math.floor(fee/100)*25, flags={quiet=true,clean=true,cold=true,fast=true},
            issued=w.t, active=false, lead=pick(w,3)}
        -- Public sightings are occasional, even before the first one has fired.
        if cfg.encounters and cfg.streetGroups and w.rng%100<cfg.sightingChance then j.outing=true end
        if prior then
            j.chapter,j.note,j.issued=prior.chapter,prior.note,prior.issued
            j.bonuses=prior.bonuses
            for _,k in ipairs(j.bonuses) do j.flags[k]=true end
            if not prior.site then j.fee,j.reward,j.active=prior.fee,prior.reward,prior.active end
        else
            w.reply=nil
            j.chapter=Mail.open(w)
            jobs.terms(w,j,b.head,first)
            S.brief(w,j)
        end
        j.aside=city.remark(w,j,b)
        publish(w,j,prior~=nil and prior.status~="Passed")
    end

    function S.accept(w)
        local j=w.job
        if not enabled(w,"contracts") or not S.live(w,j) or j.active then return false end
        if (w.claim and w.claim.site==j.site) or (w.war and w.war.site==j.site) then return false end
        if j.hunt then
            j.active=true
            S.say(w,"Contracts",S.hunts.reminder)
            return true
        end
        jobs.start(w,j,w.bases[j.site].head)
        j.active=true
        local site=C.sites[j.site]
        local label=site.label..(if site.storefront then " / "..site.storefront else "")
        S.say(w,"Contracts",label.."   /   "..(if j.outing then "Watch for a sighting." else "Site marked."))
        return true
    end

    -- A world event can change the target without closing an unanswered letter.
    local function unavailable(w,i,uid)
        local j=w.job
        if not j or j.site~=i or j.uid~=uid then return end
        if j.active then retire(w,"Target lost. Contract closed.") return end
        w.job=nil
        S.offer(w,C.sites[i].x,C.sites[i].y,j)
    end
    -- Use the same GTA calendar as scheduled raids. A skipped payday makes
    -- one batch due, never a series of catch-up transfers.
    local function nextPay(now)
        local payday=9*3600
        return (math.floor((now-payday)/86400)+1)*86400+payday
    end
    function S.payable(w)
        return if w.payAt and (w.lastCalendar or w.world)>=w.payAt then w.pending else 0
    end
    function S.payTime(w)
        if w.transfer then return "Payment pending" end
        if not w.payAt then return "9 AM" end
        local m=math.ceil((w.payAt-(w.lastCalendar or w.world))/60)
        return if m<=0 then "Due now" else string.format("9 AM in %dh %02dm",math.floor(m/60),m%60)
    end
    local function cleanExit(w,i,earned)
        local c=w.clean
        if not c or c.site~=i then return end
        w.clean=nil
        if earned then
            local site,fee,count,_,name=Mail.details(w,c.chapter)
            if site~=i then return end
            local amount,n=tonumber(fee)+c.reward,tonumber(count)+1
            Mail.receipt(w,c.chapter,i,name,amount,n,false)
            w.pending+=c.reward
            w.rep=math.min(25,w.rep+1)
            if w.reply and w.reply.uid==c.uid then w.reply.amount,w.reply.count=amount,n end
        elseif w.reply and w.reply.uid==c.uid then
            w.reply.flags.clean=false
        end
        S.say(w,"Contract",titles.clean.."   /   "..(if earned then "+$"..c.reward.." earned" else "Bonus lost"))
    end
    function S.observe(w,i, seen,harm,wanted,waiting)
        if harm then cleanExit(w,i,false) end
        local j=w.job
        if not j or not j.active or j.site~=i then return end
        if not j.arrived and not waiting then j.arrived=w.t end
        if seen then j.flags.quiet=false end
        if harm then j.flags.clean=false end
        if wanted then j.flags.cold=false end
        if j.flags.study and not j.scouted and (seen or harm) then j.flags.study=false end
        if j.arrived and w.t-j.arrived>90 then j.flags.fast=false end
    end

    function S.value(j,available)
        local count=0
        for _,k in ipairs(j.bonuses) do
            if j.flags[k] and (k~="study" or j.scouted or available) then count+=1 end
        end
        return j.fee+j.reward*count,count
    end

    -- Settle against a confirmed identity, before the site has any outcome.
    local function targetDown(w,i,uid,street)
        local j=w.job
        if not j or j.site~=i or j.uid~=uid then return false end
        if not j.active then unavailable(w,i,uid) return false end
        jobs.finish(j,street)
        local fee,count=S.value(j)
        local wait=not street and j.flags.clean and table.find(j.bonuses,"clean")
        if wait then fee-=j.reward count-=1 end
        local chapter=Mail.finish(w,j,fee,count,street)
        if not chapter then return false end
        if not j.hunt then jobs.record(w,j,if street then "street" else "site") end
        w.job=nil
        nextOffer(w)
        w.jobs+=1
        if S.guard and S.guard.onContract then S.guard.onContract() end
        w.rep=math.min(25,w.rep+count)
        w.pending+=fee
        local line=Mail.preview(chapter*2)
        w.reply={hunt=j.hunt,text=line,chapter=chapter,amount=fee,count=count,street=street,uid=uid,site=i,name=j.name,owner=j.owner,
            base=j.fee,reward=j.reward,bonuses=j.bonuses,flags=table.clone(j.flags)}
        if wait then w.clean={site=i,uid=uid,chapter=chapter,reward=j.reward} end
        S.say(w,if chapter==49 then "Contracts" else cfg.broker,line)
        if chapter~=49 then w.feed[1].letter="reply" end
        local label,detail=(if Extended then Extended.guide else require("./fieldguide")).summary(j,fee,wait)
        w.feed[1].settlement=label.." / "..detail
        S.news(w,"Contract",j.name.."   /   $"..fee.." earned   /   "..count.."/2 bonuses"..(if wait then "   /   Clean exit pending" else ""))
        return true
    end
    function S.completeHunt(w,j)
        if not j or not j.active or w.job~=j or not j.hunt then return false end
        if not j.hunt.found then j.flags.identify=false end
        return targetDown(w,0,j.uid,true)
    end
    local function homeRaid(w,event)
        return event and w.hq and crew.protected(w,event.site)
    end
    -- Older campaigns can have either stage of a raid at Home. Drop it
    -- before spawning a wave, rolling an outcome or charging either side.
    local function clearHomeRaid(w)
        local war,plan=homeRaid(w,w.war),homeRaid(w,w.plan)
        if not war and not plan then return end
        if war then w.war=nil end
        if plan then w.plan=nil end
        w.warAt=math.max(w.warAt,w.t+cfg.warGap)
    end
    -- Older saves can contain a confirmed target whose payout used to wait for the takeover.
    function S.resumeTarget(w)
        clearHomeRaid(w)
        if cfg.hunts then w.searchSeed=w.searchSeed or w.rng end
        w.dog=nil
        -- Old automatic timeouts were never a player decision. Reopen only
        -- the unanswered chapter. Those saves did not retain the bonus pair.
        if not w.job and w.retired and w.retired.status=="Expired" and (w.dogSent or 0)%2==1 then
            w.retired.status="Pending"
            w.offerInterval=nil w.offerWorld=nil w.offerAt=w.t
        end
        -- Preserve elapsed game time on upgrades from either previous interval.
        if w.offerWorld and w.offerInterval~=cfg.betweenJobs then
            local prior=tonumber(w.offerInterval) or 4*3600
            if w.offerWorld>w.world then w.offerWorld=w.offerWorld-prior+cfg.betweenJobs end
            w.offerInterval=cfg.betweenJobs
        end
        local cl=w.claim
        if cl and not cl.vacant then targetDown(w,cl.site,cl.uid,false) end
        if cfg.hunts and w.job and not w.job.hunt then
            if w.event and w.event.field then w.event=nil end
            local j=S.hunts.make(w,w.job.chapter or Mail.open(w),w.job,S.storyApi)
            S.brief(w,j)
            publish(w,j,true)
            S.say(w,"Contracts","John Dog sent a revised address. Check your mail for "..j.name..".")
        end
    end

    -- Ownership changes never pay a contract or start an offer cooldown.
    local function transfer(w,i,winner,uid,cause,wonVacancy)
        local b=w.bases[i]
        if not b or b.vacantUntil or b.head.uid~=uid or winner==b.owner or not C.groups[winner] or winner=="Vacant" then return false end
        if b.head.due and not ((b.tasks or wonVacancy) and winner==CREW and cause=="Takeover") then return false end
        if w.claim and w.claim.site==i then return false end
        local old=b.owner
        if winner==CREW then tactics.raise(w,old,S) end
        city.track(w,i)
        b.tipUid=nil
        if w.seek==b.head.uid then w.seek=nil end
        if S.onDisplaced then S.onDisplaced(i) end
        if old==CREW then
            crew.lost(w,i)
            b.postCount,b.paidPosts,b.watchDog,b.watchName=nil,nil,nil,nil
        end
        if w.war and w.war.site==i then w.war=nil w.warAt=w.t+cfg.warGap end
        local before={}
        if old~=CREW then
            for _,k in ipairs(S.land(w,old)) do before[k]=naturalRank(w,k) end
        end
        do
            local f=w.families[old]
            f.loss+=1
            bank.post(f,-260,"Lost operation")
            f.men=math.max(0,f.men-2)
            f.supply=math.max(0,f.supply-12)
            f.heat=math.min(10,f.heat+2)
            f.revenge=i
            feud(w,old,winner,-13)
        end
        local vacate=winner==CREW and cause~="Dispute"
        if vacate then
            b.tasks=nil
            b.owner="Vacant"
            b.vacantUntil=w.world+cfg.vacancy
        else
            if cause=="Dispute" and winner~=CREW then
                local head=emptyPost(w,i)
                head.raid=true
                w.bases[i]={owner=winner,head=head,paidAt=w.t,since=w.t}
            else
                post(w,i,winner)
            end
            -- An expansion can undo a pending rise through the ranks.
            for _,k in ipairs(S.land(w,winner)) do
                local p=w.bases[k].head
                if p.rankAt and ranks[naturalRank(w,k)]<=ranks[p.oldRank] then p.rankAt=nil p.oldRank=nil end
            end
            local f=w.families[winner]
            f.wins+=1
            bank.post(f,95,"Takeover",winner==CREW)
            if old==CREW then f.heat=math.max(0,f.heat-2) end
        end
        city.track(w,i)
        if old~=CREW then
            local rest=S.land(w,old)
            if #rest==0 then
                S.say(w,"Wire",C.groups[old].label.." lost its last base.",i,nil,nil,{out=old})
            else
                local at
                for _,k in ipairs(rest) do
                    local p=w.bases[k].head
                    if p.due then continue end
                    if winner==CREW then
                        p.grudge=math.min(5,p.grudge+1)
                        if S.resent then S.resent(p) end
                    end
                    if ranks[naturalRank(w,k)]>ranks[before[k]] then
                        at=at or appointment(w)
                        p.oldRank=p.oldRank or before[k] p.rankAt=at
                    end
                end
            end
        end
        if vacate then
            S.say(w,"Vacant",C.sites[i].label.." secured. Crew arrives in "..math.ceil(cfg.vacancy/3600).." game hours.",i,C.groups[old].label.." lost the site. Income starts when your crew arrives.")
        else
            S.say(w,cause or "Turf",C.groups[winner].label.." took "..C.sites[i].label.." from "..C.groups[old].label..".",i)
        end
        if w.job and not w.job.active then unavailable(w,i,uid) end
        return true
    end
    function S.change(w,i,winner,uid,cause)
        return transfer(w,i,winner,uid,cause,false)
    end

    function S.successor(w,i,uid)
        local b=w.bases[i]
        if b.vacantUntil or b.head.due or b.head.uid~=uid then return end
        if w.claim and w.claim.site==i then return end
        if w.war and w.war.site==i then w.war=nil w.warAt=w.t+cfg.warGap end
        if S.retireRival then S.retireRival(b.head) end
        city.track(w,i)
        b.head=emptyPost(w,i)
        city.track(w,i)
        if b.owner~=CREW then
            local f=w.families[b.owner]
            bank.post(f,-120,"Leader lost")
            f.loss+=1
        end
        S.news(w,"Succession",C.sites[i].label.." has no leader. "..C.groups[b.owner].label.." will appoint a replacement in two to three days.",i)
        unavailable(w,i,uid)
    end

    local function staff(w,i,b)
        if w.claim and w.claim.site==i then return end
        local head=b.head
        if head.rankAt and w.world>=head.rankAt then
            local old=head.oldRank
            head.rankAt=nil head.oldRank=nil
            local rank=S.rank(w,i)
            if ranks[rank]>ranks[old] then
                if Extended and Extended.lineage and rank=="Boss" then Extended.lineage.promoted(w,i) end
                if w.job and w.job.uid==head.uid then w.job.rank=rank end
                if S.onPromotion then S.onPromotion(i,head,rank) end
                local facts={person=head,was=old,rank=rank}
                if rank=="Boss" then S.say(w,"Succession",head.name.." now leads "..C.groups[b.owner].label..".",i,S.context and S.context(head),nil,facts)
                else S.news(w,"Promotion",head.name.." is now "..rank.." at "..C.sites[i].label..".",i,S.context and S.context(head),facts) end
            end
        end
        if head.due and w.world>=head.due then
            local p=if head.raid then nil else candidate(w,i,b.owner)
            if not p and b.owner~=CREW then p=candidate(w,nil,b.owner) end
            city.track(w,i)
            b.head=p or hire(w,b,i)
            city.track(w,i)
            if head.raid then
                if p then p.wins+=1 p.promoted="Won a raid" end
            else
                b.head.promoted=if p then "Promoted to command" else "Appointed to command"
                b.head.grudge=math.min(5,b.head.grudge+1)
            end
            local pawn
            if b.owner~=CREW and S.resent and (not head.raid or (S.peaceful and S.peaceful(b.head.uid)=="Ally")) then
                pawn=S.resent(b.head,false,i)
            end
            if S.onPromotion then S.onPromotion(i,b.head,S.rank(w,i)) end
            S.say(w,"Succession",b.head.name.." took over at "..C.sites[i].label..".",i,S.context and S.context(b.head),nil,{person=b.head,promoted=p~=nil,pawn=pawn})
        end
    end

    -- The same contract can be completed on an outing or at its home operation.
    function S.sighting(w,x,y,z)
        local j=w.job
        if not j or not j.active or not j.outing or w.event or w.claim or not S.live(w,j) or S.away(w,j.site) then return end
        w.event={kind="Walk",field=true,site=j.site,owner=j.owner,uid=j.uid,person=j.uid,name=j.name,
            party=if j.scouted then (if j.prepared then 3 else 2) else (if j.prepared then 5 else 2+pick(w,3)),ends=w.t+cfg.eventTime,x=x,y=y,z=z}
    end
    function S.streetPayment(w,e)
        local j=w.job
        if not j or not j.active or not e or not e.field or e~=w.event or w.claim
            or j.uid~=e.person or j.site~=e.site or not S.live(w,j) then return false end
        if not targetDown(w,j.site,j.uid,true) then return false end
        w.event=nil
        S.successor(w,j.site,j.uid)
        return true
    end

    -- Word spreads only through the attacked family. A new owner never
    -- inherits the warning. Calendar time includes sleep and travel.
    function S.warnPosts(w,i)
        local b=w.bases[i]
        local f=w.families[b.owner]
        if b.owner==CREW or b.vacantUntil or not f then return end
        f.warnedAt=i
        f.watchUntil=w.world+6*3600
    end
    function S.onWatch(w,i)
        local f=w.families[w.bases[i].owner]
        return f and f.warnedAt~=i and type(f.watchUntil)=="number" and f.watchUntil>w.world
    end
    function S.fail(w,i,reason,victor)
        local b=w.bases[i]
        if b and b.owner~=CREW and not b.vacantUntil and not b.head.due and not (w.claim and w.claim.site==i) then
            local f=w.families[b.owner]
            f.heat=math.min(10,f.heat+1)
            if b.head.uid~=victor then
                b.head.grudge=math.min(5,b.head.grudge+1)
                if S.resent then S.resent(b.head) end
                b.head.wins+=1
                if not victor then S.say(w,"Grudge",b.head.name.." held "..C.sites[i].label.." and remembers you.") end
            end
        end
        if w.claim and w.claim.site==i then
            local uid=w.claim.uid
            cleanExit(w,i,false)
            w.claim=nil
            S.successor(w,i,uid)
        end
        if w.job and w.job.active and w.job.site==i then
            local j=w.job
            if j.contactClock and S.live(w,j) and not b.head.fallen then
                if S.contractChoice then S.contractChoice(b.head,i,"escape") end
                jobs.record(w,j,"escape")
            end
            retire(w,reason)
        end
    end

    -- Fresh members earn a fixed three points for a credited kill. Keep
    -- named defenders' proportional progress and existing saved guarantees.
    function S.odds(cl,w)
        local seen={}
        local cleared,total,named,knownDown,slots,kills=0,0,0,0,0,0
        for _,g in ipairs(cl.guards or {}) do
            if not g.uid or g.uid==cl.uid or seen[g.uid] then continue end
            seen[g.uid]=true
            total+=1
            local out=g.dead or (cfg.countIncapacitated and g.down)
            if out then cleared+=1 end
            if g.unnamed then
                if not g.bonus then slots+=1 end
                if g.dead and g.credit~=false then kills+=1 end
            else
                named+=1
                if out then knownDown+=1 end
            end
        end
        if cl.vacant and cleared==0 then return 0,0,total end
        local leader=if cl.vacant then 0 else 1
        local o=w and w.options
        if (not cl.vacant and total==cleared) or (o and (o.sbClaim or (cl.crewAttack and o.sbWin))) then
            return 100,cleared+leader,total+leader
        end
        local floor=if cl.vacant then cfg.takeoverFloor/2 else cfg.takeoverFloor
        local pool=if cl.vacant then floor else math.max(0,100-floor-3*slots)
        local odds=math.round(floor+pool*knownDown/math.max(1,named))+3*kills
        return math.min(99,odds),cleared+leader,total+leader
    end
    function S.progress(cl,w)
        local odds,n,total=S.odds(cl,w)
        return "Takeover "..odds..(if odds==100 then "% guaranteed" else "% likely").."   /   "..n.." of "..total.." cleared"
    end
    function S.takedown(w,i,uid,guards,tasks)
        if not enabled(w,"claims") then return false end
        local b=w.bases[i]
        if not b or b.vacantUntil or b.owner==CREW or b.head.uid~=uid or w.claim then return false end
        local vacant=b.head.due~=nil
        if vacant then
            if not S.vacantPost(w,i) then return false end
            local credited=false
            for _,g in ipairs(guards or {}) do
                if type(g.uid)~="number" or g.uid<=0 or g.uid%1~=0 or (g.owner and g.owner~=b.owner)
                    or g.role=="raider" or not (g.dead or cfg.countIncapacitated and g.down) then return false end
                if g.credit~=false then credited=true end
            end
            if not credited then return false end
        end
        S.warnPosts(w,i)
        local attacking=w.war and w.war.site==i and w.war.attacker==CREW
        if w.war and w.war.site==i then w.war=nil w.warAt=w.t+cfg.warGap end
        w.claim={site=i,uid=uid,tasks=tasks,vacant=vacant or nil,crewAttack=attacking or nil}
        if guards and #guards>0 then
            w.claim.guards=guards
            -- Retain one roll through saves and later changes in clearance.
            w.claim.roll=pick(w,100)
        end
        S.say(w,if vacant then "Takeover" else "Leader down",if tasks then "Site objectives "..tasks..". Finish them before your crew can move in." else S.progress(w.claim,w)..". Leave the area to resolve it.")
        if not vacant then targetDown(w,i,uid,false) end
        return true
    end

    local function displaced(w,i,p,owner)
        p=table.clone(p)
        p.family=owner p.hurtAt=w.t p.origin=i
        if S.trackRival then S.trackRival(p) end
        w.displaced=w.displaced or {}
        for n,old in ipairs(w.displaced) do
            if old.uid==p.uid then w.displaced[n]=p return p end
        end
        table.insert(w.displaced,p)
        if #w.displaced>18 then
            local first=1
            for n,old in ipairs(w.displaced) do if not old.tier then first=n break end end
            local old=table.remove(w.displaced,first)
            if old.tier and S.retireRival then S.retireRival(old) end
        end
        return p
    end
    S.displace=displaced
    local function survivors(b)
        local list={b.head}
        if b.localMember then table.insert(list,b.localMember) end
        if b.vets then for _,p in ipairs(b.vets) do table.insert(list,p) end end
        return list
    end
    -- Keep indices in old letters, journals and site history stable. A zero
    -- deadline is a permanent empty slot, never a pending crew takeover.
    function S.retireSites(w)
        local redirect
        for i,site in ipairs(C.sites) do
            if not site.retired then continue end
            crew.lost(w,i)
            -- Preserve living Rivals without evicting unrelated survivors.
            local b=w.bases[i]
            if b.owner~=CREW and not b.vacantUntil and not (w.claim and w.claim.site==i) then
                for _,p in ipairs(survivors(b)) do
                    if p.tier and not p.fallen and #(w.displaced or {})<18 then
                        displaced(w,i,p,b.owner).hurtAt=p.hurtAt
                    end
                end
            end
            for _,key in ipairs({"plan","war","event"}) do
                if w[key] and w[key].site==i then w[key]=nil end
            end
            for _,f in pairs(w.families) do if f.revenge==i then f.revenge=0 end end
            for n=#(w.locals or {}),1,-1 do if w.locals[n].site==i then table.remove(w.locals,n) end end
            if w.seenSites then w.seenSites=w.seenSites:gsub(","..i..",",",") end
            if w.job and w.job.site==i then
                Mail.init(w)
                if w.claim and w.claim.site==i and w.job.active then targetDown(w,i,w.claim.uid,false) end
                if w.job then
                    redirect=w.job
                    redirect.status="Pending"
                    w.retired,w.job,w.offerAt,w.offerWorld=redirect,nil,w.t,nil
                end
            end
            if w.claim and w.claim.site==i then cleanExit(w,i,true) w.claim=nil end
            local r=w.retired
            if r and r.site==i and (r.status=="Passed" or r.status=="Pending" or r.status=="Expired") then
                r.site,r.name,r.aside=nil,nil,nil
            end
            w.bases[i]={owner="Vacant",vacantUntil=0,paidAt=0,head={uid=-2*i,name="Vacant",trait="",grudge=0,wins=0,due=0}}
        end
        if redirect then S.offer(w) end
    end
    -- Preserve a survivor before the vacated branch is repopulated by the crew.
    local function saveDefenders(w,i,cl,won)
        local b=w.bases[i]
        for _,g in ipairs(cl.guards or {}) do
            if g.dead or not g.down then continue end
            if S.defer and S.defer(i,g) then continue end
            local p=S.roster(w,i,g.uid)
            if not p or not p.hurtAt or w.t-p.hurtAt>=60 then
                S.remember(w,i,g.uid,g.look)
                p=S.roster(w,i,g.uid)
            end
            if not p then
                p=S.identity(w,b.owner,g.uid)
                p.look=g.look p.grudge=1
            elseif not won then continue end
            displaced(w,i,p,b.owner)
        end
    end
    function S.secure(w,i,_dt,meters)
        local cl=w.claim
        if not cl or cl.site~=i then return end
        if meters<cfg.exitRange then return end
        cleanExit(w,i,true)
        w.claim=nil
        local b=w.bases[i]
        if b.head.uid~=cl.uid or b.vacantUntil or b.owner==CREW then return end
        if cl.vacant and (not S.vacantPost(w,i) or not cl.roll) then return end
        local odds=S.odds(cl,w)
        local won=(cl.roll or 1)<=odds
        saveDefenders(w,i,cl,won)
        if won and cl.tasks then
            -- Bank the result on this site. Free the global claim so leaving,
            -- reloading or taking another job cannot repeat the payout or roll.
            city.track(w,i)
            b.head=emptyPost(w,i)
            b.tasks=cl.tasks
            city.track(w,i)
            S.say(w,"Claim pending",C.sites[i].label.."   /   Finish site objectives ("..b.tasks..") to start the handoff.")
            return true,true
        elseif won then
            if not transfer(w,i,CREW,cl.uid,"Takeover",cl.vacant) then return end
        else
            if not cl.vacant then S.successor(w,i,cl.uid) end
            S.say(w,"Takeover failed",C.groups[b.owner].label.." kept "..C.sites[i].label..". Leadership is vacant.",i)
        end
        S.news(w,"Takeover",C.sites[i].label.."   /   "..S.progress(cl,w)..(if won then "   /   Secured" else "   /   Repelled"))
        return true,won
    end


    -- A lead names a whole hour on GTA's calendar. The battle itself uses
    -- playable time so a hospital stay cannot simulate a backlog of fights.
    local function raidDate(w)
        local now=w.lastCalendar or w.world
        return (math.floor(now/3600)+cfg.raidHours+pick(w,3))*3600
    end
    function S.raidTime(w)
        local at=w.plan and w.plan.at
        if not at or homeRaid(w,w.plan) then return "Pending" end
        local hour=math.floor(at/3600)%24
        local tomorrow=math.floor(at/86400)>math.floor((w.lastCalendar or w.world)/86400)
        return string.format("%d:00 %s%s",(hour+11)%12+1,if hour>=12 then "PM" else "AM",if tomorrow then " tomorrow" else "")
    end
    function S.raidWait(w,short)
        local at=w.plan and w.plan.at
        if not at or homeRaid(w,w.plan) then return "" end
        local m=math.ceil((at-(w.lastCalendar or w.world))/60)
        if m<=0 then return "Now" end
        local h=math.floor(m/60)
        m%=60
        local function unit(n,s)
            return n..(if short then s:sub(1,1) else " "..s..(if n==1 then "" else "s"))
        end
        local t=if h>0 then unit(h,"hour") else ""
        if m>0 then t..=(if h>0 then " " else "")..unit(m,"minute") end
        return if short then "In "..t else t.." from now"
    end
    local function raidTarget(w,id,source,k,b)
        if tactics.truce(w,id,b.owner) then return false end
        if b.vacantUntil or b.head.due or b.owner==id then return false end
        if b.owner==CREW and (not enabled(w,"raids") or not cfg.allowRaids or crew.protected(w,k) or w.t-b.since<cfg.safeTime) then return false end
        if w.job and w.job.site==k and (w.job.active or source) then return false end
        return not w.claim or w.claim.site~=k
    end
    -- Measure once at launch, including a planned raid whose tip arrived hours ago.
    -- Default crew response is 5 min plus 15 s/km, capped at 7 min. Scale test clocks too.
    local function raidWindow(i,b,x,y)
        if b.owner~=CREW then return cfg.warWindow end
        local p=C.sites[i]
        local d=if x and y then math.sqrt((p.x-x)^2+(p.y-y)^2) else 0
        return math.round(cfg.warWindow*(300+math.min(120,d*.015))/180)
    end
    function S.contest(w,source,x,y)
        if not enabled(w,"wars") then return end
        if w.war or w.plan then clearHomeRaid(w) return end
        if not source then w.warAt=w.t+cfg.warGap end
        local options={}
        for _,id in ipairs(teams) do
            local f=w.families[id]
            local land=S.land(w,id)
            if #land<C.siteCount and #land>0 and activeSite(w,id) then
                local odds=1+math.floor(f.heat/2)+bank.tier(f)
                for _=1,odds do table.insert(options,id) end
            end
        end
        if #options==0 or source and not table.find(options,source) then return end
        local id=source or options[pick(w,#options)]
        local f=w.families[id]
        local i=choose(w,function(k,b)
            return raidTarget(w,id,source,k,b)
        end,function(k,b)
            local r=S.relation(w,id,b.owner)
            local weight=if r<=cfg.warLine then 24 elseif r<=cfg.clashLine then 10 else 3
            if f.revenge==k then weight+=12+f.heat*2 end
            return weight
        end)
        if not i then return end
        local b=w.bases[i]
        local ally=not source and S.warning and not (w.job and w.job.site==i) and S.warning(id,b.owner,i)
        if source or ally then
            w.plan={site=i,uid=b.head.uid,attacker=id,at=raidDate(w)}
            if ally then
                S.say(w,ally,C.groups[id].label.." are moving on "..C.sites[i].label.." at "..S.raidTime(w)..", "..S.raidWait(w)..".",nil,nil,"Planned")
            end
            return
        end
        w.war={site=i,uid=b.head.uid,attacker=id,ends=w.t+raidWindow(i,b,x,y),defeated=0,lost=0}
        travel.depart(C,w)
        bank.launch(w)
        unavailable(w,i,b.head.uid)
        S.say(w,if b.owner==CREW then "Defend your turf" else "Dispute",C.groups[id].label.." moving on "..C.sites[i].label..".",i,nil,"War")
    end

    -- Keep the first two answers and pause at their old positions on disk.
    function S.answers(r)
        local a,b,at,c=(r.intel or ""):match("^(%-?%d+),(%-?%d+),(%d+),?(%-?%d*)$")
        return {tonumber(a) or 0,tonumber(b) or 0,tonumber(c) or 0},(tonumber(at) or 0)/10
    end
    -- Ownership is public. The person posted there is a separate lead.
    -- A replacement gets a new UID and cannot inherit their predecessor's pin.
    function S.informed(w,i)
        local b=w.bases[i]
        return b~=nil and b.owner~=CREW and b.owner~="Vacant" and not C.sites[i].retired
            and not b.head.due and b.tipUid~=nil and b.tipUid==b.head.uid and not (w.claim and w.claim.site==i)
    end
    -- Map knowledge is a read-only projection. Keep visits and the legacy
    -- discovered-only contract filter independent of ownership and tips.
    function S.mapKnown(w,i)
        local b=w.bases[i]
        if not b or not C.sites[i] or C.sites[i].retired then return false end
        return b.owner==CREW or S.discovered(w,i) or S.informed(w,i)
            or (b.owner=="Vacant" and (b.vacantUntil or 0)>0)
            or type(b.tasks)=="string" or (w.claim and w.claim.site==i)
            or city.heldByCrew(w,i)
    end
    -- The F3 map may show locations without granting visits, tips or world blips.
    function S.mapVisible(w,i)
        if w.options and w.options.showAllSites then
            return w.bases[i]~=nil and C.sites[i]~=nil and not C.sites[i].retired
        end
        return S.mapKnown(w,i)
    end
    function S.located(w,i)
        local b=w.bases[i]
        local j=w.job
        return b~=nil and (b.owner==CREW or S.informed(w,i) or
            (j~=nil and j.active==true and j.site==i and j.uid==b.head.uid and not b.head.due))
    end
    function S.findLead(w,id,source,bond)
        local killer=bond and bonds.prospect(C,S,w,id,source,bond)
        local first,rival
        for i,b in ipairs(w.bases) do
            if killer and b.head.uid==killer and b.owner==bond.owner and not (b.head.due or b.head.fallen
                or b.vacantUntil or b.tasks or C.sites[i].retired or (w.claim and w.claim.site==i)
                or S.away(w,i) or S.located(w,i)) then return i,true end
            if b.owner~=id or id==CREW or id=="Vacant" or C.sites[i].retired or b.head.due
                or b.head.uid==source or (w.claim and w.claim.site==i) or S.located(w,i) then continue end
            if b.head.uid==w.seek then return i end
            if not rival and (b.head.beat or (b.head.grudge or 0)>0) then rival=i end
            if not first or C.sites[i].rate>C.sites[first].rate then first=i end
        end
        return rival or first
    end
    -- A lead is a particular officer, even when the original post changes
    -- hands. A family conversation must never substitute the next candidate.
    function S.sought(w,e)
        if not w.seek or e.person==w.seek or w.claim or (w.job and w.job.active) or not S.live(w,e) then return end
        if not S.roster(w,e.site,e.person) then return end
        local i=S.findLead(w,e.owner,e.person)
        if i and w.bases[i].head.uid==w.seek and not w.bases[i].vacantUntil then return i end
    end
    -- Keep the clock on the live encounter, never in campaign storage.
    function S.listen(w,e,v,clear)
        if v.heard then return end
        local ally=e.quiet and e.kind=="Reunion"
        if not clear or not e.approached or not S.live(w,e) or w.claim or e.field
            or (ally and (not S.peaceful or S.peaceful(e.person)~="Ally" or not w.seek))
            or (not ally and e.kind~="Meeting") then
            v.listening=nil
            return
        end
        if not v.listening or v.listening.uid~=w.seek or w.t<v.listening.start then
            v.listening={start=w.t,uid=w.seek}
            return
        end
        if w.t-v.listening.start<3 then return end
        v.listening=nil
        local target=S.sought(w,e)
        if ally and not target then return end
        local person=S.roster(w,e.site,e.person)
        if not person then return end
        v.heard=true
        if target then
            local b=w.bases[target]
            b.tipUid=b.head.uid
            w.seek=nil
            return target,(if S.displayName then S.displayName(b.head) else b.head.name).." runs "..C.sites[target].label..".",true
        end
        return e.site,(if S.displayName then S.displayName(person) else person.name).." mentioned "..C.sites[e.site].label.."."
    end
    local subject={orders=1,boss=2,locate=2,successor=3}
    function S.attitude(person,role)
        local peace=S.peaceful and S.peaceful(person.uid)
        local trust=if peace=="Ally" then 16 elseif peace=="Truce" then 8 elseif (person.grudge or 0)>0 then -math.min(10,2*person.grudge) else 0
        local loyalty=if role=="Officer" then 21 else 0
        if person.trait=="Loyal" then loyalty+=12 elseif person.trait=="Cautious" then loyalty-=7 end
        return trust,loyalty
    end
    local function vacancy(w,id)
        local pending
        for k,b in ipairs(w.bases) do
            if b.owner~=id then continue end
            if not b.tasks and b.head.due and (not pending or b.head.due<w.bases[pending].head.due) then pending=k end
        end
        return pending
    end
    local function rememberTip(r,text)
        local old=r.answer
        r.answer=text
        if old and old~="Refused to talk" then r.answer..="\n"..old end
    end
    local function knowsPlan(w,id)
        local event=w.war or w.plan
        if cfg.wars and enabled(w,"wars") and event and not homeRaid(w,event) and (event.attacker==id or w.bases[event.site].owner==id) then return true end
        -- A real gathering takes precedence over rolling a new raid.
        if S.memorial then
            local loss,spot=S.memorial(w,id)
            if loss and spot and not loss.revealed then return true,loss,spot end
        end
        if not cfg.wars or not enabled(w,"wars") or event or not activeSite(w,id) then return false end
        for k,b in ipairs(w.bases) do
            if raidTarget(w,id,true,k,b) then return true end
        end
        return false
    end
    -- The HUD and the actual roll share this read-only check. Never roll a
    -- plan, consume random numbers or register a refusal while browsing.
    function S.questionChance(w,person,id,role,topic,score,r,bond)
        if not enabled(w,"questions") or not person or not w.families[id] or id==CREW then return 0,"unknown" end
        local q=subject[topic] or 1
        local answers,due=S.answers(r)
        if answers[q]==-1 then return 0,"told" end
        local site,loss,spot,named
        if q==1 then
            local known
            known,loss,spot=knowsPlan(w,id)
            if not known then return 0,"unknown" end
        elseif q==3 then
            site=vacancy(w,id)
            if not site then return 0,"noVacancy" end
        elseif topic=="locate" then
            site,named=S.findLead(w,id,person.uid,bond)
            if not site then return 0,"noLead" end
        else
            site=S.command(w,id)[1]
            if not site or w.bases[site].head.due or S.rank(w,site)~="Boss" then return 0,"vacant" end
        end
        local _,reserve=S.attitude(person,role)
        if q==1 then reserve+=6 end
        local required=math.max(36+reserve,answers[q])
        if answers[q]>score then return 0,"repeatAsk",required end
        if w.t<due then return 0,"wait",math.ceil(due-w.t) end
        if score<required then return 0,"fear",required end
        local odds=math.clamp(math.floor((score-30)*4/7)-math.floor(reserve/3),2,40)
        return odds,nil,nil,site,loss,spot,named
    end
    function S.question(w,person,id,role,topic,score,r,bond)
        local odds,reason,_,bossSite,loss,spot,named=S.questionChance(w,person,id,role,topic,score,r,bond)
        if reason=="told" then return nil,"I already told you everything I know about that.",reason end
        if reason=="repeatAsk" then return nil,"You already asked. I'm not talking.",reason end
        if reason=="wait" then return nil,"Give me a second.",reason end
        if reason=="unknown" then return nil,"Nobody's told me about a move.",reason end
        if reason=="noVacancy" then return nil,"Every place has a boss right now.",reason end
        if reason=="vacant" then return nil,"No one has taken over yet.",reason end
        if reason=="noLead" then return nil,"You know every other post I can give you.",reason end
        local q=subject[topic] or 1
        local answers=S.answers(r)
        local function decide(value)
            answers[q]=value
            r.intel=table.concat({answers[1],answers[2],math.ceil(10*(w.t+2.5)),answers[3]},",")
        end
        if odds==0 or pick(w,100)>odds then
            decide(score+10)
            if not r.answer then r.answer="Refused to talk" end
            return nil,if q==3 then "I'm not telling you where we're short." elseif q==2 then "I'm not handing you a name." elseif person.trait=="Loyal" then "Those are my people. I'm done talking." else "Whatever you heard, you didn't hear it from me.",if topic=="locate" then "boss" else topic
        end
        if loss then
            local tip="We're saying goodbye to "..loss.name.." at "..spot.label..". Let us have that much."
            loss.revealed=true
            decide(-1)
            rememberTip(r,"Funeral / "..loss.name.." / "..spot.label)
            S.say(w,person.name,tip)
            return nil,tip,"memorial"
        end
        if q==1 and not w.war and not w.plan then S.contest(w,id) end
        local event=w.war or w.plan
        if q==1 then
            if not event or homeRaid(w,event) or (event.attacker~=id and w.bases[event.site].owner~=id) then
                return nil,"Nobody's told me about a move.","unknown"
            end
            local site=event.site
            local when=if w.war then "right now" else "at "..S.raidTime(w)
            local tip=C.groups[event.attacker].label.." are moving on "..C.sites[site].label.." "..when..(if w.plan then ", "..S.raidWait(w) else "").."."
            decide(-1)
            rememberTip(r,"Raid / "..C.sites[site].label.." / "..when)
            S.say(w,person.name,tip,nil,nil,if w.plan then "Planned" else nil)
            return site,tip,"tip"
        end
        local b=w.bases[bossSite]
        if q==3 then
            local place=C.sites[bossSite].label
            local left=math.max(1,math.ceil((b.head.due-w.world)/3600))
            local wait=if left==1 then "about an hour" else "about "..left.." hours"
            local tip=place..". Nobody's running it. They'll pick someone in "..wait.."."
            decide(-1)
            rememberTip(r,"Vacancy / "..place.." / "..wait)
            S.say(w,person.name,tip)
            return bossSite,tip,"name"
        end
        local boss=b.head
        local rank=S.rank(w,bossSite)
        local place=C.sites[bossSite].label
        local tip=if boss.uid==person.uid then "That's me. I run "..place.."." else boss.name.." runs "..place..". "..boss.trait.." type."
        b.tipUid=boss.uid
        if w.seek==boss.uid then w.seek=nil end
        if topic=="locate" then
            tip=boss.name.."? Try "..place..". "..(if C.sites[bossSite].storefront then "Look for "..C.sites[bossSite].storefront.."." else "That's where the "..rank:lower().." runs things.")
            if named then tip=boss.name.." killed "..bond.name..". Try "..place.."." end
        end
        decide(-1)
        rememberTip(r,rank.." / "..boss.name.." / "..place)
        S.say(w,person.name,tip)
        return bossSite,tip,"name"
    end
    local function updatePlan(w,x,y)
        local plan=w.plan
        if not plan then return end
        local i=plan.site
        local b=w.bases[i]
        if not b or b.vacantUntil or b.head.due or not activeSite(w,plan.attacker) or b.head.uid~=plan.uid or b.owner==plan.attacker or
            (w.job and w.job.active and w.job.site==i) or (w.claim and w.claim.site==i) then
            w.plan=nil
            S.say(w,"Orders","The raid was called off. The situation changed.")
            w.warAt=w.t+cfg.warGap
        elseif (w.lastCalendar or w.world)>=plan.at and not w.war then
            w.plan=nil
            w.war={site=i,uid=plan.uid,attacker=plan.attacker,ends=w.t+raidWindow(i,b,x,y),defeated=0,lost=0}
            travel.depart(C,w)
            bank.launch(w)
            S.say(w,if b.owner==CREW then "Defend your turf" else "Raid underway",
                C.groups[plan.attacker].label.." moving on "..C.sites[i].label..".",i,nil,"War")
        end
    end

    -- One adjustment to unattended combat, never to the subsequent capture roll.
    function S.territoryEdge(w,a)
        if a.involved or a.leaderDown or a.lost>0 or a.defeated>0 then return 0 end
        local gap=#S.land(w,w.bases[a.site].owner)-#S.land(w,a.attacker)
        return math.clamp(gap*cfg.territoryStep,-cfg.territoryCap,cfg.territoryCap)
    end
    function S.resolve(w,result)
        clearHomeRaid(w)
        local a=w.war
        if not a then return end
        w.war=nil
        local spread=math.floor(cfg.warGap/10)
        w.warAt=w.t+cfg.warGap+pick(w,2*spread+1)-spread-1
        local b=w.bases[a.site]
        if b.head.uid~=a.uid then return end
        local f=w.families[a.attacker]
        local other=w.families[b.owner]
        -- A live result is decisive. Only unresolved remote raids roll for control.
        local remote=result==nil
        local from=activeSite(w,a.attacker)
        if remote and not from then
            if a.leaderDown then S.successor(w,a.site,a.uid) end
            return
        end
        if remote then
            local function strength(team,i,defending)
                local score=bank.power(team)+math.min(14,team.men/2)+team.supply/9+team.heat
                if team==w.families[CREW] then score+=crew.upgrades.power(w) end
                if i then
                    local officer=w.bases[i].head
                    local rank=S.rank(w,i)
                    score+=if rank=="Boss" then 4 elseif rank=="Lieutenant" then 2 elseif rank=="Enforcer" then 1 else 3
                    score+=crew.personal(w,officer,defending)
                end
                return score
            end
            local attack=strength(f,from)+(a.support or 0)
            local defense=strength(other,a.site,true)+crew.defense(w,a.site)+2+3*(a.extra or 0)
            if S.onWatch(w,a.site) then defense+=3 end
            if a.leaderDown then defense-=15 end
            local odds=math.clamp(50+attack-defense+18*(a.lost-a.defeated)+S.territoryEdge(w,a),5,92)
            result=pick(w,100)<=odds
        end
        -- Apply the assist to the outcome only. Preserve losses and the normal handoff.
        local guaranteed=w.options and w.options.sbWin and (a.attacker==CREW or b.owner==CREW)
        if guaranteed then result=a.attacker==CREW end
        if a.support==nil then bank.post(f,-140,"Raid") end -- Older saves paid at resolution.
        f.supply=math.max(0,f.supply-8)
        other.supply=math.max(0,other.supply-6)
        f.men=math.max(0,f.men-math.max(a.defeated,if result then 0 else 2))
        other.men=math.max(0,other.men-a.lost)
        feud(w,a.attacker,b.owner,-5)
        if result then
            if from then w.bases[from].head.wins+=1 end
            -- Only a completely unattended loss gets the higher default capture rate.
            -- Once the site streamed in, preserve normal odds even if the player left.
            local capture=cfg.raidCapture
            if capture==50 and b.owner==CREW and not (a.involved or a.wave or a.extended)
                and a.absent==nil and a.lost==0 and a.defeated==0 then capture=65 end
            if remote and not guaranteed and not a.leaderDown and pick(w,100)>capture then
                other.men=math.max(0,other.men-2)
                other.loss+=1
                other.revenge=a.site
                f.wins+=1
                S.news(w,"Aftermath",b.head.name.." kept command. The defenders lost "..(a.lost+2).." members and 6 supplies.")
                S.say(w,"Raid",C.groups[a.attacker].label.." won the fight. "..C.groups[b.owner].label.." kept "..C.sites[a.site].label..".",a.site,b.head.name.." kept command. The defense cost "..C.groups[b.owner].label.." "..(a.lost+2).." members.")
                return "repelled"
            end
            S.change(w,a.site,a.attacker,a.uid,"Dispute")
            return "taken"
        else
            other.wins+=1
            f.heat=math.max(0,f.heat-1)
            if a.leaderDown then
                S.successor(w,a.site,a.uid)
                S.say(w,"Dispute",C.groups[b.owner].label.." held "..C.sites[a.site].label.." but lost their leader.",a.site)
                return "held"
            end
            if a.absent then
                S.say(w,"Dispute",C.groups[b.owner].label.." held "..C.sites[a.site].label.." against "..C.groups[a.attacker].label..".",a.site,nil,nil,{lost=a.lost})
                return "held"
            end
            b.head.wins+=1
            S.say(w,"Dispute",b.head.name.." held "..C.sites[a.site].label.." against "..C.groups[a.attacker].label..".",a.site,b.head.name.." has now won "..b.head.wins..(if b.head.wins==1 then " fight" else " fights").." for "..C.groups[b.owner].label..".",nil,{lost=a.lost})
            return "held"
        end
    end

    function S.home(w,owner,x,y)
        if owner==CREW then return end
        local near,best=nil,math.huge
        for i,b in ipairs(w.bases) do
            if b.owner==owner and not b.vacantUntil then
                local d=(x-C.sites[i].x)^2+(y-C.sites[i].y)^2
                if d<best then near=i best=d end
            end
        end
        return near
    end
    function S.streetSurvivor(w,owner,p,model,x,y,confirmed)
        local near=S.home(w,owner,x,y)
        if not near then return end
        S.contact(w,near,p)
        S.remember(w,near,p.uid,model,nil,confirmed)
        return near
    end
    -- Personal wins and escapes are distinct from a site's simulated defense record.
    -- The death callback consumes the encounter, so a wounded victor gets one step.
    local function harden(p,won)
        p.lastWin=won or nil
        if won then p.beat=(p.beat or 0)+1 else p.escaped=(p.escaped or 0)+1 end
        if p.tier then p.tier=math.min(3,p.tier+1)
        elseif won or p.escaped>=2 then p.tier=1 p.originWin=won end
    end
    local function recent(w,person,model)
        repair(person,w)
        person.hurtAt=w.t
        if not person.recruited or not person.look then person.look=model end
        person.grudge=math.min(5,person.grudge+1)
        local count,oldest=0,nil
        for _,site in ipairs(w.bases) do
            if site.vacantUntil then continue end
            for _,p in ipairs(survivors(site)) do
                if p.hurtAt then
                    count+=1
                    if not oldest or (oldest.tier and not p.tier)
                        or ((not p.tier)==(not oldest.tier) and p.hurtAt<oldest.hurtAt) then oldest=p end
                end
            end
        end
        if count>18 then
            oldest.hurtAt=nil oldest.metAt=nil
            if not oldest.recruited and not C.isWoman(oldest) then oldest.look=nil end
        end
    end
    function S.victory(w,i,person,model,scene)
        local b=w.bases[i]
        if not b or b.owner==CREW or b.vacantUntil or person.uid<=0 then return end
        local p=S.roster(w,i,person.uid) or person
        local first=not p.tier
        harden(p,true)
        p.wins+=1
        -- A verified victor can take the next vacancy. Give the promotion
        -- an immediate field rank without displacing a living commander.
        if p~=b.head then
            p.promoted=if p.tier==3 then "Veteran squad leader" elseif p.tier==2 then "Squad leader" else "Senior member"
        end
        if S.resent then S.resent(p) end
        S.contact(w,i,p)
        recent(w,p,model)
        if S.won then S.won(p,scene,first) end
        local where=if scene then " at "..C.sites[scene].label else " on the street"
        local who=if p~=b.head then p.promoted.." "..p.name else p.name
        S.say(w,"Rival",who.." of "..C.groups[b.owner].label.." beat you"..where..".",scene or i,
            if p~=b.head then p.promoted.."   /   Victories over you "..p.beat
            elseif p.beat==1 then "Their first victory over you. Remember the name." else "Victories over you so far   /   "..p.beat,nil,{person=p,win=true,street=not scene})
        return p.uid
    end
    function S.remember(w,i,uid,model,lost,confirmed)
        local b=w.bases[i]
        if not lost and (b.vacantUntil or b.owner==CREW) then return end
        local person=if lost then lost.person else S.roster(w,i,uid)
        local fresh=not person
        if fresh then person=S.identity(w,b.owner,uid) end
        if person.fallen or (not confirmed and person.hurtAt and w.t-person.hurtAt<60) then return end
        local previous=person.tier
        -- A raid can leave a guard incapacitated without any player involvement.
        if confirmed~=false then harden(person,false) end
        if confirmed==true and not person.tier and S.rivalCause then
            local why=S.rivalCause(person,false)
            if why and (why~="fight" or w.t-(w.lastFeud or -100)>=90) then
                person.tier=1 person.motive=why
                w.lastFeud=w.t
            end
        end
        if fresh or (w.event and w.event.member==person) then S.contact(w,i,person) end
        recent(w,person,model)
        local owner=b.owner
        if lost then
            owner=lost.owner
            person=displaced(w,i,person,owner)
        end
        if not lost and not S.roster(w,i,uid) then return end
        if S.survived then S.survived(person,i,confirmed~=false,person.tier and not previous) end
        if person.tier and not previous then
            if person.motive then
                S.say(w,"Rival",S.displayName(person).." survived. You have a new rival.",i,S.context(person),nil,{person=person})
            else
                S.say(w,"Rival",person.name.." survived a second fight with you.",i,
                    C.groups[owner].label.." has a new veteran. You have a new rival.",nil,{person=person})
            end
            return
        end
        S.say(w,"Survivor",person.name.." of "..C.groups[owner].label.." survived.",i,
            (S.context and S.context(person)) or (if lost then "The encounter at "..C.sites[i].label.." left a grudge." else nil),nil,{person=person})
    end

    function S.outing(w)
        local angle=(pick(w,360)-180)*math.pi/180
        local arc=angle+(if pick(w,2)==1 then 1 else -1)*(0.85+pick(w,175)/100)
        local near,far=32+pick(w,24),27+pick(w,21)
        return {ax=math.cos(angle)*near,ay=math.sin(angle)*near,bx=math.cos(arc)*far,by=math.sin(arc)*far,
            stay=14+pick(w,39),spacing=3.8+pick(w,18)/10,idle=pick(w,5)}
    end
    -- Showing a question mark reserves the cast. Only discovering it spends
    -- tension or consumes a memorial. Site streaming can still cancel a cast.
    local function discovered(w,e)
        local kind=e.kind
        if kind=="Skirmish" or kind=="DriveBy" then w.nextClash=w.t+cfg.clashGap end
        w.encounterAt=w.t+S.streetDelay(e.delay)
        w.tension=cfg.afterEvent
        w.fire=e.threshold
        E.commit(w,e)
    end
    function S.arrive(w,e)
        if e.pendingDiscovery then
            e.pendingDiscovery=nil
            discovered(w,e)
            e.ends=math.max(e.ends,w.t+180)
        end
        local kind,i,visiting=e.kind,e.site,e.visiting
        local b=w.bases[i]
        local person=S.roster(w,i,e.person) or b.head
        if not e.quiet and person.uid==e.person and (person.hurtAt or person.tier or (S.grievanceAt and S.grievanceAt(person.uid))) then
            person.metAt=w.t
        end
        if e.scout then
            tactics.discover(w,S,C,e)
        elseif kind=="Meeting" then
            S.say(w,"Meeting",person.name.." is meeting a contact. Listen on foot within 12 m for 3 seconds.")
        elseif kind=="Survivor" then
            if person.tier then S.say(w,"Rival",person.name.." is nearby.",i,S.context and S.context(person),nil,{person=person,returning=true})
            else S.say(w,"Familiar face",person.name.." survived "..C.sites[person.origin or i].label..". They're nearby.") end
        elseif kind=="Tip" then
            S.say(w,"Source",b.head.name.." is running "..C.sites[i].label..". "..b.head.trait.." type.")
        elseif kind=="Reprisal" then
            local first=e.approached and person.uid==e.person and S.challenge and S.challenge(person)
            if first then w.lastFeud=w.t end
            if person.tier then S.say(w,"Rival",(if first then S.displayName(person) else person.name).." has come looking for you.",i,S.context and S.context(person),nil,{person=person,returning=not first,reprisal=true})
            else S.say(w,"Grudge",person.name.." remembers you.") end
        elseif not visiting then
            S.say(w,"Wire",C.groups[b.owner].label.." patrol spotted up ahead.")
        end
    end
    function S.event(w,x,y,z,owner,model,meeting,visiting,quietOnly,defer,mystery,service)
        if not enabled(w,"street") or w.event or w.claim or S.nearWar(w,x,y) then return end
        local job=w.job and not w.job.hunt and w.job.active and w.job
        if job then
            local home=C.sites[job.site]
            if not visiting or not S.companion or w.plan or job.arrived or (x-home.x)^2+(y-home.y)^2<450^2 then return end
        end
        local function available(k,b)
            return b.owner~=CREW and not b.vacantUntil and not b.head.due and not b.head.fallen and not b.tasks and not (w.war and w.war.site==k)
                and not (job and job.site==k) and not C.sites[k].retired and (not owner or b.owner==owner)
        end
        local remembered,at,rememberedAt
        for k,b in ipairs(w.bases) do
            if available(k,b) and (b.owner==owner or visiting) then
                local eligible=survivors(b)
                for _,p in ipairs(w.displaced or {}) do
                    if not p.defected and p.family==b.owner then table.insert(eligible,p) end
                end
                for _,person in ipairs(eligible) do
                    if person.uid==b.head.uid and S.rank(w,k)=="Boss" then continue end
                    local atTime=person.hurtAt or (S.grievanceAt and S.grievanceAt(person.uid))
                    if not atTime and person.tier and person.motive then atTime=person.metAt end
                    if atTime and not person.fallen and (not job or (person.uid~=job.uid and not person.tier)) and (person.look==model or visiting) and w.t-atTime>=90
                        and (not S.stillHere or not S.stillHere(person.uid))
                        and w.t-(person.metAt or -900)>=(if person.tier then 360 else 600) and (not remembered or
                        person.grudge+(person.tier or 0)>remembered.grudge+(remembered.tier or 0)
                        or (person.grudge+(person.tier or 0)==remembered.grudge+(remembered.tier or 0) and atTime<rememberedAt)) then
                        remembered,at,rememberedAt=person,k,atTime
                    end
                end
            end
        end
        local travel=job and remembered and mystery and not quietOnly
        local allowPeace=true
        if remembered and mystery and visiting and not (service or quietOnly) then
            local keep
            keep,allowPeace=E.returnVisit(w,remembered,S.peaceful and S.peaceful(remembered.uid),job,pick)
            if not keep then remembered,at=nil,nil end
        end
        if (job and not travel or quietOnly) and not remembered then return end
        local funeral,loss
        if service then
            if not mystery or not visiting or job or quietOnly or meeting then return end
            local place
            loss,place,funeral=S.memorial(w,service.owner,x,y)
            if not loss or loss~=service or not available(funeral,w.bases[funeral])
                or (x-place.x)^2+(y-place.y)^2>20^2 then return end
            local host=w.bases[funeral].head
            if S.away(w,funeral) or (S.stillHere and S.stillHere(host.uid)) or (w.job and w.job.uid==host.uid) then return end
            remembered=nil
        end
        -- One officer with a real grievance can lead a reprisal even when
        -- the player cleared a site without leaving a wounded survivor.
        local reprisal
        if not (funeral or remembered or job or meeting or quietOnly) and mystery and visiting
            and S.rivalCause and w.t-(w.lastFeud or -300)>=240 and w.lastVisit~="Reprisal" then
            for k,b in ipairs(w.bases) do
                local p=b.head
                if available(k,b) and S.rank(w,k)~="Boss" and S.rivalCause(p,true) and not (S.stillHere and S.stillHere(p.uid))
                    and w.t-(p.metAt or -600)>=360 and (not reprisal or p.grudge>w.bases[reprisal].head.grudge) then
                    reprisal=k
                end
            end
            if reprisal and pick(w,100)>35 then reprisal=nil end
        end
        -- The native street hook supplies an actor already in the world.
        -- Only cast an officer who fits that actor. A managed visit can
        -- instead request the known officer's own model.
        local scout=not (funeral or reprisal or at or job or meeting or quietOnly or service)
            and mystery and visiting and tactics.source(w,C,S,x,y,available)
        local i=funeral or reprisal or at or scout or choose(w,function(k,b)
                return available(k,b) and (visiting or not model or C.isWoman(b.head)==(C.womanModel(model)~=nil)
                    or (S.rank(w,k)=="Boss" and #S.land(w,b.owner)==1))
            end,
            function(k,b)
                local p=C.sites[k]
                local near=if visiting then 1+math.floor(75/(1+((x-p.x)^2+(y-p.y)^2)/750000)) else 1
                return near*(1+w.families[b.owner].heat+b.head.grudge)
            end)
        if not i then return end
        local b=w.bases[i]
        local roll=pick(w,4)
        local person=remembered or b.head
        local rank=S.rank(w,i)
        -- Keep the same neighborhood, branch weight and party roll. The head
        -- UID validates the occupation, it need not identify the street lead.
        local member
        if scout or (not loss and person.uid==b.head.uid and rank=="Boss") then
            if not visiting and model then
                member=S.identity(w,b.owner,nil,not C.womanModel(model))
                member.look=model:upper()
            else member=S.newMember(w,b.owner) end
            person=member
        end
        local size=if rank=="Boss" then 4 elseif rank=="Captain" then 3 else 2
        local party=if pick(w,100)<=cfg.alone then 1 else math.clamp(size+pick(w,4)-2,2,6)
        local rival,kind
        local read=remembered and jobs.read(remembered)
        local quiet=allowPeace and remembered and visiting and S.companion and not w.plan and
            (mystery or job or S.peaceful(person.uid) or person.trait=="Cautious" or roll==1)
        if (job and not travel or quietOnly) and not quiet then return end
        local friend
        if scout then kind="Scouts" party=2
        elseif reprisal then kind="Reprisal"
        elseif quiet then
            kind="Reunion"
            if party>1 or (read and read.escort and cfg.alone<100) then friend=S.companion(i,person) end
            party=if friend then 2 else 1
        elseif remembered then
            if read and read.escort and cfg.alone<100 then party=math.max(2,party) end
            local retaliation=math.clamp(person.grudge*14+(if read then 18*read.pressure else 0),0,75)
            kind=if meeting then "Meeting" elseif S.peaceful and S.peaceful(person.uid) then "Survivor"
                elseif pick(w,100)<=retaliation then "Reprisal" else "Survivor"
        elseif loss then kind="Funeral"
        elseif meeting then kind="Meeting"
        elseif visiting then
            if not travel and pick(w,100)<=cfg.clashChance and w.t>=(w.nextClash or 0) then
                local rivals={}
                for _,id in ipairs(C.rivals) do
                    if id~=b.owner and S.relation(w,id,b.owner)<=cfg.clashLine and activeSite(w,id) then table.insert(rivals,id) end
                end
                if #rivals>0 then rival=rivals[pick(w,#rivals)] end
            end
            if rival then
                kind="Skirmish"
                party=math.max(4,party)
            elseif pick(w,100)<=cfg.patrolChance then kind="Patrol"
            elseif not travel and person.grudge>0 and roll==4 and not (S.peaceful and S.peaceful(person.uid)) then kind="Reprisal"
            else
                local passing=if w.tension>=cfg.travelThreshold then cfg.passingWeight else 0
                local v=pick(w,math.max(1,cfg.idleWeight+passing+cfg.aheadWeight))
                if v<=cfg.idleWeight then kind="Hangout"
                elseif v<=cfg.idleWeight+passing then kind="Walk"
                elseif party>=2 then kind="Meeting"
                else kind="Tip" end
            end
        else kind=if roll==1 then "Tip" else "Patrol" end

        w.event={kind=kind,site=i,owner=b.owner,uid=b.head.uid,person=person.uid,name=person.name,member=member,
            party=party,rival=rival,ends=w.t+cfg.eventTime,x=x,y=y,z=z}
        if job then w.event.job=job.uid end
        if quiet then w.event.quiet=true w.event.friend=friend end
        w.event.visiting=visiting or nil
        if scout then
            w.event.scout,w.event.scoutUid=w.plan.site,w.plan.uid
        elseif mystery and visiting and not reprisal and not quiet and not job then E.choose(w,w.event,person,remembered,pick,S,loss) end
        -- Pick a quiet alternative before charging the family or creating actors.
        local kind=w.event.kind
        if (kind=="DriveBy" and not enabled(w,"drive")) or
            ((kind=="Ambush" or kind=="Reprisal" or (kind=="DriveBy" and w.event.personal)) and not enabled(w,"revenge")) then
            w.event.kind=if w.event.rival then "Skirmish" else "Patrol"
            w.event.personal=nil
        end
        bank.plan(w,w.event)
        -- The visitor director reserves the slot while its cast streams.
        -- Native encounters already have a living lead and commit now.
        local pending=w.event
        local function commit(actors)
            if not pending or w.event~=pending then return end
            -- Roll once so the campaign random stream does not depend on approach timing.
            pending.delay=pick(w,cfg.eventJitter)
            pending.threshold=cfg.fireMin+pick(w,cfg.fireMax-cfg.fireMin+1)-1
            bank.deploy(w,pending,actors)
            if pending.scout then tactics.bind(w,pending) end
            pending=nil
            if mystery then
                w.event.pendingDiscovery=true
                w.event.ends=w.t+math.max(cfg.eventTime,150)
                -- Passing up a visible marker still spaces out the next offer.
                -- No tension, rivalry or memorial is consumed until discovery.
                w.encounterAt=w.t+S.streetDelay(w.event.delay)
            else
                discovered(w,w.event)
                S.arrive(w,w.event)
            end
        end
        if defer then return commit end
        commit()
    end

    -- A scheduled raid is only a tip. An active battle matters on its own block.
    function S.nearWar(w,x,y)
        local p=w.war and not homeRaid(w,w.war) and C.sites[w.war.site]
        return p and (x-p.x)^2+(y-p.y)^2<=cfg.leaveRange^2
    end
    -- Sleep advances the wait between offers and the occupation of vacant turf.
    -- Loading an older game clock cannot backdate a payment or grant an instant site.
    -- A veteran can challenge a weaker incumbent. Both survive in the
    -- same roster, so their existing relationships follow the change.
    function S.intrigue(w,x,y)
        if not w.nextIntrigue then w.nextIntrigue=w.world+43200 return end
        if w.world<w.nextIntrigue or w.claim or w.war or w.event then return end
        w.nextIntrigue=w.world+43200
        if pick(w,100)>27 then return end
        local start=pick(w,#w.bases)
        for offset=0,#w.bases-1 do
            local i=1+(start+offset-1)%#w.bases
            local b,site=w.bases[i],C.sites[i]
            local head=b.head
            if not b.vets or b.owner==CREW or b.owner=="Vacant" or site.retired or b.vacantUntil or b.tasks
                or head.due or head.rankAt or head.fallen or (w.job and w.job.site==i) or (w.plan and w.plan.site==i)
                or (x-site.x)^2+(y-site.y)^2<350^2 or (S.stillHere and S.stillHere(head.uid)) then continue end
            for n,p in ipairs(b.vets) do
                if p.fallen or p.recruited or p.due or p.rankAt or p.uid==head.uid or (p.family and p.family~=b.owner)
                    or (w.job and p.uid==w.job.uid) or (S.stillHere and S.stillHere(p.uid))
                    or not (p.tier or (p.wins or 0)>0 or (p.escaped or 0)>0)
                    or merit(p)<=merit(head) then continue end
                city.track(w,i)
                b.vets[n],b.head=head,p
                local pawn=S.resent and S.peaceful and S.peaceful(p.uid)=="Ally" and S.resent(p,false,i)
                b.tipUid=nil
                p.promoted="Ousted "..head.name
                head.promoted=nil
                city.track(w,i)
                if S.onPromotion then S.onPromotion(i,p,S.rank(w,i)) end
                S.news(w,"Betrayal",p.name.." pushed "..head.name.." out of command at "..site.label..".",i,
                    head.name.." is still with "..C.groups[b.owner].label..".",{person=p,former=head.name,pawn=pawn})
                w.nextIntrigue=w.world+86400
                return i
            end
        end
    end

    function S.update(w,dt,x,y,calendar,fighting,night,liveRaid)
        w.t+=dt
        clearHomeRaid(w)
        -- Prior per-award holds are already included in pending.
        w.johnCredits=nil
        if not w.payAt and (calendar~=false or w.lastCalendar) then
            local previous=w.lastCalendar or calendar or w.world
            w.payAt=nextPay(if calendar then math.min(previous,calendar) else previous)
        elseif calendar and w.lastCalendar and calendar<w.lastCalendar and w.payAt then
            -- A substantially older GTA save can move the calendar back
            -- months. Keep a just-paid morning closed on a short rewind.
            local nextMorning=nextPay(calendar)
            if nextMorning+86400<w.payAt then w.payAt=nextMorning end
        end
        if calendar==nil then w.world+=dt -- headless simulation
        elseif type(calendar)=="number" then
            if w.plan and w.plan.at and w.lastCalendar and calendar<w.lastCalendar and w.plan.at-calendar>86400 then
                -- An older save can move the date back. Keep the promised hour on the next available day.
                w.plan.at=calendar+(w.plan.at-calendar)%86400
            end
            if w.lastCalendar then w.world+=math.max(0,calendar-w.lastCalendar) end
            w.lastCalendar=calendar
        end
        if not w.raidClock then
            w.raidClock=1
            if not w.war then w.warAt=w.t+cfg.warGap end
        end
        if not enabled(w,"wars") and not w.war then w.warAt+=dt end
        if w.plan and not w.plan.at then
            w.plan.starts=nil
            w.plan.at=raidDate(w)
        end
        if cfg.hunts and cfg.encounters and enabled(w,"intrigue") and not fighting then S.intrigue(w,x,y) end
        if enabled(w,"street") and not fighting and not w.event then
            w.tension=math.min(100,w.tension+dt*(cfg.tensionRise+(if night then 2 else 0)+math.min(w.rep/5,3))/60)
        end
        if w.life and w.life.tryFavor and w.world>=w.life.tryFavor and not fighting then pocket.tick(w,C,S) end
        local receipts
        local sites,income=enabled(w,"sites"),enabled(w,"income")
        for i,b in ipairs(w.bases) do
            if not sites then b.paidAt+=dt continue end
            if C.sites[i].retired or b.tasks then continue end
            if b.vacantUntil then
                if w.world>=b.vacantUntil then
                    city.track(w,i)
                    post(w,i,CREW)
                    city.track(w,i)
                    w.takes+=1
                    w.families[CREW].wins+=1
                    S.news(w,"Crew arrival","",i)
                    S.say(w,"Crew",C.sites[i].label.." is yours. $"..crew.rate(w,i).." per cycle.")
                end
                continue
            end
            if b.head.due or b.head.rankAt then staff(w,i,b) end
            if b.owner==CREW and not income then b.paidAt+=dt continue end
            local elapsed=math.floor((w.t-b.paidAt)/cfg.payEvery)
            if elapsed>=1 then
                local amount=C.sites[i].rate*elapsed
                if b.owner==CREW then
                    receipts=receipts or {}
                    amount=crew.accrue(w,i,math.floor(b.paidAt/cfg.payEvery)+1,elapsed,receipts)
                end
                b.paidAt+=elapsed*cfg.payEvery
                bank.income(w.families[b.owner],b,C.sites[i],amount,elapsed)
            end
        end
        if receipts then w.pending+=crew.settle(w,receipts) end
        local now=w.lastCalendar or w.world
        if w.payAt and now>=w.payAt and w.pending==0 then w.payAt=nextPay(now) end
        if w.event then
            local e=w.event
            local valid=if e.field then w.job and w.job.active and w.job.uid==e.person
                elseif e.quiet or e.job then not S.nearWar(w,x,y) and e.job==(if w.job and w.job.active and not w.job.hunt then w.job.uid else nil)
                    and S.roster(w,e.site,e.person)~=nil
                else not (w.job and w.job.active and not w.job.hunt)
            if valid and not e.field and e.person==e.uid and S.rank(w,e.site)=="Boss"
                and not (e.kind=="Funeral" and e.memorial and e.party>=2) then valid=false end
            if not valid or not S.live(w,e) or w.claim or (not e.field and (w.t>=e.ends
                or w.war and (w.war.site==e.site or S.nearWar(w,x,y) or S.nearWar(w,e.x,e.y)))) then w.event=nil end
        end
        if w.war and w.t>=w.war.ends and not liveRaid then S.resolve(w,nil) end
        if w.job and not S.live(w,w.job) then unavailable(w,w.job.site,w.job.uid) end
        if w.plan then updatePlan(w,x,y) end
        if cfg.wars and enabled(w,"wars") and not w.war and not w.plan and w.t>=w.warAt then S.contest(w,nil,x,y) end
        if not w.job and w.t>=w.offerAt then S.offer(w,x,y) end
    end

    -- Store the request before the companion can spend it. Never infer a deposit
    -- from the amount in a single inventory item or re-send an ambiguous request.
    function S.requestPayment(w,persist,quote)
        if w.transfer or w.pending<=0 or w.internalFunds==true or not cfg.bank then return nil end
        local amount=math.min(2000000,S.payable(w))
        if amount<=0 then return nil end
        local deadline=w.payAt
        if quote and quote.limit<=0 then
            -- No credit can be issued. Never persist a transfer that a
            -- reload could mistake for an interrupted bank submission.
            w.payAt=nextPay(w.lastCalendar or w.world)
            if not persist() then w.payAt=deadline return nil end
            return nil,quote.reason or "full"
        end
        if quote then amount=math.min(amount,quote.limit) end
        local id=(w.requestNo or 0)+1
        if id>2147483647 then return nil end
        w.payAt=nextPay(w.lastCalendar or w.world)
        w.requestNo=id
        w.transfer={id=id,amount=amount,before=if quote then quote.before else -1}
        if not persist() then w.transfer=nil w.payAt=deadline return nil end
        return {id=id,amount=amount}
    end
    -- After an interrupted submission, count the amount as sent exactly
    -- once. Only a confirmed bank delta can issue the last-credit receipt.
    function S.finishPayment(w)
        local tx=w.transfer
        if not tx then return end
        w.pending-=tx.amount
        w.banked+=tx.amount
        w.transfer=nil
        if type(tx.id)=="number" then w.requestNo=math.max(w.requestNo or 0,tx.id) end
    end
    function S.paymentResult(w,r)
        local tx=w.transfer
        if not tx or not tx.id or type(r)~="table" or r.id~=tx.id then return "ignored" end
        if r.status=="paid" and type(r.amount)=="number" and r.amount>0 and r.amount%1==0 and r.amount<=tx.amount
            and type(r.before)=="number" and r.before>=0 and r.before%1==0 and r.after==r.before+r.amount
            and (tx.before<0 or r.before==tx.before) and r.after<=2000000 then
            w.pending-=r.amount
            w.banked+=r.amount
            w.transfer=nil
            w.receipt={amount=r.amount,at=w.t}
            S.say(w,"BuckMe","Deposit  +$"..r.amount..(if w.pending>0 then "   /   $"..w.pending.." pending" else ""))
            return "paid"
        end
        local changed=type(r.before)=="number" and type(r.after)=="number" and r.before>=0 and r.after>=0 and r.after~=r.before
        if not changed and (r.status=="unavailable" or r.status=="rejected" or r.status=="full") and r.amount==0 then
            w.transfer=nil
            return r.status
        end
        S.finishPayment(w)
        return "sent"
    end
    return S
end
return campaign

