-- Campaign-level checks. The runtime provides the clear/on-foot/peaceful signal.
local C=require("../src/catalog")
local Links=require("../src/connections")
local Mail=require("../src/mail")
local cfg=table.clone(require("../src/config"))
cfg.wars=false
local function copy(v)
    if type(v)~="table" then return v end
    local t={}
    for k,x in pairs(v) do t[k]=copy(x) end
    return t
end
local function setup(quiet)
    local S=require("../src/sim")(C,cfg)
    local w=S.new(81)
    local m=Links(C,S,w,{})
    local order=S.command(w,"S4S")
    local target,source=order[3],order[4]
    local b=w.bases[source]
    local p=S.identity(w,b.owner)
    p.grudge=0
    S.contact(w,source,p)
    w.seek=w.bases[target].head.uid
    local e={kind=if quiet then "Reunion" else "Meeting",quiet=quiet,site=source,
        uid=b.head.uid,person=p.uid,owner=b.owner,approached=true}
    assert(S.sought(w,e)==target and not S.informed(w,target))
    return S,w,m,p,e,{},target
end
for _,ally in ipairs({false,true}) do
    local S,w,m,p,e,v,i=setup(ally)
    local uid=w.seek
    if ally then
        m.peace(p)
        assert(m.status(p.uid)=="Truce")
        assert(not S.listen(w,e,v,true))
        w.t+=4
        assert(not S.listen(w,e,v,true) and not v.listening)
        assert(m.peace(p) and m.status(p.uid)=="Ally")
    end
    assert(not S.listen(w,e,v,true))
    w.t+=2.9
    assert(not S.listen(w,e,v,true))
    assert(not S.listen(w,e,v,false) and not v.listening)
    w.t+=5
    assert(not S.listen(w,e,v,true))
    w.t+=2
    assert(not S.listen(w,e,v,true) and w.seek==uid)
    w.t+=1
    local at,line,tip=S.listen(w,e,v,true)
    assert(at==i and tip and line:find(C.sites[i].label,1,true))
    assert(not w.seek and S.informed(w,i) and S.mapKnown(w,i) and not S.discovered(w,i))
    m.lead(p,i,ally)
    if ally then m.peace(p,true) end
    local note=m.view(p.uid)
    local detail=if ally then note.latest else note.first
    assert(detail:find(if ally then "Shared a lead" else "You overheard",1,true))
    assert(detail:find(C.sites[i].label,1,true))
    w.t+=6
    assert(v.heard and not S.listen(w,e,v,true))
    local save=copy(Mail.storage(w))
    Mail.restore(save)
    Mail.init(save)
    assert(S.valid(save) and S.informed(save,i) and not save.seek)
    local restored=Links(C,S,save,{}).view(p.uid)
    assert((if ally then restored.latest else restored.first)==detail)
    save.bases[i].head.uid+=999
    assert(not S.informed(save,i))
end
for _,mode in ipairs({"other family","claim","active job","stale source","stale target","missing speaker","vacant","succession","self"}) do
    local S,w,m,p,e,v,i=setup(true)
    m.peace(p) m.peace(p)
    assert(not S.listen(w,e,v,true))
    local b=w.bases[i]
    if mode=="other family" then b.owner="M7"
    elseif mode=="claim" then w.claim={site=i}
    elseif mode=="active job" then w.job={active=true,site=e.site,uid=e.uid}
    elseif mode=="stale source" then e.uid+=9000
    elseif mode=="stale target" then b.head.uid+=9000
    elseif mode=="missing speaker" then e.person+=9000
    elseif mode=="vacant" then b.vacantUntil=w.world+600
    elseif mode=="succession" then b.head.due=w.world+600
    elseif mode=="self" then w.seek=e.person end
    local sought=w.seek
    w.t+=4
    assert(not S.sought(w,e) and not S.listen(w,e,v,true),mode)
    assert(w.seek==sought and not b.tipUid and not v.heard,mode)
end
do
    local S,w,_,_,e,v,i=setup(false)
    assert(not S.listen(w,e,v,true))
    w.t+=3
    w.seek=nil
    assert(not S.listen(w,e,v,true),"changing targets must restart the timer")
    w.t+=3
    local at,line,tip=S.listen(w,e,v,true)
    assert(at==e.site and not tip and line:find(C.sites[e.site].label,1,true))
    assert(not S.informed(w,i))
end
-- A meeting can still mention its own address without resolving a separate hunt.
for _,mode in ipairs({"different family","active job","other encounter","not approached","field"}) do
    local S,w,_,_,e,v,i=setup(false)
    local canTalk=mode=="different family" or mode=="active job"
    if mode=="different family" then
        i=S.command(w,"M7")[1]
        w.seek=w.bases[i].head.uid
    elseif mode=="active job" then w.job={active=true,site=e.site,uid=e.uid}
    elseif mode=="other encounter" then e.kind="Walk"
    elseif mode=="not approached" then e.approached=nil
    elseif mode=="field" then e.field=true end
    local sought=w.seek
    assert(not S.listen(w,e,v,true))
    w.t+=4
    local at,_,tip=S.listen(w,e,v,true)
    if canTalk then assert(at==e.site,mode) else assert(not at and not v.listening,mode) end
    assert(not tip and w.seek==sought and not S.informed(w,i),mode)
end
-- An interrupted session can resume a saved search, never a half-heard tip.
do
    local S,w,_,_,e,v,i=setup(false)
    assert(not S.listen(w,e,v,true))
    w.t+=2
    local save=copy(Mail.storage(w))
    Mail.restore(save)
    Mail.init(save)
    assert(S.valid(save) and save.seek==w.seek and not S.informed(save,i))
    local fresh={}
    save.t+=10
    assert(not S.listen(save,e,fresh,true))
    save.t+=3
    assert(S.listen(save,e,fresh,true)==i and not save.seek)
end
print("PASS three-second meetings and ally tips, interrupted and stale leads, memory and reload")
