-- Isolated packet/transaction fixture. Requires no SQLite or GTA.
local Vault=require("../src/vault")
local Progress=require("../src/progress")
local R=require("../src/records")
local crew=require("../release/Perpetuity/scripts/lib/inperpetuity_crew")
local journal=crew.journal
local Systems,C,cfg,_,_,Mail=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
local S=Systems(C,cfg)
local function make(legacy)
    local h={rows={},log={},status="legacy"}
    local tx,callback,data
    local function list(t)
        local a={}
        for k in pairs(t) do table.insert(a,k) end
        return a
    end
    function h.emit(name,q)
        assert(name=="inperpetuity.db.request")
        local current=tx or h.rows
        local function reply(s,ok)
            if q.op==h.drop then return end
            callback({id=q.id,ok=ok~=false,data=s,index=1,total=if s==nil then 0 else 1})
        end
        if q.op==h.fail then return reply("",false) end
        if q.op=="hello" then tx=nil return reply(h.status)
        elseif q.op=="get" then return reply(current[q.key])
        elseif q.op=="keys" then return reply(table.concat(list(current),"\n"))
        elseif q.op=="set" then
            assert(#q.data<=3800)
            if q.index==1 then data={} end
            table.insert(data,q.data)
            if q.index<q.total then return end
            current[q.key]=table.concat(data)
        elseif q.op=="remove" then current[q.key]=nil
        elseif q.op=="begin" then assert(not tx) tx=table.clone(h.rows)
        elseif q.op=="abort" then tx=nil
        elseif q.op=="commit" then h.rows=assert(tx) tx=nil h.status="ready"
        else error(q.op) end
        reply("")
    end
    h.stub={events={on=function(_,f) callback=f end,emit=h.emit},storage={
        keys=function() return list(legacy) end,get=function(k) return legacy[k] end,
        set=function() error("legacy storage modified") end}}
    function h.start()
        local db=Vault.open(h.stub,function(line) table.insert(h.log,line) end)
        for i=1,300 do if db.step() or db.fault then break end end
        return db
    end
    return h
end
local owner="SARC0015"
local prefix=owner.."."
local w=S.new(3000)
w.banked=142 w.pending=20 w.jobs=7
local legacy={[prefix.."campaign"]=Mail.storage(w),
    [prefix.."inPerpetuityJournalV1"]={"!~1!S!24|Márquez|Local"},
    [prefix.."encounterReports"]={{uid=1,outcome="Dead"}},
    ["SAVE0001.beforeSharing.campaign"]=Mail.storage(S.new(390)),
    PerpetuityInterface1={layout="classic"}}
local h=make(legacy)
h.fail="set"
assert(h.start().fault and not next(h.rows))
h.fail=nil
assert(make({}).start().fault)
local absent=make(legacy)
absent.drop="hello" assert(absent.start().fault)
local db=h.start()
assert(db.ready and db.get("PerpetuityInterface1").layout=="classic")
local text=string.rep("💥~α{n:false}11",1602)
assert(db.set("notes",{[82]=text,k=true,[200]=false,x=-9.125}))
assert(db.get("notes")[82]==text and not db.get("notes")[200])
assert(not pcall(Vault.decode,"P1{1:xt1:xf}"))
assert(not pcall(Vault.decode,"P12:x"))
local function open()
    local p=assert(Progress.open({storage=db,perf={now_ms=function()return 10 end}},owner,"campaign",print,S.valid))
    local j=journal.new(p)
    local saved=p.get("campaign")
    Mail.restore(saved)
    assert(not j.locked and S.valid(saved))
    R.bind(saved,p)
    return p,j,saved
end
local p,j,world=open()
assert(world.pending==20 and j:lookup(1).name=="Márquez" and j:detail(1).outcome=="Dead")
for id=2,10802 do
    assert(j:record({uid=id,t=id,site=0,name="Sal "..id,role="Local",status="Seen",owner="Civilian"}))
    if id<135 then j:detail(id,true).outcome="Returned" end
end
world.serial=10803
for n=1,280 do R.retire(world,{who="Injury",time=n,text="Paper "..n}) end
local r=j:detail(5,true)
local figure=crew.figure
for i=1,23 do
    local old=r.track
    figure.append(r,"Head",77,"",i)
    R.injury(j,5,r.track:match("^[^|]+"),old)
end
local d={schema=1,verified=true,owner=owner,generation=1,uid=8,revision=1,cut="short",beard=false,
    paper=10,skin=20,light=30,shadow=40,hair=50,shirt=60,handle="not saved"}
assert(not R.portrait(world,1,7,d))
assert(R.portrait(world,1,8,d).shirt==60)
local function flush()
    local ok=db.atomic(function()
        return p.set("campaign",Mail.snapshot(world)) and j:save() and R.save(world)
    end)
    if ok then R.saved(world,j) end
    return ok
end
h.fail="set"
assert(not flush() and j.dirty)
h.fail=nil
assert(flush())
legacy[prefix.."campaign"].jobs=0
db=h.start()
p,j,world=open()
assert(world.jobs==7 and j.total==10802 and j:lookup(1).name=="Márquez" and j:detail(3).outcome=="Returned")
assert(R.portrait(world,5,8).generation==5 and not R.portrait(world,5,8).handle)
local ui={inspect={report=figure.details(j:detail(5)),uid=5},frame=1}
for i=1,23 do
    R.hit(ui,j,1,figure,function(a)return a end)
    assert(ui.inspect.report.frames[ui.frame].t==23-(i%23))
end
local list={}
for i=1,9 do R.more(world,{city={edition=function(a)return a end}},list,#list) end
assert(#list==280 and list[1].text=="Paper 280" and list[280].text=="Paper 1")
assert(j:record({uid=8,t=50000,site=0,name="Sal 8",role="Local",status="Met",owner="Civilian"}))
assert(flush())
p,j,world=open()
assert(j.total==10802 and j:lookup(8).status=="Met")
h.drop="commit"
assert(not flush() and db.fault)
print("PASS SQLite migration, retries, 10802 people, long reports, archived hits, editions, portrait scope and uncertain commit")
return make
