local C=require("../src/catalog")
local city=require("../src/chronicle")(C,{})
local draw=require("../src/atlas")
local Mail=require("../src/mail")
-- Freeze a copy right down to individual leaders so a reader writing even
-- the same value back to the campaign would fail the test.
local function frozen(v)
    if type(v)~="table" then return v end
    local copy={}
    for k,x in pairs(v) do copy[k]=frozen(x) end
    return table.freeze(copy)
end
local function read(w)
    local a=city.overview(frozen(w))
    local first,now=0,0
    for id,n in pairs(a.counts) do
        first+=a.starting[id]
        now+=n
    end
    assert(first==38 and now==38 and not a.owners[14])
    return a
end
-- Exercise actual sim hooks as well as the synthetic stress test below.
do
    local S=require("../src/sim")(C,require("../src/config"))
    local r=S.new(81)
    r.news={}
    r.world=90000
    assert(S.change(r,3,"Crew",r.bases[3].head.uid,"Turf"))
    local waiting=S.city.overview(r)
    assert(waiting.counts.Vacant==1 and waiting.transfers==0 and waiting.moves[3]==0)
    r.world=r.bases[3].vacantUntil
    S.update(r,0,0,0)
    local before=r.rng
    local settled=S.city.overview(r)
    assert(settled.owners[3]=="Crew" and settled.counts.Vacant==0 and settled.transfers==1)
    assert(settled.moves[3]==1 and settled.touched==1 and r.rng==before)
    assert(S.change(r,3,"M7",r.bases[3].head.uid,"Dispute"))
    local a=S.city.overview(r)
    assert(a.owners[3]=="M7" and a.transfers==2 and a.moves[3]==2)
    r.world=r.bases[3].head.due
    S.update(r,0,0,0)
    assert(S.city.overview(r).transfers==2)
end
local function world()
    local w={recordFrom=0,world=7200,bases={},feed={}}
    for i,s in ipairs(C.sites) do
        w.bases[i]={owner=s.owner,head={uid=i,name="Test "..i}}
    end
    return w
end
local function change(w,i,id)
    city.track(w,i)
    w.bases[i].owner=id
    w.bases[i].head.uid+=100
    city.track(w,i)
end
local w=world()
local start=read(w)
assert(start.transfers==0 and not start.partial and not start.hot and not w.turfCounts and not w.turf)
for id,n in pairs(start.starting) do assert(n==start.counts[id]) end
w.world=10000
change(w,1,"Vacant")
local vacant=read(w)
assert(vacant.transfers==0 and vacant.touched==0 and vacant.counts.Vacant==1)
change(w,1,"Crew")
local first=read(w)
assert(first.transfers==1 and first.touched==1 and first.counts.Crew==1 and first.starting.Crew==0)
change(w,39,"S4S")
local latest=read(w)
assert(latest.transfers==2 and latest.touched==2 and latest.ties==2)
assert(latest.moves[1]==1 and latest.moves[39]==1 and latest.owners[39]=="S4S")
-- Upgrade from an intact rolling ledger, including the vacancy pair.
local intact=table.clone(w)
intact.turfCounts=nil
local migrated=read(intact)
assert(not migrated.partial and migrated.transfers==2 and migrated.moves[1]==1)
for _=1,10 do change(w,1,"Crew") end
assert(#city.timeline(w,1)==6 and read(w).transfers==2)
w.world=12000
change(w,2,"FinalChapter")
assert(read(w).transfers==3)
-- Legacy ledgers with a truncated first site and an earlier second site.
local old=world()
old.recordFrom=7200
local unknown=read(old)
assert(unknown.partial and unknown.transfers==0)
for k=1,8 do
    old.world+=60
    change(old,if k==1 then 2 else 1,if k%2==1 then "M7" else "Kolt")
end
old.turf,old.turfSeq,old.turfStart,old.turfCounts=nil,nil,nil,nil
local baseline=read(old)
assert(not old.turf and baseline.partial and baseline.transfers==5 and baseline.moves[1]==5)
change(old,1,"Guardia")
assert(read(old).partial and read(old).transfers==6)
-- Taking back the starting sites does not cancel either takeover.
local contested=world()
for _,i in ipairs({1,2}) do
    change(contested,i,"Crew")
    change(contested,i,C.sites[i].owner)
end
local tie=read(contested)
assert(tie.transfers==4 and tie.touched==2 and tie.ties==2 and tie.peak==2 and tie.counts.Crew==0)
change(contested,1,"Crew")
local hot=read(contested)
assert(hot.hot==1 and hot.peak==3 and hot.ties==1 and hot.transfers==5)
-- Every retained map must match a real world, including after the rolling limit.
local snapshots={}
local active={}
local expected=table.clone(read(w).moves)
for i,s in ipairs(C.sites) do if not s.retired then table.insert(active,i) end end
for k=1,240 do
    w.world+=7200.5
    local i=active[k%#active+1]
    local id=C.rivals[k%#C.rivals+1]
    if w.bases[i].owner==id then id=C.rivals[(k+1)%#C.rivals+1] end
    change(w,i,id)
    expected[i]+=1
    local snap={}
    for _,j in ipairs(active) do snap[j]=w.bases[j].owner end
    snapshots[k]=snap
end
local saved=Mail.storage(w)
Mail.restore(saved)
assert(#saved.turf<=1152 and city.atlas(saved).total==97)
local lifetime=read(saved)
assert(not lifetime.partial and lifetime.transfers==243 and lifetime.touched==38)
for _,i in ipairs(active) do assert(lifetime.moves[i]==expected[i]) end
for n=0,96 do
    local a=city.atlas(saved,n)
    local total=0
    for _,count in pairs(a.counts) do total+=count end
    assert(total==38 and not a.owners[14] and a.at==math.floor(12000+7200.5*(240-n)))
    for i,id in pairs(snapshots[240-n]) do assert(a.owners[i]==id) end
end
-- On a pre-counter save only the last 96 events can be reconstructed.
-- New takeovers must add to that lower bound, including after saving again.
saved.turfCounts=nil
local partial=read(saved)
assert(partial.partial and partial.transfers==96)
change(saved,1,"Crew")
local upgraded=Mail.storage(saved)
Mail.restore(upgraded)
assert(read(upgraded).partial and read(upgraded).transfers==97)
local function render(a)
    local pins,words={},{}
    local rings=0
    local function bounds(x,y) assert(x>=0 and x<=1440 and y>=116 and y<786) end
    local function rect(x,y,w,h,c)
        assert(c and w>0 and h>0)
        bounds(x,y)
        bounds(x+w,y+h)
    end
    local function dot(x,y,r,c)
        if r==10 and x~=64 then rings+=1 end
        if r==6.5 and x<672 then
            -- All pins stay at their geographic centers, even when close together.
            -- The zoom view expands clusters without changing coordinates.
            local i=0
            local matched=false
            for _,site in ipairs(C.sites) do
                if site.retired then continue end
                i+=1
                if i==#pins+1 then
                    local u=70+1.65*(152+(site.x+2722)*.01925)
                    local z=137+1.65*(190+(1084-site.y)*.01925)
                    matched=math.abs(x-u)<.001 and math.abs(y-z)<.001
                    break
                end
            end
            assert(matched,"misplaced operation")
            table.insert(pins,{x,y})
        end
        rect(x-r,y-r,r*2,r*2,c)
    end
    local function font(size) return size end
    local function label(s,x,y,w,c,f)
        assert(s)
        words[s]=true
        rect(x,y,w,f,c)
    end
    draw({sites=C.sites,atlas=a},rect,dot,bounds,label,font,font,C.groups,{},{},1,1,1,1,1,1,1)
    assert(words["Territory history"] and words["CAMPAIGN"] and words["38 operations"])
    assert(words.START and words.NOW and words.NET and #pins==38 and rings==a.touched)
    assert(words[if a.partial then "Earlier transfers are missing from this save." else "A takeover counts once the new owner moves in."])
    return words
end
assert(render(start)["No sites have changed hands"])
assert(render(vacant)["Awaiting a new owner   /   1"])
local once=render(first)
assert(once["1 takeover across 1 site"] and once["+1"] and once["-1"])
assert(render(tie)["2 sites tied   /   2 takeovers each"])
assert(render(hot)[C.sites[1].label.."   /   3 takeovers"])
assert(render(lifetime)["243 takeovers across 38 sites"])
assert(render(unknown)["No takeovers on record"])
assert(render(partial)["At least 96 takeovers across 38 sites"])
print("PASS 243 lifetime takeovers, 38 pins, single handoffs, ties, immutable reads, partial migrations and save/load")
