-- Site records and editorial copy are frozen on the event. Drawing the UI
-- never advances the campaign's RNG or decides what happened at a site.
return function(C,S)
    local N={}
    local function group(id)
        return C.groups[id].label
    end
    local function post(b)
        local empty=b.owner=="Vacant" or b.head.due
        return table.concat({b.owner,if empty then 0 else b.head.uid,
            if empty then "" else (b.head.name:gsub("[|~#]"," "))},"|")
    end
    -- Six snapshots per site, thirteen sites per saved value. Old campaigns
    -- begin on the first day observed, without inventing prior ownership.
    local function ledger(w,i)
        local key="sites"..math.ceil(i/13)
        local page=w[key] or ""
        local pattern="#"..i..":([^#]+)"
        return page:match(pattern),key,page,pattern
    end
    -- Reverse transfers from live ownership. Each entry is elapsed seconds,
    -- a two-digit site number and the old owner's unique two-character prefix.
    local codes={}
    for id in pairs(C.groups) do codes[id:sub(1,2)]=id end
    local limit=96
    -- Keep old transfers in the save, but skip retired sites on the map.
    local decoded,visible,last
    local function history(w,map)
        local rows={}
        if type(w.turf)=="string" and type(w.turfStart)=="number" and type(w.turfSeq)=="number" then
            if last~=w.turf then
                visible={}
                for t,i,c in w.turf:gmatch("(%d+)(%d%d)(%a%w)") do
                    local k=tonumber(i)
                    if codes[c] and w.bases[k] and C.sites[k] then
                        local r={at=tonumber(t),i=k,old=codes[c]}
                        table.insert(rows,r)
                        if not C.sites[k].retired then table.insert(visible,r) end
                    end
                end
                decoded,last=rows,w.turf
            end
            return map and visible or decoded,w.turfStart,w.turfSeq
        end
        -- On upgrade, go back only as far as every site's ledger allows.
        local start=math.floor(w.recordFrom or 0)
        for i in ipairs(w.bases) do
            if not ledger(w,i) then continue end
            local entries=N.timeline(w,i)
            if #entries==0 then continue end
            start=math.max(start,entries[#entries].at)
            for k=1,#entries-1 do
                local r,prior=entries[k],entries[k+1]
                if r.owner~=prior.owner then
                    table.insert(rows,{at=r.at,i=i,old=prior.owner,order=#rows})
                end
            end
        end
        table.sort(rows,function(a,b) return a.at>b.at or (a.at==b.at and a.order<b.order) end)
        while #rows>0 and rows[#rows].at<start do table.remove(rows) end
        return rows,start,#rows
    end
    -- Old campaigns can have property records but no visit list. Only an
    -- actual Crew tenure establishes that the player knew the address.
    -- Read both bounded histories, since either one can roll over first.
    local held,bases,transfers
    function N.heldByCrew(w,i)
        if bases~=w.bases or transfers~=w.turf then
            bases,transfers,held=w.bases,w.turf,{}
            for k,s in ipairs(C.sites) do
                local entries=ledger(w,k)
                if not s.retired and entries and entries:find("|"..C.player.."|",1,true) then held[k]=true end
            end
            if type(w.turf)=="string" then
                for _,r in ipairs(history(w,true)) do
                    if r.old==C.player then held[r.i]=true end
                end
            end
        end
        return held[i]==true
    end
    -- Per-site totals survive the rolling event ledger. A vacancy is a
    -- pending handoff. Count it only once, when a new owner arrives.
    local function totals(w,site,old)
        local packed=w.turfCounts
        local moves=table.create(#C.sites,0)
        if type(packed)=="string" then
            local n=0
            for v in packed:gmatch("%d+") do
                n+=1
                if n>#C.sites then break end
                moves[n]=tonumber(v)
            end
            if n==#C.sites then return moves,packed:sub(1,1)=="?" end
            table.clear(moves)
            for i in ipairs(C.sites) do moves[i]=0 end
        end
        local rows,start,seq=history(w)
        local dest={}
        if site then dest[site]=old end
        for _,r in ipairs(rows) do
            local owner=dest[r.i] or w.bases[r.i].owner
            if owner~="Vacant" and owner~=r.old then moves[r.i]+=1 end
            dest[r.i]=r.old
        end
        local partial=start>0 or seq>#rows or (w.recordFrom or 0)>0
        for i,s in ipairs(C.sites) do
            if not s.retired and (dest[i] or w.bases[i].owner)~=s.owner then partial=true end
        end
        return moves,partial
    end
    local function record(w,i,at,old)
        local rows,start,seq=history(w)
        local moves,partial=totals(w,i,old)
        if old and w.bases[i].owner~="Vacant" then moves[i]+=1 end
        w.turfCounts=(if partial then "?" else "")..table.concat(moves,",")
        if old then
            rows=table.clone(rows)
            table.insert(rows,1,{at=at,i=i,old=old})
            seq+=1
        end
        local packed={}
        for k,r in ipairs(rows) do
            if k>limit then
                start=r.at
                break
            end
            packed[k]=string.format("%d%02d%s",r.at,r.i,r.old:sub(1,2))
        end
        w.turf,w.turfStart,w.turfSeq=table.concat(packed),start,seq
    end
    function N.atlas(w,offset,serial)
        local rows,start,seq=history(w,true)
        local n=math.clamp((offset or 0)+seq-(serial or seq),0,math.min(limit,#rows))
        local r=rows[n+1]
        local a={owners={},counts={},labels={},order={C.player},offset=n,serial=seq,sites=C.siteCount,
            total=math.min(limit,#rows)+1,at=if r then r.at else start}
        for _,id in ipairs(C.rivals) do table.insert(a.order,id) end
        table.insert(a.order,"Vacant")
        for _,id in ipairs(a.order) do
            a.labels[id]=group(id)
            a.counts[id]=0
        end
        for i,b in ipairs(w.bases) do if not C.sites[i].retired then a.owners[i]=b.owner end end
        for k=1,n do a.owners[rows[k].i]=rows[k].old end
        for _,id in pairs(a.owners) do a.counts[id]+=1 end
        -- Compare the selected map with the present. Multiple transfers of
        -- one site only count once, and taking it back cancels the change.
        a.changed={} a.gained=0 a.lost=0 a.different=0
        for i,thenOwner in pairs(a.owners) do
            local now=w.bases[i].owner
            if now~=thenOwner then
                a.changed[i]=now
                a.different+=1
                if now==C.player then a.gained+=1 end
                if thenOwner==C.player then a.lost+=1 end
            end
        end
        if r and n<limit then a.site,a.before,a.after=r.i,r.old,a.owners[r.i] end
        return a
    end
    function N.overview(w,known)
        local a=N.atlas(w)
        a.moves,a.partial=totals(w)
        a.starting={} a.transfers=0 a.touched=0 a.peak=0
        for _,id in ipairs(a.order) do a.starting[id]=0 end
        for i,s in ipairs(C.sites) do
            if s.retired then continue end
            if known and not known[i] then
                a.sites-=1
                a.counts[a.owners[i]]-=1 a.owners[i]=nil a.moves[i]=0
                continue
            end
            a.starting[s.owner]+=1
            local n=a.moves[i]
            if n>0 then a.transfers+=n a.touched+=1 end
            if n>a.peak then a.peak=n a.hot=i a.ties=1
            elseif n>0 and n==a.peak then a.ties+=1 end
        end
        return a
    end
    function N.track(w,i)
        if C.sites[i].retired then return end
        if Extended and Extended.lineage then Extended.lineage.changed(w,i,S) end
        local old,key,page,pattern=ledger(w,i)
        local current=post(w.bases[i])
        if old and old:match("^%d+|([^~]+)")==current then return end
        local at=if old then w.world else w.recordFrom or 0
        if Extended and Extended.archive then Extended.archive.track(w,i,N.timeline,at,w.bases[i]) end
        local prior=old and old:match("^%d+|(%w+)|")
        if prior and prior~=w.bases[i].owner then record(w,i,at,prior)
        elseif not w.turf then record(w) end
        local rows=if old then string.split(old,"~") else {}
        if #rows>=6 then table.remove(rows) end
        table.insert(rows,1,math.floor(at).."|"..current)
        w[key]="#"..i..":"..table.concat(rows,"~")..(page:gsub(pattern,""))
    end
    function N.timeline(w,i)
        local entries={}
        if C.sites[i].retired then return entries end
        local packed=ledger(w,i) or (math.floor(w.recordFrom or 0).."|"..post(w.bases[i]))
        for t,id,uid,name in packed:gmatch("(%d+)|(%w+)|(%d+)|([^~]*)") do
            if C.groups[id] then
                if S.factionLabels and S.factionLabels[name:lower()] then name=S.identity(w,id,tonumber(uid)).name end
                table.insert(entries,{at=tonumber(t),owner=id,label=group(id),uid=tonumber(uid),
                    name=if name~="" then name else nil})
            end
        end
        return entries
    end
    function N.age(seconds)
        local m=math.floor(math.max(0,seconds)/60)
        if m<1 then return "Now" end
        if m<60 then return m.."m ago" end
        if m<1440 then return math.floor(m/60).."h ago" end
        return math.floor(m/1440).."d ago"
    end
    local function elapsed(seconds)
        if seconds<3600 then return "less than an hour" end
        if seconds<7200 then return "an hour" end
        if seconds<172800 then return math.floor(seconds/3600).." hours" end
        return math.floor(seconds/86400).." days"
    end
    local function previous(w,uid,kind)
        for _,e in ipairs(w.news) do
            if not e.brief and e.actor==uid and (not kind or kind==e.who) then return e end
        end
    end
    local function holdings(w,id)
        local n=#S.land(w,id)
        if n==0 then return group(id).." has lost its last foothold in Leonida." end
        if n==1 then return "That leaves "..group(id).." with one address in Leonida, "..C.sites[S.land(w,id)[1]].label.."." end
        return group(id).." still holds "..n.." other sites in Leonida."
    end
    -- Keep the raw record for personal histories. Only the outcome of an
    -- incident goes into the paper. Never roll different people together.
    local routine={Recruit=true,Promotion=true,Meeting=true,Reunion=true,
        ["Raid underway"]=true,["Defend your turf"]=true}
    local personal={Death=true,Injury=true,Survivor=true,Rival=true}
    local importance={Wire=5,Dispute=4,Turf=4,Vacant=4,["Takeover failed"]=4,Succession=3,
        Rival=5,Death=4,Survivor=3,Injury=1}
    local function sameIncident(newer,e)
        return newer and newer.place==e.place and newer.time and e.time and newer.time-e.time<=90
            and newer.world and e.world and newer.world-e.world<3600
    end
    function N.edition(news)
        local picked,sites,people,skipped={},{},{},{}
        for _,e in ipairs(news) do
            local k=e.who
            if not S.public(e) or e.brief or routine[k] then continue end
            if k=="Wire" and e.text:find(" finished the meeting.",1,true) then continue end
            if k=="Dispute" and e.text:find(" moving on ",1,true) then continue end
            local site=sites[e.place]
            if (k=="Death" or k=="Injury") and e.actor and sameIncident(site,e) and site.former==e.actor then continue end
            local index=if personal[k] then people else sites
            local id=if personal[k] then e.actor else e.place
            if id and not e.localReport then
                local newer=index[id]
                if sameIncident(newer,e) then
                    if (importance[k] or 2)<=(importance[newer.who] or 2) then continue end
                    skipped[newer]=true
                end
                index[id]=e
            end
            table.insert(picked,e)
        end
        local list={}
        for _,e in ipairs(picked) do if not skipped[e] then table.insert(list,e) end end
        return list
    end
    -- Select links from this slot's visible archive. A person can change
    -- address. A different person carrying the same name is not a match.
    function N.related(stories,at)
        local e=stories[at]
        if not e or e.localReport then return end
        local sameSite
        for k=at+1,#stories do
            local old=stories[k]
            if old.localReport then continue end
            if e.actor and old.actor==e.actor then return k end
            if e.place and e.place==old.place and not sameSite then
                if e.who=="Succession" and old.world==e.world and (old.who=="Recruit" or old.who=="Promotion") then continue end
                sameSite=k
            end
        end
        return sameSite
    end
    local function office(w,i)
        local b=w.bases[i]
        if b.owner=="Vacant" then return "The operation is changing hands." end
        local home=C.sites[i].owner
        local n=#S.land(w,b.owner)
        if n==1 then return "This is the last operation still in the hands of "..group(b.owner).."." end
        if home~=b.owner and (w.recordFrom or 0)==0 then
            return "At the start of our coverage, "..group(home).." ran this operation. It is now one of "..n.." held by "..group(b.owner).."."
        end
        local main=S.command(w,b.owner)[1]
        if main==i then return "Of the "..n.." sites controlled by "..group(b.owner)..", this one is among the most lucrative." end
        local boss=w.bases[main].head
        if not boss.due and S.rank(w,main)=="Boss" then
            return "The appointment leaves "..boss.name.." in charge of "..group(b.owner).." at "..C.sites[main].label.."."
        end
        return group(b.owner).." has "..n.." operations. The top job in the family is still open."
    end
    -- At most nine scalars per article, including the raw log line.
    function N.report(w,e,i,facts)
        local kind,place=e.who,e.place
        local b=i and w.bases[i]
        local gang=b and group(b.owner)
        local p=facts and facts.person
        e.world=math.floor(w.world or 0)
        if p then e.actor=p.uid end
        -- Decide from the posting and history at the time, never today's
        -- roster. Keep these small records for future reporting.
        local priorEscape=if kind=="Death" and p then previous(w,p.uid,"Survivor") else nil
        if (personal[kind] and p and not p.tier and (not b or b.head.uid~=p.uid)
                and not priorEscape)
            or (facts and (facts.meeting or (facts.returning and not facts.reprisal)))
            or (kind=="Dispute" and facts and facts.lost and facts.lost<2 and b
                and not b.head.tier and #S.land(w,b.owner)>1) then
            e.brief=true
            return
        end
        local function story(title,body,background)
            e.headline=title
            e.copy=body
            if background then e.context=background end
        end
        local function past()
            local rows=N.timeline(w,i)
            return rows[2],rows[3]
        end
        if kind=="DriveBy" and p then
            local recent=previous(w,p.uid)
            local past=if recent and recent.place then "Our last report placed "..p.name.." at "..recent.place.."." else ""
            story("Gunfire from a passing car",e.text,p.name.." was behind the wheel. "..past)
        elseif kind=="Betrayal" and p then
            local last=previous(w,p.uid)
            local lead=if last and last.world and last.place then p.name.." was last in these pages "..elapsed(w.world-last.world).." ago at "..last.place..". " else ""
            story("A split inside "..gang,lead..e.text.." The operation remains in the same hands.",facts.former.." lost the post but stayed with the family.")
        elseif kind=="Funeral" and p then
            local death
            for _,row in ipairs(w.news) do
                if row.actor==p.uid and row.who=="Death" and row.world then death=row break end
            end
            local detail=if death then "The death was reported "..elapsed(w.world-death.world).." ago." else nil
            story("A service for "..p.name,e.text,detail and (detail.." "..(e.context or "")))
        elseif kind=="Ambush" and p then
            local old=previous(w,p.uid,"Survivor") or previous(w,p.uid,"Rival")
            local past=if old and old.world then "The feud made the papers "..elapsed(w.world-old.world).." ago." else nil
            story(p.name.." strikes back",gang.." members took up positions on both sides of the street. "..p.name.." led the ambush.",past)
        elseif kind=="Succession" and p and p.tier and (p.escaped or 0)>=2 then
            local prior=previous(w,p.uid,"Rival")
            local job=if S.rank(w,i)=="Boss" then "now leads "..gang.." from "..place else "now runs "..place.." for "..gang
            local name=if p.escaped==2 then "Twice a survivor, now in charge" else "A survivor takes command"
            local trail=if prior and prior.place and prior.place~=place then "That feud last made news at "..prior.place..", "..elapsed(w.world-prior.world).." ago." else nil
            local fights=if p.escaped==2 then "two" else tostring(p.escaped)
            local lead="After surviving "..fights.." fights in the same feud, "..p.name.." "..job.."."
            local vacancy,former=past()
            if facts.promoted and vacancy and former and former.name and former.owner==b.owner then
                local death=previous(w,former.uid,"Death")
                local change=if death and death.world>=former.at and death.place==place then "the death of "..former.name else former.name.."'s departure"
                lead..=" The promotion comes "..elapsed(w.world-vacancy.at).." after "..change.."."
            end
            story(name,lead,trail)
        elseif facts and facts.reunion then
            story(p.name.." resurfaces",e.text.." "..(if facts.friend then "Both walked away from the meeting without a fight." else "The reunion passed without incident."))
        elseif facts and facts.returning then
            local last=previous(w,p.uid,"Rival")
            story(if facts.reprisal then "An old score for "..p.name else p.name.." is back",
                p.name.." of "..gang.." has turned up again."..(if last then " The last report on this rivalry came "..elapsed(w.world-last.world).." ago." else "")..
                    (if facts.reprisal then " This time the search is personal." else " The rivalry has a connection to "..place.."."))
        elseif facts and facts.out then
            local rows=S.command(w,facts.out)
            if #rows>0 then return end
            local who=group(facts.out)
            local old=past()
            local holder=if b.vacantUntil then "Your crew is due to move in within "..elapsed(b.vacantUntil-w.world).."."
                else gang.." now controls the site."
            story(who.." loses its last address",place.." was the last foothold "..who.." had in Leonida. "..
                (if old and old.name then "The last name on the door was "..old.name.."." else "That foothold is gone."),holder)
        elseif facts and facts.rank then
            local name=p.name
            story(if facts.rank=="Boss" then name.." takes the top job" else "A promotion for "..name,
                name.." has gone from "..string.lower(facts.was).." to "..string.lower(facts.rank).." without changing addresses. "..place.." remains home base for the newly promoted "..gang.." officer.")
        elseif kind=="Vacant" then
            local old=past()
            if old then
                story("An empty post at "..place,old.label.." no longer controls "..place.."."..(if old.name then " The last person to run it was "..old.name.."." else "").." Your crew is due to move in within "..elapsed(b.vacantUntil-w.world)..".",
                    holdings(w,old.owner))
            end
        elseif kind=="Crew arrival" then
            local old,prior=past()
            if old then
                story("A new crew at "..place,"After "..elapsed(w.world-old.at).." with nobody in charge, "..b.head.name.." has taken over at "..place.." for your crew.",
                    if prior then "The operation belonged to "..prior.label.." before it stood empty." else nil)
            end
        elseif kind=="Succession" and b then
            local old,prior=past()
            if b.head.due then
                local death=old and old.name and previous(w,old.uid,"Death")
                local confirmed=death and death.world>=old.at and death.place==place
                if confirmed then e.former=old.uid end
                local lead=if confirmed then "The death of "..old.name.." leaves a vacancy at "
                    elseif old and old.name then old.name.." is out of the top job at " else "There is an opening at "
                story("Who takes over at "..place.."?",lead..place..". "..gang.." is expected to name a replacement in "..elapsed(b.head.due-w.world)..".")
            elseif p and old then
                local link=""
                local subject=gang.." has put "..p.name.." in charge of "..place..", filling a post that sat empty for "..elapsed(w.world-old.at).."."
                if prior and prior.name then
                    local died=previous(w,prior.uid,"Death")
                    link=if died and died.world>=prior.at and died.place==place then " The vacancy followed the death of "..prior.name.."." else " The previous postholder was "..prior.name.."."
                end
                local note=if not e.context then office(w,i) else nil
                story(if facts.promoted then p.name.." gets the top job" else "A new face at "..place,subject..link,note)
            end
        elseif kind=="Death" and p then
            local last=priorEscape or previous(w,p.uid,"Rival")
            local lead=if p.tier then "A long rivalry has ended. " else ""
            if last then
                lead=if last.who=="Survivor" then elapsed(w.world-last.world):gsub("^%l",string.upper).." ago, "..p.name.." walked away from an earlier encounter. " else "The rivalry made news "..elapsed(w.world-last.world).." ago. "
            end
            story(p.name.." confirmed dead",lead..e.text:gsub("^Your rival ",""))
        elseif kind=="Injury" and p then
            local last=previous(w,p.uid,"Survivor")
            story(p.name.." reported wounded",e.text..(if last then " This is the second report of trouble for "..p.name.." since word came through of an earlier escape." else " No further word on their condition was available at press time."))
        elseif kind=="Survivor" and p then
            local injury=previous(w,p.uid,"Injury")
            local lead=if injury then "An update on "..p.name..", reported wounded "..elapsed(w.world-injury.world).." ago. " else ""
            story(p.name.." pulls through",lead..e.text..(if (p.escaped or 0)>1 then " That makes "..p.escaped.." separate encounters with you." else ""))
        elseif kind=="Rival" and p then
            if facts.returning then
                local last=previous(w,p.uid,"Injury") or previous(w,p.uid,"Survivor")
                local detail=if last and last.world then "The last report on "..p.name.."'s injuries came in "..elapsed(w.world-last.world).." ago." else nil
                story(p.name.." is back",e.text,detail)
            elseif facts.win then
                story(if p.beat==1 then "First blood to "..p.name else "The rematch goes to "..p.name,
                    e.text..(if p.beat==1 then " It is the first recorded win for "..p.name.." in this feud." else " The pair have been here before. That brings the tally to "..p.beat.." wins for "..p.name.."."),
                    (if facts.street then "The two crossed paths away from the operation." else "The encounter took place on the grounds of "..place.."."))
            elseif p.motive then
                story("A new rival",e.text,S.context(p))
            else
                story("Twice a survivor",p.name.." walked away from a second encounter with you. That puts a familiar name on the list of personal rivals.")
            end
        elseif kind=="Raid" then
            story(place.." stays with "..gang,e.text.." The winners left without taking the one thing they came for.")
        elseif kind=="Takeover failed" then
            story("Still standing, without a leader",gang.." held on to "..place.." but lost the person running it.",
                if b.head.due then "A replacement is expected in "..elapsed(b.head.due-w.world).."." else nil)
        elseif b and (kind=="Raid underway" or kind=="Defend your turf" or kind=="Dispute" or kind=="Turf") then
            local old=past()
            if w.war and w.war.site==i then
                local attacker=group(w.war.attacker)
                local hook=if old and old.owner==w.war.attacker then "The group is back for a place it once held. " else ""
                story(place.." under pressure",hook..attacker.." has moved on "..place..", one of the operations held by "..gang..".",
                    if #S.land(w,b.owner)==1 then "A loss here would cost "..gang.." its last base in Leonida." else e.context)
            elseif old and old.owner~=b.owner and e.text:find(" took ",1,true) then
                local returned=false
                for k,r in ipairs(N.timeline(w,i)) do if k>1 and r.owner==b.owner then returned=true end end
                story(if returned then gang.." returns to "..place else place.." changes hands",
                    e.text..(if old.name then " That ends "..old.name.."'s time in charge." else "")..(if b.head.due then " The incoming crew has yet to name a replacement." else ""),holdings(w,old.owner))
            elseif e.text:find(" held ",1,true) then
                local losses=facts and facts.lost or 0
                local detail=if b.head.due then " The search for a replacement begins with the site still under "..gang.." control."
                    elseif losses>0 then " The defense cost "..gang.." "..losses..(if losses==1 then " member." else " members.")
                    elseif #S.land(w,b.owner)==1 then " A defeat here could have cost "..gang.." its last address in Leonida."
                    elseif old and old.name then " The last person to hold the post here was "..old.name.."."
                    else " The raid ended with "..gang.." still in control of all "..#S.land(w,b.owner).." of its operations."
                story(if b.head.due then "A costly defense at "..place else place.." holds out",e.text..detail)
            end
        end
    end

    -- Only the active letter gets a new observation. A replacement offer
    -- must be about someone the player has really met at this point.
    function N.remark(w,j,b)
        local n=j.chapter
        if not n or n<=1 or n>=39 then return end
        local p=b.head
        local late=n>=29
        if p.beat and p.beat>0 then
            if late then return p.name..". I remember the view from the floor. I remember looking down at it." end
            if n%2==1 then return "I see "..p.name.." has already had the pleasure of making your acquaintance. My condolences." end
            return p.name.." got the better of you before. I have left the space for the date of payment blank."
        elseif (p.escaped or 0)>0 then
            if late then return p.name..". Still warm. The same name keeps coming through." end
            if n%2==1 then return "There is a pencil mark beside "..p.name..". I use pencil when I have reason to doubt the outcome." end
            return "I kept the carbon copy for "..p.name..". It seemed premature to throw it away."
        elseif w.lastReceipt and w.world-w.lastReceipt>=4*86400 then
            if late then return "The days you were away are all dated the same. I have checked." end
            return "It has been "..math.floor((w.world-w.lastReceipt)/86400).." days since I last paid you. For the first two I continued to set a place."
        elseif n%3==0 and ledger(w,j.site) then
            local list=N.timeline(w,j.site)
            local old=list[2]
            if old and not old.name then old=list[3] end
            if old and old.name and old.uid~=p.uid then
                return if late then "Under "..p.name.." I can still read "..old.name..". The paper is getting thin." else
                    "My envelope for "..C.sites[j.site].label.." still says "..old.name..". I have crossed it out."
            end
        end
    end
    return N
end
