-- Move posted earnings between two ledgers in the same campaign save.
-- The normal BuckMe settlement is the only path to the story bank.
local M={}
local presets={25,50,100,250,500,1000,2500,5000,10000,15000,20000,25000,50000,100000,250000,500000}
local function money(n)
    local digits=tostring(math.abs(n)):reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,","")
    return (if n<0 then "-$" else "$")..digits
end
local function limits(w,S,C,rt)
    local f=w.families[C.player]
    if rt.noSave or rt.blocked then return 0,0,"Transfers paused until the campaign can save." end
    if w.transfer or rt.awaiting then return 0,0,"Wait for the current BuckMe payment to clear." end
    local available=w.pending
    for _,c in ipairs(w.johnCredits or {}) do available-=c.amount end
    return math.max(0,math.floor(math.min(available,S.bank.cap-f.funds))),math.floor(f.funds)
end
local function quote(w,S,C,rt,add)
    local incoming,outgoing,why=limits(w,S,C,rt)
    if why then return 0,why end
    if add then
        if outgoing>=S.bank.cap then return 0,"Crew reserves are full." end
        if incoming<1 then
            if w.pending>0 and w.johnCredits and w.johnCredits[1] then return 0,"These earnings are earmarked for BuckMe. Check again after payday." end
            return 0,"Earn money from an operation before adding funds."
        end
        return incoming
    end
    if outgoing<1 then return 0,"There is no money in crew reserves." end
    return outgoing
end
function M.back(t)
    if t.statement then t.statement=nil return true end
    if t.payoutReview then t.payoutReview=nil return true end
    local q=t.funds
    if not q then return false end
    if q.confirm then q.confirm=nil else t.funds=nil end
    return true
end
local function receipt(t,w,msg,ok,blocked)
    t.funds=nil
    t.cashReceipt={text=msg,ok=ok,blocked=blocked,untilTime=(t.wallTime or w.t)+7}
end
function M.input(t,w,S,C,rt,dy,enter,save)
    if not enter and dy==0 then return end
    local archived=Extended and Extended.archive and Extended.archive.enabled(w)
    if t.statement and archived then
        local a=t.statement
        if enter then a.personal=not a.personal a.first=0
        else a.first=math.clamp(a.first+dy,0,a.last or 0) end
        return
    end
    t.cashReceipt=nil
    local q=t.funds
    if not q then
        if dy<0 and t.at==1 then t.cursor=5 return end
        if dy~=0 then t.payoutReview=nil end
        t.at=math.clamp(t.at+dy,1,if archived then 4 else 3)
        if not enter then return end
        if t.at==4 then
            t.statement={personal=false,first=0}
            return
        end
        if t.at==3 then
            local _,_,why=limits(w,S,C,rt)
            if why then t.payoutReview=nil receipt(t,w,why,false,true) return end
            if not t.payoutReview then t.payoutReview=true return end
            t.payoutReview=nil
            local old=w.internalFunds
            w.internalFunds=if old then nil else true
            if not save(true) then
                w.internalFunds=old
                receipt(t,w,"Could not save. Payouts unchanged.",false)
            else
                receipt(t,w,if old then "BuckMe payouts resumed." else "Earnings stay in Perpetuity.",true)
            end
            return
        end
        local add=t.at==1
        local limit,why=quote(w,S,C,rt,add)
        if why then receipt(t,w,why,false,true) return end
        local amounts={}
        for _,n in ipairs(presets) do
            if n>=limit then break end
            table.insert(amounts,n)
        end
        table.insert(amounts,limit)
        t.funds={add=add,amounts=amounts,index=math.min(3,#amounts)}
        return
    end
    if dy~=0 then
        q.confirm=nil
        q.index=math.clamp(q.index+dy,1,#q.amounts)
        return
    end
    local amount=q.amounts[q.index]
    local limit,why=quote(w,S,C,rt,q.add)
    if why or not amount or amount<=0 or amount>limit or amount%1~=0 or (t.at==1)~=q.add then
        receipt(t,w,why or "The balance changed. Choose a new amount.",false)
        return
    end
    local f=w.families[C.player]
    if not q.confirm then
        q.confirm={amount=amount,balance=f.funds,pending=w.pending}
        return
    end
    -- A payday, payroll or raid can change either balance while this menu is open.
    local approved=q.confirm
    if approved.amount~=amount or approved.balance~=f.funds or approved.pending~=w.pending then
        receipt(t,w,"The balance changed. Review the new totals.",false)
        return
    end
    local delta=if q.add then amount else -amount
    local change,reason=f.change,f.reason
    S.bank.post(f,delta,if q.add then "Added from BuckMe" else "Moved to BuckMe",true)
    w.pending-=delta
    local ok,saved=pcall(function() return f.funds-approved.balance==delta and save(true) end)
    if not ok or not saved then
        w.pending=approved.pending
        f.funds,f.change,f.reason=approved.balance,change,reason
        receipt(t,w,"Could not save. No money moved.",false)
        return
    end
    receipt(t,w,money(amount)..(if q.add then " added to crew reserves." elseif w.internalFunds then " added to held earnings." else " added to your next BuckMe payout."),true)
end

function M.view(v,t,w,S,C,rt)
    local a=v.team
    local pick=t.preview or t
    local q=pick.funds
    local f=w.families[C.player]
    local incoming,outgoing,block=limits(w,S,C,rt)
    local setting=pick.at==3 and not q
    local add=pick.at==1
    if q then add=q.add end
    local limit,why=quote(w,S,C,rt,add)
    if setting then why=block end
    local amount=q and q.amounts[q.index]
    local msg=pick.cashReceipt
    -- A late bank reply can unlock transfers while the wall is still open.
    -- Clear its warning as soon as the corresponding lock is gone.
    if msg and ((pick.wallTime or w.t)>=msg.untilTime or (msg.blocked and why~=msg.text)) then msg=nil end
    if amount and amount>limit and not why then why="The balance changed. Choose a smaller amount." end
    local cash={
        incoming=incoming,outgoing=outgoing,cap=S.bank.cap,pending=w.pending,reserves=f.funds,
        reason=f.reason,change=f.change,pay=if w.internalFunds then "Held in Perpetuity" elseif rt.noClock then "Waiting for clock" else S.payTime(w),
        internal=w.internalFunds,setting=setting,review=pick.payoutReview,
        add=add,picking=q~=nil,confirm=q and q.confirm~=nil,amounts=q and q.amounts,index=q and q.index,
        delta=if amount and not why then (if add then amount else -amount) else 0,
        message=if msg then msg.text else why,success=msg and msg.ok,limit=limit,
        blocked=why~=nil,denied=msg and not msg.ok
    }
    a.cash=cash
    cash.archived=Extended and Extended.archive and Extended.archive.enabled(w)
    if cash.archived and pick.at==4 and not q then
        local h=pick.statement or {personal=false,first=0}
        local entries,n,first=Extended.archive.funds(w,h.personal,h.first,5)
        h.last=math.max(0,n-5) h.first=first
        cash.rows={}
        for i,row in ipairs(entries) do
            cash.rows[i]={reason=row.label,gain=row.delta>=0,amount=(if row.delta>0 then "+" else "")..money(row.delta),
                balance=money(row.balance),age=S.city.age(w.world-row.at)}
        end
        cash.personal,cash.selected=h.personal,pick.statement~=nil
        cash.range=if n==0 then "No transactions yet" else (first+1).."–"..(first+#entries).." of "..n
        if not t.cursor and not v.tabs then
            v.primary=if not cash.selected then "Read ledger" elseif cash.personal then "Reserves" else "Earnings"
            if cash.selected then v.back="Funds" end
        end
        return
    end
    if t.cursor or v.tabs then return end
    if setting then
        v.primary=if why then nil elseif cash.review then "Confirm" elseif cash.internal then "Resume BuckMe" else "Hold earnings"
        if cash.review then v.back="Cancel" end
        return
    end
    if q then v.back=if q.confirm then "Amount" else "Cancel" end
    v.primary=if why then nil elseif cash.confirm then "Confirm" elseif q then "Review" else "Choose amount"
end

local amber={1,.77,.32}
function M.draw(a,rect,dot,line,label,paragraph,face,heading,colors,night,rule,white,muted,pink,mint,lilac,rail,listRow,width,atTabs,image)
    local c=a.cash
    local small,base,bold=face(20),face(23),face(29,2)
    local pen,brush,large=face(24,3),face(31,3),face(44,3)
    local function tag(s,x,y,w,color,f,align)
        if width(s,f)>w then f=brush end
        if width(s,f)>w then f=bold end
        label(s,x,y,w,color,f,align)
    end
    local source=if c.internal then "Held earnings" else "Pending BuckMe"
    local title=if c.setting then "Earnings" elseif c.add then "Add to reserves" else "Withdraw"
    local picking=c.picking
    local index=if picking then c.index elseif c.setting then 3 elseif c.add then 1 else 2
    local function option(i)
        if picking then return if c.amounts[i] then money(c.amounts[i]) else nil end
        return if i==1 then "Add to reserves" elseif i==2 then "Withdraw" elseif i==3 then "Earnings" else nil
    end
    local selection=option(index)
    if picking then
        tag(if c.confirm then "Review transfer" else title,56,136,592,lilac,pen,.5)
    end
    if not c.confirm and not c.review then
        local before,after=option(index-1),option(index+1)
        if before then tag(before,151,245,484,muted,pen,.5) end
        if after then tag(after,81,588,484,muted,pen,.5) end
    end
    local color=if c.confirm or c.review then mint else pink
    tag(selection,58,369,586,color,large,.5)
    local span=math.clamp(width(selection,large),130,485)
    if image then image("swipe",355-span*.5,426,span,11,.93,color) end
    dot(341-span*.5,435,4,color)
    dot(333-span*.5,430,2.5,color)
    if picking then
        if not c.confirm then
            local detail=if c.limit==c.amounts[index] then "Max" else index.." / "..#c.amounts
            label(detail,86,462,531,lilac,base,.5)
        end
    elseif c.setting then
        label(if c.internal then "Hold in Perpetuity" else "Automatic BuckMe payouts",58,467,585,white,base,.5)
    else
        label("Available    "..money(if c.add then c.incoming else c.outgoing),58,467,585,white,base,.5)
    end

    local function balance(y,key,now,change)
        local value=now+change
        label(key,742,y,644,lilac,base)
        if picking then
            label(money(now),742,y+40,220,muted,bold)
            label((if change>0 then "+" else "")..money(change),963,y+40,172,if change<0 then amber else mint,bold,.5)
            label(money(value),1139,y+37,250,white,face(32,true),1)
        else
            tag(money(value),742,y+32,644,white,brush)
        end
    end
    if picking then
        label("Now",742,147,208,muted,small)
        label("Change",963,147,172,muted,small,.5)
        label("After transfer",1139,147,250,muted,small,1)
    else
        label("Limit "..money(c.cap),1006,221,382,muted,small,1)
    end
    balance(220,"Crew reserves",c.reserves,c.delta)
    balance(347,source,c.pending,-c.delta)
    label("Next payout",742,492,206,lilac,base)
    label(c.pay,954,487,434,white,bold,1)
    if c.message then
        paragraph(c.message,742,594,644,if c.success then mint else amber,bold,32,4)
    elseif c.setting then
        local msg=if c.internal then "Resume automatic BuckMe payouts? Pending earnings will be eligible for the next transfer to your story bank."
            else "Hold earnings in Perpetuity? Payments stay pending. Move them to crew reserves here or resume BuckMe at any time."
        paragraph(msg,742,594,642,if c.review then white else lilac,base,29,5)
    elseif c.confirm then
        paragraph((if c.add then "Move " else "Withdraw ")..money(math.abs(c.delta))..
            (if c.add then " from pending earnings to crew reserves?" elseif c.internal then " from crew reserves to held earnings?" else " from crew reserves for your next BuckMe payout?"),
            742,593,641,white,bold,33,4)
    elseif not picking and c.reason and c.change then
        label("Last reserve transaction",742,591,644,muted,small)
        label(c.reason,742,627,411,white,bold)
        label((if c.change>0 then "+" else "")..money(c.change),1156,627,231,if c.change>0 then mint else amber,bold,1)
    else
        local msg=if c.internal then (if c.add then "From held earnings" else "To held earnings")
            elseif c.add then "From pending BuckMe earnings" else "To your next BuckMe payout"
        label(msg,742,596,645,lilac,base)
    end
end
return M
