-- VISE permanently retains each distinct text even after its final release.
local lib=require("../release/Perpetuity/scripts/lib/inperpetuity_content")
local Sfn,C,cfg=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
local S=Sfn(C,cfg)
local words,refs={},{}
local total,serial=0,0
local function nextId() serial+=1 return serial end
local function lease(s)
    if not words[s] then total+=1 words[s]=total end
    local id=words[s]
    refs[id]=(refs[id] or 0)+1
    return id
end
local function release(id)
    assert(refs[id] and refs[id]>0)
    refs[id]-=1
end
local function noop() end
local tracker={add_coord_blip=nextId,add_radius_blip=nextId,remove_blip=noop,tick=noop,cleanup=noop}
local nav={BlipTracker={new=function() return tracker end},COLORS={RED=1}}
local looks={}
local function style(name,spec) looks[name]=spec return nextId() end
local vise={native={call=noop},gameui={text_key=lease,text_key_release=release,map={style_add=style}}}
local function play(start)
    local w=S.new(start)
    for i in ipairs(C.sites) do S.discover(w,i) end
    w.job=nil w.options={sites=true} w.world=0 w.t=0 w.lastCalendar=nil
    local map=lib.mapMarkers(vise,nav,C,noop,S,cfg)
    local function refresh()
        for _=1,14 do map.update(w) end
    end
    -- The same unfinished objectives can span the exit. They stay tracked
    -- without taking ownership early or showing a fictional arrival clock.
    local b=w.bases[1]
    local previous=b.owner
    w.options.sites=false
    w.claim={site=1,tasks="1/2"}
    map.update(w)
    local key=assert(words["Finish site objectives"])
    local pending=looks.operation_Objectives
    assert(pending.sprite==0x84BA40CC and pending.frame_color==0xFF913D)
    assert(refs[key]==1 and map.kind(w,1,1)=="Objectives" and not map.timing(w,1,"Objectives"))
    b.tasks,w.claim="1/2",nil
    refresh()
    assert(b.owner==previous and map.kind(w,1,1)=="Objectives" and refs[key]==1)
    b.tasks=nil
    refresh()
    assert(refs[key]==0)
    w.options.sites=true
    for _,team in ipairs(S.teams) do
        for i,p in ipairs(C.sites) do if not p.retired then w.bases[i].owner=team end end
        refresh()
    end
    for i,p in ipairs(C.sites) do
        if p.retired then continue end
        map.update(w,i)
        w.job={site=i,active=true}
        map.update(w)
        w.job=nil
        w.claim={site=i}
        map.update(w)
        assert(map.timing(w,i,map.kind(w,i))=="on exit" and refs[words["Claim resolves on exit"]]==1)
        w.claim.tasks="1/2"
        map.update(w)
        assert(refs[key]==1 and refs[words["Claim resolves on exit"]]==0)
        w.claim=nil
        w.bases[i].vacantUntil=86400
    end
    refresh()
    assert(looks.operation_Pinned.sprite==0x944E8C34)
    assert(refs[key]==0 and refs[words["Crew arrives within 24h 00m"]]==38)
    w.world=-1 map.refreshTimers(w)
    assert(words["Crew arrival pending"])
    for minute=0,1440 do
        w.world=60*minute
        map.refreshTimers(w)
    end
    assert(words["Crew arrives within 24h 00m"] and words["Crew arrives within 1h 15m"])
    assert(words["Crew arrives in 1h 00m"] and words["Crew arrives in 1m"] and words["Crew arrives now"])
    for _,b in ipairs(w.bases) do b.vacantUntil=nil end
    w.world=0
    refresh()
    for hour=0,47 do
        w.plan={site=1,at=hour*3600}
        map.update(w)
        map.refreshTimers(w)
    end
    w.plan=nil
    w.bases[1].owner="S4S"
    w.war={site=1,attacker="Kolt",ends=181}
    map.update(w)
    assert(words["Turf war"])
    w.bases[1].owner=C.player
    w.war.ends=420
    for second=0,239 do w.t=second map.refreshTimers(w) end
    for m=4,7 do assert(words["Turf war - within "..m.."m"]) end
    w.t=0 w.war.ends=180
    for second=0,180 do w.t=second map.refreshTimers(w) end
    assert(words["Turf war - 3:00"] and words["Turf war - Live"])
    w.war=nil
    for uid=start,start+9999 do
        C.groups.Crew.label="Crew "..uid
        w.bases[1].owner="Crew"
        w.bases[1].head={uid=uid,name="Name "..uid}
        w.job={site=1,uid=uid,active=uid%2==0}
        map.update(w)
        map.leader(w,uid,1,1,2,3)
    end
    assert(words["Leader"] and words["Contract target"])
    map.stop()
    for _,n in pairs(refs) do assert(n==0,"leaked lease") end
end
play(1)
local first=total
play(10001)
assert(first==total and total<=726,"unexpected caption growth "..first.." -> "..total)
print("PASS 38 sites, two complete takeover clocks, 20,000 people and gang names, distinct captions",first,total)

-- Without VISE custom plates the stock override takes a named color hash, not RGB.
do
    local badge
    tracker.add_coord_blip=function(_,x,y,z,opts) badge=opts return nextId() end
    local w=S.new(740)
    for i in ipairs(C.sites) do S.discover(w,i) end
    w.options={sites=false}
    w.claim={site=1}
    local map=lib.mapMarkers({native=vise.native},nav,C,noop,S,cfg)
    map.update(w)
    assert(badge.sprite==0xFCB21626 and badge.color==0xE5F3941E)
    map.stop()
end
print("PASS pending handoff uses GTA's teal clock without a custom plate")
