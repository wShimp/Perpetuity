-- Classic reads the same campaign and view data as Experimental. In particular,
-- keep contract decisions, People records, news links and setting IDs shared.
local function upgrades(v,t,w,S,C)
    local M,group=S.crew,C.groups[C.player]
    local a={name=group.label,crest=group.crest,tint=group.tint,tab=7,cursor=t.cursor,
        count=#M.list(w).." / "..M.capacity(w),home=w.hq and C.sites[w.hq].label,
        wait=M.homeWait(w),rows={},upgrades={},n=3,at=t.upgradeAt or 1,
        msg=t.msg,good=t.good and not t.upgradeConfirm,confirm=t.upgradeConfirm}
    v.team=a
    for n=1,3 do
        local q=M.upgrades.quote(w,C,n)
        local item=q.item or q.track[q.level]
        q.hint=if item.slots then "Crew capacity   /   "..item.slots.." hires."
            elseif item.accuracy then "Minimum accuracy   /   "..item.accuracy.." for deployed fighters."
            else "Crew issue   /   "..M.arms[item.arm].label.."   /   "..item.protection.."% damage reduction for deployed fighters."
        a.upgrades[n]=q
    end
    local q=a.upgrades[a.at]
    a.hint=q.hint
    v.nav="Upgrade"
    v.primary=if a.confirm then "Confirm" elseif q.item then "Review" else nil
    v.back=if a.confirm then "Cancel" else "Crew"
end

-- An equipment upgrade changes the default issue. The same gun can
-- appear in the weapon list, but there is no separate purchase for it.
local function issuedGear(v,a,pick,w,M)
    local issued=M.upgrades.issued(w,M).label
    for k,row in ipairs(a.rows) do
        local choice=pick.rows[(a.first or 1)+k-1]
        if choice.kit then
            if choice.pick==1 then row.choice="Crew issue"
            elseif M.upgrades.included(w,choice.pick) then
                row.choice=issued.."   /   Included"
                local quote=a.style.quote
                if quote then quote.price=0 quote.buy=0 end
            end
        elseif choice.key=="arm" then
            if choice.pick==1 then row.note="Crew issue   /   "..issued
            elseif M.upgrades.included(w,choice.pick) then
                row.tag="Included"
                if row.active then
                    v.primary=nil
                    a.hint="Your crew already issues the "..issued..". Choose Crew issue to use it."
                end
            end
        end
    end
end

local function team(v,t,w,S,C,rt,journal)
    local pick=t.preview or t
    if t.cursor==8 or pick.tab==8 then
        local runs=S.runs.panel(w,pick.runs or {},rt)
        v.team={tab=8,cursor=t.cursor,runs=runs,at=math.clamp(pick.at or 1,1,#runs.rows),
            msg=t.msg,good=t.good,rows={},n=#runs.rows}
        v.nav="Run" v.primary="Select" v.back="Crew"
        return
    end
    if t.cursor==7 or pick.tab==7 then
        upgrades(v,t,w,S,C)
        return
    end
    Team.view(v,t,w,S,C,journal)
    local a=v.team
    if (a.posting or a.style) and (w.crewGear or 0)>0 then issuedGear(v,a,pick,w,S.crew) end
    if a.tab==5 then
        components.funds.view(v,t,w,S,C,rt)
    elseif not t.cursor and not v.tabs and not a.posting and (a.tab==1 or a.tab==2) then
        -- Team.view supplies just the visible slice. Match queued recruits
        -- and roster members by identity even if the list changes after a hire.
        a.pick=t.pick or {}
        for i,row in ipairs(a.rows) do
            local member=pick.rows[a.first+i-1]
            if member then row.mark=table.find(a.pick,member.id) end
        end
    end
    if v.back=="Wall" then v.back=if t.pick then "Clear marks" else "Tabs" end
end

local function peopleView(v,ui)
    v.tab=5
    if v.inspect then return end
    v.filter=v.filter or 1
    v.filterFrom=ui.filterFrom
    if ui.newsLink then
        v.linkedHeadline=v.linkedHeadline or "News"
        v.first,v.total,v.selected=1,#v.people,1
        return
    end
    if ui.filterCursor then
        v.filterCursor=ui.filterCursor
        v.back="Cancel" v.nav="Category" v.primary="Results"
    elseif ui.findCol then
        v.back=if ui.pick then "Cancel" else "Results"
        v.nav=if ui.pick then "Choose" elseif v.find.enabled then "Field" else "Category / Results"
        v.primary=if ui.pick then "Apply" else "Choose"
    else
        local p=v.people[v.selected]
        v.primary=nil
        if p and not v.find.loading and (p.owner~="Animal" or Figure.supports(Figure.subject(p)) or (p.report and p.report.pose)) then
            local frames=p.report and p.report.frames
            v.primary=if frames and #frames>1 then "Hit history" else "Inspect"
            v.nav=v.foot
        end
    end
end

return function(ui,w,S,C,rt,journal,padInput,deps)
    local v=deps.buildRegion()
    if not ui.open or not w or not rt.ready or rt.blocked or ui.talk then return v end
    v.wall=nil v.pointer=nil
    if not ui.tabs and (v.back=="Wall" or v.back=="Close") then v.back="Tabs" end
    if v.tab==1 then
        if v.pane=="list" and not ui.pane then v.pane="text" end
        return v
    elseif v.tab==5 or ui.newsLink then
        peopleView(v,ui)
        return v
    elseif v.tab==6 then
        if v.linkedStory and v.earlier then
            v.hint="Left / Right   Choose action"
        end
        return v
    elseif v.tab==7 then
        if v.settings and not ui.features and not ui.sandbox then
            v.settings[1]={"Gameplay","Open","Choose which Perpetuity features are active in this campaign."}
        end
        return v
    end

    local CREW,cfg=deps.CREW,deps.cfg
    local timeLeft,distance,range=deps.timeLeft,deps.distance,deps.range
    local people,map=deps.people,deps.map
    local j,a,cl=w.job,w.war,w.claim
    local function dist(i) return range(distance(rt.x,rt.y,rt.z,C.sites[i])) end
    if ui.raidOrder then
        components.orders.view(v,ui.raidOrder,w,S,C,rt,dist)
    elseif v.tab==4 and not ui.fam then
        local operations=deps.operations
        local prior=operations[ui.ops]
        deps.groupSites()
        local pos=if prior then table.find(operations,prior) else ui.ops
        ui.ops=math.clamp(pos or 1,1,math.max(1,#operations))
        local selected=operations[ui.ops]
        v.sites=C.sites v.known=deps.known v.owners=deps.owners
        if rt.x and rt.y then
            v.mapPlayer={x=rt.x,y=rt.y}
            if w.options.mapFog~=false then v.fog=rt.fog end
        end
        if not selected or prior and not pos then
            ui.team=nil ui.siteAction=nil ui.timeline=nil ui.routeWarning=nil
            if not ui.tabs then ui.atlas="owners" end
        end
        if ui.team then
            if selected and ui.team.manage==selected and w.bases[selected].owner==CREW then
                team(v,ui.team,w,S,C,rt,journal)
                return v
            end
            ui.team=nil ui.siteAction=nil
        end
        if selected and ui.siteAction==4 and w.bases[selected].owner=="Vacant" then ui.siteAction=nil end
        if ui.tabs or ui.atlas or not selected then
            v.atlas=if deps.currentAtlas then deps.currentAtlas() else S.city.overview(w,deps.known)
            v.back=if ui.tabs then "Close" elseif ui.atlas=="sites" then "Owners" else "Tabs"
            if not selected then
                v.foot="No known sites" v.hint="Explore to discover gang sites."
            end
            v.primary="Choose owner"
            if ui.atlas then
                local a=v.atlas
                if ui.atlas=="sites" then
                    a.selectedSite=operations[ui.ops]
                    ui.owner=a.owners[a.selectedSite]
                    v.primary="Browse sites"
                else
                    if ui.owner=="Vacant" and a.counts.Vacant==0 then ui.owner=CREW end
                    v.primary=if ui.owner=="Vacant" then "Browse sites" else "Open family"
                end
                a.selectedOwner=ui.owner
            end
            return v
        end
        v.back="Map"
        if cl then
            local site=C.sites[cl.site]
            local left=math.max(0,math.ceil(cfg.exitRange-distance(rt.x,rt.y,rt.z,site)))
            v.progress=S.progress(cl,w)
            v.exit=site.label.."   /   "..(if cl.tasks then "Finish site objectives ("..cl.tasks..")" else "Move "..left.." m farther away")
        end
        local rows=if cl then 7 else 8
        local first=math.clamp(ui.ops-3,1,math.max(1,#operations-rows+1))
        v.ops={} v.first=first v.total=#operations v.selected=ui.ops-first+1
        v.nav="Operation" v.primary="Actions"
        -- Territory history stays on the parent atlas. The third site
        -- command must match the actual officer and pin, even during handoff.
        local b=w.bases[selected]
        local seek=b.owner~="Vacant" and not b.head.due and not S.located(w,selected)
        local tracking=if seek then (if w.seek==b.head.uid then "Stop looking" else "Seek lead")
            elseif rt.pin==selected then "Clear pin" else "Pin site"
        v.mapCommands={"GPS site","Site history",tracking,
            if b.owner==CREW then "Assign Crew" elseif b.owner~="Vacant" then "Order raid" else nil}
        v.siteAction=ui.siteAction
        if ui.siteAction then
            v.nav="Action" v.primary="Select" v.back="List"
            if ui.siteAction==2 then
                local old=S.city.timeline(w,selected)[2]
                if old and seek and old.uid==b.head.uid then v.hint="Previous   /   Officer unidentified"
                else v.hint=if old then "Previous   /   "..(S.displayName(old) or old.label) else "No earlier leaders recorded." end
            elseif ui.siteAction==3 then
                v.hint=if seek and w.seek==b.head.uid then "Stop asking about this officer."
                    elseif seek then "Ask members of this family about the officer at this site."
                    elseif rt.pin==selected then "Remove this site's pin."
                    else "Keep this site marked on the game map."
            elseif ui.siteAction==4 then v.hint=if b.owner==CREW then "Choose a manager from your roster and compare income and defense." else "Review the deployment cost before sending your crew."
            end
        end
        if ui.timeline then
            v.back="Sites"
            v.primary="GPS site"
            if Extended and Extended.archive then
                v.timeline,v.totalPosts,ui.past=Extended.archive.site(w,selected,C,S.city.timeline,ui.past)
                v.firstPost=ui.past
                ui.older=math.max(0,v.totalPosts-6)
                if ui.older>0 then v.nav="History" end
            else v.timeline=S.city.timeline(w,selected) end
            v.lastHit=S.contracts.last(w,selected)
            for _,entry in ipairs(v.timeline) do
                local hidden=entry.uid~=0 and entry.uid==b.head.uid and not S.located(w,selected)
                entry.name=if hidden then "Officer unidentified" else S.displayName(entry)
                entry.age=S.city.age(w.world-entry.at)
            end
        end
        v.warning=ui.routeWarning
        for k=first,math.min(first+rows-1,#operations) do
            local i=operations[k]
            table.insert(v.ops,components.siteView.operation(w,C,S,map,rt,i,dist,timeLeft))
        end
    elseif v.tab==3 then
        if ui.naming then
            v.naming=ui.naming v.back="Cancel" v.primary="Select"
            return v
        end
        if not ui.team then ui.team=Team.open(w,S,C,journal) end
        ui.team.wallTime=ui.wallTime
        team(v,ui.team,w,S,C,rt,journal)
        if v.team.site then v.team.distance=dist(v.team.site) end
        if ui.routeWarning and v.team.tab==3 and not ui.team.cursor and not ui.team.manage and not ui.tabs then
            v.team.msg=ui.routeWarning v.team.good=false
        end
        if ui.tabs then v.back="Close"
        elseif ui.team.cursor then
            v.back=if ui.team.cursor==ui.team.tab and ui.team.tab>=6 then "Tabs" else "Cancel"
            v.primary=if ui.team.cursor==Team.naming then "Edit name" else "Open"
        end
    elseif ui.fam then
        local id=S.teams[ui.fam]
        local f=w.families[id]
        local land={}
        for _,i in ipairs(S.command(w,id)) do
            if S.mapVisible(w,i) then table.insert(land,i) end
        end
        if not table.find(land,ui.branch) then ui.branch=land[1] ui.treeFocus=false end
        v.kicker=string.format("FAMILY   %02d / %02d",ui.fam,#S.teams)
        v.title=C.groups[id].label
        local tree={id=id,crew=id==CREW,lieutenants=S.lieutenants(#land),selected=table.find(land,ui.branch or 0),posts={},pinned=rt.pin==ui.branch}
        v.tree=tree
        tree.canRecord=Extended and Extended.lineage and Extended.lineage.available(w)
        if tree.canRecord and ui.chronicle then
            tree.record=Extended.lineage.view(w,S,C,journal,id,ui.chronicle)
            tree.siteCount=#land
            v.kicker="FAMILY   /   HISTORY"
            v.primary="Return"
        end
        tree.profile=C.groups[id].profile
        tree.focus=ui.treeFocus
        tree.crewNote=if w.hq then "Home   /   "..C.sites[w.hq].label else "No home base selected"
        S.bank.summary(w,tree,if id==CREW then S.crew.budget(w) else nil)
        tree.results=f.wins..(if f.wins==1 then " win" else " wins").."   /   "..f.loss..(if f.loss==1 then " loss" else " losses")
        if id~=CREW then
            local r=S.relation(w,id,CREW)
            tree.stance=(if r<=cfg.warLine then "At war" elseif r<=cfg.clashLine then "Hostile" else "Uneasy").." ("..r..")"
        end
        if tree.record then return v end
        for _,i in ipairs(land) do
            local b=w.bases[i]
            local known=b.head.due or S.located(w,i)
            local sought=not known and w.seek==b.head.uid
            table.insert(tree.posts,{role=S.rank(w,i),name=S.displayName(b.head),due=b.head.due,unknown=not known,sought=sought,
                site=if known then C.sites[i].label elseif sought then "Seeking lead" else "Location unknown",
                down=known and cl and cl.site==i,job=known and j and j.site==i,war=known and a and a.site==i,planned=known and w.plan and w.plan.site==i})
        end
        components.siteView.familySites(v,ui,w,S,C,rt,map,land,dist,timeLeft)
        if tree.selected then
            local officer=w.bases[ui.branch].head
            if officer.due then
                tree.trait="Leadership vacant"
                tree.grudge=w.bases[ui.branch].tasks or timeLeft(officer.due)
                tree.history=if w.bases[ui.branch].tasks then "Site objectives pending." else "The post will stay open until a replacement takes command."
            else
                v.memory=people.memory.view(officer.uid,if officer.originCrew then officer else nil)
                tree.temper=officer.trait
                local history=journal:detail(officer.uid)
                tree.trait=officer.trait.."   /   "..officer.wins..(if officer.wins==1 then " win" else " wins")
                tree.grudge=if officer.originCrew then "Trust   "..officer.trust.." / 5" else "Grudge   "..officer.grudge.." / 5"
                tree.history=if officer.recruited then "Former civilian"
                    elseif history and history.outcome=="Dead" then "Dead"
                    elseif people.injury(officer.uid) then "Injured"
                    elseif officer.beat then "Beat you "..(if officer.beat==1 then "once" else officer.beat.." times")
                    elseif officer.hurtAt then "Survived your attack"
                    elseif officer.promoted then officer.promoted
                    elseif journal.index[officer.uid] then "Seen before" else "No prior contact"
                if officer.rankAt then tree.history="Promotion in "..timeLeft(officer.rankAt) end
            end
            if not ui.treeFocus then return v end
            v.nav="Officer "..tree.selected.." / "..#land
            local row=tree.posts[tree.selected]
            if row.unknown then
                tree.pinned=false
                v.primary=if row.sought then "Stop looking" else "Seek lead"
                v.kicker="FAMILIES   /   CHAIN OF COMMAND"
            else
                v.primary=if tree.pinned then "Clear pin" else "Pin site"
                v.kicker=if tree.pinned then "PINNED   /   "..row.site else "FAMILIES   /   CHAIN OF COMMAND"
            end
        end
    end
    return v
end
