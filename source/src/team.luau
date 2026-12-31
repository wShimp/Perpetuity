-- Crew. Build a bounded list on entry and after a decision.
-- Commit by campaign identity, never by a moving list position.
local Team={naming=4}
local tabs={"Recruit","Roster","Assignments","Name","Funds","Style"}
local function stage(w,i)
    if w.war and w.war.site==i then return 1 end
    if w.plan and w.plan.site==i then return 2 end
    if w.bases[i].head.due then return 3 end
    if i==w.hq then return 4 end
    return 5
end
local status={"Under raid","Raid due","Vacant","Home"}
local function name(S,p)
    return if S.displayName then S.displayName(p) else p.name
end
local perks={
    Bold="Maximum accuracy",
    Cautious="Takes half damage",
    Loyal="Starts at 3x health, up to 4x at full Trust",
    Hotheaded="Deals double damage",
    Resourceful="Unlimited ammo, no reloads",
}
Team.perks=perks
local outlook={
    Bold="Favors defense",Hotheaded="Favors defense",Resourceful="Favors income",
    Cautious="Balances income and defense",Loyal="Strengthens defenses",
}
Team.management=outlook
local function personal(p,w,M)
    return p.style or (if w.crewDress==2 then #M.styles else 1)
end
local function refresh(t,w,S,C,journal,selectId)
    local M=S.crew
    local rows={}
    local roster=M.list(w)
    local function append(p,site)
        table.insert(rows,{id=p.uid,p=p,site=site})
    end
    if t.posting then
        local p,at=M.find(w,t.posting)
        if not p then t.posting=nil t.tab=2 t.at=1 end
        if p then
            local sites=S.command(w,C.player)
            local function post(i)
                if i and i~=at then table.insert(rows,{id=i,p=p,site=i,from=at,prior=w.bases[i].head.uid}) end
            end
            if at==0 and S.guard then
                -- From the default assignment, Up calls the guard and Down
                -- reaches their gear, even with every operation under control.
                table.insert(rows,{id=-1,p=p,site=0,from=0,duty=true})
                post(sites[1])
                table.insert(rows,{id=-2,p=p,site=0,from=0,key="style",pick=personal(p,w,M)})
                table.insert(rows,{id=-3,p=p,site=0,from=0,key="arm",pick=p.arm or 1})
                for n=2,#sites do post(sites[n]) end
            else for _,i in ipairs(sites) do post(i) end end
            table.insert(rows,{id=0,p=p,site=0,from=at})
        end
    end
    if not t.posting then
        if t.tab==1 and #roster<M.capacity(w) then
            local function consider(r)
                local p=M.offer(w,r)
                if p then append(p,0) end
            end
            for _,r in ipairs(w.links or {}) do
                if r.peace or r.ally then consider(journal:lookup(r.uid)) end
            end
            for _,r in ipairs(journal:introductions(36)) do consider(r) end
        elseif t.tab==2 then
            for _,r in ipairs(roster) do append(r.person,r.site) end
            -- Site staff are visible after paid hires. Never put a local
            -- foreman in M.list, which drives payroll, guard duty and transfers.
            for _,i in ipairs(S.command(w,C.player)) do
                local p=w.bases[i].head
                if not p.originCrew and not p.due and not p.fallen then
                    table.insert(rows,{id=p.uid,p=p,site=i,localStaff=true})
                end
            end
        elseif t.tab==3 then
            t.owned=S.command(w,C.player)
            local b=t.manage and w.bases[t.manage]
            if b and b.owner==C.player then
                local i=t.manage
                local head=b.head
                local function option(id,kind,p,from)
                    table.insert(rows,{id=id,site=i,kind=kind,p=p,prior=head.uid,from=from or 0})
                end
                for _,r in ipairs(roster) do
                    if r.site==0 and (not S.guard or S.guard.active()~=r.person.uid) then
                        option(r.person.uid,"Assign",r.person)
                    end
                end
                if t.operation then
                    for _,r in ipairs(roster) do
                        if r.site>0 and r.site~=i and (not S.guard or S.guard.active()~=r.person.uid) then
                            option(r.person.uid,"Assign",r.person,r.site)
                        end
                    end
                end
                if head.originCrew and not head.due then option(-1,"Recall",head) end
                if not t.operation then option(-2,"Home") end
            else
                t.manage=nil
                for _,i in ipairs(t.owned) do
                    table.insert(rows,{id=i,site=i,priority=stage(w,i),rate=M.rate(w,i),label=C.sites[i].label})
                end
                table.sort(rows,function(a,b)
                    if a.priority~=b.priority then return a.priority<b.priority end
                    if a.rate~=b.rate then return a.rate>b.rate end
                    if a.label~=b.label then return a.label<b.label end
                    return a.id<b.id
                end)
            end
        end
    end
    if t.tab==5 then
        rows={{id=1},{id=2},{id=3}}
        if Extended and Extended.archive and Extended.archive.enabled(w) then rows[4]={id=4} end
    end
    if t.tab==6 then
        for n,opt in ipairs(M.options) do
            local pick=if opt.items[w[opt.key]] then w[opt.key] else 1
            rows[n]={id=n,label=opt.label,items=opt.items,pick=pick,current=pick}
        end
        table.insert(rows,{id=#rows+1,label="Bodyguard kits",items=M.arms,pick=1,kit=true})
    end
    t.rows=rows t.total=#roster t.limit=M.capacity(w) t.seq=w.seq
    t.raid=w.war and w.war.site t.plan=w.plan and w.plan.site
    t.at=math.clamp(t.at,1,math.max(1,#rows))
    for n,r in ipairs(rows) do if r.id==selectId then t.at=n break end end
    t.confirm=nil
end
function Team.open(w,S,C,journal,section)
    local t={at=1,tab=section or (if #S.crew.list(w)>0 then 2 else 1)}
    refresh(t,w,S,C,journal,S.guard and S.guard.active())
    return t
end
function Team.forSite(w,S,C,journal,i)
    if not w.bases[i] or w.bases[i].owner~=C.player then return end
    local t={at=1,tab=3,manage=i,operation=true}
    refresh(t,w,S,C,journal)
    return t
end
function Team.back(t)
    if t.tab==6 and t.cursor==6 then return false end
    if t.cursor then t.cursor=nil t.preview=nil return true end
    if t.confirm then t.confirm=nil t.msg=nil return true end
    if t.tab==6 then t.cursor=6 t.seq=nil t.msg=nil return true end
    if t.operation then return false end
    if t.manage then
        t.restore=t.manage t.manage=nil t.at=t.prior or 1 t.msg=nil t.seq=nil
        return true
    end
    if not t.posting then return false end
    t.posting=nil t.at=t.prior or 1 t.msg=nil t.seq=nil
    return true
end
function Team.input(t,w,S,C,journal,dx,dy,enter,save,refreshIdentity)
    if dx~=0 then t.payoutReview=nil end
    if (dx~=0 or dy~=0) and t.confirm then t.confirm=nil t.msg=nil end
    if t.tab==6 and not t.cursor then
        local M,r=S.crew,t.rows[t.at]
        if dx~=0 then
            r.pick=(r.pick-1+dx)%#r.items+1
            t.msg=nil
        elseif dy~=0 then
            r.pick=r.current or 1
            if t.at==1 and dy<0 then t.cursor=6 else t.at=math.clamp(t.at+dy,1,#t.rows) end
            t.msg=nil
        elseif enter then
            if r.kit then
                local q=M.kitQuote(w,r.pick)
                if t.confirm then
                    t.good,t.msg=M.kit(w,r.pick,t.confirm,save)
                    t.confirm=nil
                elseif q.why then t.good=false t.msg=q.why
                else
                    t.confirm=q.key
                    t.msg="Equip "..#q.rows.." hires with "..r.items[r.pick].label.." for $"..q.price.." total?"
                end
            elseif r.pick~=r.current then
                t.good,t.msg=M.identityChoice(w,r.id,r.pick,save)
                if t.good then
                    r.current=r.pick
                    if refreshIdentity then refreshIdentity() end
                else r.pick=r.current end
            end
        end
        return
    end
    if dx~=0 and t.posting then
        local r=t.rows[t.at]
        if r and r.key then
            local choices=if r.key=="style" then S.crew.styles else S.crew.arms
            r.pick=(r.pick-1+dx)%#choices+1
            t.msg=nil
        end
        return
    end
    if dx~=0 and not t.posting and not t.manage then
        t.cursor=((t.cursor or t.tab)-1+dx)%#tabs+1
        -- Keep the original rows and selection intact until the player enters a section.
        t.preview=nil
        if t.cursor~=t.tab then
            t.preview={tab=t.cursor,at=1}
            refresh(t.preview,w,S,C,journal,if t.cursor==2 and S.guard then S.guard.active() else nil)
        end
    elseif t.cursor then
        if enter and t.cursor~=Team.naming then
            if t.preview then
                local row=t.preview.rows[t.preview.at]
                t.tab=t.cursor t.at=t.preview.at t.msg=nil
                refresh(t,w,S,C,journal,row and row.id)
            end
            t.cursor=nil t.preview=nil
        end
    elseif dy<0 and t.at==1 and not t.posting and not t.manage then
        t.cursor=t.tab
    elseif dy~=0 then
        t.at=math.clamp(t.at+dy,1,math.max(1,#t.rows)) t.msg=nil t.confirm=nil
    elseif enter then
        local r=t.rows[t.at]
        if not r then return end
        local M=S.crew
        local ok,msg,selectId
        if t.posting then
            local p,at=M.find(w,t.posting)
            selectId=t.posting
            if not p or at~=r.from or (r.site>0 and w.bases[r.site].head.uid~=r.prior) then
                msg="This assignment has changed."
            elseif S.guard and S.guard.active()==p.uid then
                msg="Dismiss this bodyguard first."
            elseif r.duty then
                ok,msg=S.guard.request(p)
            elseif r.key then
                local price=if r.key=="arm" then M.cost(p,r.pick) else 0
                if price>0 and t.confirm~=r then
                    t.confirm=r
                    t.msg="Spend $"..price.." of $"..w.families[C.player].funds.." in reserves for "..name(S,p).."?"
                    return
                end
                t.confirm=nil
                t.good,t.msg=M.equip(w,p,r.key,r.pick,save)
                return
            elseif r.site>0 then
                ok,msg=M.assign(w,p.uid,r.site)
            elseif at>0 then
                ok,msg=M.recall(w,at)
            elseif not t.confirm then
                t.confirm=true t.msg="Release "..name(S,p).."? This ends their place on your roster."
                return
            else
                ok,msg=M.release(w,p.uid)
            end
            if ok then t.posting=nil t.at=t.prior end
        elseif t.tab==1 then
            local cost=M.budget(w)
            if t.confirm~=r.id or t.seq~=w.seq then
                t.confirm=r.id
                t.msg="Sign "..name(S,r.p).." for $"..cost.signing.."? Wages are $"..cost.wage.." per cycle, even in reserve."
                return
            end
            ok,msg=M.hire(w,journal:lookup(r.id))
            if ok then t.tab=2 selectId=r.id end
        elseif t.tab==2 and r.localStaff then
            local b=w.bases[r.site]
            if b and b.owner==C.player and b.head.uid==r.id and not b.head.originCrew and not b.head.due and not b.head.fallen then
                t.tab=3 t.at=1 t.msg=nil
                refresh(t,w,S,C,journal,r.site)
                return
            end
            msg="This assignment has changed."
        elseif t.tab==2 then
            local p,at=M.find(w,r.id)
            if not p or at~=r.site then msg="This assignment has changed."
            elseif t.active==r.id then
                -- Never let a delayed recovery turn a first-aid press into dismissal.
                if not S.guard or S.guard.active()~=r.id then msg="Bodyguard duty ended."
                else
                    ok,msg=S.guard.request(p,t.aidId==r.id)
                    if ok and t.aidId==r.id then msg=nil end
                end
            else
                t.posting=r.id t.prior=t.at t.at=1 t.msg=nil
                refresh(t,w,S,C,journal)
                -- Keep the first operation preselected for a two-press assignment.
                if t.rows[1].duty and t.rows[2].site>0 then t.at=2 end
                return
            end
            selectId=r.id
        elseif t.manage then
            local i=t.manage
            selectId=i
            local b=w.bases[i]
            if not b or b.owner~=C.player or b.head.uid~=r.prior then
                msg="This assignment has changed."
            elseif t.operation and (t.confirm~=r.id or t.seq~=w.seq) then
                t.confirm=r.id
                t.msg=if r.kind=="Recall" then "Recall "..name(S,r.p).." to reserve?"
                    else "Assign "..name(S,r.p).." to "..C.sites[i].label.."?"
                return
            elseif r.kind=="Assign" then
                local p,at=M.find(w,r.id)
                if not p or at~=r.from then msg="This assignment has changed."
                elseif S.guard and S.guard.active()==r.id then msg="Dismiss this bodyguard first."
                else ok,msg=M.assign(w,r.id,i) end
            elseif r.kind=="Recall" then ok,msg=M.recall(w,i)
            else ok,msg=M.home(w,i) end
            if t.operation then selectId=r.id else t.manage=nil t.at=t.prior end
        else
            t.manage=r.id t.prior=t.at t.at=1 t.msg=nil
            refresh(t,w,S,C,journal)
            return
        end
        refresh(t,w,S,C,journal,selectId)
        t.msg=msg t.good=ok
        return ok
    end
end
local function comparison(w,S,C,p,i,from)
    local M=S.crew
    local recall=i==0
    if recall then i=from end
    local function column(q)
        local rate,defense=M.output(w,i,q)
        return {name=if not q then "New foreman" elseif q.due then "Vacant" else name(S,q),
            trait=if q and not q.due then q.trait else nil,trust=q and q.trust,
            income=rate,defense=defense+M.personal(w,q,true)}
    end
    local b=w.bases[i]
    local c={site=C.sites[i].label,protected=M.protected(w,i),before=column(b.head),
        after=column(if recall then M.relief(b) else p)}
    if recall then c.note=name(S,p).." returns to reserve."
    elseif b.head.originCrew then c.note=name(S,b.head).." returns to reserve."
    elseif b.head.due then c.note="This fills the vacant post."
    else c.note="The current foreman steps aside." end
    if not recall and from>0 then
        local prev=w.bases[from]
        local relief=M.relief(prev)
        local rate,defense=M.output(w,from,relief)
        c.from=C.sites[from].label
        c.money=rate-M.rate(w,from)
        c.points=if M.protected(w,from) then nil else defense+M.personal(w,relief,true)-M.defense(w,from)-M.personal(w,p,true)
    end
    return c
end
function Team.view(v,t,w,S,C,journal)
    local cursor=t.cursor
    t=t.preview or t
    local active=S.guard and S.guard.active()
    if t.seq~=w.seq or t.active~=active or t.tab==3 and (t.raid~=(w.war and w.war.site) or t.plan~=(w.plan and w.plan.site)) then
        local row=t.rows[t.at]
        if t.seq~=w.seq or not active then t.msg=nil end
        t.active=active
        refresh(t,w,S,C,journal,t.restore or row and row.id)
        t.restore=nil
    end
    local M=S.crew
    local r=t.rows[t.at]
    local state=active and S.guard.condition and S.guard.condition()
    if active and S.guard.pending and S.guard.pending() then state="calling" end
    if state~=t.guardState and r and r.id==active and t.tab==2 and not t.posting then t.msg=nil end
    t.guardState=state
    t.aidId=if state=="down" then active else nil
    local a={name=C.groups[C.player].label,tab=t.tab,cursor=cursor,posting=t.posting,rows={},n=#t.rows,at=t.at,
        count=t.total.." / "..t.limit,home=w.hq and C.sites[w.hq].label,
        msg=t.msg,good=t.good and not t.confirm,confirm=t.confirm,active=active,wait=M.homeWait(w)}
    a.crest=C.groups[C.player].crest a.tint=C.groups[C.player].tint
    v.team=a a.manage=t.manage and C.sites[t.manage].label a.operation=t.operation
    v.back=if t.confirm then "Cancel" elseif t.operation then "Actions" elseif t.posting then "Roster" elseif t.manage then "Assignments" elseif t.tab==6 and not t.cursor then "Crew" else "Wall"
    if t.tab==5 then return end
    if t.tab==6 then
        for _,u in ipairs(t.rows) do
            local selected=u.items[u.pick]
            table.insert(a.rows,{label=u.label,choice=selected.label or selected[1],at=u.pick,total=#u.items,
                changed=not u.kit and u.current~=u.pick})
        end
        local hue=M.palette[t.rows[1].pick]
        local badge=M.marks[t.rows[2].pick]
        local card={tint=M.rgb(hue[2]),art=badge[2],palette=M.palette,swatch=t.rows[1].pick,marks=M.marks,
            mark=t.rows[2].pick,look=t.rows[3].pick,all=t.rows[4].pick==2,balance=w.families[C.player].funds}
        a.style=card
        if r.kit then
            local q=M.kitQuote(w,r.pick)
            card.quote={count=#q.rows,buy=q.buy,price=q.price,why=q.why}
            if not q.why then v.primary=if t.confirm then "Confirm" else "Review" end
        elseif r.pick~=r.current then v.primary="Apply" end
        return
    end
    local first=math.clamp(t.at-3,1,math.max(1,#t.rows-6))
    a.first=first
    if t.tab==Team.naming then
        a.title="Rename your crew"
        a.hint="Select up to 22 characters with the on-screen keys. Choose Save to update the name on the map."
        return
    end
    if not t.posting and (t.tab==1 or t.tab==2) then
        a.budget=M.budget(w)
        if t.tab==1 and r then a.after=M.budget(w,true) end
    end
    for k=first,math.min(first+6,#t.rows) do
        local u=t.rows[k]
        local i,p=u.site,u.p
        local row={active=k==t.at}
        if t.manage then
            if u.kind=="Home" then
                row.label=if i==w.hq then "Current Home" elseif w.hq then "Move Home here" else "Set as Home"
                row.note=M.homeBlock(w,i) or "Protect this site from raids for at least 24 hours"
            elseif u.kind=="Recall" then
                row.label="Recall "..name(S,p) row.note="Return this manager to reserve"
            else
                row.label=name(S,p) row.tag=p.trait
                row.note=(if u.from>0 then C.sites[u.from].label else "Reserve").."   /   Trust "..p.trust.." of 5"
                row.rate=M.output(w,i,p)
            end
        elseif t.posting or t.tab==3 then
            if u.duty then
                row.label="Bring as bodyguard"
                row.tag=if active then "BUSY" else "RESERVE"
                row.note=if active then "Dismiss your current bodyguard first" else "Wages stay at $"..M.budget(w).wage.." per cycle"
            elseif u.key then
                local style=u.key=="style"
                row.label=if style then "Appearance" else "Bodyguard weapon"
                row.note="Left / Right    "..(if style then M.styles[u.pick] else M.arms[u.pick].label)
                local cost=if style then 0 else M.cost(p,u.pick)
                local selected=if style then personal(p,w,M) else p.arm or 1
                row.tag=if selected==u.pick then "Selected" elseif cost>0 then "$"..cost else "Available"
            elseif i>0 then
                local b=w.bases[i]
                row.label=C.sites[i].label
                row.note=if b.head.due then "Vacant" else name(S,b.head)
                row.rate=M.rate(w,i)
                row.position=if b.head.due then "Vacant" elseif b.head.originCrew then "Manager" else "Foreman"
                row.tag=status[stage(w,i)] or row.position
            else
                row.label=if u.from>0 then "Recall to reserve" else "Release from crew"
                row.note=if u.from>0 then "Leave this post" else "Free a place on the roster"
            end
        elseif u.localStaff then
            row.label=name(S,p) row.tag="Foreman" row.note=C.sites[i].label row.owner=C.player
        else
            row.label=name(S,p) row.tag=if p.uid==active then "BODYGUARD" else p.trait
            if t.tab==2 then
                local _,extra=M.role(p)
                if p.uid~=active then
                    row.tag=if i>0 then "MANAGER" else "RESERVE"
                    if i==0 then row.detail=p.trait end
                end
                row.flow=(if i>0 then extra else 0)-a.budget.wage
            end
            row.note=if t.tab==1 then (if p.originCrew=="Civilian" then "Local" else C.groups[p.originCrew].label)
                elseif i>0 then C.sites[i].label..(if i==w.hq then "   /   Home" else "")
                elseif p.uid==active then (if state=="down" then "Down   /   First aid" elseif state=="spent" then "Down   /   Aid used"
                    elseif state=="treating" then "Receiving first aid" elseif state=="calling" then "On the way" else "On duty") else "Reserve"
            if t.tab==2 and S.runs and S.runs.busy(w,p.uid) then
                row.tag="BUSY" row.note="On delivery" row.detail="Courier"
            end
            row.owner=if t.tab==1 then p.originCrew else C.player
        end
        table.insert(a.rows,row)
    end
    if not r then
        if t.operation then
            a.title="No available crew"
            a.hint="Recruit a member in Crew or dismiss your bodyguard to free them for an assignment."
            return
        end
        a.title=if t.tab==3 then "No operations yet" elseif t.tab==2 then "Build your crew"
            elseif t.total==t.limit then "Crew at capacity" else "No recruits yet"
        a.hint=if t.tab==3 then "Once your crew takes over a site, make it Home to prevent raids and double the manager's Trust growth. You can move Home once per in-game day."
            elseif t.tab==2 then "Move left to Recruit to see who is willing to join."
            elseif t.total==t.limit then "Recall a manager if needed, then release a reserve from Roster to free a place."
            else "Greet a local so People records the introduction. A former rival can also join after a peaceful reunion, once they are off duty and free of senior posts."
        return
    end
    local i,p=r.site,r.p
    if r.localStaff then
        a.title=name(S,p) a.localSite=C.sites[i].label
        a.trait=p.trait a.income=M.rate(w,i)
        a.defense=M.defense(w,i)+M.personal(w,p,true)
        v.primary="View site"
        return
    end
    if p then
        a.title=name(S,p)
        a.trait,a.income,a.defense=M.role(p)
        a.defense+=M.personal(w,p,true)
        a.trust=p.trust a.perk=perks[p.trait] a.managing=i>0 and not t.posting
        a.health=M.guardHealth(p)
        a.cycles=math.ceil((4-(p.trustProgress or 0))/(if i>0 and i==w.hq then 2 else 1))
        a.owner=if t.tab==1 and not t.posting then p.originCrew else C.player
        a.source=if a.owner=="Civilian" then "Local" else C.groups[a.owner].label
    end
    if t.manage and r.kind~="Home" then
        a.compare=comparison(w,S,C,p,if r.kind=="Recall" then 0 else i,if r.kind=="Recall" then i else r.from)
        v.primary=if t.confirm then "Confirm" else r.kind
    elseif r.key then
        a.guardChoice=true a.aim=M.guardAim(p,w)
        if r.key=="style" then
            a.hint="Left / Right to choose. Crew look follows Style. Original restores this recruit's saved appearance on their next call or assignment."
            v.primary="Choose look"
        else
            a.hint="Left / Right to choose a weapon. Purchases use crew reserves and stay with this recruit for future bodyguard calls."
            local cost=M.cost(p,r.pick)
            v.primary=if t.confirm then "Confirm" elseif cost>0 then "Buy $"..cost else "Equip"
        end
    elseif r.duty then
        a.guardChoice=true a.aim=M.guardAim(p,w)
        a.hint=if active then "Dismiss your current bodyguard before calling another."
            else "Bring one reserve with you. Complete a contract together to earn Trust. Death is permanent."
        if not active then v.primary="Bring as bodyguard" end
    elseif t.posting then
        if i>0 or r.from>0 then a.compare=comparison(w,S,C,p,i,r.from) end
        if i>0 then
            v.primary="Assign"
        else
            a.hint=if r.from>0 then "Recall from "..C.sites[r.from].label..". You can assign a new post later." else "Release this recruit from your crew. Their history stays in People."
            v.primary=if r.from>0 then "Recall" elseif t.confirm then "Confirm" else "Release"
        end
    elseif t.tab==1 then
        a.hint=if a.budget.gross==0 then "No operation income yet. Signing fees wait for your first earnings."
            else "Recruits start in reserve. Only managers raise site income."
        v.primary=if t.confirm then "Sign $"..a.budget.signing else "Review offer"
    elseif t.tab==2 then
        a.deployed=p.uid==active
        a.aim=M.guardAim(p,w)
        if not a.deployed then state=nil end
        a.hint=if state=="down" then "Down but alive. Get within 3.5 m on foot and use first aid. One attempt per call."
            elseif state=="calling" then "Joining you in free roam. Give them room to arrive."
            elseif state=="treating" then "Checking for recovery. Stay close and protect your bodyguard."
            elseif state=="spent" then "First aid used. Protect them until they recover. Death is permanent."
            elseif a.deployed then "On duty. Finish a contract together to earn Trust. Death is permanent."
            elseif i~=0 then "You hired this manager to run "..C.sites[i].label..". They earn wages and build Trust. Recall them for bodyguard duty."
            else "Choose Manage to assign a site, change their look or weapon, or call them as a bodyguard."
        if state=="down" then v.primary="First aid"
        elseif state=="calling" then v.primary="Cancel call"
        elseif a.deployed and not state then v.primary="Dismiss bodyguard"
        elseif not a.deployed then v.primary="Manage" end
    else
        local head=w.bases[i].head
        a.title=C.sites[i].label a.held=i==w.hq
        a.site=i a.owned=t.owned a.sites=C.sites
        a.foreman=if head.due then "Vacant" else name(S,head)
        a.income=M.rate(w,i)
        a.block=M.homeBlock(w,i)
        a.stage=stage(w,i)
        a.status=status[a.stage] or "Operating"
        a.position=if head.due then "Vacant" elseif head.originCrew then "Manager" else "Foreman"
        a.managerTrait=not head.due and head.trait
        a.managerTrust=not head.due and head.trust
        a.defense=M.defense(w,i)+M.personal(w,head,true)
        a.inReserve=0
        for _,q in ipairs(w.crew or {}) do if q.uid~=active then a.inReserve+=1 end end
        if not t.manage then v.primary="Manage site"
        elseif not a.block then v.primary=if w.hq then "Move Home" else "Set Home" end
    end
end
return Team
