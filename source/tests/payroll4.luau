-- Luau CLI, no VISE host, game save, timer or bank required.
local C=require("../src/catalog")
local cfg=table.clone(require("../src/config"))
cfg.wars=false
cfg.encounters=false
cfg.firstText=1e9
local S=require("../src/sim")(C,cfg)
local M=S.crew
local Mail=require("../src/mail")
local cycle=cfg.payEvery
assert(cycle==600 and M.limit==12 and C.sites[1].rate==95 and C.sites[2].rate==75 and C.sites[3].rate==110)

local function step(w,seconds,calendar)
    S.update(w,seconds,0,0,calendar)
    assert(S.valid(w))
end
local function own(w,i)
    assert(S.change(w,i,C.player,w.bases[i].head.uid,"Dispute"))
end
local function person(w)
    local p=S.identity(w,"Civilian")
    return {uid=p.uid,name=p.name,owner="Civilian",status="Met",role="Local"}
end
local function hire(w)
    local r=person(w)
    local was=w.signingFees or 0
    assert(M.hire(w,r))
    assert(not M.hire(w,r) and w.signingFees==was+50)
    return assert(M.find(w,r.uid))
end
local function copy(row)
    if type(row)~="table" then return row end
    local out={}
    for k,v in pairs(row) do out[k]=copy(v) end
    return out
end
local function reload(w,packed)
    local out=copy(Mail.storage(w))
    if packed then assert(out.memory18,"fixture must exercise packed roster storage") end
    Mail.restore(out)
    Mail.init(out)
    assert(S.valid(out))
    for _,k in ipairs({"pending","banked","wagePeriod","wageLeft","signingFees"}) do
        assert(out[k]==w[k],"round-trip changed "..k)
    end
    assert(M.budget(out).count==M.budget(w).count)
    return out
end
local function legacy(count)
    local w=S.new(77)
    w.crew={}
    for _=1,count do
        local p=S.identity(w,"Crew")
        p.originCrew="Civilian" p.trust=1 p.trait="Bold"
        table.insert(w.crew,p)
    end
    assert(not w.wagePeriod and not w.wageLeft and not w.signingFees)
    return w
end

do
    local w=S.new(30)
    local r=person(w)
    local balance=900
    w.pending=balance
    for _=1,4 do
        local b=M.budget(w,true)
        assert(M.offer(w,r) and b.count==1 and b.wages==8 and b.fees==50 and b.next==0)
        assert(not w.signingFees and not w.crew and w.pending==balance)
    end
    local a,b=hire(w),hire(w)
    assert(M.release(w,b.uid))
    step(w,3*cycle)
    assert(not w.wageLeft and not w.wagePeriod and w.pending==balance and w.signingFees==100)
    own(w,1)
    a.trait="Bold"
    assert(M.assign(w,a.uid,1))
    local plan=M.budget(w)
    assert(plan.gross==100 and plan.wages==8 and plan.net==92 and plan.next==0 and plan.reserves==0)
    step(w,cycle)
    assert(w.signingFees==8 and w.pending==balance and w.banked==0)
    w=reload(w)
    assert(M.recall(w,1) and M.release(w,a.uid))
    assert(M.budget(w).count==0 and M.budget(w).fees==8)
    step(w,cycle)
    assert(w.pending==balance+95-8 and not w.signingFees)
    print("PASS one signing charge per hire, no debt for idle wages, no release refund or contract deduction")
end

do
    local w=S.new(31)
    own(w,1) hire(w) hire(w)
    step(w,150) own(w,2)
    step(w,150) own(w,3)
    local plan=M.budget(w)
    assert(plan.gross==280 and plan.wages==16 and plan.next==164)
    step(w,300)
    assert(w.pending==0 and w.signingFees==21 and w.wagePeriod==1 and not w.wageLeft)
    w=reload(w)
    step(w,150)
    assert(w.pending==54 and not w.signingFees)
    step(w,150)
    assert(w.pending==plan.next and w.wagePeriod==1)
    step(w,3*cycle)
    assert(w.pending==plan.next+3*plan.net and w.wagePeriod==4)
    step(w,0)
    assert(w.pending==956 and not w.wageLeft and not w.signingFees)
    print("PASS staggered receipts share one payroll, carry fees and settle three elapsed cycles once")
end

do
    local w=legacy(12)
    own(w,2)
    assert(not M.hire(w,person(w)) and not w.signingFees)
    step(w,cycle)
    assert(w.wageLeft==21 and w.pending==0)
    w=reload(w)
    for _=1,4 do assert(M.release(w,w.crew[1].uid)) end
    assert(M.budget(w).wages==64)
    step(w,cycle)
    assert(w.pending==11 and not w.wageLeft and not w.signingFees)
    for _,k in ipairs({"signingFees","wagePeriod","wageLeft"}) do
        for _,v in ipairs({-1,0.5,"bad"}) do
            local invalid=table.clone(w)
            invalid[k]=v
            assert(not S.valid(invalid),"invalid "..k.." accepted")
        end
    end
    print("PASS unfunded wages expire, releases reduce future payroll, malformed money fields rejected")
end

do
    local w=legacy(2)
    own(w,1)
    local id=w.crew[1].uid
    assert(M.assign(w,id,1))
    -- Force the large-campaign branch with ordinary synthetic contacts.
    for i,b in ipairs(w.bases) do
        if not C.sites[i].retired then
            for _=1,3 do S.contact(w,i,S.identity(w,b.owner)) end
        end
    end
    w.pending=777 w.banked=222
    step(w,0,9*3600-1)
    step(w,1,9*3600)
    local req=assert(S.requestPayment(w,function() return true end,{before=1000,limit=500}))
    assert(req.amount==500 and S.paymentResult(w,{id=req.id,status="uncertain"})=="sent")
    w=reload(w,true)
    assert(not w.transfer and w.pending==277 and w.banked==722)
    assert(not w.signingFees and M.budget(w).wages==16 and select(2,M.find(w,id))==1)
    hire(w)
    assert(w.signingFees==50)
    step(w,cycle-1)
    assert(w.pending==277+100-24-50 and w.banked==722 and not w.signingFees)
    assert(not S.requestPayment(w,function() error("settled transfer replayed") end))
    w=reload(w,true)
    S.finishPayment(w)
    assert(w.pending==303 and w.banked==722 and not w.transfer)
    assert(S.paymentResult(w,{id=req.id,status="paid",amount=500,before=1000,after=1500})=="ignored")
    assert(w.pending==303 and w.banked==722)
    print("PASS packed save, existing manager and reserve without retroactive fees, no duplicate payout")
end

do
    -- Direct VISE banking is synchronous. Exercise the quote, submission,
    -- readback and settlement with no game or account access.
    local services=require("../src/services")
    local vise={story={},native={resolve=function() return 1 end}}
    local function check(mode,expected,credited,calls)
        local balance,sent=1000,0
        local function call(name,_,amount)
            if name=="PLAYER::PLAYER_PED_ID" then return "me" end
            if name=="ENTITY::GET_ENTITY_MODEL" then return "0X6B13B6B43F959856" end
            if name=="VISE::_BANK_ROOM" then
                if mode=="offline" then return nil end
                return if mode=="no room" then 0 elseif mode=="limited" then 50 else 500
            end
            if name=="VISE::_GET_BANK_BALANCE" then return balance end
            assert(name=="VISE::_BANK_CREDIT" and sent==0)
            sent+=1
            if mode=="rejected" then return -1 end
            if mode=="refused" then return 0 end
            if mode=="partial" then amount=35 end
            balance+=amount
            if mode=="lost" then return nil end
            if mode=="mismatch" then return amount-1 end
            return amount
        end
        local function current()
            return mode~="before switch" and (mode~="after switch" or sent==0)
        end
        local w=S.new(101)
        w.pending=123 w.payAt=100 w.lastCalendar=100
        local q=assert(services.quote(vise,call,"me"))
        local req,state=S.requestPayment(w,function()
            assert((w.transfer~=nil)==(q.limit>0))
            return true
        end,q)
        if req then
            local answer=services.deposit(q,req,call,current)
            state=S.paymentResult(w,answer)
            assert(S.paymentResult(w,answer)=="ignored")
        end
        assert(sent==calls and expected==state and w.payAt>100,mode)
        assert(w.pending==123-credited and w.banked==credited and not w.transfer,mode)
        assert((w.receipt and w.receipt.amount)==(if state=="paid" then credited else nil),mode)
        assert(not S.requestPayment(w,function() error("same-day repeat") end,q))
    end
    check("ok","paid",123,1)
    check("partial","paid",35,1)
    check("limited","paid",50,1)
    check("rejected","unavailable",0,1)
    check("refused","full",0,1)
    check("offline","unavailable",0,0)
    check("no room","full",0,0)
    check("before switch","unavailable",0,0)
    check("after switch","sent",123,1)
    check("lost","sent",123,1)
    check("mismatch","sent",123,1)
    print("PASS direct bank route, partial credit, refusal, full account, missing reply and slot changes")
end

do
    -- The second operation's payday and a new payroll window can straddle
    -- one ordinary frame. Both updates must allocate the same wages.
    local w=legacy(12)
    own(w,2)
    step(w,cycle-.05) own(w,1)
    step(w,.05)
    assert(w.wageLeft==21)
    step(w,cycle-.1)
    local split=reload(w)
    step(split,.0625) step(split,.0625)
    step(w,.125)
    assert(split.pending==74 and split.wageLeft==21)
    assert(w.pending==split.pending and w.wageLeft==split.wageLeft,
        "frame boundary changed the wage remainder from "..split.wageLeft.." to "..tostring(w.wageLeft))
    step(w,cycle-.05)
    step(split,cycle-.05)
    assert(w.pending==148 and split.pending==148)
    print("PASS staggered paydays across a frame boundary do not change income")
end

do
    local w=legacy(2)
    own(w,1) own(w,3)
    local a,b=w.crew[1],w.crew[2]
    b.trait="Loyal"
    assert(M.assign(w,a.uid,1) and M.assign(w,b.uid,3) and M.home(w,1))
    local split=reload(w)
    for _=1,19 do step(split,cycle) end
    step(w,19*cycle)
    -- $100 + $120 gross at Trust 1, $16 wages. Home gains $1 every
    -- two cycles and the second site every four, each up to Trust 5.
    assert(w.pending==212*19-60 and split.pending==w.pending)
    assert(a.trust==5 and b.trust==5)
    local low=legacy(12)
    own(low,2)
    step(low,100000*cycle)
    assert(low.wagePeriod==100000 and low.wageLeft==21 and low.pending==0)
    print("PASS catch-up honors manager Trust raises and carries at most one window of unpaid wages")
end
