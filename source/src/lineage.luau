-- Build the family record at the same boundary as the site ledger. A site
-- that enters escrow belongs to neither side until the claim actually clears.
local L={}
local store=Archive or require("./archive")
local motors=Vehicles or require("./vehicles")
local live=setmetatable({},{__mode="k"})
local function occupant(b)
    return if b.owner=="Vacant" or not b.head or b.head.due then 0 else b.head.uid or 0
end
local function write(w,state,id,kind,site,who,other)
    local a=state[id]
    if not a then return end
    a.peak=math.max(a.peak,a.count)
    if kind=="lost" or kind=="out" then a.loss+=1 end
    if kind=="gain" or kind=="first" or kind=="return" then a.gain+=1 end
    store.append(w,"family",id,{at=math.floor(w.world),kind=kind,site=site,count=a.count,
        peak=a.peak,gain=a.gain,loss=a.loss,other=other,uid=who and who.uid,name=who and who.name})
end
function L.bind(w,S,C)
    live[w]=nil
    if not store.enabled(w) then return end
    local state={posts={}}
    for _,id in ipairs(S.teams) do
        state[id]={count=0,peak=0,gain=0,loss=0}
    end
    for i,b in ipairs(w.bases) do
        if C.sites[i].retired then continue end
        local a=state[b.owner]
        if a then a.count+=1 end
        state.posts[i]={owner=b.owner,uid=occupant(b),name=b.head and b.head.name}
    end
    for _,id in ipairs(S.teams) do
        local rows=store.page(w,"family",id,0,1)
        local prev=rows[1]
        local a=state[id]
        if prev then
            a.peak=math.max(a.count,prev.peak or prev.count)
            a.gain,a.loss=prev.gain or 0,prev.loss or 0
        end
        if not prev or prev.count~=a.count then
            write(w,state,id,if prev then "recount" else "start",0)
        end
    end
    live[w]=state
end
function L.promoted(w,i)
    local state=live[w]
    local b=w.bases[i]
    if state and state.posts[i] and occupant(b)~=0 then
        write(w,state,b.owner,"boss",i,b.head)
    end
end
function L.changed(w,i,S)
    local state=live[w]
    local old=state and state.posts[i]
    if not old then return end
    local b=w.bases[i]
    local id,uid=b.owner,occupant(b)
    local a,z=state[old.owner],state[id]
    if old.owner~=id then
        if a then
            a.count-=1
            write(w,state,old.owner,if a.count==0 then "out" else "lost",i,nil,id)
        end
        if z then
            z.count+=1
            local kind=if z.count>1 then "gain" elseif z.peak>0 then "return" else "first"
            write(w,state,id,kind,i,nil,old.owner)
        end
    elseif uid~=old.uid and z then
        if uid==0 then write(w,state,id,"vacancy",i,old)
        elseif S and S.rank(w,i)=="Boss" then L.promoted(w,i)
        else write(w,state,id,"head",i,b.head) end
    end
    old.owner,old.uid,old.name=id,uid,b.head and b.head.name
end
function L.available(w)
    return live[w]~=nil
end
local function describe(w,C,S,j,id,r)
    if r.kind=="start" then return "First record", "Began tracking this organization" end
    if r.kind=="recount" then return "New count","Operations checked on loading the campaign" end
    local b=w.bases[r.site]
    local known=b and S.mapKnown(w,r.site)
    local place=if known then C.sites[r.site].label else "Undiscovered site"
    if r.kind=="head" or r.kind=="vacancy" or r.kind=="boss" then
        local reveal=known and (id==C.player or (j and j.index and j.index[r.uid])
            or (b.head and b.head.uid==r.uid and S.located(w,r.site)))
        local who=if reveal and r.name then r.name.."  /  " else ""
        return if r.kind=="boss" then "New boss" elseif r.kind=="head" then "New site leader" else "Post vacated",who..place
    end
    local gain=r.kind=="gain" or r.kind=="first" or r.kind=="return"
    local other=r.other and r.other~="Vacant" and C.groups[r.other]
    local side=if other and known then (if gain then " from " else " to ")..other.label else ""
    local label=if r.kind=="out" then "Last site lost" elseif r.kind=="return" then "Comeback"
        elseif r.kind=="first" then "First foothold" elseif gain then "Gained" else "Lost"
    if gain and r.count>1 and r.count==r.peak then label="Gained  /  Peak territory" end
    return label,place..side
end
-- One bounded query serves both layouts. Offset 0 always means newest.
function L.view(w,S,C,j,id,cursor)
    local a=live[w] and live[w][id]
    if not a then return end
    local cars,n,k=motors.history(w,"family."..id,if cursor.cars then cursor.at else 0,if cursor.cars then 4 else 1)
    local vehicle=cursor.cars and n>0
    local rows,total,offset=cars,n,k
    if not vehicle then rows,total,offset=store.page(w,"family",id,cursor.at,4) end
    local v={rows={},at=offset,total=total,vehicles=n>0,cars=vehicle,
        title=C.groups[id].label,summary=a.count..(if a.count==1 then " site now" else " sites now").."    /    Peak "..a.peak.."    /    "..a.gain.." gained    /    "..a.loss.." lost"}
    for i,r in ipairs(rows) do
        local kind,detail
        if vehicle then kind,detail="Vehicle",r.text
        else kind,detail=describe(w,C,S,j,id,r) end
        v.rows[i]={age=S.city.age(w.world-r.at),kind=kind,text=detail,count=r.count}
    end
    v.range=(offset+1).."–"..(offset+#rows).." of "..total
    return v
end
function L.move(c,d,delta,toggle)
    if toggle and d.vehicles then c.cars=not d.cars c.at=0
    else c.at=math.clamp(d.at+delta,0,math.max(0,d.total-4)) end
end
return L
