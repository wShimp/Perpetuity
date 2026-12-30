-- Synthetic campaign, real payment and combat paths. Never touches game storage.
local Systems,C,cfg,_,_,Mail=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
local S=Systems(C,cfg)
local M,U=S.crew,S.crew.upgrades
local funds=require("../src/funds")
local w=S.new(614)
local f=w.families[C.player]
local function clone(x)
    if type(x)~="table" then return x end
    local out={}
    for k,v in pairs(x) do out[k]=clone(v) end
    return out
end
local function reload()
    w=clone(Mail.storage(w))
    Mail.restore(w)
    assert(S.valid(w))
    f=w.families[C.player]
end
local commits=0
local function save(later)
    assert(later and S.valid(w))
    commits+=1
    return true
end
local function fail() return false end
local function fault() error("Simulated storage failure") end
local function bid(n) return assert(U.quote(w,C,n)) end
local function buy(n)
    local prior,spent=commits,f.funds
    local q=bid(n)
    local level=q.level
    assert(U.purchase(w,S,C,{},q,save))
    assert(commits==prior+1 and f.funds==spent-q.item.price and f.change==-q.item.price)
    assert(bid(n).level==level+1)
    assert(not U.purchase(w,S,C,{},q,save) and commits==prior+1)
end
local function moveMax(add)
    local t={at=if add then 1 else 2}
    local function input(dy) funds.input(t,w,S,C,{},dy or 0,not dy,save) end
    input() input(999) input() input()
    assert(t.cashReceipt.ok)
end
local function civilian(n)
    local p=S.identity(w,"Civilian")
    return {uid=p.uid,name="Alexandra Test "..n,owner="Civilian",role="Local",status="Met"}
end
assert(M.capacity(w)==12 and not w.crewGear and U.damage(w)==1 and U.power(w)==0)
assert(not U.purchase(w,S,C,{},bid(1),save) and f.funds==700 and commits==0)
for _,invalid in ipairs({-1,1.5,"1",5,false}) do
    w.crewGear=invalid
    assert(not S.valid(w))
end
w.crewGear=nil
reload()
f.funds=25000
local power=S.bank.power(f)
w.pending=8893221
local total=f.funds+w.pending
moveMax(true)
assert(f.funds==1000000 and w.pending==total-f.funds and w.banked==0)
assert(S.bank.power(f)==power and power==9 and S.bank.raidCost(f)==690)
local balance,pending,reason,change=f.funds,w.pending,f.reason,f.change
for _,rt in ipairs({{noSave=true},{blocked=true},{awaiting=9}}) do
    assert(not U.purchase(w,S,C,rt,bid(1),save))
end
w.transfer={id=1,amount=1500}
assert(not U.purchase(w,S,C,{},bid(1),save))
w.transfer=nil
local stale=bid(1)
f.funds-=1
assert(not U.purchase(w,S,C,{},stale,save))
f.funds+=1
assert(not U.purchase(w,S,C,{},bid(1),fail))
assert(not U.purchase(w,S,C,{},bid(1),fault))
for _,price in ipairs({0,-3,1.5,1000001}) do
    local touched=false
    assert(not U.spend(w,S,C,{},price,"Invalid",save,function() touched=true end,function() end))
    assert(not touched)
end
assert(commits==1 and f.funds==balance and f.reason==reason and f.change==change and not w.crewGear)
assert(w.pending==pending and w.banked==0)
print("PASS old saves, $8,893,221 pending, capped power, stale price, payment locks and full save rollback")
local first=civilian(1)
assert(M.hire(w,first))
local p=M.find(w,first.uid)
assert(M.equip(w,p,"arm",2,save))
local bits=p.arsenal
assert(S.change(w,1,C.player,w.bases[1].head.uid,"Dispute"))
assert(M.assign(w,p.uid,1))
local old=clone(p)
for i=1,4 do buy(1) end
for i=1,3 do buy(2) end
assert(not U.purchase(w,S,C,{},bid(1),save))
assert(M.guardAim({trait="Loyal",trust=3},w)==90 and M.guardAim({trait="Bold"},w)==100)
assert(U.issued(w,M,p)==M.arms[2] and U.issued(w,M)==M.arms[4])
assert(U.damage(w)==.68 and U.power(w)==7 and p.arsenal==bits)
assert(w.pending==pending and w.banked==0 and f.funds==balance-400+95-830000)
assert(not M.kit(w,4,M.kitQuote(w,4).key,save))
assert(S.change(w,1,C.rivals[1],w.bases[1].head.uid,"Dispute"))
reload()
assert(U.power(w)==7 and U.damage(w)==.68 and bid(1).current=="Military")
assert(w.pending==pending and w.banked==0)
local credits=w.pending
w.johnCredits={{amount=credits-125,at=1234}}
moveMax(true)
assert(w.pending==credits-125 and f.change==125)
w.johnCredits=nil
moveMax(true)
assert(f.funds==S.bank.cap)
local hired=#M.list(w)
for _,size in ipairs({12,20,30,40}) do
    assert(M.capacity(w)==size)
    while hired<size do assert(M.hire(w,civilian(hired+1))) hired+=1 end
    assert(not M.hire(w,civilian(hired+1)))
    if size<40 then buy(3) end
end
assert(M.budget(w).wages==40*8 and #M.list(w)==40)
assert(not U.purchase(w,S,C,{},bid(3),save))
reload()
assert(#M.list(w)==40 and M.capacity(w)==40 and not S.valid({}))
local new=M.list(w)[40].person
assert(U.issued(w,M,new)==M.arms[4] and not new.arm and not new.arsenal)
assert(not M.equip(w,new,"arm",4,save) and not new.arm and not new.arsenal)
local before=f.funds+w.pending
moveMax(false)
assert(f.funds==0 and w.pending==before and w.banked==0)
print("PASS all ten purchases, personal kits, new hires, loss of last site, 40 hires, reload and exclusion of legacy holds")

-- Director actors and asynchronous item delivery. No changes to civilians,
-- native residents, fallen or recycled actors. Never grant a second time.
local model="0xAABBCCDDEEFF1234"
local scene={i=1,uid=w.bases[1].head.uid,roster={},battle=C.player}
local row={h=10,owner=C.player,role="raider",postModel=model:upper(),equipped=true}
local state={accuracy=40,grants=0,ready=false,model=model,selected=0}
local function call(key,sig,h,num)
    assert(h==row.h)
    if key=="ENTITY::GET_ENTITY_MODEL" then return state.model
    elseif key=="PED::IS_PED_A_PLAYER" or key=="PED::IS_PED_INCAPACITATED" then return false
    elseif key=="PED::IS_PED_HUMAN" then return true
    elseif key=="PED::GET_PED_ACCURACY" then return state.accuracy
    elseif key=="PED::SET_PED_ACCURACY" then assert(num>state.accuracy) state.accuracy=num
    elseif key=="PED::_SET_TOTAL_PED_DAMAGE_MODIFIER" then state.damage=num
    elseif key=="VISE::_GIVE_ITEM_TO_PED" then state.grants+=1 state.hash=num return 1
    elseif key=="WEAPON::HAS_PED_GOT_WEAPON" then return state.ready
    elseif key=="WEAPON::SET_CURRENT_PED_WEAPON" then state.selected+=1 assert(num==state.hash)
    elseif key=="WEAPON::GET_PED_AMMO_TYPE_FROM_WEAPON" then return 1001
    elseif key=="WEAPON::SET_PED_AMMO_BY_TYPE" then assert(num==1001)
    else error(key) end
end
local function tick()
    scene.roster[row.h]=row
    U.field(w,C,M,scene,row,999,call)
end
for _,key in ipairs({"resident","down","dog","unknown","prone"}) do
    row[key]=true tick() row[key]=nil
end
row.equipped=nil tick() row.equipped=true
row.owner=C.rivals[1] tick() row.owner=C.player
scene.battle=nil tick() scene.battle=C.player
scene.uid+=1 tick() scene.uid-=1
assert(not row.issued and not state.damage and state.grants==0)
tick() tick()
assert(state.grants==1 and state.accuracy==90 and state.damage==.68 and state.hash==M.arms[4].hash and state.selected==0)
state.ready=true tick() tick()
assert(state.selected==1 and state.grants==1)
state.accuracy=99 state.ready=false
row.issued=nil row.identity=old
tick()
assert(state.grants==2 and state.accuracy==99 and state.hash==M.arms[2].hash)
state.model="0x11223344" state.ready=true tick()
assert(state.selected==1 and not row.issue)
state.model=model state.ready=false row.issued=nil
tick() w.t+=5 tick() tick()
assert(state.grants==3 and not row.issue and state.selected==1)
assert(S.change(w,2,C.player,w.bases[2].head.uid,"Dispute"))
scene.i=2 scene.uid=w.bases[2].head.uid scene.battle=nil
row.role="guard" row.issued=nil row.identity=nil
state.ready=true tick() tick()
assert(state.grants==4 and state.selected==2 and state.hash==M.arms[4].hash)
print("PASS raid and site deployment, stronger marksmen, delayed gear, exact-once grants, stale handles and actor exclusions")

do
    -- Match the shared-save stress case with expanded watches and reserves.
    local big=S.new(43000)
    big.crewSlots=3 big.crewGear=4 big.crewAim=3
    for i,b in ipairs(big.bases) do
        if C.sites[i].retired then continue end
        assert(S.change(big,i,C.player,b.head.uid,"Dispute"))
        b=big.bases[i]
        b.watchName="T'emp_+ Jess "..i b.watchDog="0x3CD15BC7AE86F886" b.postCount=4 b.paidPosts=4
    end
    for i,base in ipairs(big.bases) do
        base.vets={S.identity(big,base.owner),S.identity(big,base.owner)}
        base.localMember=S.identity(big,base.owner)
        for _=1,4 do S.contact(big,i,S.identity(big,base.owner)) end
    end
    big.slotLedgers={}
    for i=1,60 do
        big.slotLedgers[string.format("SARC%04d",i)]={pending=i+1500,banked=153534,transfer={id=i,amount=535,before=35353},
            receipt={amount=465,at=533.8},payAt=123456789,lastCalendar=123456789,johnCredits={{amount=88,at=9}}}
    end
    for i=1,40 do
        local p=S.identity(big,"Civilian")
        assert(M.hire(big,{uid=p.uid,name="An unusually long crew name #"..i,owner="Civilian",role="Local",status="Met"}))
        local t=M.find(big,p.uid)
        t.guardOutfit=0xDEADBEEF t.style=1 t.guardModel="0x0000000000000000" t.arm=4 t.arsenal=28 t.trustProgress=3
    end
    local function nodes(v)
        local n=1
        for _,a in pairs(v) do n+=if type(a)=="table" then nodes(a) else 1 end
        return n
    end
    local data=clone(Mail.storage(big))
    local before=nodes(data)
    assert(before<1024 and data.memory18.hires and data.memory18.watches)
    local swapped=clone(data)
    swapped.bases[1].head.uid+=100000
    table.remove(swapped.crew,1)
    Mail.restore(swapped)
    assert(not swapped.bases[1].watchName and #swapped.crew==39 and not M.find(swapped,big.crew[1].uid))
    Mail.restore(data)
    assert(S.valid(data) and #M.list(data)==40)
    for i,b in ipairs(data.bases) do
        if C.sites[i].retired then continue end
        assert(b.watchName==big.bases[i].watchName and b.watchDog==big.bases[i].watchDog and b.postCount==4 and b.paidPosts==4)
    end
    for i,r in ipairs(data.crew) do
        for k,v in pairs(big.crew[i]) do assert(v==r[k]) end
    end
    for key,row in pairs(big.slotLedgers) do assert(row.transfer.id==data.slotLedgers[key].transfer.id) end
    print("PASS 40 equipped hires, every site watch, 60 ledgers and stale UID guards",before,"nodes")
end

