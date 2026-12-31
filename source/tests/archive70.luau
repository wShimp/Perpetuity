-- All databases below are disposable, in-memory objects. Exercise the same
-- encode/decode path as the SQLite wire format and real transaction boundaries.
local Vault=require("../src/vault")
local raw,staged={},{}
local db={slot="SAVE0001",owner="SAVE0001",native=true,reads=0}
function db.set(k,v)
    if k==db.refuse then return false end
    staged[k]=Vault.encode(v)
    return true
end
function db.get(k)
    db.reads+=1
    if raw[k] then return Vault.decode(raw[k]) end
end
local A=require("../src/archive")
local function start()
    local world={world=1,families={Crew={funds=1200}},pending=0,banked=0}
    A.bind(world,db)
    return world
end
local function commit(w)
    if not A.save(w) then staged={} return false end
    for k,v in pairs(staged) do raw[k]=v end
    staged={}
    A.saved(w)
    return true
end
local w=start()
local C={groups={M7={label="M7"},Crew={label="Custom name"}}}
local function older() return {{uid=2,owner="M7",name="Grace",at=0}} end
local b={owner="M7",head={uid=2,name="Grace"}}
for i=1,110 do
    w.world+=3600
    b.head={uid=i+100,name="Head "..i}
    b.owner=if i%2==1 then "Crew" else "M7"
    A.track(w,5,older,w.world,b)
    A.contact(w,77,"Event "..i,{})
    A.contact(w,77,"Event "..i,{})
    w.pending+=10
    w.families.Crew.funds+=20
    if i%3==0 then assert(commit(w)) end
end
assert(commit(w))
A.bind(w,db)
for off=0,105 do
    local rows,n,first=A.site(w,5,C,older,off)
    assert(#rows==6 and n==111 and first==off)
    assert(rows[1].name=="Head "..(110-off))
    rows[1].name="Hidden"
end
local old,n=A.site(w,5,C,older,105)
assert(old[6].name=="Grace" and n==111)
local contacts,count=A.contacts(w,77,106,4)
assert(contacts[4].text=="Event 1" and count==110)
local statements,total=A.funds(w,true,1,5)
assert(#statements==5 and total==37 and statements[1].delta==30 and statements[1].balance==1080)
local entries=A.funds(w,false,32,5)
assert(entries[5].balance==1260)
local reads=db.reads
for i=1,500 do A.site(w,5,C,older,105) A.funds(w,true,1,5) A.contacts(w,77,106,4) end
assert(db.reads<=reads+2,"open views must not query SQLite on every frame")
print("PASS paged territory, personnel, relationship and financial history, duplicate suppression and hot-page caching")
db.slot="SAVE0002" w.pending=150 w.banked=0
A.bind(w,db)
local private=A.funds(w,true,0,5)
assert(#private==0)
assert(#A.funds(w,false,0,5)==5)
db.refuse="archive.cash.SAVE0002"
w.pending-=50 w.families.Crew.funds+=50
assert(not commit(w))
w.pending+=50 w.families.Crew.funds-=50
db.refuse=nil
assert(commit(w))
assert(#A.funds(w,true,0,5)==0)
w.pending-=30 w.banked+=30
assert(commit(w))
local sent=A.funds(w,true,0,5)[1]
assert(sent.confirmed==false and sent.label=="Transfer unverified")
w.pending-=90 w.banked+=90 w.receipt={amount=90,at=0}
assert(commit(w))
assert(A.funds(w,true,0,5)[1].confirmed==true)
print("PASS linked histories preserve separate wallets, rollback and receipt evidence")
local car,ped=string.rep("X",16),string.rep("Y",16)
local inSeat=false
local function call(name,sig,h)
    if name=="PED::GET_VEHICLE_PED_IS_USING" then assert(h==ped) return car end
    if name=="VEHICLE::GET_PED_IN_VEHICLE_SEAT" then assert(h==car) return if inSeat then ped else "not driver" end
    if name=="ENTITY::GET_ENTITY_MODEL" then assert(h==car) return "0xBF0A70C52349C98F" end
    error(name)
end
A.driver(w,77,ped,call,"Downtown")
assert(not A.fleet(w,77))
inSeat=true
A.driver(w,77,ped,call,"Downtown")
A.vehicle(w,"family.M7","0xAC66DA55BED1EB5F","Escort","The docks")
assert(commit(w))
A.bind(w,db)
local carRecord=A.fleet(w,77)
assert(carRecord.kind=="Driving" and carRecord.label=="Stanier G2" and carRecord.place=="Downtown")
assert(A.fleet(w,"family.M7").label=="Baller")
assert(not raw["archive.fleet.77"]:find(ped,1,true) and not raw["archive.fleet.77"]:find(car,1,true))
print("PASS vehicle use requires confirmed driver, model never implies ownership, no handles saved")
local backup=raw["archive.person.77"]
raw["archive.person.77"]="corrupt"
A.bind(w,db)
A.contact(w,77,"Fresh",{})
assert(not commit(w) and raw["archive.person.77"]=="corrupt")
raw["archive.person.77"]=Vault.encode({id=0,rows={{at=0,text=true}}})
A.bind(w,db)
assert(#A.contacts(w,77,0,4)==0 and not commit(w))
raw["archive.person.77"]=backup
A.bind(w,{native=false})
assert(not A.enabled(w) and A.save(w))
print("PASS corrupt archive cannot be overwritten, legacy storage remains independent")

-- Exercise production module wiring. All bundled modules must share the
-- same weak campaign key and use it without altering simulation outcomes.
do
    local Systems,C,cfg=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
    A=require("../release/Perpetuity/scripts/lib/inperpetuity_extended").archive
    local content=require("../release/Perpetuity/scripts/lib/inperpetuity_content")
    local Wall=content.crewWall
    local keyboard=require("../release/Perpetuity/scripts/lib/inperpetuity_crew").crewName
    local parts=require("../release/Perpetuity/scripts/lib/inperpetuity_people")
    local S=Systems(C,cfg)
    local w=S.new(534)
    S.crew.identity(w)
    raw={}
    A.bind(w,db)
    for i=1,39 do
        w.world+=120
        w.bases[1].head=S.identity(w,w.bases[1].owner)
        S.city.track(w,1)
        w.families.Crew.funds+=5
        w.pending+=11
        assert(commit(w))
    end
    A.bind(w,db)
    local first,n=A.site(w,1,C,S.city.timeline,0)
    assert(n>=39 and #first==6 and first[1].name==w.bases[1].head.name)
    local ui,rt={tab=3,pointer={},wallTime=0},{}
    local records={index={},introductions=function() return {} end,lookup=function() end}
    local hits,view
    local function nop() end
    local function render()
        ui.wallTime+=.1
        hits={}
        view={pointer=ui.pointer,wallTime=ui.wallTime,hit=function(id,x,y,width,height)
            assert(x>=0 and x+width<=1440 and y>=0 and y+height<=900,id)
            hits[id]=true
        end}
        assert(Wall.view(view,ui,w,S,C,records,rt))
        assert(Wall.draw(view,nop,nop,nop,nop,function(n) return n end,nop,function(s,f) return #s*f*.5 end,nop,{},nop))
    end
    local function use(id)
        ui.pointer.hover="cw:"..id
        assert(hits[ui.pointer.hover],id)
        Wall.input(ui,w,S,C,records,rt,0,0,true,false,function() error("Browsing must not save") end,nop,.05)
        render()
    end
    local rng=w.rng
    Wall.open(ui,w,S,C,records,content.team,parts,keyboard,cfg)
    render()
    use("funds")
    use("fund4")
    assert(#view.teamWall.cash.rows==5 and not view.teamWall.cash.personal)
    use("more")
    assert(ui.crewWall.funds.statement.first==1)
    use("cash")
    assert(view.teamWall.cash.personal and ui.crewWall.funds.statement.first==0)
    use("fund1")
    assert(not ui.crewWall.funds.statement and view.teamWall.cash.picking)
    assert(w.rng==rng)
    assert(S.change(w,1,C.player,w.bases[1].head.uid,"Dispute"))
    local b=w.bases[1]
    b.vets={}
    for i=1,5 do b.vets[i]=S.identity(w,C.player) end
    Wall.open(ui,w,S,C,records,content.team,parts,keyboard,cfg)
    render()
    -- Each of five members needs a vertical drop, but a single line joins
    -- them all. Previously the same center segment was repainted five times.
    local horizontal,vertical=0,0
    local function segment(x,y,u,v,_,width)
        if width~=1.7 then return end
        if y==v then assert(x<u) horizontal+=1
        elseif x==u then vertical+=1 end
    end
    assert(Wall.draw(view,nop,nop,segment,nop,function(n) return n end,nop,function(s,f) return #s*f*.5 end,nop,{},nop))
    assert(horizontal==1 and vertical==5,"expected one trunk and five drops, saw "..horizontal.." and "..vertical)
    local personnel=require("../release/Perpetuity/scripts/lib/inperpetuity_crew")
    local classic=personnel.modules.gameplay.classic(personnel,parts,content,require("../release/Perpetuity/scripts/InPerpetuity")[5])
    local labels={}
    classic.display.useGroups(C.groups)
    local r={uid=77,name="Grace",age="Now",where="Downtown",role="Member",group=C.groups.M7.label,owner="M7",status="Met"}
    local page={open=true,tab=5,people={r},first=1,total=1,selected=1,filter=1,memoryAt=0,contactCount=6,memories={},eventAges={}}
    for i=1,4 do page.memories[i]={text="Event "..i} page.eventAges[i]=i.."h" end
    classic.display.draw({viewport_size=function() return 1280,720 end,
        load_font=function(_,n) return n end,measure_text=function(s,n) return #s*n*.46,n end,
        draw_rect=nop,draw_line=nop,draw_text=function(_,_,s) labels[s]=true end},page,0)
    for i=1,4 do assert(labels["Event "..i]) end
    assert(labels[r.group.."  /  Member"] and labels[r.group.."    /    Member"],"same-color family labels should draw in one piece")
end
print("PASS production succession, Crew ledger browsing, Classic history, branch and affiliation draw counts")
