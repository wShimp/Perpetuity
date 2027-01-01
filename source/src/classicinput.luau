-- Classic shares campaigns, actions and settings with Experimental. Only
-- focus and navigation are local to this layout.
local M={}
function M.open(ui)
    ui.sandbox=nil ui.classic=true ui.open=true ui.canvas=nil ui.explore=nil
    ui.tab=1 ui.tabs=true ui.ops=1 ui.option=1 ui.person=1 ui.feed=1
    ui.mail=1 ui.choice=0 ui.angle=.38 ui.fam=nil
    ui.chronicle=nil ui.memoryAt=nil ui.motorLog=nil
    ui.slide=1 ui.filterSlide=1 ui.wallTime=ui.wallTime or 0 ui.changed=true
end

local function focusTab(ui,id,w,S,C,journal)
    personnel.wallOptions.cancel(ui)
    ui.restartError=nil ui.features=nil ui.sandbox=nil
    ui.raidOrder=nil ui.team=nil ui.naming=nil ui.atlas=nil ui.legend=nil ui.siteAction=nil
    ui.inspect=nil ui.selectHit=nil ui.peekAt=nil ui.angle=.38
    ui.findCol=nil ui.pick=nil ui.filterCursor=nil ui.filterFrom=nil ui.filterSlide=1
    if journal then journal.search=nil end
    ui.ops=1 ui.timeline=nil ui.returnStory=nil ui.sorted=nil ui.routeWarning=nil ui.pane=nil ui.scroll=nil
    ui.newsLink=nil ui.newsAction=nil ui.newsScroll=nil
    ui.chronicle=nil ui.memoryAt=nil ui.motorLog=nil
    ui.tab=id ui.cancel=nil ui.branch=nil ui.fam=nil ui.owner=C.player ui.treeFocus=nil ui.familySite=nil
    ui.secondary=false ui.tabs=true ui.choice=0 ui.mail=1 ui.changed=true
    if id==3 then ui.team=Team.open(w,S,C,journal) end
end
local function enterTab(ui,w,fromDown)
    ui.tabs=false
    if ui.tab==1 then
        ui.pane=if fromDown and Mail.rows(w)>0 then "list" else nil
        ui.choice=0 ui.cancel=nil
    elseif ui.tab==4 then ui.atlas="owners"
    end
end
local function cycleTab(ui,delta,w,S,C,journal)
    local index=table.find(Display.order,ui.tab) or 1
    ui.previous=ui.tab ui.slide=0
    focusTab(ui,Display.order[(index-1+delta)%#Display.order+1],w,S,C,journal)
end
function M.select(ui,tab,w,S,C,journal)
    if not table.find(Display.order,tab) then return end
    focusTab(ui,tab,w,S,C,journal)
    enterTab(ui,w)
    if tab==7 then ui.option=23 end
end

-- Upgrades is a seventh Crew section. Keep outstanding quotes local to
-- that section. The shared purchase code rechecks the campaign before spending.
local function upgradeInput(t,w,S,C,rt,dy,enter,save)
    if dy~=0 then
        t.upgradeConfirm=nil t.msg=nil
        if dy<0 and t.upgradeAt==1 then t.cursor=7
        else t.upgradeAt=math.clamp(t.upgradeAt+dy,1,3) end
    elseif enter then
        local upgrades=S.crew.upgrades
        if t.upgradeConfirm then
            t.good,t.msg=upgrades.purchase(w,S,C,rt,t.upgradeConfirm,save)
            t.upgradeConfirm=nil
        else
            local q=upgrades.quote(w,C,t.upgradeAt)
            t.good=false t.msg=upgrades.lock(w,rt)
            if t.msg then return end
            if not q.item then t.msg="Already fully upgraded."
            elseif q.item.price>q.balance then
                t.msg="Short by $"..(q.item.price-q.balance)..". Add to reserves in Funds."
            else
                t.upgradeConfirm=q
                t.msg="Spend $"..q.item.price.." of $"..q.balance.." in reserves for "..q.item.name.."?"
            end
        end
    end
end
-- Marking a recruit or employee only queues their UID. Each offer, cost
-- and destination still goes through the existing individual confirmation.
local function markMember(t)
    if t.cursor or t.posting or (t.tab~=1 and t.tab~=2) then return end
    local r=t.rows[t.at]
    if not r or r.localStaff or r.status or r.id==t.active or r.id==t.second then return end
    t.confirm=nil t.msg=nil
    t.pick=t.pick or {}
    local k=table.find(t.pick,r.id)
    if k then table.remove(t.pick,k) else table.insert(t.pick,r.id) end
    if #t.pick==0 then t.pick=nil end
end
local function nextMarked(t)
    while t.pick and t.pick[1] do
        for i,r in ipairs(t.rows) do
            if r.id==t.pick[1] and not r.localStaff and not r.status and r.id~=t.active and r.id~=t.second then
                t.at=i t.confirm=nil
                return
            end
        end
        table.remove(t.pick,1)
    end
    t.pick=nil
end
local function crewInput(ui,w,S,C,journal,rt,dx,dy,enter,padInput,save,crewLabel)
    local t=ui.team
    ui.routeWarning=nil
    local opening=t.cursor and (enter or (dy>0 and dx==0))
    if opening then padInput.gate() end
    if t.tab==5 and not t.cursor and (dx==0 or t.funds or t.statement) then
        t.wallTime=ui.wallTime
        components.funds.input(t,w,S,C,rt,dy,enter or (t.statement and dx~=0),save)
    elseif dx~=0 and not t.posting and not t.manage and (t.cursor or t.tab~=6) then
        t.upgradeConfirm=nil t.confirm=nil t.msg=nil t.payoutReview=nil t.pick=nil
        t.cursor=((t.cursor or t.tab)-1+dx)%8+1
        if t.runs then t.runs.dump=nil end
        t.preview=nil
        if t.cursor~=t.tab then
            t.preview=if t.cursor>=7 then {tab=t.cursor} else Team.open(w,S,C,journal,t.cursor)
        end
    elseif opening and t.cursor==Team.naming then
        ui.naming=personnel.crewName.open(C.groups[C.player].label)
    elseif opening and t.cursor==7 then
        ui.team={tab=7,upgradeAt=t.upgradeAt or 1}
    elseif opening and t.cursor==8 then
        ui.team={tab=8,runs=t.runs or {},at=1}
    elseif t.tab==8 then
        if opening then ui.team=t.preview
        elseif not t.cursor and dy~=0 then
            t.msg=nil t.runs.dump=nil
            if t.at==1 and dy<0 then t.cursor=8
            else t.at=math.clamp(t.at+dy,1,#S.runs.panel(w,t.runs,rt).rows) end
        elseif not t.cursor and enter then
            local a=w.runs and w.runs.active
            t.good,t.msg=S.runs.choose(w,t.runs,rt,t.at,save)
            if t.good and a~=w.runs.active then t.at=1 end
        end
    elseif t.tab==7 then
        if opening then ui.team=t.preview
        elseif not t.cursor then upgradeInput(t,w,S,C,rt,dy,enter,save) end
    elseif t.cursor~=7 and t.cursor~=8 then
        local tab=t.tab
        if enter and t.posting then
            local row=t.rows[t.at]
            if row and row.key=="arm" and S.crew.upgrades.included(w,row.pick) then
                t.confirm=nil t.good=false
                t.msg="Already included. Select Crew issue."
                return
            end
        end
        -- A queued site assignment must not intercept a guard's orders,
        -- especially when the selected hire needs first aid.
        local selected=t.rows and t.rows[t.at]
        local marked=enter and t.pick and t.pick[1] and not t.cursor and not t.orders and not (selected and selected.status)
        if marked and not t.posting then
            local row=t.rows[t.at]
            if not row or not table.find(t.pick,row.id) then nextMarked(t) return end
            marked=row.id
        elseif marked then marked=t.posting end
        if Team.input(t,w,S,C,journal,dx,dy,enter or opening,save,crewLabel) then
            save()
            if marked and not t.posting and t.pick then
                local k=table.find(t.pick,marked)
                if k then table.remove(t.pick,k) end
                if tab==1 and #t.pick>0 then
                    local more=Team.open(w,S,C,journal,1)
                    more.pick=t.pick
                    nextMarked(more)
                    if more.pick then ui.team=more else t.pick=nil end
                else nextMarked(t) end
            end
        end
    end
end
local function crewBack(ui)
    local t=ui.team
    ui.routeWarning=nil
    if t.runs and t.runs.dump then t.runs.dump=nil t.msg=nil
    elseif t.tab==8 and not t.cursor then t.cursor=8 t.msg=nil
    elseif t.tab==8 and t.cursor==8 then t.cursor=nil ui.tabs=true
    elseif t.upgradeConfirm then t.upgradeConfirm=nil t.msg=nil
    elseif t.pick and not (t.posting or t.cursor or t.confirm) then t.pick=nil
    elseif t.tab==7 and not t.cursor then t.cursor=7 t.msg=nil
    elseif t.tab==7 and t.cursor==7 then t.cursor=nil ui.tabs=true
    elseif t.posting and not t.confirm then
        -- The departing assignment rows contain site IDs, which can coincide
        -- with other people's UIDs. Restore the selected person explicitly.
        t.restore=t.posting
        Team.back(t)
    elseif not components.funds.back(t) and not Team.back(t) then
        if t.operation then ui.team=nil ui.siteAction=4
        else t.cursor=nil t.preview=nil ui.tabs=true end
    end
end

-- Never expose a hidden site through the alternate family hierarchy.
local function visibleSites(w,S,id)
    local land={}
    for _,i in ipairs(S.command(w,id)) do
        if S.mapVisible(w,i) then table.insert(land,i) end
    end
    return land
end
local function mapInput(ui,w,S,C,journal,rt,dx,dy,enter,padInput,deps)
    local operations,save,CREW=deps.operations,deps.save,C.player
    local prior=operations[ui.ops]
    deps.groupSites()
    ui.ops=math.clamp(ui.ops or 1,1,math.max(1,#operations))
    -- A lost tip can remove the selected site. Never route an action to
    -- whichever operation happens to have taken its place.
    if not ui.fam and prior and operations[ui.ops]~=prior then
        ui.team=nil ui.siteAction=nil ui.timeline=nil ui.atlas="owners"
        return
    end
    local function track(site,id)
        local b=site and w.bases[site]
        if not b or b.owner~=id or not S.mapVisible(w,site) then return end
        if id~="Vacant" and not b.head.due and not S.located(w,site) then
            local old=w.seek
            w.seek=if old==b.head.uid then nil else b.head.uid
            if not save() then w.seek=old ui.routeWarning="Could not save. No change made." end
        else
            rt.pin=if rt.pin==site then nil else site
            rt.leadPin=if rt.pin and S.informed(w,site) then {site=site,uid=b.head.uid} else nil
        end
    end
    local function leaveFamily()
        ui.branch=nil ui.fam=nil ui.treeFocus=nil ui.atlas="owners" ui.familySite=nil ui.routeWarning=nil
    end
    if ui.fam then
        if ui.chronicle then
            local d=rt.view and rt.view.tree and rt.view.tree.record
            if enter then ui.chronicle=nil padInput.gate()
            elseif d then Extended.lineage.move(ui.chronicle,d,dy,dx~=0) end
            ui.changed=true
            return
        end
        local id=S.teams[ui.fam]
        local land=visibleSites(w,S,id)
        if dx<0 and not ui.treeFocus and id~=CREW and table.find(land,ui.familySite) then
            ui.raidOrder=components.orders.quote(w,S,C,ui.familySite)
            padInput.gate()
        else
            components.siteView.familyInput(ui,w,S,C,rt,dx,dy,enter,function() track(ui.branch,id) end,leaveFamily,land)
        end
        return
    end
    if ui.atlas then
        local a=if deps.currentAtlas then deps.currentAtlas() else S.city.overview(w,deps.known)
        if ui.atlas=="sites" then
            if #operations==0 then ui.atlas="owners" return end
            if enter then ui.atlas=nil
            elseif dx>0 then ui.atlas="owners"
            elseif dy~=0 then ui.ops=(ui.ops-1+dy)%#operations+1 end
            ui.owner=a.owners[operations[ui.ops]]
            return
        end
        local id=ui.owner
        local index=table.find(a.order,id) or 1
        if dy<0 and index==1 then ui.atlas=nil ui.tabs=true
        elseif dy~=0 then
            local last=#a.order-(if a.counts.Vacant==0 then 1 else 0)
            ui.owner=a.order[math.clamp(index+dy,1,last)]
        elseif dx<0 or (enter and id=="Vacant") then
            if #operations==0 then return end
            if a.owners[operations[ui.ops]]~=id then
                for k,i in ipairs(operations) do
                    if a.owners[i]==id then ui.ops=k break end
                end
            end
            ui.owner=a.owners[operations[ui.ops]]
            ui.atlas="sites"
            if enter then ui.atlas=nil end
        elseif enter or dx>0 then
            ui.fam=table.find(S.teams,id)
            if not ui.fam then return end
            ui.branch=visibleSites(w,S,id)[1] ui.lastFamilySite=nil
            ui.familySite=if a.owners[operations[ui.ops]]==id then operations[ui.ops] else nil
            ui.routeWarning=nil
            ui.treeFocus=false
            ui.atlas=nil
        end
        return
    end
    if #operations==0 then ui.atlas="owners" ui.siteAction=nil ui.timeline=nil ui.team=nil return end
    local site=operations[ui.ops]
    local owned=w.bases[site].owner==CREW
    if ui.team then
        if not owned or site~=ui.team.manage then ui.team=nil ui.siteAction=nil
        elseif Team.input(ui.team,w,S,C,journal,dx,dy,enter,save,deps.crewLabel) then
            save()
            ui.team=nil ui.siteAction=4
        end
    elseif ui.siteAction then
        if enter then
            ui.routeWarning=nil
            if ui.siteAction==1 then rt.gpsSite=operations[ui.ops]
            elseif ui.siteAction==2 then ui.timeline=true ui.past=0
            elseif ui.siteAction==3 then track(site,w.bases[site].owner)
            elseif ui.siteAction==4 then
                if owned then ui.team=Team.forSite(w,S,C,journal,site)
                else ui.raidOrder=components.orders.quote(w,S,C,site) end
            end
            ui.siteAction=nil
        elseif dx<0 then ui.siteAction=nil
        elseif dy~=0 then ui.siteAction=math.clamp(ui.siteAction+dy,1,if w.bases[site].owner=="Vacant" then 3 else 4) end
    elseif dy<0 and ui.ops==1 and not ui.timeline then ui.atlas="sites" ui.owner=w.bases[site].owner ui.routeWarning=nil
    elseif ui.timeline and dy~=0 and (ui.older or 0)>0 then ui.past=math.clamp((ui.past or 0)+dy,0,ui.older)
    elseif dy~=0 then ui.ops=math.clamp(ui.ops+dy,1,#operations) ui.routeWarning=nil
    elseif ui.timeline then
        if enter then rt.gpsSite=operations[ui.ops] end
    elseif enter or dx>0 then ui.siteAction=1 ui.routeWarning=nil padInput.gate() end
end

local function contracts(ui,w,S,padInput,dx,dy,enter,action,search)
    local enabled=S.enabled
    local count=Mail.rows(w)
    local live=w.job and (w.job.active or enabled(w,"contracts")) and ui.mail==1 and S.live(w,w.job)
    local pane=ui.pane or (if live then "actions" elseif count>0 then "text" else "tools")
    local scroll=ui.scroll or {at=0,last=0}
    local function focus(p)
        ui.pane=p ui.choice=0 ui.cancel=nil
        padInput.gate()
    end
    if pane=="actions" then
        if not live then focus("list")
        elseif dy<0 then
            if scroll and scroll.last>0 then focus("text")
            else ui.tabs=true padInput.gate() end
        elseif dx<0 and ui.choice==0 then focus("list")
        elseif dx~=0 then
            local last=if w.job.active and w.job.hunt then 2 else 1
            ui.choice=math.clamp(ui.choice+dx,0,last) ui.cancel=nil
        elseif enter and ui.choice==1 and w.job.active and w.job.hunt then
            local ok,reason=search.retry(w)
            ui.retryJob=w.job ui.retryUntil=ui.wallTime+8
            ui.retryNote=if ok then "Checking the ground for a new spot." else reason or "Waiting for a safe spot."
        elseif enter then action(ui.choice==0) end
    elseif pane=="list" then
        if dy<0 and ui.mail==1 then ui.tabs=true
        elseif dy>0 and ui.mail>=count then return
        elseif dy~=0 then ui.mail+=dy ui.scroll=nil
        elseif dx>0 or enter then focus(if live then "actions" else "text") end
    elseif pane=="text" then
        if enter and live then focus("actions")
        elseif dx<0 then focus("list")
        elseif dy<0 and scroll.at<=0 then ui.tabs=true
        elseif dy>0 and scroll.at>=scroll.last then
            if live then focus("actions") end
        elseif dy~=0 then scroll.at=math.clamp(scroll.at+dy,0,scroll.last) end
    else
        if dy<0 then
            if count==0 then ui.tabs=true else focus("list") end
        elseif dx>0 and count>0 then focus(if live then "actions" else "text") end
    end
end

local function peopleInput(ui,S,C,journal,rt,padInput,filters,dx,dy,enter)
    if ui.memoryAt then
        if enter then ui.memoryAt=nil
        elseif dx~=0 and rt.view and rt.view.hasCars and rt.view.hasNotes then
            ui.motorLog=not rt.view.motorLog ui.memoryAt=0 ui.changed=true
        else ui.memoryAt=math.clamp(ui.memoryAt+dy+4*dx,0,math.max(0,(rt.view and rt.view.contactCount or 0)-4)) end
    elseif ui.inspect then
        local frames=ui.inspect.report and ui.inspect.report.frames
        if enter then
            if frames and #frames>1 then ui.selectHit=not ui.selectHit ui.zoom=1
            else ui.inspect=nil end
        elseif ui.selectHit then
            if dy~=0 then
                if ui.inspect.report.hitCount and ui.inspect.report.hitCount>#frames then
                    Extended.records.hit(ui,journal,dy,Figure,components.injuries)
                    frames=ui.inspect.report.frames
                else ui.frame=(ui.frame-1+dy)%#frames+1 end
                ui.angle=Figure.openAngle(frames[ui.frame],Figure.subject(ui.inspect))
            end
        else
            ui.angle=(ui.angle+dx*math.pi/12)%(2*math.pi)
            ui.zoom=math.clamp(ui.zoom-dy*.25,1,3)
        end
    elseif ui.newsLink and not enter then return
    elseif dx~=0 and (ui.filterCursor or not ui.findCol) then
        ui.filterFrom=ui.filterCursor or ui.filter
        ui.filterCursor=(ui.filterFrom-1+dx)%#filters+1 ui.filterSlide=0
    elseif ui.filterCursor then
        if enter or dy>0 then
            local q=journal:preview(ui)
            if ui.filter~=q.filter then ui.angle=.38 end
            ui.filter,ui.person=q.filter,q.person
            ui.order,ui.family,ui.rank=q.order,q.family,q.rank
            ui.filterCursor=nil ui.findCol=nil
            padInput.gate()
        elseif dy<0 then
            ui.filterFrom=ui.filterCursor ui.filterCursor=nil ui.filterSlide=0
            ui.findCol=nil ui.tabs=true
            padInput.gate()
        end
    elseif ui.findCol then
        local col=ui.findCol
        local controls=journal:filters(C,S.teams,ui)
        local key=controls.field
        if ui.pick then
            if enter then
                ui[key]=ui.pick ui.pick=nil ui.person=1 ui.angle=.38
            elseif dy~=0 then ui.pick=(ui.pick-1+dy)%controls.size+1 end
        elseif enter then ui.pick=ui[key]
        elseif dy<0 then ui.filterCursor=ui.filter padInput.gate()
        elseif dy>0 then ui.findCol=nil padInput.gate()
        elseif dx~=0 then ui.findCol=math.clamp(col+dx,1,if controls.enabled then 3 else 1) end
    elseif enter and rt.view and rt.view.people then
        if rt.view.find and rt.view.find.loading then return end
        local p=rt.view.people[rt.view.selected]
        if p and (p.owner~="Animal" or Figure.supports(Figure.subject(p)) or (p.report and p.report.pose)) then
            ui.inspect=table.clone(p) ui.peekAt=ui.wallTime
            if p.report then
                local pet=p.owner=="Animal" and (Figure.species(Figure.subject(p)) or "Animal")
                ui.inspect.report=components.injuries(p.report,pet)
            end
            ui.zoom=1 ui.frame=1
            ui.angle=Figure.openAngle(p.report,Figure.subject(p))
            ui.selectHit=p.report and p.report.frames and #p.report.frames>1 or false
        end
    elseif dy<0 and ui.person==1 then ui.findCol=1 padInput.gate()
    elseif dy~=0 and not (journal.search and not journal.search.done) then
        ui.person=math.clamp(ui.person+dy,1,math.max(1,ui.total or 0)) ui.angle=.38
    end
end

local function newsInput(ui,S,journal,rt,dx,dy,enter)
    local news=rt.view
    local scroll=ui.newsScroll
    if scroll and dy~=0 and (scroll.max or 0)>0 then
        local line=math.clamp(scroll.line+dy*3,0,scroll.max)
        if line~=scroll.line then scroll.line=line return end
    end
    if dx~=0 and news and news.linkedStory and news.earlier then
        ui.newsAction=dx>0
    elseif enter and news and news.linkedStory and (not news.earlier or ui.newsAction) then
        local story=news.linkedStory
        if rt.stories[ui.feed]==story and journal:lookup(story.actor) then ui.newsLink=story end
    elseif enter and rt.stories then
        local link=S.city.related(rt.stories,ui.feed)
        if link then
            ui.returnStory=ui.returnStory or rt.stories[ui.feed]
            ui.feed=link ui.newsAction=nil
        end
    elseif dy~=0 then
        ui.returnStory=nil ui.newsAction=nil
        ui.newsFromEnd=dy<0 and ui.feed>1
        if dy<0 and ui.feed==1 then ui.tabs=true
        else ui.feed=math.clamp(ui.feed+dy,1,math.max(1,ui.total or 0)) end
    end
end

local function gameplay(ui,w,S,C,rt,dy,enter,deps)
    local enabled,CREW,cfg,save,map,flush,outside=S.enabled,C.player,deps.cfg,deps.save,deps.map,deps.flush,deps.outside
    if dy~=0 then
        ui.features=components.features.move(ui.features,dy)
        ui.featureError=nil
    elseif enter then
        local sites=enabled(w,"sites")
        local ok,reason=components.features.change(w,ui.features,cfg,save,CREW)
        ui.featureError=reason
        if not ok then return end
        if not enabled(w,"questions") then rt.pendingAsk=nil rt.ask=nil end
        if not enabled(w,"street") then
            -- Let each director release its own cast. A combined visit
            -- can also contain the live hunt, which must keep its handles.
            rt.street=nil w.event=nil
            map.encounter(w,nil)
        end
        if sites~=enabled(w,"sites") then
            if rt.scene then flush() end
            outside.clear() rt.requestAt=nil
            rt.pin=nil rt.leadPin=nil
            map.resetSites()
        end
        rt.labelMode=nil rt.tags=nil rt.contact=nil
        rt.notices=nil
    end
end

local function back(ui,w,rt,operations)
    if ui.tabs then ui.open=false
    elseif ui.chronicle then ui.chronicle=nil
    elseif ui.memoryAt then ui.memoryAt=nil
    elseif ui.sandbox then ui.sandbox=nil ui.optionError=nil
    elseif ui.features then ui.features=nil ui.featureError=nil
    elseif ui.setting or ui.restartConfirm then personnel.wallOptions.cancel(ui)
    elseif ui.inspect then
        local frames=ui.inspect.report and ui.inspect.report.frames
        if not ui.selectHit and frames and #frames>1 then ui.selectHit=true ui.zoom=1
        else ui.inspect=nil ui.selectHit=nil ui.peekAt=nil end
    elseif ui.newsLink then
        ui.feed=table.find(rt.stories,ui.newsLink) or ui.feed
        ui.newsLink=nil
    elseif ui.returnStory then
        ui.feed=table.find(rt.stories,ui.returnStory) or ui.feed
        ui.returnStory=nil ui.newsAction=nil
    elseif ui.team and not ui.tabs then crewBack(ui)
    elseif ui.legend then ui.legend=nil
    elseif ui.fam then
        ui.branch=nil ui.fam=nil ui.treeFocus=nil ui.atlas="owners" ui.familySite=nil ui.routeWarning=nil
    elseif ui.atlas=="sites" then ui.atlas="owners"
    elseif ui.atlas then ui.atlas=nil ui.tabs=true
    elseif ui.timeline then ui.timeline=nil
    elseif ui.siteAction then ui.siteAction=nil
    elseif ui.tab==4 and not ui.tabs then
        local site=operations[ui.ops]
        ui.atlas=if site then "sites" else "owners"
        if site then ui.owner=w.bases[site].owner end
        ui.routeWarning=nil
    elseif ui.pick then ui.pick=nil
    elseif ui.filterCursor then
        ui.filterFrom=ui.filterCursor ui.filterCursor=nil ui.filterSlide=0
    elseif ui.findCol then ui.findCol=nil
    elseif ui.cancel and ui.cancel>ui.wallTime then ui.cancel=nil ui.choice=0
    else ui.tabs=true end
end

function M.controls(ui,w,S,C,rt,journal,padInput,dt,pressed,deps)
    if ui.binding then return end
    local save,crewLabel=deps.save,deps.crewLabel
    if ui.raidOrder then
        if pressed("BACKSPACE","B") then ui.raidOrder=nil padInput.gate()
        elseif pressed("ENTER","A") then components.orders.commit(ui,w,S,C,rt,save) padInput.gate() end
        return
    end
    if not ui.naming then
        if pressed("BACKSPACE","B") then
            ui.shoulder=nil
            padInput.gate()
            back(ui,w,rt,deps.operations)
            return
        end
        if padInput.down("LB") and padInput.down("RB") then ui.shoulder=nil return end
        -- Wait for shoulder release so a staggered LB+RB never visits a
        -- different tab before switching layouts. Keyboard stays immediate.
        local cycle=if pressed("Q") then -1 elseif pressed("E") then 1 else 0
        if cycle==0 then
            if padInput.pressed("LB") then ui.shoulder="LB"
            elseif padInput.pressed("RB") then ui.shoulder="RB" end
            if ui.shoulder then
                if padInput.down(ui.shoulder) then return end
                cycle=if ui.shoulder=="LB" then -1 else 1
                ui.gamepad=true ui.changed=true
            end
        end
        if cycle~=0 then
            ui.shoulder=nil
            cycleTab(ui,cycle,w,S,C,journal)
            if ui.gamepad and ui.tab~=4 then enterTab(ui,w) end
            padInput.gate()
            return
        end
    end
    local dx=if pressed("LEFT") then -1 elseif pressed("RIGHT") then 1 else 0
    local dy=if pressed("UP") then -1 elseif pressed("DOWN") then 1 else 0
    local enter=pressed("ENTER","A")
    if enter then
        dx=0 dy=0 padInput.gate()
    elseif dx==0 and dy==0 then
        dx,dy=padInput.move(dt,ui.naming~=nil or ui.tabs or ui.inspect~=nil or ui.atlas~=nil or ui.fam~=nil,not ui.tabs)
        if dx~=0 or dy~=0 then ui.gamepad=true ui.changed=true end
    end
    if ui.naming then
        local draft=ui.naming
        local result=if pressed("BACKSPACE","B") then false else personnel.crewName.navigate(draft,dx,dy,enter)
        if result~=nil then
            if result then
                local previous=w.crewName
                w.crewName=result
                if not save() then
                    w.crewName=previous
                    draft.warning="Could not save the new name. Try again."
                    return
                end
                crewLabel()
            end
            ui.naming=nil
            crewBack(ui)
        end
        return
    end
    if dx==0 and dy==0 and not enter then
        if ui.tab==4 and ui.fam and not ui.tabs and Extended and Extended.lineage and Extended.lineage.available(w) and pressed("SPACE","X") then
            ui.chronicle=if ui.chronicle then nil else {at=0}
            ui.changed=true padInput.gate()
        elseif ui.tab==5 and not ui.tabs and not ui.inspect and not ui.findCol and not ui.filterCursor and
            rt.view and (rt.view.contactCount or 0)>0 and pressed("SPACE","X") then
            ui.motorLog=nil
            ui.memoryAt=if ui.memoryAt then nil else 0
            ui.changed=true padInput.gate()
        elseif ui.tab==3 and not ui.tabs and pressed("SPACE","X") then
            local t=ui.team
            if t.tab==3 and not t.cursor and not t.manage then
                ui.routeWarning=nil
                local row=t.rows[t.at]
                local site=row and row.site
                if site and w.bases[site] and w.bases[site].owner==C.player and S.mapKnown(w,site) then
                    rt.gpsSite={crew=true,id=site,owner=C.player}
                end
            else markMember(t) end
            padInput.gate()
        end
        return
    end
    if ui.tabs then
        if dx~=0 then cycleTab(ui,dx,w,S,C,journal)
        elseif dy>0 or enter then enterTab(ui,w,dy>0) padInput.gate() end
    elseif ui.sandbox then
        if dy~=0 then
            ui.sandbox=math.clamp(ui.sandbox+dy,1,components.options.sandboxCount)
            ui.optionError=nil
        elseif enter then deps.action(true) end
    elseif ui.features then gameplay(ui,w,S,C,rt,dy,enter,deps)
    elseif ui.legend then
        if enter then ui.legend=nil end
    elseif ui.tab==1 then contracts(ui,w,S,padInput,dx,dy,enter,deps.action,deps.search)
    elseif ui.tab==3 then crewInput(ui,w,S,C,journal,rt,dx,dy,enter,padInput,save,crewLabel)
    elseif ui.tab==4 then mapInput(ui,w,S,C,journal,rt,dx,dy,enter,padInput,deps)
    elseif ui.tab==5 or ui.newsLink then peopleInput(ui,S,C,journal,rt,padInput,deps.filters,dx,dy,enter)
    elseif ui.tab==6 then newsInput(ui,S,journal,rt,dx,dy,enter)
    elseif ui.tab==7 then
        if dy~=0 then
            personnel.wallOptions.cancel(ui)
            if dy<0 and ui.option==1 then ui.tabs=true
            else
                local order=Display.optionOrder
                ui.option=order[math.clamp(table.find(order,ui.option)+dy,1,#order)]
            end
        elseif enter and ui.option==1 then ui.features=1
        elseif enter and ui.option==29 then ui.sandbox=1
        else components.options.input(ui,dy,dx,enter,padInput,C,deps.action) end
    end
end
return M
