-- Exercise the shipped modules and the real campaign serialization path.
local Systems,C,cfg,_,_,Mail=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
local lib=require("../release/Perpetuity/scripts/lib/inperpetuity_people")
local F=lib.features
do
    local perf={now_ms=function() return 0 end}
    for _,events in ipairs({false,{}, {on=function() error("unavailable") end,emit=function() error("unexpected") end},
        {on=function() return 1 end,emit=function() error("unavailable") end}}) do
        local status=lib.options.updates({perf=perf,events=events})
        assert(status.state=="Not checked")
        status.check()
        assert(status.state=="Unavailable" and not status.waiting and not status.latest)
    end
end
local S=Systems(C,cfg)
local function new()
    local w=S.new(53)
    Mail.init(w)
    w.news={}
    return w
end
local function switch(w,label,save)
    local v={}
    F.view(v,{features=1},w)
    for i,row in ipairs(v.settings) do
        if row[1]==label then
            return F.change(w,i,cfg,save or function() return true end,C.player)
        end
    end
    error("missing menu item "..label)
end
local function reload(w)
    local snapshot=Mail.storage(w)
    Mail.restore(snapshot)
    assert(S.valid(snapshot))
    Mail.init(snapshot)
    snapshot.news={}
    S.resumeTarget(snapshot)
    return snapshot
end
local function advance(w,dt)
    S.update(w,dt,0,0,nil,false,false)
end
do
    local w=new()
    assert(not F.on(w,"only") and F.on(w,"sites") and F.on(w,"wars") and F.on(w,"claims"))
    assert(switch(w,"Hitman contracts"))
    advance(w,cfg.firstText+1)
    S.offer(w)
    assert(w.dogSent==0 and not w.job)
    assert(switch(w,"Contracts only"))
    local v={}
    F.view(v,{features=1},w)
    for i,r in ipairs(v.settings) do
        local contract=i<=2 or r[1]=="Tougher targets" or r[1]=="Target routines"
        assert(r[2]==(if contract then "On" else "Off"),r[1])
    end
    assert(not F.on(w,"runs") and F.on(w,"tough") and F.on(w,"routines"))
    assert(not switch(w,"Gang wars"))
    w=reload(w)
    w.warAt=0
    advance(w,cfg.warGap*2)
    local job=assert(w.job)
    S.contest(w,"S4S")
    S.event(w,0,0,0,"S4S")
    assert(not w.war and not w.plan and not w.event)
    assert(not S.takedown(w,3,w.bases[3].head.uid))
    assert(S.accept(w) and job.active)
    assert(S.completeHunt(w,job))
    assert(not S.completeHunt(w,job))
    assert(w.pending>=job.fee and w.jobs==1 and not w.claim and not w.news[1])
    local credit=w.pending
    assert(switch(w,"Contracts only"))
    assert(not F.on(w,"contracts") and F.on(w,"sites"))
    advance(w,cfg.betweenJobs+2)
    assert(not w.job and w.jobs==1 and w.pending==credit)
    assert(F.on(new(),"contracts") and F.on(new(),"street"))
end
do
    local w=new()
    S.offer(w)
    local j=assert(w.job)
    assert(switch(w,"Hitman contracts"))
    S.pass(w)
    assert(not S.accept(w) and w.job==j and not j.active)
    w=reload(w)
    assert(w.job.uid==j.uid and w.dogSent==1 and not S.accept(w))
    assert(switch(w,"Hitman contracts") and S.accept(w))
    assert(switch(w,"Hitman contracts") and S.completeHunt(w,w.job))
    advance(w,cfg.betweenJobs+1)
    assert(not w.job and w.jobs==1 and w.pending>0)
    assert(switch(w,"Hitman contracts"))
    advance(w,1)
    assert(w.job and w.dogSent==3)
end
do
    local w=new()
    S.contest(w,"S4S")
    local plan=assert(w.plan)
    local clock=w.warAt
    assert(not switch(w,"Gang wars",function() return false end))
    assert(w.plan==plan and w.warAt==clock and not w.features)
    assert(switch(w,"Gang wars"))
    assert(not w.plan and F.on(w,"claims"))
    local quote=assert(lib.orders.quote(w,S,C,plan.site))
    local before=w.families[C.player].funds
    assert(not lib.orders.commit({raidOrder=quote},w,S,C,{},function() error("charged") end))
    S.contest(w,"S4S")
    S.contest(w)
    assert(not w.plan and not w.war and w.families[C.player].funds==before)
    local b=w.bases[3]
    assert(S.takedown(w,3,b.head.uid))
    assert(not switch(w,"Contracts only"))
    assert(switch(w,"Site takeovers"))
    assert(S.secure(w,3,0,cfg.exitRange+1))
    assert(w.bases[3].vacantUntil)
    advance(w,cfg.vacancy+1)
    assert(w.bases[3].owner==C.player)
    assert(not S.takedown(w,4,w.bases[4].head.uid))
    assert(switch(w,"Operation income"))
    local amount=w.pending
    advance(w,cfg.payEvery*10)
    assert(w.pending==amount)
    assert(switch(w,"Operation income"))
    advance(w,cfg.payEvery)
    assert(w.pending==amount+C.sites[3].rate)
    assert(switch(w,"Gang wars"))
    assert(not F.on(w,"claims") and F.on(w,"wars"))
    w.plan={site=3,attacker="M7",at=w.world+10,uid=w.bases[3].head.uid}
    assert(switch(w,"Raids on your crew"))
    assert(not w.plan)
    for n=1,100 do
        S.contest(w)
        assert(not w.war or w.war.site~=3)
        w.war=nil
    end
    S.contest(w)
    local war=assert(w.war)
    assert(not switch(w,"Operations"))
    assert(switch(w,"Gang wars") and w.war==war)
    advance(w,cfg.warWindow+1)
    assert(not w.war)
    assert(switch(w,"Operations"))
    local earned=w.pending
    advance(w,cfg.payEvery*5)
    assert(w.pending==earned and w.bases[3].owner==C.player)
end
do
    local w=new()
    assert(switch(w,"Reprisals") and switch(w,"Drive-bys") and switch(w,"Funerals"))
    S.loss(w,w.bases[3].head,w.bases[3].owner,3)
    assert(not w.losses)
    for i=1,120 do
        S.event(w,0,0,0,nil,nil,false,true,false,true,true)
        local e=assert(w.event)
        assert(e.kind~="Ambush" and e.kind~="Reprisal" and e.kind~="DriveBy")
        w.event=nil
    end
    assert(switch(w,"Street encounters"))
    S.event(w,0,0,0,nil,nil,false,true,false,true,true)
    assert(not w.event and not switch(w,"Drive-bys"))
    assert(switch(w,"Street encounters") and not F.on(w,"drive"))
    assert(switch(w,"Questioning"))
    assert(S.questionChance(w,w.bases[3].head,w.bases[3].owner,"Member","orders",100,{})==0)
end
print("PASS per-slot gameplay choices, held offers, protected campaigns, raid costs, income and contracts-only play")
