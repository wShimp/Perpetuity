-- Deterministic VISE-style store. No real game data or disk writes.
local B=require("../src/savebudget")
local Journal=require("../src/history")
local P=require("../src/progress")
local Systems,C,Settings,_,_,Mail=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
local S=Systems(C,Settings)
local sid="SARC0015"
local prefix=sid.."."
local main=prefix.."campaign"
local jk="inPerpetuityJournalV1"
local function copy(v)
    if type(v)~="table" then return v end
    local t={}
    for k,x in pairs(v) do t[k]=copy(x) end
    return t
end
local function store(cap)
    local db={raw={},cap=cap,writes=0}
    function db.keys()
        local t={}
        for k in pairs(db.raw) do table.insert(t,k) end
        return t
    end
    function db.get(k) return copy(db.raw[k]) end
    function db.set(k,v)
        db.writes+=1
        if db.throw==k then error("synthetic failure") end
        if db.refuse==k then return false end
        local _,count=B.size(v)
        if count>1024 then return false end
        local t=table.clone(db.raw)
        t[k]=v
        if B.size(t)>db.cap then return false end
        db.raw[k]=copy(v)
        return true
    end
    local function open()
        local p=P.open({storage=db,perf={now_ms=function() return 10 end}},sid,"campaign",print,S.valid)
        local j=Journal.new(p,nil,true)
        while j.loading do j:loadNext() end
        assert(not j.locked)
        local w=p.get("campaign")
        if w then Mail.restore(w) assert(S.valid(w)) end
        assert(p.enter(w,S.valid))
        w=w or S.new(9876)
        p.get("worldNews")
        while p.budget.scan do p.budget.scan() end
        p.budget.ready=true
        local function save()
            return p.set("campaign",p.snapshot(w,Mail.storage))
        end
        return p,j,w,save
    end
    return db,open
end
local function fill(j,first,last)
    for i=first,last do
        local civilian=i%5~=0
        assert(j:record({uid=i,name="Márquez "..i,t=123400+i,status=if civilian then "Seen" else "Met",
            site=if civilian then 0 else 2,owner=if civilian then "Civilian" else "Gang",role=if civilian then "Local" else "Member"}))
    end
end
assert(B.size({s="a\nb\\c\""})==#'{"s":"a\\nb\\\\c\\""}')
local news,reports={},{}
for i=1,100 do news[i]={time=i,text=string.rep("n",190),place="Downtown",who="Local",context="Report"} end
for i=1,96 do
    reports[i]={uid=i,pose=string.rep("p",178),outcome="Wounded",track="t",region="head",bone=42,
        side="L",weapon="pistol",who="a",distance=120,health=11}
end
for _,cap in ipairs({65536,1048576}) do
    local db,open=store(cap)
    local p,j,w,save=open()
    w.pending=345 w.banked=20 w.jobs=7
    assert(save())
    print("Campaign bytes",B.size(db.raw[main]))
    fill(j,1,10000)
    local bytes=0
    for _,b in ipairs(j.blocks) do bytes+=#b.data end
    assert(p.set("worldNews",news))
    assert(p.set("encounterReports",reports))
    assert(j:save())
    local disk=db.raw[prefix..jk]
    print("Limit",cap,"stored",B.size(db.raw),"journal",bytes,"->",B.size(disk),"blocks",#disk,"news",#db.raw[prefix.."worldNews"],"reports",#db.raw[prefix.."encounterReports"])
    assert(not p.deferred and not p.failure and #disk>0)
    assert(db.raw[prefix.."worldNews"][1].text==news[1].text)
    assert(db.raw[prefix.."encounterReports"][1].pose==reports[1].pose)
    w.nextData=string.rep("E",3400) w.jobs+=1
    assert(save())
    local q,reload,loaded,again=open()
    assert(loaded.jobs==8 and loaded.pending==345 and loaded.banked==20)
    assert(reload:lookup(10000).owner=="Gang" and reload:lookup(9999).name=="Márquez 9999")
    if cap>65536 then
        assert(reload.total==10000 and B.size(disk)<bytes*.85)
        for i=1,10000 do assert(reload:lookup(i).name=="Márquez "..i) end
    end
    for i=1,20 do
        fill(reload,10000+(i-1)*50+1,10000+i*50)
        loaded.jobs+=1
        assert(again() and reload:save() and not q.deferred)
    end
    local _,last,world=open()
    assert(last:lookup(11000) and world.jobs==28)
end
print("PASS 10,000 mixed encounters, VISE node and byte limits, newest identities, growth and reloads")
-- Pre-upgrade store at the cap, including another slot and an immutable
-- before-sharing archive. No repair until the active history is verified.
for _,limit in ipairs({65536,1048576}) do
    local db,open=store(limit)
    local old=S.new(555)
    db.raw[main]=Mail.storage(old)
    local other="SAVE0042.campaign"
    local archive=prefix.."beforeSharing.campaign"
    db.raw[other]=Mail.storage(S.new(4))
    db.raw[archive]=Mail.storage(S.new(55))
    local oldSeed,otherSeed=db.raw[archive].rng,db.raw[other].rng
    local blocks={}
    local j=Journal.new({get=function()end,set=function(_,v) blocks=v return true end})
    fill(j,1,700)
    assert(j:save() and blocks[1]:sub(1,1)=="~")
    db.raw[prefix..jk]=blocks
    db.raw[prefix.."worldNews"]=table.move(news,1,12,1,{})
    local filler={}
    db.raw["SAVE0042.beforeSharing."..jk]=filler
    while B.size(db.raw)<limit-16 do
        table.insert(filler,string.rep("x",math.min(8000,limit-B.size(db.raw)-8)))
    end
    local initial=B.size(db.raw)
    local p,loaded,w,save=open()
    assert(loaded:lookup(699) and loaded:lookup(700) and loaded.dirty)
    assert(math.abs(p.budget.used-initial)<4)
    w.jobs=16 w.pending=2200 w.transfer={id=10,amount=120,before=100}
    w.extraData=string.rep("x",3600)
    db.refuse=main
    assert(not save() and p.failure=="refused")
    assert(B.size(db.raw)==initial and db.raw[main].jobs==0)
    assert(table.concat(db.raw[prefix..jk])==table.concat(blocks))
    db.refuse=nil db.throw=main
    assert(not save() and p.failure=="exception" and B.size(db.raw)==initial)
    db.throw=nil p.budget.ready=false
    assert(not save() and B.size(db.raw)==initial)
    p.budget.ready=true
    assert(save() and loaded:save() and not p.failure)
    assert(db.raw[archive].rng==oldSeed and db.raw[other].rng==otherSeed)
    assert(db.raw["SAVE0042.beforeSharing."..jk]==filler)
    local _,recent,back=open()
    assert(recent:lookup(700) and back.transfer.amount==120 and back.pending==2200 and back.jobs==16)
    print("PASS near-full legacy recovery, rollback, inactive and archived records",limit,initial,B.size(db.raw))
end
do
    local db,open=store(1048576)
    local p,j,w,save=open()
    -- Simulate additional scalar state on a large feature-rich campaign.
    w.options={}
    for i=1,580 do w.options["opt"..i]=i end
    assert(save())
    local _,count=B.size(db.raw[main])
    assert(count<=1024 and db.raw[main].bases[1].head.trait==nil)
    local _,_,loaded=open()
    assert(loaded.options.opt580==580 and loaded.bases[1].head.trait==w.bases[1].head.trait)
    print("PASS dense campaign officer fields",count)
    db.raw[prefix..jk]={"!~4!S!1|Jane|Local~4!S!2|Jane|Local"}
    local damaged=Journal.new(p)
    assert(damaged.locked and not damaged:save())
    print("PASS damaged folded journal locks writes")
end
do
    local db,open=store(65536)
    local p,j,w,save=open()
    assert(save())
    local extras={}
    db.raw["SAVE0004.beforeSharing."..jk]=extras
    while B.size(db.raw)<62000 do
        table.insert(extras,string.rep("x",math.min(6000,62000-B.size(db.raw))))
    end
    p,j,w,save=open()
    fill(j,1,128)
    assert(j:save())
    local _,short=open()
    assert(short.total>0 and short.total<128 and short:lookup(128).name=="Márquez 128")
    assert(short.total==#short:page("All",1,128))
    print("PASS recent entries survive a partial block",short.total)
end
