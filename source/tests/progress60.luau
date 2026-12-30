-- Isolated fake VISE persistence. No game, native money or player files.
local P=require("../src/progress")
local Systems,C,Settings,_,_,Mail=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
local S=Systems(C,Settings)
local function copy(v)
    if type(v)~="table" then return v end
    local out={}
    for k,x in pairs(v) do out[k]=copy(x) end
    return out
end
local A,B,D,E,F="SARC0001","SAVE0015","SAVE0002","SARC0004","SAVE0005"
local raw,logs,refuse,throw={},{},nil,nil
local function log(s) table.insert(logs,s) end
local function count(x)
    local n=1
    if type(x)=="table" then for _,child in pairs(x) do n+=count(child) end end
    return n
end
local db={}
function db.keys()
    local t={}
    for k in pairs(raw) do table.insert(t,k) end
    return t
end
function db.get(k) return copy(raw[k]) end
function db.remove(k) raw[k]=nil end
function db.set(k,v)
    if k==throw then error("synthetic exception") end
    if k==refuse or count(v)>1024 then return false end
    raw[k]=copy(v)
    return true
end
local vise={storage=db,perf={now_ms=function() return 8000 end}}
local function valid(v)
    Mail.restore(v)
    return S.valid(v)
end
local function open(slot) return P.open(vise,slot,"campaign",log,valid) end
local function load(slot)
    local p=assert(open(slot))
    local w=p.get("campaign")
    assert(not w or valid(w))
    assert(p.enter(w,S.valid))
    w=w or S.new(991)
    local function save() return p.set("campaign",p.snapshot(w,Mail.storage)) end
    return p,w,save
end
local function stage(p,text,save)
    local edit={}
    p.choose(edit)
    for i=1,#edit.choices do
        if p.row(edit)[2]==text then
            assert(not p.commit(edit,save) and edit.confirm)
            return edit
        end
        p.select(edit,1)
    end
    error("Missing "..text)
end
local function change(p,text,save)
    local edit=stage(p,text,save)
    assert(p.commit(edit,save),edit.problem or "change rejected")
end
local a,w,save=load(A)
raw[F..".worldNews"]={{text="orphan"}}
assert(not open(F).enter(nil,S.valid))
raw[F..".worldNews"]=nil
assert(save())
refuse=A..".worldNews"
assert(not a.set("worldNews",{"test"}) and a.deferred)
throw=A..".encounterReports"
assert(not a.set("encounterReports",{"test"}))
refuse=nil
assert(a.set("worldNews",{"test"}) and a.deferred)
throw=nil
assert(a.set("encounterReports",{"test"}) and not a.deferred)
w.jobs=3 w.pending=630 w.banked=400 w.receipt={amount=400,at=0}
w.transfer={amount=45,id=7,before=0} w.requestNo=7 w.lastCalendar=345600
w.crewName="Owner"
assert(save())
for _,k in ipairs({"worldNews","inPerpetuityJournalV1","encounterReports"}) do assert(a.set(k,{k})) end
local b,v,store=load(B)
v.jobs=19 v.pending=132 v.crewName="Independent"
assert(store())
local mode="Link / "..A
local edit=stage(b,mode,store)
refuse=A..".beforeSharing.worldNews"
assert(not b.commit(edit,store) and edit.problem)
assert(not raw[A..".beforeSharing.campaign"] and open(B).owner==B)
refuse="PerpetuitySharing1"
edit=stage(b,mode,store)
assert(not b.commit(edit,store) and edit.problem)
assert(not raw[A..".beforeSharing.campaign"] and open(B).owner==B)
refuse=nil
change(b,mode,store)
assert(b.owner==B and b.get("campaign").jobs==19,"changed active session")
b,v,store=load(B)
assert(b.owner==A and v.jobs==3 and v.crewName=="Owner")
assert(v.pending==0 and v.banked==0 and not v.receipt and not v.transfer and not v.lastCalendar)
for _,k in ipairs({"worldNews","inPerpetuityJournalV1","encounterReports"}) do
    assert(b.get(k)[1]==k and raw[A..".beforeSharing."..k][1]==k)
end
v.jobs+=1 v.pending=550 v.lastCalendar=123456 v.payAt=120000
assert(store())
refuse=A..".campaign"
assert(not S.requestPayment(v,store) and not v.transfer and b.failure=="refused")
assert(logs[#logs]:find("last campaign write "..A,1,true))
refuse=nil throw=A..".campaign"
assert(not store() and b.failure=="exception")
throw=nil
assert(store() and not b.failure)
local req=assert(S.requestPayment(v,store))
local answer={id=req.id,amount=req.amount,status="paid",before=5,after=5+req.amount}
assert(S.paymentResult(v,answer)=="paid" and v.pending==0)
refuse=A..".campaign"
assert(not store()) -- bank confirmed, campaign write failed
local _,interrupted,retry=load(B)
assert(interrupted.transfer and not S.requestPayment(interrupted,retry),"uncertain payment automatically repeated")
S.finishPayment(interrupted)
assert(not retry(),"refused settlement must remain a failed write")
local _,again=load(B)
S.finishPayment(again)
assert(again.pending==0 and again.banked==550 and not again.transfer and not again.receipt)
assert(S.paymentResult(again,answer)=="ignored" and again.banked==550)
refuse=nil assert(store())
b,v,store=load(B)
assert(not v.transfer and v.pending==0 and v.banked==550 and v.receipt.amount==550)
assert(S.paymentResult(v,answer)=="ignored" and v.banked==550)
a,w,save=load(A)
assert(w.jobs==4 and w.pending==630 and w.banked==400 and w.receipt.amount==400)
assert(w.transfer.amount==45 and w.lastCalendar==345600)
S.finishPayment(w)
assert(w.pending==585 and w.banked==445 and not w.transfer and w.receipt.amount==400 and save())
a,w,save=load(A)
S.finishPayment(w)
assert(w.pending==585 and w.banked==445 and not w.transfer)
assert(raw[A..".beforeSharing.campaign"].jobs==3 and raw[B..".campaign"].jobs==19)
-- A newly linked manual save, an unrelated save, and runner-wide sharing.
local d,q,write=load(D)
assert(write())
change(d,mode,write)
d,q,write=load(D)
assert(q.jobs==4 and q.pending==0)
q.pending=121 q.jobs=5 assert(write())
local e,u,flush=load(E)
u.jobs=7 assert(flush())
change(d,"All saves / "..A,write)
e,u,flush=load(E)
assert(e.owner==A and u.jobs==5 and u.pending==0)
u.pending=90 u.transfer={id=50,amount=60,before=0}
assert(flush())
e,u,flush=load(E)
S.finishPayment(u)
assert(u.banked==60 and u.pending==30 and u.requestNo>=50 and flush())
e,u,flush=load(E)
S.finishPayment(u)
assert(u.banked==60 and u.pending==30 and not u.transfer)
local f,new,first=load(F)
assert(f.owner==A and new.jobs==5 and not raw[F..".campaign"])
change(f,"Per save",first)
f,new,first=load(F)
assert(f.owner==F and new.jobs==0)
e,u=load(E)
assert(e.owner==E and u.jobs==7)
d,q=load(D)
assert(d.owner==A and q.pending==121)
b,v,store=load(B)
assert(v.jobs==5 and v.banked==550)
change(b,"Per save",store)
b,v=load(B)
assert(v.jobs==19 and v.pending==132 and v.crewName=="Independent")
-- Broken routing and missing sources must never cause an implicit reset.
raw[A..".campaign"]=nil
assert(not open(D).enter(nil,S.valid) and not open(A).enter(nil,S.valid))
raw.PerpetuitySharing1.links[D]="invalid"
assert(open(D)==nil)
assert(not pcall(open,"bad"))
-- Stress independent bank records with populated sites and contact history.
local big=S.new(43000)
for i,base in ipairs(big.bases) do
    base.vets={S.identity(big,base.owner),S.identity(big,base.owner)}
    base.localMember=S.identity(big,base.owner)
    for _=1,4 do S.contact(big,i,S.identity(big,base.owner)) end
end
big.slotLedgers={}
for i=1,60 do
    local sid=string.format("SARC%04d",i)
    big.slotLedgers[sid]={pending=i+1500,banked=153534,transfer={id=i,amount=535,before=35353},
        receipt={amount=465,at=533.8},payAt=123456789,lastCalendar=123456789,johnCredits={{amount=88,at=9}}}
end
local packed=Mail.storage(big)
local size=count(packed)
assert(size<=1024 and packed.buckMeSlots and not packed.slotLedgers)
Mail.restore(packed)
for sid,account in pairs(big.slotLedgers) do
    local restored=packed.slotLedgers[sid]
    assert(restored.pending==account.pending and restored.receipt.at==533.8 and restored.transfer.id==account.transfer.id)
    assert(restored.johnCredits[1].amount==88 and restored.banked==153534 and restored.payAt==123456789)
end
print("PASS 60 separate bank records and populated roster",size,"nodes")
print("PASS 0.6 independent, linked and all saves, archives, refused writes and interrupted payments")
