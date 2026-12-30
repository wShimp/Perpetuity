local C=require("../src/catalog")
local Connections=require("../src/connections")
local cfg=table.clone(require("../src/config"))
cfg.wars=false
for _,kind in ipairs({"raid","promotion","oust","existing"}) do
    local S=require("../src/sim")(C,cfg)
    local w=S.new(1206)
    w.news={} w.offerAt=1e8
    local m=Connections(C,S,w,{})
    local i=8
    local b=w.bases[i]
    local member=S.identity(w,b.owner)
    local peer=S.identity(w,b.owner)
    for _,person in ipairs({member,peer}) do
        person.grudge=0
        m.peace(person) assert(m.peace(person))
        assert(S.peaceful(person.uid)=="Ally")
    end
    member.wins=10
    if kind=="existing" then
        b.head=member
        m=Connections(C,S,w,{})
    elseif kind=="oust" then
        S.contact(w,i,member)
        w.nextIntrigue=w.world w.rng=3
        assert(S.intrigue(w,C.sites[i].x+1000,C.sites[i].y)==i)
    else
        S.successor(w,i,b.head.uid)
        if kind=="raid" then
            b.head.raid=true
            member.family=b.owner
            w.displaced={member}
        else
            S.contact(w,i,member)
        end
        b.head.due=w.world
        S.update(w,.1,0,0,0,true,false,false)
    end
    assert(b.head==member,kind)
    assert(not S.peaceful(member.uid) and S.peaceful(peer.uid)=="Ally")
    local r=m.view(member.uid)
    assert(r and r.turn and r.turn:find("Used you to take command",1,true),kind)
    for _,row in ipairs(w.links) do
        if row.uid==member.uid then assert(not row.owes and not row.crossed) end
    end
    if kind~="existing" then
        local found=false
        for _,e in ipairs(w.news) do
            if e.actor==member.uid and e.context and e.context:find("used your alliance",1,true) then found=true end
        end
        assert(found,kind.." news")
    end
    Connections(C,S,w,{})
    assert(not S.peaceful(member.uid))
    print("PASS rival command, ally history, no player betrayal or stray warning",kind)
end
