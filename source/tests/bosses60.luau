-- The branch's head validates occupation. Only the actual visitor has
-- their identity, appearance, record and rank applied to a street actor.
local Systems,World,Settings=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
local cfg=table.clone(Settings)
cfg.alone=100
cfg.hunts=false
cfg.wars=false
local S=Systems(World,cfg)
local function single(owner,seed)
    local w=S.new(seed)
    local i=S.command(w,owner)[1]
    for _,k in ipairs(S.command(w,owner)) do
        if k~=i then w.bases[k].owner="Crew" end
    end
    w.t,w.offerAt=1100,9000
    local p=w.bases[i].head
    assert(S.rank(w,i)=="Boss" and #S.land(w,owner)==1)
    return w,i,p
end
local kinds={}
local count=0
for _,owner in ipairs(World.rivals) do
    for seed=1,56 do
        local w,i,p=single(owner,seed)
        local b=w.bases[i]
        local look=World.groups[owner].models[1]
        if seed%2==0 then
            p.hurtAt,p.tier,p.grudge,p.motive,p.look=110,3,9,"fight",look:upper()
            S.rivalCause=function(q) return if q==p then "fight" else nil end
            S.grievanceAt=function(id) return if id==p.uid then 90 else nil end
        else S.rivalCause=nil S.grievanceAt=nil end
        local function member()
            local e=assert(w.event)
            assert(e.owner==owner and e.site==i and e.uid==p.uid and e.person~=p.uid and e.person~=e.uid)
            local q=assert(S.roster(w,i,e.person))
            assert(e.member==q and q.name==e.name and not q.tier and q.grudge==0 and not q.hurtAt)
            assert(not S.roster(w,i,e.person,true) and S.live(w,e))
            kinds[e.kind]=true
            count+=1
            return q
        end
        S.event(w,0,0,0,owner,look:upper(),seed%3==0,false,false,false,true)
        assert(member().look==look:upper())
        w.event=nil
        if World.women[owner] then
            local id=World.women[owner][1]:upper()
            S.event(w,0,0,0,owner,id,false,false,false,false,true)
            local q=member()
            assert(q.female and q.look==id)
            w.event=nil
        end
        local funds=w.families[owner].funds
        local commit=assert(S.event(w,0,0,0,owner,nil,false,true,false,true,true))
        local q=member()
        assert(not b.vets and b.head==p and not p.due)
        w.event=nil
        commit({})
        assert(not S.roster(w,i,q.uid) and not b.vets and b.head==p and not p.due and w.families[owner].funds==funds)
        S.event(w,0,0,0,owner,nil,false,true,true)
        assert(not w.event,"boss chose a private reunion")
    end
end
for _,kind in ipairs({"Meeting","Patrol","Tip","Defection","Extortion","Deal","Execution","Informant","Hangout"}) do
    assert(kinds[kind],kind)
end
print("PASS",count,"native and staged street leads across every rival family, solitary rolls, sex, identity, rivalry and cancellation")
S.rivalCause=nil S.grievanceAt=nil
do
    local w,i,p=single("S4S",111)
    local b=w.bases[i]
    p.grudge,p.hurtAt=8,200
    local q=S.newMember(w,b.owner)
    q.hurtAt=180
    S.contact(w,i,q)
    S.event(w,0,0,0,b.owner,nil,false,true)
    assert(w.event.person==q.uid and w.event.uid==p.uid and not w.event.member)
    w.event=nil
    q.hurtAt=nil
    S.event(w,0,0,0,b.owner,nil,false,true)
    local member=assert(w.event.member)
    assert(S.victory(w,i,member,World.groups.S4S.models[3])==member.uid)
    w.event=nil
    assert(S.roster(w,i,member.uid)==member and member.wins==1 and member.tier)
    assert(b.head==p and p.wins==0 and not p.tier and p.grudge==8)
    w.job={site=i,uid=p.uid,name=p.name,owner=b.owner,outing=true,active=true}
    S.sighting(w,20,20,1)
    assert(w.event.person==p.uid and w.event.field and w.event.party>=2)
    print("PASS returning veteran, real junior victory and protected contract outing")
end
do
    local w,i,p=single("PTT",112)
    local b=w.bases[i]
    b.tasks="1/2"
    S.event(w,0,0,0,b.owner,nil,false,true)
    assert(not w.event)
    b.tasks=nil
    S.loss(w,{uid=850,name="Jordan Reed"},b.owner,i)
    w.t+=80
    local loss,place=S.memorial(w,b.owner)
    local function reserve()
        return S.event(w,place.x,place.y,place.z,nil,nil,false,true,false,true,true,loss)
    end
    S.stillHere=function(uid) return uid==p.uid end
    assert(not reserve() and not w.event)
    S.stillHere=nil
    w.job={uid=p.uid,site=i}
    assert(not reserve() and not w.event)
    w.job=nil
    assert(reserve() and w.event.kind=="Funeral" and w.event.person==p.uid and w.event.party==3)
    assert(w.losses[1]==loss)
    print("PASS pending objectives, existing appearance and protected contract keep a host out of overlapping service")
end
