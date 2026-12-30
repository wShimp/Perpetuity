-- A player order uses the normal simulated and in-person raid paths. Only
-- the location, timing and the choice to commit reserves are player-directed.
local M={}
local window=360
local function dollars(n)
    local m=tostring(math.abs(n)):reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,","")
    return (if n<0 then "-$" else "$")..m
end
function M.quote(w,S,C,i)
    local b=w.bases[i]
    if not b or not C.sites[i] or C.sites[i].retired or b.owner==C.player or b.owner=="Vacant" then return end
    return {i=i,owner=b.owner,uid=b.head.uid,price=S.bank.raidCost(w.families[C.player])}
end
local function blocked(q,w,S,C,rt)
    local site=C.sites[q.i]
    local b=w.bases[q.i]
    local f=w.families[C.player]
    if not site or site.retired or not b or b.owner~=q.owner or b.head.uid~=q.uid or b.owner=="Vacant" or b.owner==C.player then
        return "The site changed hands or leadership. Select a site again."
    end
    if not S.enabled(w,"wars") then return "Enable Gang wars in Options > Gameplay to order a raid." end
    if rt.noSave or rt.blocked then return "Crew funds are locked until your campaign can save." end
    if w.war or w.plan then return "A turf war is underway or planned. Wait for it to end." end
    if w.claim then return "Finish your current takeover first." end
    if b.head.due or b.tasks or b.vacantUntil then return "Wait for this operation to reopen." end
    if w.job and w.job.site==q.i then return "This operation is tied to a contract. Finish or pass it first." end
    if w.event and w.event.site==q.i then return "Finish the encounter at this site first." end
    local source=false
    for k,own in ipairs(w.bases) do
        if own.owner==C.player and not C.sites[k].retired and not own.head.due and not own.tasks and not own.vacantUntil then
            source=true break
        end
    end
    if not source then return "Take an operation before sending a raid." end
    if f.funds<q.price then return "Short by "..dollars(q.price-f.funds)..". Add money in Crew > Funds." end
    if q.price~=S.bank.raidCost(f) then return "The deployment cost changed. Reopen the order to review it." end
end
function M.view(v,q,w,S,C,rt,dist)
    local b=blocked(q,w,S,C,rt)
    local funds=w.families[C.player].funds
    v.order={site=C.sites[q.i],distance=dist(q.i),owner=q.owner,label=C.groups[q.owner].label,
        funds=funds,price=q.price,message=b or q.error,extra=S.tactics.alert(w,q.owner)}
    v.back="Cancel"
    if not b then v.primary="Send raid" end
end
function M.commit(ui,w,S,C,rt,save)
    local q=ui.raidOrder
    if not q or blocked(q,w,S,C,rt) then return false end
    local f=w.families[C.player]
    local funds,change,reason=f.funds,f.change,f.reason
    w.war={site=q.i,uid=q.uid,attacker=C.player,ends=w.t+window,defeated=0,lost=0}
    S.tactics.fortify(w,w.war)
    S.bank.launch(w)
    -- Persist the launch and charge together before the next world tick.
    if funds-f.funds~=q.price or not save() then
        w.war=nil
        f.funds,f.change,f.reason=funds,change,reason
        q.error="Could not save this raid. Your balance is unchanged."
        return false
    end
    ui.raidOrder=nil ui.siteAction=nil ui.routeWarning=nil
    S.say(w,"Raid underway",C.groups[C.player].label.." moving on "..C.sites[q.i].label..".",q.i,nil,"War")
    if w.war.extra then
        S.say(w,"Reinforced",C.groups[q.owner].label.." called in reinforcements after losing ground.",q.i)
    end
    return true
end
function M.draw(q,rect,line,dot,label,paragraph,face,fit,colors,locator,ink,white,muted,body,rule,mint,gold,red)
    local accent=colors[q.owner] or gold
    local project=locator(43,146,593,607,1.46)
    local x,y=project(q.site)
    dot(x,y,20,ink) dot(x,y,18,white) dot(x,y,14,ink) dot(x,y,10,accent)
    local function row(y,title,value,color)
        label(title,731,y,307,muted,face(22))
        label(value,1040,y-3,346,color,face(26,true),1)
    end
    label("Order raid",731,150,380,body,face(23,true))
    label(q.distance,1170,150,216,muted,face(22),1)
    fit(q.site.label,730,193,660,white,39)
    dot(740,270,7,accent)
    label(q.label,759,255,620,accent,face(24,true))
    row(353,"Crew reserves",dollars(q.funds),white)
    row(412,"Deployment",dollars(-q.price),gold)
    row(505,"After deployment",dollars(q.funds-q.price),if q.funds<q.price then red else mint)
    if q.extra and q.extra>0 then row(547,"Extra guard posts","+"..q.extra,gold) end
    if q.message then
        paragraph(q.message,731,597,651,gold,face(24),32,4)
    else
        paragraph("Your crew attacks immediately. Join them within six minutes or let them fight on their own.",731,592,650,body,face(23),32,3)
        paragraph("The deployment cost applies even if the raid fails.",731,708,650,muted,face(20),26,2)
    end
end
return M
