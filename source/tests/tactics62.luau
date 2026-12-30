-- Exercise both direct simulation and packaged code, including the actual HUD.
local C=require("../src/catalog")
local cfg=table.clone(require("../src/config"))
local S=require("../src/sim")(C,cfg)
local T=S.tactics
local O=require("../src/orders")
local function setup()
    local w=S.new(543)
    w.news={} w.options={alerts=true}
    w.world=45000 w.lastCalendar=45000
    local order=S.command(w,"S4S")
    local i,j=order[#order],order[1]
    assert(i~=j and S.valid(w))
    w.life={pact="S4S"}
    assert(T.truce(w,"S4S",C.player) and not T.truce(w,"S4S","PTT"))
    assert(S.change(w,i,C.player,w.bases[i].head.uid,"Dispute"))
    assert(T.alert(w,"S4S")==1 and not T.truce(w,"S4S",C.player))
    return w,i,j
end
do
    local w,i,j=setup()
    T.raise(w,"S4S",S) T.raise(w,"S4S",S) T.raise(w,"S4S",S)
    assert(T.alert(w,"S4S")==3 and T.alert(w,"PTT")==0 and S.valid(w))
    local quote=assert(O.quote(w,S,C,j))
    local v={}
    O.view(v,quote,w,S,C,{},function() return "1 km" end)
    assert(v.order.extra==3 and not v.order.message)
    local ui={raidOrder=quote}
    local funds=w.families[C.player].funds
    assert(not O.commit(ui,w,S,C,{},function() return false end))
    assert(w.families[C.player].funds==funds and not w.war)
    assert(O.commit(ui,w,S,C,{},function() return S.valid(w) end))
    assert(w.war.extra==3 and w.families[C.player].funds==funds-quote.price)
    w.world+=172800
    assert(T.alert(w,"S4S")==2 and w.war.extra==3)
    w.world+=2*172800
    assert(T.alert(w,"S4S")==0 and w.war.extra==3)
    w.war.posts=9 assert(S.valid(w))
    w.war.posts=10 assert(not S.valid(w))
    w.war.posts=6 w.war.extra=4 assert(not S.valid(w))
    w.war.extra=3 w.war.attacker="PTT" assert(not S.valid(w))
    w.war.extra=nil w.war.posts=7 assert(not S.valid(w))
    w.war.posts=6 assert(S.valid(w))
    T.fortify(w,w.war) assert(not w.war.extra)
    w.families.S4S.alertAt=nil assert(not S.valid(w))
end
print("PASS family response, rollback, cap, decay, frozen deployment and legacy campaign bounds")
local function planned()
    local w,i,j=setup()
    w.plan={attacker="S4S",site=i,uid=w.bases[i].head.uid,at=w.lastCalendar+3600}
    return w,i,j
end
local function cast(w,i,d,owner)
    local site=C.sites[i]
    return S.event(w,site.x+d,site.y,site.z,owner,nil,false,true,false,true,true)
end
do
    local w,i,j=planned()
    local send=assert(cast(w,i,300,"S4S"))
    local e=w.event
    assert(e.scout==i and e.kind=="Scouts" and e.member and e.person~=e.uid and e.owner=="S4S")
    assert(not T.stopped(w,S,C,e))
    send({{},{}})
    assert(T.current(w,e) and not w.plan.scouted)
    local plan=w.plan
    local when=plan.at
    S.arrive(w,e)
    assert(plan.scouted and w.feed[1].text:find(C.sites[i].label,1,true))
    for key,val in pairs({site=j,attacker="M7",uid=0,at=w.lastCalendar,lookout=e.person+1}) do
        local old=plan[key] plan[key]=val
        assert(not T.stopped(w,S,C,e) and not e.stopped)
        plan[key]=old
    end
    w.plan=nil assert(not T.stopped(w,S,C,e))
    w.plan={attacker=plan.attacker,uid=plan.uid,site=i,at=when}
    assert(not T.stopped(w,S,C,e))
    w.plan=plan
    assert(T.stopped(w,S,C,e) and plan.at==when+6*3600)
    assert(not T.stopped(w,S,C,e) and plan.at==when+6*3600 and S.valid(w))
    w.event=nil
    cast(w,i,300,"S4S")
    assert(not w.event or not w.event.scout)
end
for _,case in ipairs({"Home","distant","local","disabled","changing","late"}) do
    local w,i=planned()
    if case=="Home" then w.hq=i end
    if case=="disabled" then w.features={raids=false} end
    if case=="changing" then w.bases[i].head.uid+=100 end
    if case=="late" then w.plan.at=w.lastCalendar end
    cast(w,i,if case=="distant" then 1100 else 300,if case=="local" then "PTT" else nil)
    assert(not w.event or not w.event.scout,case)
end
print("PASS nearby pre-raid scouts, actual discovery, local gang, Home protection, stale plans and six hours once")
do
    local w,i,j=setup()
    local b=w.bases[j]
    local r={me="me",x=0,y=0,z=0,officer={h="lead",i=j,uid=b.head.uid,wx=16,wy=0,wz=0}}
    local hp,visible=100,true
    local function call(native)
        if native=="ENTITY::GET_ENTITY_HEALTH" then return hp end
        if native=="PED::GET_PED_MAX_HEALTH" then return 100 end
        if native=="ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY" then return visible end
        error(native)
    end
    S.displayName=function(p) return p.name end
    local function sample() return T.health(w,S,r,call) end
    assert(not sample())
    hp=43
    local q=assert(sample())
    assert(q.name==b.head.name and q.ratio==.43)
    visible=false assert(not sample())
    visible=true hp=0 assert(not sample())
    hp=30 r.officer.uid+=1 assert(not sample())
    r.officer.i=0
    w.job={uid=r.officer.uid,name="Mia",active=true,hunt={}}
    assert(not sample())
    w.job.hunt.found=true
    assert(sample().name=="Mia")
    w.options.alerts=false assert(not sample())
    local _,_,_,_,D=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
    local labels,bars={},{}
    D.draw({viewport_size=function() return 1280,720 end,
        measure_text=function(s) return #s*9,15 end,
        draw_rect=function(x,y,width,height) table.insert(bars,width) end,
        draw_text=function(x,y,s) table.insert(labels,s) end},{specialHealth=q})
    assert(labels[1]==q.name and labels[2]=="43%" and #bars==2 and math.abs(bars[2]/bars[1]-.43)<.001)
end
print("PASS packaged health overlay, identity, hidden targets and actual percent")
