-- The Crew wall has no campaign state. A pick carries a UID and an expected
-- post. One actual manager per site, one confirmed move per selected hire.
local W={}
local Emblems=modules and modules.emblems
local function name(S,p) return if S.displayName then S.displayName(p) else p.name end
local function cash(n)
    local digits=tostring(math.abs(n)):reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,","")
    return (if n<0 then "-$" else "$")..digits
end
local function aim(ui,id)
    if ui.pointer then ui.pointer.focus=id end
end
local function unzoom(t)
    t.rosterZoom=1 t.cx=.5 t.cy=.5 t.detail=nil
    t.peek=nil t.tip=nil t.glide=nil t.rest=nil t.zoomSite=nil
end
local function reset(t)
    unzoom(t)
    t.chronicle=nil
    t.runs=nil
    t.funds={at=1}
    t.gang=nil t.officer=nil t.order=nil t.raidOrder=nil t.person=nil
    t.confirm=nil t.review=nil t.msg=nil t.gps=nil
end
local function inspect(t,key)
    t.chronicle=nil
    t.detail=key t.review=nil t.confirm=nil t.msg=nil
    t.order=nil t.raidOrder=nil
end
local function roster(t,w,S,C,j)
    local M=S.crew
    local hires,offers={},{}
    for _,r in ipairs(M.list(w)) do
        if r.site==0 then table.insert(hires,r.person) end
    end
    local seen={}
    for _,r in ipairs(t.team.open(w,S,C,j,1).rows) do
        if not seen[r.id] then table.insert(offers,r.p) seen[r.id]=true end
    end
    t.offers,t.hires,t.seq=offers,hires,w.seq
end
function W.open(ui,w,S,C,j,team,components,keyboard,cfg,people)
    local t={team=team,parts=components,keyboard=keyboard,cfg=cfg,people=people,
        pick={},recruitAt=1,reserveAt=1,funds={at=1},kit=1}
    ui.crewWall=t
    reset(t)
    roster(t,w,S,C,j)
    aim(ui,"cw:roster")
end
function W.focus(ui,owner,site)
    local t=ui.crewWall
    reset(t)
    if owner=="Crew" then
        t.go=site aim(ui,if site then "cw:site"..site else "cw:roster")
    else
        t.gang=owner t.officer=site aim(ui,"cw:gang"..owner)
    end
end
-- Each ownership chart has a stable slot even while assignments change.
local x0,y0,span,rise=316,114,804,438
local function center(t,x,y,z)
    local edge=.5/z
    local margin=math.max(edge,.5-152*rise/(380*span))
    t.cx=math.clamp(x,margin,1-margin)
    t.cy=math.clamp(y,edge,1-edge)
    t.rosterZoom=z
end
local function arrange(t,w,S,C)
    if t.branches and not t.go then
        local same=true
        for i,b in ipairs(w.bases) do
            if (b.owner==C.player and not C.sites[i].retired)~=(t.branches[i]~=nil) then same=false break end
        end
        if same then return end
    end
    t.land=S.command(w,C.player)
    local geo=t.parts.siteView or (LocationBook and LocationBook.siteView) or require("./siteview")
    t.rosterMax=if #t.land>0 then 12 else 1
    center(t,t.cx,t.cy,math.min(t.rosterZoom,t.rosterMax))
    t.branches={} t.layout=nil
    for _,i in ipairs(t.land) do
        local u,v=geo.project(C.sites[i])
        t.branches[i]={x=.5+(u-152)*rise/(380*span),y=v/380}
    end
    if t.go then
        local a=t.branches[t.go]
        if a then center(t,a.x,a.y,t.rosterMax) t.zoomSite=t.go inspect(t,t.go) end
        t.go=nil
    end
end
local function position(t,a)
    return x0+span*(.5+(a.x-t.cx)*t.rosterZoom),y0+rise*(.5+(a.y-t.cy)*t.rosterZoom)
end
local function inTip(t,x,y)
    local a=t.tip
    return a and x and y and x>=math.min(a.x-10,a.from-6) and x<=math.max(a.x+a.w+10,a.from+6)
        and y>=a.y-9 and y<=a.y+a.h+9
end
local function closeTip(t)
    t.peek=nil t.tip=nil
    if type(t.detail)=="number" then inspect(t,nil) end
end
local function camera(t,clock)
    local old=t.glide
    if not old then return t end
    local s=math.clamp((clock-old.at)/.14,0,1)
    if s==1 then t.glide=nil return t end
    local a,b=old.z*(1-s)^3,t.rosterZoom*(1-(1-s)^3)
    return {cx=(a*old.x+b*t.cx)/(a+b),cy=(a*old.y+b*t.cy)/(a+b),rosterZoom=a+b}
end
local function still(t,p)
    local s=t.rest
    return s and s.x and p.x and math.abs(p.x-s.x)+math.abs(p.y-s.y)<8
end
local function navigate(t,p,dt,wheel,i,clock)
    local x,y=p.x,p.y
    local z=t.rosterZoom
    if wheel~=0 then
        -- A second wheel detent can land on a different tile as captions move.
        -- Continue following the pin until the pointer moves or pans.
        if still(t,p) then i=t.zoomSite end
        local branch=t.branches[i]
        if branch and (not x or not y or wheel>0 or t.zoomSite==i) then x,y=position(t,branch) end
        local target=math.clamp(z*1.43^wheel,1,t.rosterMax)
        if target==z then return false end
        t.zoomSite=if target>1 then i else nil
        local u=((x or x0+span/2)-x0)/span-.5
        local v=((y or y0+rise/2)-y0)/rise-.5
        local old=camera(t,clock)
        t.glide={x=old.cx,y=old.cy,z=old.rosterZoom,at=clock}
        center(t,t.cx+u*(1/z-1/target),t.cy+v*(1/z-1/target),target)
    elseif z>1 and p.free then
        local u,v=p.dragX or 0,p.dragY or 0
        if u==0 and v==0 then
            if not x or not y or (t.zoomSite and still(t,p)) or inTip(t,x,y) or x<x0 or x>x0+span or y<y0 or y>y0+rise then return false end
            local function edge(d,len) return math.clamp(1-d/28,0,1)-math.clamp(1-(len-d)/28,0,1) end
            local speed=math.min(.05,dt or .016)*491
            u,v=edge(x-x0,span)*speed,edge(y-y0,rise)*speed
        end
        if u==0 and v==0 then return false end
        t.glide=nil
        local px,py=t.cx,t.cy
        center(t,t.cx-u/(span*z),t.cy-v/(rise*z),z)
        if t.cx==px and t.cy==py then return false end
        t.zoomSite=nil
    else return false end
    closeTip(t)
    t.rest={x=p.x or x,y=p.y or y}
    return true
end
local function inQueue(t,id)
    for n,p in ipairs(t.pick) do if p.uid==id then return n end end
end
local function choose(t,w,S,p,site)
    local n=inQueue(t,p.uid)
    if n then table.remove(t.pick,n) return end
    if S.runs and S.runs.busy(w,p.uid) then t.msg="On a delivery. Wait for the courier to return." return end
    local count=#S.crew.list(w)
    for _,q in ipairs(t.pick) do if not q.from then count+=1 end end
    if not site and count>=S.crew.capacity(w) then t.msg="Your crew is full." return end
    table.insert(t.pick,{uid=p.uid,from=site,label=name(S,p)})
end
local function first(t,w,S,j)
    local q=t.pick[1]
    if not q then return end
    if not q.from then return S.crew.offer(w,j:lookup(q.uid)) end
    local p,at=S.crew.find(w,q.uid)
    if p and at==q.from and not t.team.duty(S.guard,q.uid) then return p end
end
local function sameSite(w,S,C,i,owner)
    return w.bases[i] and w.bases[i].owner==owner and S.mapKnown(w,i)
end
-- Quotes include both ends of a move. A changed contact, manager, Trust
-- bonus, raid or balance cannot silently become a different confirmation.
local function proposal(t,w,S,C,j,i)
    local q=t.pick[1]
    local M=S.crew
    local p=first(t,w,S,j)
    if not p or not q then return nil,"This assignment has changed." end
    local cost=M.budget(w)
    local token={p.uid,p.name,p.trait,p.trust,q.from or -1,i,cost.count,cost.wages,cost.gross,cost.fees}
    local a={uid=p.uid,person=p,site=i,from=q.from,label=q.label}
    a.cost=if q.from then "" else cash(cost.signing).." to sign   /   "..cash(cost.wage).." per cycle"
    local delta=if q.from then 0 else -cost.wage
    if i>0 then
        local why=M.postBlock(w,p.uid,q.from or 0,i)
        if why then return nil,why end
        local b=w.bases[i]
        local function effect(k,lead)
            local rate,def=M.output(w,k,lead)
            return rate,def+M.personal(w,lead,true)
        end
        local old,def=effect(i,b.head)
        local now,after=effect(i,p)
        delta+=now-old
        a.prior=if b.head.due then "Vacant" else name(S,b.head)
        a.note=if b.head.originCrew then a.prior.." returns to reserve." elseif b.head.due then "Fill the vacancy." else "The foreman steps aside."
        a.stats="Income  "..cash(old).." > "..cash(now).."     Defense  "..def.." > "..after.."     Trust  "..p.trust
        table.insert(token,b.head.uid) table.insert(token,a.stats)
        if q.from and q.from>0 then
            local base=w.bases[q.from]
            local before,bdef=effect(q.from,p)
            local net,points=effect(q.from,M.relief(base))
            delta+=net-before
            a.loss=C.sites[q.from].label.."    "..cash(net-before).."    Defense "..(points-bdef)
            table.insert(token,a.loss)
        end
    elseif q.from then return nil,"Select a recruit." end
    a.net=cash(cost.net).." > "..cash(math.max(0,cost.gross-cost.wages+delta))
    a.key=table.concat(token,"|")
    return a
end
local function saveAction(t,save,ok,msg)
    t.msg=msg
    if not ok then return false end
    t.seq=nil
    if not save() then t.msg="Campaign save pending. Check storage." end
    return true
end
local function place(ui,t,w,S,C,j,i,save)
    local quote=t.review
    local a,why=proposal(t,w,S,C,j,i)
    if not a or not quote or quote.key~=a.key then
        t.review=nil t.msg=why or "This assignment has changed."
        return
    end
    local ok,msg=true,nil
    if not a.from then ok,msg=S.crew.hire(w,j:lookup(a.uid)) end
    if ok and i>0 then ok,msg=S.crew.assign(w,a.uid,i) end
    if not saveAction(t,save,ok,msg) then return end
    table.remove(t.pick,1)
    t.pop={uid=a.uid,site=i,at=ui.wallTime or 0}
    if i>0 then
        closeTip(t)
        if #t.pick==0 then t.msg=msg end
    else reset(t) end
    aim(ui,if i>0 then "cw:site"..i else "cw:hire"..a.uid)
end
local function account(t,w,S,C,rt,key,save)
    local f=t.funds
    local m=t.parts.funds
    if key=="max" then
        if f.funds then m.input(f,w,S,C,rt,#f.funds.amounts,false,save) end
        return
    end
    local n=tonumber(key:match("^fund(%d)$"))
    if n then
        -- A second click on the same word keeps the amount. Only the
        -- separate Confirm target may complete a move or change payouts.
        if f.at==n and (f.payoutReview or (f.funds and f.funds.confirm)) then return end
        if f.at~=n then f.funds=nil f.payoutReview=nil f.statement=nil end
        f.at=n
    end
    m.input(f,w,S,C,rt,if key=="less" then -1 elseif key=="more" then 1 else 0,not (key=="less" or key=="more"),save)
end
local function changeName(ui,t,w,save,refresh,dx,dy,enter,key)
    local draft=t.name
    local r,c=key:match("^key(%d+)_(%d+)$")
    if enter and r then
        draft.row,draft.col=tonumber(r),tonumber(c) draft.side=0
    end
    local result=t.keyboard.navigate(draft,dx,dy,enter)
    if result then
        local old=w.crewName
        w.crewName=result
        if not save() then w.crewName=old draft.warning="Could not save the new name. Try again." return end
        refresh()
    end
    if result~=nil then t.name=nil t.capture=nil aim(ui,"cw:name")
    else aim(ui,"cw:key"..draft.row.."_"..draft.col) end
end
local function clearDetail(ui,t)
    local id=t.detail
    reset(t)
    aim(ui,if type(id)=="number" then "cw:site"..id else "cw:roster")
end
function W.input(ui,w,S,C,j,rt,dx,dy,enter,back,save,refresh,dt)
    local t=ui.crewWall
    if not t then return false end
    local p=ui.pointer or {}
    local key=(p.hover or ""):match("^cw:(.*)$") or ""
    if key:sub(1,4)=="row_" then key=key:sub(5) end
    local wheel=p.zoom or 0
    local M=S.crew
    if t.chronicle then
        if back or enter and (key=="history" or key=="out") then
            t.chronicle=nil ui.changed=true return true
        end
        if wheel~=0 or enter and (key=="earlier" or key=="later" or key=="fleet") then
            local d=rt.view and rt.view.teamWall and rt.view.teamWall.record
            if d then
                local n=if wheel<0 then 1 elseif wheel>0 then -1 elseif key=="earlier" then 4 else -4
                Extended.lineage.move(t.chronicle,d,n,enter and key=="fleet")
                ui.changed=true
            end
            return true
        end
    end
    if t.detail=="funds" and t.funds.statement and wheel~=0 and not back then
        t.parts.funds.input(t.funds,w,S,C,rt,if wheel>0 then -1 else 1,false,save)
        ui.changed=true
        return true
    end
    if back or (enter and key=="out") then
        if t.runs and t.runs.dump then t.runs.dump=nil
        elseif t.name then t.name=nil t.capture=nil aim(ui,"cw:name")
        elseif t.detail=="funds" and t.parts.funds.back(t.funds) then
            aim(ui,if t.funds.funds then "cw:cash" else "cw:fund"..t.funds.at)
        elseif t.order then t.order=nil
        elseif t.confirm then t.confirm=nil
        elseif type(t.detail)=="number" then closeTip(t)
        elseif t.detail or t.gang then clearDetail(ui,t)
        elseif #t.pick>0 and back then table.clear(t.pick)
        else return false end
        t.msg=nil
        return true
    end
    if t.name then
        if enter and p.free and not key:find("^key") then return true end
        if enter or dx~=0 or dy~=0 then changeName(ui,t,w,save,refresh,dx,dy,enter,key) end
        return true
    end
    if key=="recruitsAll" then key="recruits" elseif key=="reservesAll" then key="reserves" end
    local i=tonumber(key:match("^site(%d+)"))
    if key=="" and p.free and p.x and p.y and t.rosterVisible and t.layout and not inTip(t,p.x,p.y) then
        local best=64
        for _,b in ipairs(t.layout) do
            local gap=(p.x-b.px)^2+(p.y-b.py)^2
            if gap<best then i=b.i best=gap end
        end
        -- A mouse click can arrive on the same frame as the first hover.
        if i and p.click then enter=true end
    end
    local uid=tonumber(key:match("^hire(%d+)"))
    local offer=tonumber(key:match("^recruit(%d+)"))
    local gang=key:match("^gang(.+)")
    if t.rosterVisible and not enter and navigate(t,p,dt,wheel,i,ui.wallTime or 0) then
        ui.changed=true
        return true
    end
    if wheel~=0 then return t.detail=="runs" end
    if t.rosterVisible and not enter and not t.review and not t.confirm then
        if p.free and still(t,p) then return true end
        t.rest=nil
        local keep=(p.free and inTip(t,p.x,p.y)) or key=="gps" or key=="home" or key=="move" or key=="recall"
        if not keep and i~=t.peek then
            closeTip(t)
            if i and t.branches[i] then t.peek=i end
            ui.changed=true
        end
    end
    if not enter then return true end
    if key~="buy" and type(t.confirm)=="table" then t.confirm=nil end
    local site=if type(t.detail)=="number" then t.detail else t.peek
    t.msg=nil t.rest=nil ui.changed=true
    if key=="history" and Extended and Extended.lineage and Extended.lineage.available(w) then
        closeTip(t)
        t.chronicle={at=0}
    elseif key=="runs" then
        reset(t) t.detail="runs" t.runs={}
        aim(ui,"cw:run1")
    elseif t.detail=="runs" and key:match("^run%d$") then
        local row=tonumber(key:sub(-1))
        local active=w.runs and w.runs.active
        local ok
        ok,t.msg=S.runs.choose(w,t.runs,rt,row,save)
        if ok and active~=w.runs.active then aim(ui,"cw:run1") end
    elseif key=="name" then
        t.name=t.keyboard.open(C.groups[C.player].label) t.capture=true
        aim(ui,"cw:key2_1")
    elseif i and sameSite(w,S,C,i,C.player) then
        closeTip(t) inspect(t,i) t.peek=i
        if t.pick[1] then
            t.review,t.msg=proposal(t,w,S,C,j,i)
            aim(ui,"cw:post")
        else aim(ui,"cw:gps") end
    elseif key=="roster" then
        reset(t)
        aim(ui,"cw:roster")
    elseif gang and table.find(C.rivals,gang) then
        reset(t) t.gang=gang
    elseif key=="recruits" or key=="reserves" or key=="style" or key=="gear" or key=="funds" then
        reset(t) t.detail=key
        aim(ui,"cw:"..(if key=="style" then "style1_1" elseif key=="gear" then (if M.upgrades.quote(w,C,1).item then "upgrade1" else "arm1") elseif key=="funds" then "fund1" else "out"))
    elseif key=="prev" or key=="next" then
        local field=if t.detail=="reserves" then "reserveAt" else "recruitAt"
        t[field]=math.max(1,t[field]+(if key=="prev" then -1 else 1))
    elseif offer or uid then
        local a,from
        if uid then a,from=M.find(w,uid)
        else a=M.offer(w,j:lookup(offer)) end
        if not a or (uid and from~=0) then t.msg="This assignment has changed."
        elseif t.team.duty(S.guard,a.uid) then
            reset(t) inspect(t,"person") t.person=a.uid
            aim(ui,if t.team.duty(S.guard,a.uid)=="ready" then "cw:order1" else "cw:guard")
        else
            choose(t,w,S,a,from)
            t.review=nil t.confirm=nil
            if t.gang then clearDetail(ui,t) else closeTip(t) end
        end
    elseif key=="reserve" and t.pick[1] then
        reset(t) t.detail="reserve" t.review,t.msg=proposal(t,w,S,C,j,0)
        aim(ui,"cw:post")
    elseif key=="post" and t.review then
        place(ui,t,w,S,C,j,t.review.site,save)
    elseif key=="clear" then
        table.clear(t.pick) clearDetail(ui,t)
    elseif key:match("^person") then
        reset(t) t.detail="person" t.person=tonumber(key:match("%d+"))
        aim(ui,if t.team.duty(S.guard,t.person)=="ready" then "cw:order1" else "cw:guard")
    elseif key:match("^officer") and t.gang then
        local n=tonumber(key:match("%d+"))
        if sameSite(w,S,C,n,t.gang) then t.officer=n t.order=nil end
    elseif key=="gps" or key=="seek" or key=="raid" then
        local n=site or t.officer
        local owner=t.gang or C.player
        if not n or not sameSite(w,S,C,n,owner) then return true end
        if key=="gps" then
            rt.gpsSite={crew=true,id=n,owner=owner} t.gps=n ui.routeWarning=nil
        elseif key=="raid" then
            if t.order then
                if t.order.i==n and t.parts.orders.commit(t,w,S,C,rt,save) then t.msg="Raid underway" end
                t.order=t.raidOrder
            else t.order=t.parts.orders.quote(w,S,C,n) t.raidOrder=t.order end
        else
            local b=w.bases[n]
            if not S.located(w,n) and not b.head.due then
                local old=w.seek
                w.seek=if old==b.head.uid then nil else b.head.uid
                if not save() then w.seek=old t.msg="Could not save. No change made." end
            else
                rt.pin=if rt.pin==n then nil else n
                rt.leadPin=if rt.pin and S.informed(w,n) then {site=n,uid=b.head.uid} else nil
            end
        end
    elseif t.detail=="funds" and (key:match("^fund%d$") or key=="cash" or key=="less" or key=="more" or key=="max") then
        t.funds.wallTime=ui.wallTime
        account(t,w,S,C,rt,key,save)
        if key~="more" and key~="less" then
            aim(ui,if t.funds.funds or t.funds.payoutReview then "cw:cash" else "cw:fund"..t.funds.at)
        end
    elseif site and sameSite(w,S,C,site,C.player) then
        local b=w.bases[site]
        if key=="home" then saveAction(t,save,M.home(w,site))
        elseif key=="move" and b.head.originCrew then choose(t,w,S,b.head,site) closeTip(t)
        elseif key=="recall" and b.head.originCrew then
            if t.confirm==b.head.uid then
                saveAction(t,save,M.recall(w,site)) t.confirm=nil
            else t.confirm=b.head.uid end
        end
    elseif t.detail=="style" and key:match("^style") then
        local row,choice=key:match("^style(%d+)_(%d+)$")
        local ok,msg=M.identityChoice(w,tonumber(row),tonumber(choice),save)
        if ok then refresh() end
        t.msg=msg
    elseif t.detail=="gear" and key:match("^upgrade[123]$") then
        local q=M.upgrades.quote(w,C,tonumber(key:sub(-1)))
        t.confirm=nil
        t.msg=M.upgrades.lock(w,rt)
        if t.msg or not q.item then return true end
        if q.item.price>q.balance then
            t.msg="Short by "..cash(q.item.price-q.balance)..". Add to reserves in Funds."
            return true
        end
        t.confirm=q
        aim(ui,"cw:buy")
    elseif t.detail=="gear" and key=="buy" and type(t.confirm)=="table" then
        local q=t.confirm
        t.confirm=nil
        local ok
        ok,t.msg=M.upgrades.purchase(w,S,C,rt,q,save)
        if ok then t.seq=nil end
        aim(ui,if M.upgrades.quote(w,C,q.n).item then "cw:upgrade"..q.n else "cw:gear")
    elseif t.detail=="gear" or t.detail=="person" then
        local a,post=M.find(w,t.person or -1)
        if t.detail=="person" and (not a or post~=0) then t.msg="Choose an off-duty reserve." return true end
        local idx=tonumber(key:match("%d+"))
        if t.detail=="person" and (t.who~=a.uid or t.duty~=t.team.duty(S.guard,a.uid)) then
            t.confirm=nil t.msg="Their condition changed."
        elseif key=="guard" and S.guard and a then
            if t.duty=="spent" or t.duty=="treating" then return true end
            local ok,msg=S.guard.request(a,t.down)
            if ok and not t.duty then
                local marked=inQueue(t,a.uid)
                if marked then table.remove(t.pick,marked) end
            end
            t.confirm=nil t.msg=if ok and t.team.duty(S.guard,a.uid) then nil else msg
        elseif t.duty and a then
            local order=key:match("^order%d$") and t.orderRows and t.orderRows[idx]
            if order then
                t.confirm=nil
                t.good,t.msg=t.team.issue(S,w,a,order,save)
            end
        elseif key=="suppressor" and a then
            t.team.fit(t,M,w,a,save,t.fitKey)
        elseif key:match("^arm") and M.arms[idx] then
            local ok
            if t.detail=="person" then
                local cost=M.cost(a,idx)
                local token=a.uid..":"..idx..":"..cost..":"..w.families[C.player].funds
                if cost>0 and t.confirm~=token then t.confirm=token t.msg="Buy "..M.arms[idx].label.." for "..cash(cost).."?" return true end
                ok,t.msg=M.equip(w,a,"arm",idx,save)
            else
                local q=M.kitQuote(w,idx)
                if q.why then t.msg=q.why return true end
                if t.confirm~=q.key then t.confirm=q.key t.msg="Equip "..#q.rows.." hires for "..cash(q.price).." total?" return true end
                ok,t.msg=M.kit(w,idx,q.key,save)
            end
            t.confirm=nil
        elseif key:match("^look") then
            local ok,msg=M.equip(w,a,"style",idx,save)
            t.confirm=nil t.msg=msg
        elseif key=="release" and a then
            if t.confirm~=a.uid then t.confirm=a.uid t.msg="Release "..name(S,a).."?" return true end
            if saveAction(t,save,M.release(w,a.uid)) then reset(t) end
        end
    end
    return true
end

local function data(w,S,C,t,id)
    local f=w.families[id]
    local a={id=id,profile=C.groups[id].profile,wins=f.wins,loss=f.loss,rows={}}
    -- The roster already uses the fresh budget for every financial figure.
    -- Its footer only needs the live family stats, not another site census.
    if id==C.player then
        a.members,a.supply,a.pressure=f.men,f.supply,f.heat
        return a
    end
    local rank={Boss=1,Captain=2,Lieutenant=3,Enforcer=4}
    S.bank.summary(w,a)
    local rel=S.relation(w,id,C.player)
    a.stance=(if rel<=t.cfg.warLine then "At war" elseif rel<=t.cfg.clashLine then "Hostile" else "Uneasy").."  "..rel
    for _,i in ipairs(S.command(w,id)) do
        if not S.mapKnown(w,i) then continue end
        local b=w.bases[i]
        local role=S.rank(w,i)
        local k=rank[role] or 4
        local p=b.head
        local entry={site=i,role=role,name=if p.due then "Vacant" else name(S,p),p=p,known=p.due or S.located(w,i)}
        a.rows[k]=a.rows[k] or {}
        table.insert(a.rows[k],entry)
        if not a.selected or i==t.officer then a.selected=entry end
    end
    return a
end
function W.view(v,ui,w,S,C,j,rt)
    local t=ui.crewWall
    if not t or ui.tabs then return false end
    if t.seq~=w.seq then roster(t,w,S,C,j) end
    t.budget=S.crew.budget(w)
    arrange(t,w,S,C)
    if t.peek and not t.branches[t.peek] then closeTip(t) end
    local own=if type(t.detail)=="number" then t.detail else t.peek
    if own and not t.branches[own] then reset(t) own=nil end
    local guard=S.guard
    t.who=t.person
    t.duty=t.team.duty(guard,t.person)
    t.guard=t.duty and t.person
    t.pending=t.duty=="calling"
    t.down=t.duty=="down"
    t.guards=t.team.count(guard)
    if t.detail=="person" then
        local q,at=S.crew.find(w,t.person)
        if not q or at~=0 then reset(t)
        elseif t.duty=="ready" then t.orderRows=t.team.orders(S,q,t.orderRows) end
    end
    if t.duty~="ready" then t.orderRows=nil end
    local f=data(w,S,C,t,t.gang or C.player)
    local a={t=t,gang=f,w=w,S=S,C=C,own=own,home=w.hq,warning=ui.routeWarning,rt=rt}
    v.teamWall=a
    a.canRecord=Extended and Extended.lineage and Extended.lineage.available(w)
    if a.canRecord and t.chronicle then a.record=Extended.lineage.view(w,S,C,j,t.gang or C.player,t.chronicle) end
    t.rosterVisible=not a.record and not t.name and not t.gang and (not t.detail or type(t.detail)=="number")
    if t.gang then
        t.officer=f.selected and f.selected.site
        if t.order then
            local check={}
            t.parts.orders.view(check,t.order,w,S,C,rt,function() return "" end)
            a.order=check.order
        end
        if f.selected then
            local p=f.selected.p
            local report=j.detail and j:detail(p.uid)
            local deadline=p.due or p.rankAt
            a.history=if deadline then (if p.due then "Vacant" else "Promotion").."  "..math.max(0,math.ceil((deadline-w.world)/3600)).."h"
                elseif p.recruited then "Former civilian" elseif report and report.outcome=="Dead" then "Dead"
                elseif t.people and t.people.injury(p.uid) then "Injured"
                elseif p.beat then "Beat you "..p.beat.." times" elseif p.hurtAt then "Survived your attack"
                elseif p.promoted then p.promoted elseif j.index and j.index[p.uid] then "Seen before" else "No prior contact"
        end
    end
    if t.detail=="runs" then
        a.runs=S.runs.panel(w,t.runs,rt)
    elseif t.detail=="funds" then
        local funds={team={}}
        t.funds.wallTime=ui.wallTime
        t.parts.funds.view(funds,t.funds,w,S,C,rt)
        a.cash=funds.team.cash a.costAction=funds.primary
    elseif own then
        local b=w.bases[own]
        a.defense=S.crew.defense(w,own)+S.crew.personal(w,b.head,true)
        a.income=S.crew.rate(w,own)
        a.block=S.crew.homeBlock(w,own)
        if t.detail==own and t.pick[1] and not t.review and not t.msg then t.review,t.msg=proposal(t,w,S,C,j,own) end
    end
    v.back=if a.record and t.gang then "Family" elseif t.detail or t.gang or t.name or a.record then "Roster" else "Wall"
    return true
end
local ivory={1,.966,.883}
local white={1,1,1}
local pink={1,.40,.66}
local gold={1,.81,.33}
local grey={.79,.84,.86}
local ink={.045,.049,.05}
-- A figure represents one real member. At reading scale the next rows
-- reveal those same people's posts and names, grouped by promotion tier.
local roles={"Relief foreman","Veteran squad leader","Squad leader","Senior member","Member"}
local function tiers(b)
    local groups={}
    for _,member in ipairs(b.vets or {}) do
        if member.fallen or member.due or member.uid==b.head.uid then continue end
        local row=if member.relief then 1 else 5-math.clamp(member.tier or 0,0,3)
        groups[row]=groups[row] or {}
        table.insert(groups[row],member)
    end
    return groups
end
local function tipAt(t,p,i,x,y,b,pin)
    local review=t.review
    local last=t.tip
    if last and last.site==i and last.review==review and (not p.free or inTip(t,p.x,p.y) or last.pin==pin) then return last end
    local wide=if review then 356 else 247
    local high=if review then 211 elseif b.head.originCrew then 179 else 141
    local from=if p.free and p.x then p.x else x
    if p.free and p.y then y=p.y end
    local right=from<x0+span*.5
    local l=if right then from+19 else from-19-wide
    if not pin then l=if right then math.max(l,x+92) else math.min(l,x-92-wide) end
    local a={site=i,pin=pin,from=from,x=math.clamp(l,x0+14,x0+span-wide-14),
        y=math.clamp(y-high*.56,y0+12,y0+rise-high-12),w=wide,h=high,review=review}
    t.tip=a
    return a
end
-- Positions are immutable geographic anchors. Pack only the captions.
-- Cache in screen units so hovering never rearranges a crowded neighborhood.
local function sites(t,f)
    local z=f.rosterZoom
    local list=t.layout
    if list and list.z==z and list.x==f.cx and list.y==f.cy then return list end
    list={x=f.cx,y=f.cy,z=z}
    t.layout=list
    local l,r,u,d=x0+7,x0+span-7,y0+6,y0+rise-6
    local primary,distance=nil,100^2
    for _,i in ipairs(t.land) do
        local x,y=position(f,t.branches[i])
        if x<l or x>r or y<u or y>d then continue end
        local q={i=i,px=x,py=y}
        table.insert(list,q)
        local gap=(x-718)^2+(y-333)^2
        if t.zoomSite==i then gap=-1 end
        if z>=4 and gap<distance then primary=q distance=gap end
    end
    local n=#list
    if primary then
        local a=primary
        a.w=344 a.h=380
        local side=0
        for _,q in ipairs(list) do side+=math.sign(q.px-a.px) end
        local left=if a.px-l<a.w+10 then false elseif r-a.px<a.w+10 then true else side>=0
        a.x=a.px+(if left then -1 else 1)*(a.w*.5+9)
        a.y=math.clamp(a.py,u+a.h*.5,d-a.h*.5)
    end
    -- Keep the overview clear. Route nearer pins to each side, then
    -- preserve north-to-south order while reserving space for later labels.
    if z==1 and n>1 then
        local rows=if n<=7 then 6 else math.max(10,math.ceil(n/2))
        local dx,dy=((r-l)-rise*.8)*.5,(d-u)/rows
        local west=0
        for _,q in ipairs(list) do if q.px<718 then west+=1 end end
        west=math.clamp(west,n-rows,rows)
        table.sort(list,function(a,b) return a.px<b.px end)
        for k,q in ipairs(list) do
            q.x=if k<=west then l+dx*.5 else r-dx*.5
            q.w,q.h=dx-5,dy-4
        end
        table.sort(list,function(a,b) return if a.x==b.x then a.py<b.py else a.x<b.x end)
        local row=0
        for k,q in ipairs(list) do
            if k==west+1 then row=0 end
            row=math.clamp(math.floor((q.py-u)/dy)+1,row+1,rows+k-(if k<=west then west else n))
            q.y=u+(row-.5)*dy
        end
        return list
    end
    local cols=if n<=7 then 4 else 6
    local rows=if n<=7 then 6 elseif n<=16 then 10 else 16
    local dx,dy=(r-l)/cols,(d-u)/rows
    -- Index pins by grid row during a glide. Test the two neighboring
    -- rows too so a pin on a seam still penalizes both adjoining cells.
    local xs,ys,costs=table.create(cols),table.create(rows),table.create(cols*rows,0)
    for k=1,cols do xs[k]=l+(k-.5)*dx end
    for j=1,rows do ys[j]=u+(j-.5)*dy end
    for _,q in ipairs(list) do
        local near=math.clamp(math.floor((q.py-u)/dy)+1,1,rows)
        q.near=near
        for j=math.max(1,near-1),math.min(rows,near+1) do
            if math.abs(q.py-ys[j])>dy*.5 then continue end
            local base=(j-1)*cols
            for k=1,cols do
                if math.abs(q.px-xs[k])<=dx*.5 then costs[base+k]=100000 end
            end
        end
    end
    if primary then
        for j=1,rows do
            if math.abs(primary.y-ys[j])>=(primary.h+dy)*.5 then continue end
            for k=1,cols do
                if math.abs(primary.x-xs[k])<(primary.w+dx)*.5 then costs[(j-1)*cols+k]=math.huge end
            end
        end
    end
    -- Check the nearest row first, then stop in either direction once
    -- vertical distance alone exceeds the best cost. Keep row-major ties.
    local horizontal=table.create(cols)
    for _,q in ipairs(list) do
        if q==primary then continue end
        local best,score=0,math.huge
        for k=1,cols do horizontal[k]=(q.px-xs[k])^2 end
        for dir=-1,1,2 do
            local from=if dir<0 then q.near else q.near+1
            for j=from,if dir<0 then 1 else rows,dir do
                local vertical=(q.py-ys[j])^2*1.4
                if vertical>score then break end
                local base=(j-1)*cols
                for k=1,cols do
                    local slot=base+k
                    local cost=horizontal[k]+vertical+costs[slot]
                    if cost<score or (cost==score and slot<best) then best=slot score=cost end
                end
            end
        end
        if best==0 then continue end
        costs[best]=math.huge
        q.w,q.h=dx-5,dy-4
        q.x,q.y=xs[(best-1)%cols+1],ys[math.ceil(best/cols)]
    end
    if n==1 and not primary then
        local q=list[1]
        q.x=math.clamp(q.px,l+q.w/2,r-q.w/2)
        q.y=q.py+(if q.py>333 then -1 else 1)*(q.h/2+9)
    end
    -- Shorten crossed leads by exchanging labels, never their pins.
    for i,a in ipairs(list) do
        if a==primary or not a.x then continue end
        for j=i+1,n do
            local b=list[j]
            if b~=primary and b.x and (a.x-b.x)*(a.px-b.px)+(a.y-b.y)*(a.py-b.py)<0 then
                a.x,b.x=b.x,a.x
                a.y,b.y=b.y,a.y
            end
        end
    end
    return list
end
local paper={.042,.077,.084}
local lifted={.144,.108,.059}
local function chart(a,p,clock,tone,dot,line,image,label,width,face,hit,choice,rect)
    local t,w,S,C=a.t,a.w,a.S,a.C
    local frame=camera(t,clock)
    local z=frame.rosterZoom
    local l,r,u,d=x0+7,x0+span-7,y0+6,y0+rise-6
    local list=sites(t,frame)
    local tip
    if a.own then
        for _,b in ipairs(list) do
            if b.i==a.own and b.x then
                local pin=p.free and p.x and (p.x-b.px)^2+(p.y-b.py)^2<=100
                tip=tipAt(t,p,a.own,b.x,b.y,w.bases[a.own],pin)
                break
            end
        end
    end
    local function obscured(x,y,w,h)
        return tip and x<tip.x+tip.w+6 and x+w>tip.x-6 and y<tip.y+tip.h and y+h>tip.y
    end
    local function write(s,x,y,size,w,c,bold)
        if x<l or x>r or y<u or y+size>d then return end
        w=math.min(w,2*(r-x),2*(x-l))
        if tip and y<tip.y+tip.h and y+size>tip.y then
            w=math.min(w,2*math.max(tip.x-x-7,x-tip.x-tip.w-7))
        end
        if w<39 then return end
        local f=face(size,bold)
        local len=width(s,f)
        if len>w then f=face(math.max(14,math.floor(size*w/len)),bold) end
        label(s,x-w*.5,y,w,c,f,.5)
    end
    local function join(x,y,ex,ey,c,n)
        if x==ex and y==ey then return end
        if math.max(y,ey)<u or math.min(y,ey)>d or math.max(x,ex)<l or math.min(x,ex)>r then return end
        if obscured(math.min(x,ex),math.min(y,ey),math.abs(x-ex),math.abs(y-ey)) then return end
        line(math.clamp(x,l,r),math.clamp(y,u,d),math.clamp(ex,l,r),math.clamp(ey,u,d),c,n)
    end
    -- One shared branch covers every connector in a horizontal row. Split
    -- around a tooltip only when it would obscure part of the branch.
    local function branch(x,y,space,count,c,n)
        if count<2 then return end
        local half=space*(count-1)*.5
        if obscured(x-half,y,half*2,0) then
            for k=0,count-1 do join(x,y,x+(k-(count-1)*.5)*space,y,c,n) end
        else join(x-half,y,x+half,y,c,n) end
    end
    local function figure(x,y,s,c)
        if x<l+s or x>r-s or y<u+s or y+2*s>d or obscured(x-s,y-s,2*s,3*s) then return end
        dot(x,y,s*.69,c)
        line(x-s,y+s*1.74,x-s*.45,y+s*1.18,c,s*.81)
        line(x-s*.45,y+s*1.18,x+s*.45,y+s*1.18,c,s*.81)
        line(x+s*.45,y+s*1.18,x+s,y+s*1.74,c,s*.81)
    end
    local function printTile(asset,x,y,w,h,c,alpha)
        local left,top,right,bottom=math.max(l,x),math.max(u,y),math.min(r,x+w),math.min(d,y+h)
        if left>=right or top>=bottom then return end
        local ok
        if image then
            if left==x and top==y and right==x+w and bottom==y+h then
                ok=image(asset,x,y,w,h,alpha,c)
            else ok=image(asset,x,y,w,h,alpha,c,left,top,right,bottom) end
        end
        if not ok and c then rect(left,top,right-left,bottom-top,c,0,alpha) end
    end
    local x,y=position(frame,{x=.5,y=.5})
    local h=rise*z
    printTile("terrain",x-h*.4,y-h*.5,h*.8,h,nil,if z>3 then .48 else .78)
    for _,q in ipairs(list) do
        local i=q.i
        q.hot=a.own==i or p.hover=="cw:site"..i
        q.color=if q.hot then gold elseif i==a.home then pink else tone
        if q.x then
            local x=math.clamp(q.px,q.x-q.w*.44,q.x+q.w*.44)
            local y=math.clamp(q.py,q.y-q.h*.45,q.y+q.h*.45)
            line(q.px,q.py,x,y,q.color,if q.hot then 2.8 else 1.4,if q.hot then 1 elseif a.own then .24 else .57)
        end
    end
    for _,q in ipairs(list) do
        -- Keep a single logical stop per site for directional navigation.
        if p.free and p.x and q.hot and (p.x-q.px)^2+(p.y-q.py)^2<=64 then
            hit("site"..q.i,q.px-7,q.py-7,14,14)
        end
        if not q.hot then
            dot(q.px,q.py,5.7,ink)
            dot(q.px,q.py,3.9,q.color)
        end
    end
    -- Highlighted pins are drawn last, including among overlapping downtown sites.
    for _,q in ipairs(list) do
        if q.hot then
            dot(q.px,q.py,8.6,ink)
            dot(q.px,q.py,6.4,gold)
            dot(q.px,q.py,2.2,ink)
        end
    end
    for _,q in ipairs(list) do
        if not q.x then continue end
        local i=q.i
        local b=w.bases[i]
        local lead=b.head
        local x,y,sx,sy=q.x,q.y,q.w,q.h
        local x1,x2=math.max(l,x-sx/2),math.min(r,x+sx/2)
        local y1,y2=math.max(u,y-sy/2),math.min(d,y+sy/2)
        if x1>=x2 or y1>=y2 then continue end
        local focus,c=q.hot,q.color
        local pop=t.pop
        local grow=if pop and pop.site==i and pop.uid==lead.uid then math.clamp(1-(clock-pop.at)/.48,0,1) else 0
        -- Short tiles cannot show a hierarchy. Do not sort members, look
        -- up ranks, or format names that would never reach the renderer.
        local rows,count=nil,0
        if sy>=60 and b.vets and b.vets[1] then
            local groups=tiers(b)
            rows={}
            for n=1,#roles do
                local group=groups[n]
                if not group then continue end
                count+=#group
                for k=1,#group,3 do
                    table.insert(rows,{title=roles[n],people=group,first=k,count=math.min(3,#group-k+1)})
                end
            end
        end
        local detailed=sy>=340
        local nrows=if rows then #rows else 0
        local head=if detailed then 27 elseif sy>=60 then 21 else 17
        local who=if detailed then 24 elseif sy>=60 then 18 else 16
        local step=if detailed then math.min(55,math.floor((sy-120)/math.max(1,nrows))) else 0
        local tall=if detailed then math.min(sy,152+nrows*step) else sy
        local top=y-tall/2
        y1,y2=math.max(u,top),math.min(d,top+tall)
        local start=x-sx*.5
        local coat=if focus then lifted else paper
        rect(start+5,top+1,sx-10,tall-2,coat,0,.82)
        printTile("swipe",start,top,sx,tall,coat,.94)
        local left,right=x1,x2
        if tip and y1<tip.y+tip.h and y2>tip.y and x1<tip.x+tip.w and x2>tip.x then
            if x<tip.x+tip.w/2 then right=tip.x else left=tip.x+tip.w end
        end
        if right-left>=37 then hit("site"..i,left,y1,right-left,y2-y1) end
        local tint=if grow>0 then gold else ivory
        local usable,mid=sx-12,x
        if detailed then
            local leadY=y-(116+nrows*step)*.5+55
            local glyph=math.min(11,7+grow*5)
            write(C.sites[i].label,mid,leadY-54,head,usable,c,2)
            join(mid,leadY-20,mid,leadY-10,c,2.4)
            if not lead.due then figure(mid,leadY,glyph,tint) end
            if not lead.due then write(S.rank(w,i),mid,leadY+15,18,usable,grey) end
            write(if lead.due then "Vacant" else name(S,lead),mid,leadY+36-grow*8,who+math.floor(8*grow),usable,tint,2)
            if nrows>0 then
                local startY=leadY+who+39
                for k,row in ipairs(rows) do
                    local ry=startY+(k-1)*step
                    local gap=math.max(4,step-36)
                    local size=usable/row.count
                    local continuous=row.count%2==1 and not obscured(mid,ry,0,gap)
                    if not continuous then join(mid,ry,mid,ry+gap*.5,c,2) end
                    branch(mid,ry+gap*.5,size,row.count,c,2)
                    for n=1,row.count do
                        local pos=mid+size*(n-.5-row.count*.5)
                        join(pos,if continuous and pos==mid then ry else ry+gap*.5,pos,ry+gap,c,2)
                        write(name(S,row.people[row.first+n-1]),pos,ry+gap,20,size-5,ivory,2)
                        write(row.title,pos,ry+gap+20,15,size-5,c,2)
                    end
                end
            end
        else
            local show=tall>=34
            local staff=tall>=60 and count>0
            local showRole=tall>=60 and not staff and not lead.due
            local top=y-(head+(if show then who+2 else 0)+(if staff or showRole then 20 else 0))*.5
            write(C.sites[i].label,x,top,head,usable,c,2)
            if show then write(if lead.due then "Vacant" else name(S,lead),x,top+head+2-grow*4,who,usable,tint,2) end
            if showRole then write(S.rank(w,i),x,top+head+who+4,16,usable,grey) end
            if staff then
                local base=top+head+who+6
                local stepX=math.min(27,usable*.90/count)
                join(x,base-5,x,base,c,2)
                branch(x,base,stepX,count,c,1.7)
                local k=0
                for _,row in ipairs(rows) do
                    for n=1,row.count do
                        local pos=x+stepX*(k+.5-count/2)
                        join(pos,base,pos,base+4,c,1.7)
                        figure(pos,base+9,3.6,if row.people[row.first+n-1].tier then gold else ivory)
                        k+=1
                    end
                end
            end
        end
    end
    if not tip then return end
    local i,x,y,size=tip.site,tip.x,tip.y,tip.w
    local b=w.bases[i]
    local lead=b.head
    rect(x,y,size,tip.h,ink,0,.94)
    printTile("swipe",x-10,y-7,size+20,tip.h+14,ink,.98)
    if image then image("swipe",x+size*.17,y+26,size*.66,5,.85,gold) end
    local function item(s,dy,c,n,bold)
        if not s then return end
        local font=face(n,bold)
        local length=width(s,font)
        if length>size-12 then font=face(math.max(14,math.floor(n*(size-12)/length)),2) end
        label(s,x+6,y+dy,size-12,c,font,.5)
    end
    local function action(id,s,n,yy)
        choice(id,s,x+size*n*.5,y+yy,size*.5,ivory,face(22,2))
    end
    item(C.sites[i].label,0,gold,25,2)
    if tip.review then
        local q=tip.review
        item(q.label.."   >   Manager",30,tone,23,2)
        item(q.stats,60,ivory,18)
        item(q.loss or q.cost,84,grey,18)
        item(q.note,108,grey,18)
        item("Net per cycle    "..q.net,132,ivory,18)
        choice("post","Confirm assignment",x,y+167,size,gold,face(25,2))
    else
        local role=if lead.due then "Vacant" else S.rank(w,i)
        item(if lead.due then role else name(S,lead),30,ivory,22,2)
        item(role.."  /  "..cash(a.income).."  /  Defense "..a.defense,56,grey,18)
        if not lead.due then item(lead.trait..(if lead.trust then "     Trust "..lead.trust.." / 5" else ""),78,grey,18) end
        action("gps","Set GPS",0,104)
        action("home",if i==w.hq then "Home" else "Set Home",1,104)
        if lead.originCrew then
            action("move","Move",0,141)
            action("recall",if t.confirm==lead.uid then "Confirm recall" else "Recall",1,141)
        end
    end
end
function W.draw(v,rect,dot,line,label,face,paragraph,width,image,colors,control)
    local a=v.teamWall
    if not a then return false end
    local t,w,S,C=a.t,a.w,a.S,a.C
    local M=S.crew
    local pick=t.pick[1]
    local f=a.gang
    local detail=t.detail
    local p=v.pointer or {}
    local tone=colors[C.player] or pink
    local clock=v.wallTime or 0
    local small,regular,bold,names,tag=face(18),face(21),face(24,2),face(28,2),face(41,3)
    local function stroke(x,y,len,c)
        if not image or not image("swipe",x,y,len,8,.94,c) then line(x,y+5,x+len,y,c,3) end
        dot(x-5,y+5,2,c)
    end
    local function hit(k,x,y,span,h)
        if v.hit then v.hit("cw:"..k,x,y,span,h) end
        return p.hover=="cw:"..k
    end
    local function text(s,x,y,span,c,font,align)
        if not s then return end
        if width(s,font)>span then font=if font==tag then names elseif font==regular then small else bold end
        label(s,x,y,span,c,font,align or .5)
    end
    local function choice(k,s,x,y,span,color,font,marked,height,hitHeight,hitWidth)
        local h=height or (if font==tag then 52 else 32)
        local focus=hit(k,x,y-2,hitWidth or span,hitHeight or h)
        local c=if focus then gold elseif marked then tone else color or ivory
        text(s,x,y,span,c,font or bold)
        if focus or marked then
            local len=math.min(span-12,width(s,font or bold)+8)
            stroke(x+(span-len)/2,y+h-7,len,c)
        end
    end
    if t.name then
        local d=t.name
        t.keyboard.draw(d,rect,dot,line,label,paragraph,face,nil,colors,ink,nil,white,grey,pink,tone,ivory,image)
        for row=1,6 do
            local count=if row==6 then 5 else 10
            for col=1,count do
                local x=120+1208*(col-1)/count
                local y=296+(row-1)*74+(if row==6 then 12 else 0)
                if hit("key"..row.."_"..col,x,y,1208/count,68) then stroke(x+18,y+59,1208/count-32,gold) end
            end
        end
        return true
    end
    local function pair(key,value,x,y,span)
        local split=math.clamp(span-width(value,regular)-9,span*.50,span*.68)
        text(key,x,y,split,ivory,bold,0)
        text(value,x+split+7,y+1,span-split-7,grey,regular,1)
    end
    local function note(s,y,c) if s then paragraph(s,352,y,736,c or ivory,regular,25,2,.5) end end
    local function action(k,s,col,n,y,selected)
        local step=752/n
        choice(k,s,344+step*(col-1),y,step-9,ivory,names,selected)
    end
    local z=t.budget
    choice("roster","Roster",319,14,269,pink,tag)
    local crew=C.groups[C.player]
    choice("name",crew.label,592,14,496,tone,tag)
    if crew.crest and Emblems then Emblems.preview(crew.crest,599,42,20,tone,rect,dot,line) end
    local hires=z.count..(if z.count==1 then " hire" else " hires")
    local show=a.canRecord and not t.detail and not t.order and not t.review and not t.confirm
    local guards=if t.guards>0 then "    /    "..t.guards..(if t.guards==1 then " guard" else " guards") else ""
    text(#t.land..(if #t.land==1 then " site" else " sites").."    /    "..hires.."    /    "..math.max(0,z.reserves-t.guards).." in reserve"..guards,322,79,if show then 554 else 780,grey,regular)
    if show then choice("history",if a.record then "Back" else "History",886,73,200,tone,bold) end
    -- People remain beside their destinations even during a transfer.
    local function list(new,rows,y)
        local key=if new then "recruits" else "reserves"
        choice(key,if new then "Recruits" else "Reserve",26,y,272,pink,tag)
        if #rows==0 then
            paragraph(if new then (if z.count>=M.capacity(w) then "Crew at capacity" else "Meet locals to recruit them.") else "No available crew",32,y+71,262,grey,regular,27,3,.5)
        end
        for n=1,math.min(#rows,5) do
            local q=rows[n]
            local mark=inQueue(t,q.uid)
            local lineY=y+64+(n-1)*43
            local courier=not new and S.runs and S.runs.busy(w,q.uid)
            local duty=not new and t.team.duty(S.guard,q.uid)
            local title=(if courier then "Courier   /   " elseif mark then mark.."   " else "")..name(S,q)
            local span=if new then 276 else 228
            if not mark and not courier then title=t.team.rosterName(title,span,bold,width) end
            choice((if new then "recruit" else "hire")..q.uid,title,24,lineY,span,
                if duty or courier then gold else ivory,names,mark)
            if not new then choice("person"..q.uid,if duty then (if duty=="down" then "+" else "*") else "...",255,lineY,45,tone) end
        end
        if #rows>5 then choice(key.."All","+"..(#rows-5).."    "..(if new then "Recruits" else "Reserve"),27,y+280,273,grey) end
    end
    list(true,t.offers,109)
    list(false,t.hires,450)
    choice("runs","Runs",1125,20,290,tone,tag,t.detail=="runs")
    choice("funds","Funds",1125,90,290,pink,tag)
    pair("Crew income",cash(z.gross),1132,157,275)
    pair("Wages",cash(z.wages),1132,192,275)
    pair("Net per cycle",cash(z.net),1132,227,275)
    pair("Reserves",cash(w.families[C.player].funds),1132,262,275)
    pair(if w.internalFunds then "Held earnings" else "BuckMe",cash(w.pending),1132,297,275)
    choice("style","Style",1125,357,290,pink,tag)
    for i,r in ipairs(M.options) do
        local item=r.items[w[r.key] or 1] or r.items[1]
        if i<=3 then pair(r.label,item[1],1132,420+(i-1)*36,275)
        else text(item[1],1130,534,279,grey,regular) end
    end
    choice("gear","Upgrades",1125,600,290,pink,tag)
    text(M.upgrades.quote(w,C,1).current.."   /   "..M.upgrades.quote(w,C,2).current,1126,660,286,ivory,bold)
    text(z.count.." of "..M.capacity(w).." hires",1126,697,286,grey,regular)
    if (t.detail or t.gang) and not a.record then choice("out",if t.rosterVisible then "Close" else "Roster",1126,752,282,tone,names) end
    if a.record then
        local d=a.record
        local c=colors[t.gang or C.player] or tone
        text(d.title..(if d.cars then "  /  Fleet" else "  /  History"),341,117,520,c,names,0)
        if d.vehicles then choice("fleet",if d.cars then "Sites" else "Vehicles",862,118,223,gold,bold) end
        text(d.summary,341,161,743,grey,regular,0)
        for n,r in ipairs(d.rows) do
            local y=204+72*(n-1)
            text(r.age,341,y,130,grey,regular,0)
            text(r.kind,472,y,429,c,bold,0)
            if r.count then text(r.count.." held",901,y,185,ivory,regular,1) end
            paragraph(r.text,341,y+28,745,ivory,small,20,2)
        end
        if d.at>0 then choice("later","Newer",341,505,165,ivory,bold) end
        text(d.range,510,505,390,grey,regular)
        if d.at+#d.rows<d.total then choice("earlier","Older",918,505,168,ivory,bold) end
    elseif t.rosterVisible then
        if #t.land==0 then note("Take a site to put a crew member in charge.",324)
        else chart(a,p,clock,tone,dot,line,image,label,width,face,hit,choice,rect) end
    elseif t.gang then
        local id=t.gang
        local c=colors[id]
        local row=f.selected
        text(C.groups[id].label,341,115,380,c,tag)
        text(f.stance,726,123,370,ivory,names)
        text(f.profile,346,171,750,grey,regular)
        local y=206
        for k=1,4 do
            local members=f.rows[k]
            if not members then continue end
            text(members[1].role,343,y,126,c,bold,0)
            local cols=math.min(4,#members)
            local offset=0
            if #members>cols then
                offset=math.clamp((table.find(members,row) or 1)-2,0,#members-cols)
                if offset>0 then choice("officer"..members[offset].site,"<",467,y,28,c) end
                if offset+cols<#members then choice("officer"..members[offset+cols+1].site,">",1074,y,28,c) end
            end
            for n=1,cols do
                local member=members[n+offset]
                local x=497+576*(n-.5)/cols
                if y>206 then line(784,y-16,784,y-9,c,2) line(784,y-9,x,y-9,c,2) line(x,y-9,x,y-2,c,2) end
                choice("officer"..member.site,member.name,x-284/cols,y,568/cols,ivory,bold,row==member)
            end
            y+=44
        end
        if row then
            local i,b=row.site,row.p
            local located=if row.known then C.sites[i].label elseif w.seek==b.uid then "Seeking lead" else "Location unknown"
            text(row.name.."    /    "..located,341,388,758,ivory,names)
            text(b.trait.."    Wins "..b.wins.."    Grudge "..b.grudge.."     "..a.history,342,426,756,grey,regular)
            action("seek",if row.known then (if a.rt.pin==i then "Clear pin" else "Pin site") elseif w.seek==b.uid then "Stop looking" else "Seek lead",1,3,466)
            action("gps","Set GPS",2,3,466)
            action("raid",if a.order and not a.order.message then "Send raid" else "Raid",3,3,466)
        else note("No known operations",305) end
        if a.order then
            note(a.order.message or ("Deploy to "..a.order.site.label.." for "..cash(a.order.price).."?    "..cash(a.order.funds-a.order.price).." left in reserves."),513,gold)
        else
            text("Reserves  "..f.fundsText.."     Net  "..cash(f.rate).."     Upkeep  "..cash(f.upkeep).."     "..(f.cashLabel or "").." "..(f.cashChange or ""),342,519,756,ivory,regular)
        end
    elseif detail=="runs" then
        local board=a.runs
        text(board.summary,345,123,750,tone,names)
        local hint=board.help
        for i,r in ipairs(board.rows) do
            local y=180+(i-1)*47
            local active=hit("run"..i,344,y-3,750,42)
            if active then
                hint=r.hint
                stroke(351,y+31,math.min(209,width(r.label,names)),gold)
            end
            text(r.label,351,y,222,if active then gold else ivory,names,0)
            text(r.value,580,y+2,505,if active then gold else tone,regular,1)
        end
        note(hint or board.rows[1].hint,429,ivory)
        note(board.note,491,grey)
    elseif detail=="funds" then
        local c=a.cash
        text(if c.denied then "Unavailable" elseif c.confirm then "Review transfer" else "Funds",341,125,758,if c.denied then gold else pink,tag)
        local actions=if c.archived then {"Deposit","Withdraw","Earnings","Ledger"} else {"Add to reserves","Withdraw","Earnings"}
        for k,s in ipairs(actions) do action("fund"..k,s,k,#actions,205,t.funds.at==k) end
        if c.rows then
            choice("cash",if c.personal then "Personal earnings" else "Crew reserves",339,259,308,tone,bold,true,35)
            text(c.range,662,262,422,grey,regular,1)
            for i,r in ipairs(c.rows) do
                local y=311+(i-1)*37
                text(r.age,348,y+1,98,grey,small,0)
                text(r.reason,454,y,316,ivory,regular,0)
                text(r.amount,766,y,145,if r.gain then tone else gold,regular,1)
                text(r.balance,917,y,164,ivory,regular,1)
            end
            choice("less","Newer",344,507,158,ivory,bold)
            choice("more","Older",929,507,158,ivory,bold)
            text("Change   /   Balance",519,510,390,grey,regular)
        else
        pair("Reserves",cash(c.reserves),349,257,341)
        pair("Pending",cash(c.pending),720,257,372)
        local route=if c.internal then (if c.add then "From held earnings" else "To held earnings")
            elseif c.add then "From pending BuckMe earnings" else "To your next BuckMe payout"
        if c.picking and not c.blocked then
            choice("less","−",385,302,138,ivory,names,false,42)
            text(cash(c.amounts[c.index]),530,301,272,white,names)
            choice("more","+",805,302,138,ivory,names,false,42)
            choice("max","Max",949,302,117,tone,names,c.index==#c.amounts,42)
            text(route,352,348,736,if c.confirm then gold else ivory,regular)
            text("After transfer",347,384,224,grey,bold,0)
            text(cash(c.reserves+c.delta),523,383,167,if c.add then tone else gold,names,1)
            text(cash(c.pending-c.delta),740,383,352,if c.add then gold else tone,names,1)
        else
            if c.message then
                note(c.message,303,if c.success then tone else gold)
            elseif c.review then
                paragraph(if c.internal then "Resume automatic BuckMe payouts? Pending earnings will be eligible for the next transfer to your story bank."
                    else "Hold earnings in Perpetuity? Payments stay pending. Move them to crew reserves here or resume BuckMe at any time.",
                    350,294,740,ivory,regular,25,3,.5)
            else text(if c.setting then "Next payout" else route,350,302,740,ivory,names) end
            text(c.pay,350,376,740,grey,regular)
        end
        if a.costAction then
            local title=if c.picking and not c.confirm then "Review transfer" else a.costAction
            choice("cash",title,492,427,456,tone,names,true,42)
        end
        pair("Limit",cash(c.cap),349,473,341)
        if not c.setting then pair("Available",cash(c.limit),720,473,372) end
        text("Next cycle  "..cash(z.next).."    /    Signing fees due  "..cash(z.fees),353,513,734,grey,regular)
        end
    elseif detail=="style" then
        for r,opt in ipairs(M.options) do
            local y=121+(r-1)*108
            text(opt.label,341,y,758,pink,names)
            local n=#opt.items
            for k,item in ipairs(opt.items) do
                local step=746/n
                local x=347+step*(k-1)
                local color=if r==1 then M.rgb(item[2]) else ivory
                if r==1 then dot(x+step/2,y+44,8,color)
                elseif r==2 and Emblems then Emblems.preview(item[2],x+step/2,y+46,11,tone,rect,dot,line) end
                choice("style"..r.."_"..k,item[1],x,y+60,step,color,bold,(w[opt.key] or 1)==k)
            end
        end
    elseif detail=="gear" or detail=="person" then
        local q,at=M.find(w,t.person or -1)
        if detail=="gear" then q=nil end
        if q then text(name(S,q),341,136,758,tone,tag) end
        if q and at==0 then
            local active=q.uid==t.guard
            local duty=if t.pending then "On the way" elseif t.duty=="ready" then "On duty" else "Down"
            local perk=t.team.perks[q.trait] or ""
            text((if active then duty.."     /     " else "")..q.trait.."      Trust "..q.trust.." / 5     Accuracy "..M.guardAim(q,w)..(if w.options and w.options.sbGod then "     Invincible" else "     Health "..M.guardHealth(q).."x"),341,196,758,grey,regular)
            text(perk.."     /     "..cash(z.wage).." per cycle",341,224,758,ivory,regular)
            if active then
                if t.orderRows then
                    local hint
                    for n,order in ipairs(t.orderRows) do
                        local x,y=344+(n-1)%2*376,266+math.floor((n-1)/2)*77
                        local key=if order.cmd=="dismiss" then "guard" else "order"..n
                        if order.disabled then text(order.label,x,y,367,grey,names)
                        else choice(key,order.label,x,y,367,ivory,names,order.on,32,63) end
                        text(if order.on==nil then order.note elseif order.on then "On" else "Off",x,y+33,367,if order.on then tone else grey,regular)
                        if p.hover=="cw:"..key then hint=order.hint end
                    end
                    note(hint,489,grey)
                elseif t.duty=="spent" or t.duty=="treating" then
                    note(if t.duty=="spent" then "First aid used. Protect them until they recover. Death is permanent." else "Checking for recovery. Stay close and protect your bodyguard.",299)
                else
                    action("guard",if t.pending then "Cancel call" elseif t.down then "First aid" else "Dismiss bodyguard",1,1,288)
                    if t.down then note("Down but alive. Get within 3.5 m on foot and use first aid. One attempt per call.",350) end
                end
            else
                if t.guards>=2 then text("Two bodyguards on duty",344,264,362,grey,regular)
                else action("guard","Bring as bodyguard",1,2,264) end
                action("release",if t.confirm==q.uid then "Confirm release" else "Release",2,2,264)
                for k,s in ipairs(M.styles) do
                    action("look"..k,s,(k-1)%4+1,4,310+41*math.floor((k-1)/4),(q.style or (if w.crewDress==2 then #M.styles else 1))==k)
                end
                if M.suppressorQuote then
                    local fit=M.suppressorQuote(w,q)
                    t.fitKey=fit.key
                    if fit.why then
                        text("Suppressor",344,495,273,grey,bold)
                        text(fit.why,617,498,479,grey,regular)
                    else
                        choice("suppressor",if t.confirm and t.confirm==fit.key then "Confirm" else fit.label,344,494,367,ivory,names,fit.selected,32,38,743)
                        text(fit.weapon.."   /   "..(if fit.price>0 then cash(fit.price) else "Owned"),720,500,367,grey,regular)
                    end
                end
            end
        else
            local U=M.upgrades
            local review=if type(t.confirm)=="table" then t.confirm else nil
            text("Crew upgrades",344,115,752,tone,tag)
            text(cash(w.families[C.player].funds).." in reserves     /     +"..U.power(w).." strength in remote raids",344,166,752,grey,regular)
            for k=1,3 do
                local quote=U.quote(w,C,k)
                local x=344+252*(k-1)
                text(quote.track.label,x,200,244,pink,names)
                text(quote.current,x,231,244,ivory,regular)
                for j=1,#quote.track do
                    local dx=x+122+38*(j-(#quote.track+1)/2)
                    line(dx-14,265,dx+14,264,if j<=quote.level then tone else grey,if j<=quote.level then 5 else 1.5)
                end
                local item=quote.item or quote.track[quote.level]
                local focus=quote.item and hit("upgrade"..k,x,277,244,89)
                local accent=if focus or review and review.n==k then gold elseif quote.item then tone else grey
                local benefit=if k==1 then ({"AZ1200","VF5","Duke 556"})[item.arm-1].." / "..item.protection.."% armor"
                    elseif k==2 then "Minimum accuracy "..item.accuracy
                    else if quote.item then "+"..(item.slots-U.capacity(w)).." permanent places" else "Full roster capacity"
                text(if quote.item then item.name else "Mastered",x,279,244,accent,names)
                text(benefit,x,311,244,ivory,small)
                if quote.item then text(cash(item.price),x,336,244,accent,bold) end
                if focus or review and review.n==k then stroke(x+71,360,102,accent) end
            end
            if review then
                text(cash(review.balance-review.item.price).." left in reserves",345,385,333,grey,regular)
                choice("buy","Buy "..review.item.name.."   "..cash(review.item.price),686,380,406,gold,names,true,38)
            else
                text("Permanent for your crew. New gear takes effect on deployment.",345,385,750,grey,regular)
            end
            text("Bodyguard kits   /   "..hires,344,423,752,pink,bold)
        end
        if not (q and t.duty) then
            local y,priceY=if q then 408 else 462,if q then 448 else 501
            for k,item in ipairs(M.arms) do
                if M.upgrades.included(w,k) then
                    text(item.label,344+(k-1)*188,y,179,grey,names)
                    text("Included",344+(k-1)*188,priceY,179,tone,regular)
                    continue
                end
                local cost=if q then M.cost(q,k) else M.kitQuote(w,k).price
                local issued=k==1 and w.crewGear and w.crewGear>0
                action("arm"..k,if issued then "Crew issue" else item.label,k,4,y,q and (q.arm or 1)==k)
                text(if issued then M.upgrades.issued(w,M).label else cash(cost),344+(k-1)*188,priceY,179,grey,regular)
            end
        end
    elseif detail=="recruits" or detail=="reserves" then
        local new=detail=="recruits"
        local rows=if new then t.offers else t.hires
        local offset=math.clamp(if new then t.recruitAt else t.reserveAt,1,math.max(1,#rows-7))
        if offset>1 then choice("prev","^",343,116,754,ivory,names) end
        for n=offset,math.min(offset+7,#rows) do
            local q=rows[n]
            local y=155+(n-offset)*44
            local mark=inQueue(t,q.uid)
            local caption=if mark then mark.."  "..name(S,q) else t.team.rosterName(name(S,q),310,bold,width)
            choice((if new then "row_recruit" else "row_hire")..q.uid,caption,343,y,310,ivory,names,mark)
            text(q.trait,659,y,156,grey,regular)
            if new then text(if q.originCrew=="Civilian" then "Local" else C.groups[q.originCrew].label,819,y,264,colors[q.originCrew] or grey,regular)
            else
                local duty=t.team.duty(S.guard,q.uid)
                choice("row_person"..q.uid,if duty=="down" then "First aid" elseif duty=="ready" then "Orders" else "Manage",827,y,218,if duty then gold else tone)
            end
        end
        if offset+7<#rows then choice("next","v",343,509,754,ivory,names) end
        if #rows==0 then note(if new then "No recruits yet" else "No available crew",291) end
    end
    if t.review and not t.rosterVisible then
        local q=t.review
        text(q.label.."   >   "..(if q.site>0 then "Manager" else "Reserve"),345,309,750,tone,names)
        note(q.stats,350)
        note(q.loss or q.cost,383,grey)
        note(q.note,415,grey)
        text("Net per cycle    "..q.net,345,450,750,ivory,regular)
        action("post",if q.site>0 then "Confirm assignment" else "Confirm hire",1,1,501)
    end
    if t.msg or a.warning then note(t.msg or a.warning,552,gold)
    elseif t.confirm and a.own then note("Recall "..name(S,w.bases[a.own].head).." to reserve?",555,gold)
    elseif a.block and not pick then note(a.block,555,grey)
    elseif pick then
        text(#t.pick.." selected    /    Next  "..pick.label,342,554,422,gold,bold)
        if not pick.from then choice("reserve","Hire to reserve",774,554,197,tone) end
        choice("clear","Clear",974,554,118,ivory)
    else
        text(f.members.." members    "..f.supply.." supplies     Pressure "..f.pressure.."/10     "..f.wins.." wins     "..f.loss.." losses",342,557,756,grey,regular)
    end
    for n,id in ipairs(C.rivals) do
        local x=340+255*((n-1)%3)
        local y=616+math.floor((n-1)/3)*55
        choice("gang"..id,C.groups[id].label,x,y,249,colors[id],names,t.gang==id)
    end
    if control then
        local keys=v.buttons
        control(55,843,347,if keys then keys.back else "Backspace",v.back,pink,0)
        control(516,843,403,if keys then "R Stick" else "Wheel",if a.cash and a.cash.rows then "Scroll" else "Zoom",tone,.5)
        control(991,843,385,if keys then keys.accept else "Enter","Select",pink,1)
    end
    return true
end
return W
