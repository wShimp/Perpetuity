-- Personal spending is separate from BuckMe, signing fees and family cash.
-- Only observed events create a record. Menus never seed or advance a wallet.
local A=Archive or require("./archive")
local P={}
local day=86400
local reasons={
    aid="You treated their wounds",rescue="You saved them from an execution",
    escape="You helped them leave their gang",shakedown="You stopped a shakedown"
}
function P.reason(why)
    return if why=="aid" or not reasons[why] then "You got them back on their feet" else reasons[why]
end
local function get(w,id)
    if not id or not A.enabled(w) then return end
    local row=A.page(w,"pocket",id,0,1)[1]
    if row and type(row.cash)=="number" then return row end
end
local function copy(w,id)
    local old=get(w,id)
    return if old then table.clone(old) else {cash=12+id*17%37}
end
local function save(w,id,row,line)
    row.at=math.floor(w.world)
    row.text=line
    return A.append(w,"pocket",id,row)
end
function P.summary(w,id)
    local r=get(w,id)
    if not r or r.dead then return end
    local state=if r.cash<10 then "Short on cash" elseif r.cash>=30 then "Money set aside" else "Getting by"
    if r.due then return state.." / Remembers your help" end
    if r.repaid then return state.." / Favor returned" end
    return state
end
-- Maintain only a rotating list of outstanding IDs in the campaign.
-- Full receipts, including cancellations, live with the individual.
local function remove(w,id)
    local d=w.life
    local list=d and d.favors
    local n=list and table.find(list,id)
    if n then
        table.remove(list,n)
        if #list==0 then d.favors=nil d.tryFavor=nil d.cursorFavor=nil d.cursorTip=nil end
    end
end
function P.cancel(w,id,dead,hurt)
    if not A.enabled(w) or not id then return end
    if not hurt and not (type(w.life)=="table" and w.life.favors and table.find(w.life.favors,id)) then return end
    local r=copy(w,id)
    if r.dead or (not r.due and (not hurt or r.hurt)) then return end
    -- A player-inflicted wound followed by first aid cannot earn a reward.
    if hurt then r.hurt=true r.cash=math.max(0,r.cash-18) end
    r.dead=dead or nil
    r.closed=true r.due=nil
    if save(w,id,r,if hurt then "Recovery expenses" elseif dead then "Died before returning a favor" else "Fell out with you") then
        remove(w,id)
    end
end
-- Check the actual source at knockdown, before a successful revival can
-- clear the native's evidence. Unattributed damage is not player harm.
function P.guardDown(w,id,h,me,car,call)
    if not A.enabled(w) then return end
    local source=call("ENTITY::GET_LAST_ENTITY_TO_DAMAGE_ENTITY","h->h",h)
    if source and source~=0 and source~=string.rep("\0",16) and (source==me or source==car) then
        P.cancel(w,id,false,true)
    end
end
function P.shakedown(w,p)
    if not A.enabled(w) or not p or not p.uid then return end
    local r=copy(w,p.uid)
    if r.cash<20 then
        save(w,p.uid,r,"Short on money, risked running from a collector")
        return true
    end
    r.cash=0
    save(w,p.uid,r,"Lost their spending money to a shakedown")
    return false
end
function P.help(w,p,why,owner,site)
    if not A.enabled(w) or not p or not p.uid or p.fallen or (p.grudge or 0)>0 then return end
    local r=copy(w,p.uid)
    if r.closed or r.due or r.dead then return end
    why=why or "aid"
    -- Medical costs and leaving a job draw on savings. Preventing extortion
    -- leaves the person's existing cash intact.
    local bill=if why=="aid" then 18 elseif why=="escape" then 24 else 0
    r.cash=math.max(0,r.cash-bill)
    r.due=math.ceil(w.world)+day*2
    r.cause=reasons[why] or reasons.aid
    r.name=p.name r.owner=owner r.site=site
    if not save(w,p.uid,r,r.cause) then return end
    if type(w.life)~="table" then w.life={} end
    local d=w.life
    d.favors=d.favors or {}
    table.insert(d.favors,p.uid)
    d.tryFavor=d.tryFavor or r.due
end
-- Eligibility is still decided by Crew. An offer of steady work matters
-- more to someone you actually helped while money was tight.
function P.eager(w,id)
    -- Crew can preview an entire recruiting list in one pass. Avoid a
    -- database lookup for every stranger when only a few owe favors.
    local list=type(w.life)=="table" and w.life.favors
    if not list or not table.find(list,id) then return false end
    local r=get(w,id)
    return r and r.due and r.cash<10
end
-- Take a share only of wages already withheld, including partial cycles.
-- Small savings ceiling models disposable cash, not total lifetime income.
function P.payroll(w,list,withheld)
    if withheld<=0 or not A.enabled(w) then return end
    local hires=list(w)
    if #hires==0 then return end
    local share=withheld/#hires
    for _,hire in ipairs(hires) do
        local id=hire.person.uid
        local r=copy(w,id)
        if r.dead or r.cash>=60 then continue end
        local before=r.cash
        r.cash=math.min(60,before+share)
        if save(w,id,r,"Crew wages") and before<10 and r.cash>=10 then
            A.contact(w,id,"Your payroll got them through a rough patch",{})
        end
    end
end
local function ready(w,S,id)
    if (w.job and w.job.uid==id) or (w.event and (w.event.person==id or w.event.friend==id))
        or (S.hostile and S.hostile(id)) then return end
    if S.guard and S.guard.active(id)==id then
        if S.guard.condition(id) then return end
    elseif S.stillHere and S.stillHere(id) then return end
    local r=get(w,id)
    if r and r.due and w.world>=r.due and not r.dead and not r.closed then return r end
end
local function paid(w,id,r,line,expense)
    local nextRow=table.clone(r)
    nextRow.due=nil nextRow.closed=true nextRow.repaid=true
    nextRow.cash-=expense or 0
    if not save(w,id,nextRow,line) then return false end
    remove(w,id)
    w.life.lastFavor=w.world
    if w.life.favors then w.life.tryFavor=w.world+day end
    A.contact(w,id,r.cause..". "..line,{})
    return true
end
local function queue(w,S)
    local d=w.life
    if type(d)~="table" or not d.favors or #d.favors==0 or not A.enabled(w)
        or (d.lastFavor and w.world-d.lastFavor<day)
        or not S.enabled(w,"sites") then return end
    return d.favors
end
-- Only a real impending raid can be warned about. The caller owns its ETA,
-- alert and launch, exactly as for an existing ally's tip.
function P.warning(w,C,S,attacker,defender,i)
    local list=queue(w,S)
    if not list or defender~=C.player or not S.enabled(w,"raids") then return end
    for _=1,math.min(4,#list) do
        local n=1+(w.life.cursorTip or 0)%#list
        w.life.cursorTip=n
        local id=list[n]
        local r=ready(w,S,id)
        if r and (not r.owner or r.owner==attacker) and paid(w,id,r,"Warned you about the raid on "..C.sites[i].label) then
            return r.name
        end
    end
end
local function tip(w,C,S,id,r)
    -- Unlike direct questioning, a volunteered tip must never reveal a
    -- hidden site. Check each familiar post, even if the most lucrative
    -- one is still hidden. Locals know their block after a change of hands.
    -- A treated personal guard can scout any place you've already seen.
    local i
    for k,b in ipairs(w.bases) do
        if (r.owner and b.owner~=r.owner and k~=r.site) or b.owner==C.player or b.owner=="Vacant"
            or b.tasks or b.vacantUntil or b.head.fallen or b.head.due or b.head.uid==id
            or (w.job and w.job.site==k) or (w.plan and w.plan.site==k)
            or not S.mapKnown(w,k) or S.located(w,k) then continue end
        if b.head.uid==w.seek then i=k break end
        if not i or k==r.site then i=k end
    end
    if not i then return end
    local b=w.bases[i]
    local line="Identified "..b.head.name.." at "..C.sites[i].label
    if paid(w,id,r,line) then
        b.tipUid=b.head.uid
        if w.seek==b.tipUid then w.seek=nil end
        S.say(w,r.name,r.cause..". "..b.head.name.." runs "..C.sites[i].label..".")
        return true
    end
end
function P.tick(w,C,S)
    local list=queue(w,S)
    if not list or w.world<(w.life.tryFavor or 0) or w.war or w.claim or w.event then return end
    local d=w.life
    d.tryFavor=w.world+10800
    local team=w.families[C.player]
    local supplies=false
    if team.supply<=94 and S.enabled(w,"income") then
        for _,b in ipairs(w.bases) do
            if b.owner==C.player and not b.tasks and not b.vacantUntil then supplies=true break end
        end
    end
    for _=1,math.min(4,#list) do
        local n=1+(d.cursorFavor or 0)%#list
        d.cursorFavor=n
        local id=list[n]
        local r=ready(w,S,id)
        if not r then continue end
        if supplies and r.cash>=30 and paid(w,id,r,"Bought six supplies for your crew",18) then
            team.supply+=6
            S.say(w,r.name,r.cause..". They brought your crew 6 supplies.")
            return
        end
        if tip(w,C,S,id,r) then return end
    end
end
return P
