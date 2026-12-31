-- Offline People archive stress fixture. Use real codecs but never touch player data.
local Journal=require("../src/history")
local R=require("../src/records")
local Vault=require("../src/vault")
local rows,tx={},nil
local store={native=true}
local reads,writes=0,0
function store.get(k)
    if k:match("^people%.") then reads+=1 end
    local raw=(tx or rows)[k]
    if raw then return Vault.decode(raw) end
end
function store.set(k,v)
    if k:match("^people%.") then writes+=1 end
    assert(tx)[k]=Vault.encode(v)
    return true
end
function store.remove(k)
    assert(tx)[k]=nil
    return true
end
local w={}
R.bind(w,store)
local function bounded(j)
    local pages=0
    for _,b in ipairs(j.blocks) do
        if rawget(b,"data") then pages+=1 end
    end
    assert(pages<=8 and #j.hot<=8,"clean People pages still resident: "..pages)
end
local function flush(j,rollback)
    tx=table.clone(rows)
    writes=0
    assert(R.writePeople(j))
    if not rollback then
        rows=tx
        R.saved(w,j)
        bounded(j)
    end
    tx=nil
end
local function open()
    local j=Journal.new(store,nil,true)
    while j.loading do j:loadNext(4) end
    assert(not j.locked)
    bounded(j)
    return j
end
local count=128*101
local function name(id) return string.format("Márquez %05d",id) end
local function person(id)
    local f=id%3
    return {uid=id,name=name(id),t=id,site=0,
        owner=if f==1 then "Civilian" elseif f==2 then "Animal" else "North",
        status=if id%7==0 then "Dead" else "Met",
        role=if f==1 then "Local" elseif f==2 then "Cat" else "Captain"}
end
local j=open()
for id=1,count do
    assert(j:record(person(id)))
    if id%512==0 then flush(j) end
end
flush(j)
j=open()
assert(j.total==count)
local function check(uid)
    assert(j.index[uid] and j.names[name(uid):lower()])
    local row=assert(j:lookup(uid))
    assert(row.uid==uid and row.name==name(uid))
end
for id=1,count,127 do check(id) end
check(count)
local before=reads
for _=1,100 do check(1) end
assert(reads-before<=1,"repeated lookup fetched the same block")
local page,n=j:page("All",count-2,3)
assert(n==count and #page==3 and page[3].uid==1)
local dead,total=j:page("Dead",math.floor(count/7),2)
assert(total==math.floor(count/7) and #dead==1 and dead[1].uid==7)
local function find(filter,sort,family,rank,first)
    for _=1,300 do
        local result,size,busy=j:find({groups={North={label="North"}}},{"North"},
            {filter=filter,order=sort,family=family,rank=rank},first,5)
        if not busy then return result,size end
    end
    error("query did not finish")
end
local sorted,size=find(1,2,1,1,count-3)
assert(size==count and #sorted==4 and sorted[4].uid==count)
local captains,size=find(2,2,2,3,1)
assert(size==math.floor(count/3) and captains[1].uid==3 and captains[5].uid==15)
j.rivalIds={[1]=true,[7]=true,[count]=true}
local rivals,nr=find(6,1,1,1,1)
assert(nr==2 and rivals[1].uid==count and rivals[2].uid==1)
local zombie=person(7)
zombie.status="Met" zombie.t=count+7
assert(not j:record(zombie))
bounded(j)
-- Touch all 101 pages between saves. Do not resurrect any dead rows.
local edited={}
for id=1,count,128 do
    local who=if id%7==0 then id+1 else id
    local row=person(who)
    row.t=count+who row.status="Wounded"
    assert(j:record(row))
    table.insert(edited,who)
end
flush(j,true)
assert(j.dirty and open():lookup(1).status=="Met")
for _,id in ipairs(edited) do assert(j:lookup(id).status=="Wounded") end
flush(j)
j=open()
assert(j.total==count)
for _,id in ipairs(edited) do assert(j:lookup(id).status=="Wounded") end
-- A single edit must not rewrite all of the cold pages.
local one=person(4)
one.t=count*3 one.status="Wounded"
assert(j:record(one))
flush(j)
assert(writes<=3,"single change rewrote the archive")
j=open()
check(4)
assert(j:page("All",1,1)[1].uid==4)
assert(j:lookup(4).status=="Wounded" and j.total==count)
local sparse=writes
-- Distinct names with the same 32-bit bucket. Reservation must compare
-- the decoded candidate, even after cold eviction and a duplicate name.
local a,b="xejbnzmcne","ampiqeqpvd"
local function rename(id,n,t)
    local p=person(id)
    p.name=n p.status="Met" p.t=t
    assert(j:record(p))
end
rename(count+1,a,count*4)
flush(j)
j=open()
assert(j.names[a] and not j.names[b])
rename(count+2,b,count*4+1)
rename(count+3,a,count*4+2)
for id=count+4,count+128*12 do rename(id,name(id),count*4+id) end
flush(j)
j=open()
assert(j.names[a] and j.names[b])
rename(count+1,"First Renamed",count*8)
assert(j.names[a] and j.names[b])
rename(count+3,"Second Renamed",count*8+1)
assert(not j.names[a] and j.names[b])
-- Revisit an entire old block, discarding its obsolete disk key.
local old=j.index[count+512]
local oldKey="people."..old.id
local ids={}
for uid in old.data:gmatch("~(%d+)|") do table.insert(ids,tonumber(uid)) end
assert(#ids==128)
for _,uid in ipairs(ids) do rename(uid,"Moved "..uid,count*9+uid) end
flush(j)
assert(not rows[oldKey])
j=open()
for _,uid in ipairs(ids) do assert(j:lookup(uid).name=="Moved "..uid) end
assert(not j.names[a] and j.names[b])
print("PASS 8-page native People cache, cold reads, sorting, rollback, sparse edits, compaction and name collisions",j.total,sparse)
-- Sixteen neighboring sort results can span sixteen different pages.
-- Runtime decorates each row in place, so a cache must keep pristine rows.
for id=1,16*128 do
    local uid=count+128*12+id
    rename(uid,if id%128==0 then string.format("000 %02d",id/128) else name(uid),count*12+id)
end
flush(j)
j=open()
local function wall()
    local q={filter=1,order=2,family=1,rank=1}
    for _=1,300 do
        local group,_,busy=j:find({groups={}}, {},q,1,16)
        if busy then continue end
        assert(#group==16 and group[1].name=="000 01" and group[16].name=="000 16")
        group[1].name="Decorated"
        return
    end
    error("wall did not finish")
end
wall()
local start=reads
wall()
bounded(j)
assert(reads==start,"repeated sorted viewport should not re-read any page")
local shifted=j:find({groups={}}, {},{filter=1,order=2,family=1,rank=1},2,16)
assert(#shifted==16 and shifted[1].name=="000 02" and reads-start<=1)
print("PASS 16 scattered sorted rows, no repeat reads, one-row scroll reads",reads-start)
-- Compare the negotiated worker path against the local sorter. Include
-- multi-byte names, ties, delayed delivery and crossing reply boundaries.
local worker,polls,pages,packets={},0,0,0
local function send(op,k,body)
    if op=="Start" then worker={} polls=0
    elseif op=="Rows" then
        assert(#body<=3800 and utf8.len(body))
        packets+=1
        local i=1
        while i<=#body do
            local sep=assert(body:find(":",i,true))
            local stop=sep+tonumber(body:sub(i,sep-1))
            local last=assert(body:find(";",stop+1,true))
            table.insert(worker,{name=body:sub(sep+1,stop),id=body:sub(stop+1,last-1),n=#worker+1})
            i=last+1
        end
    elseif op=="Finish" then
        table.sort(worker,function(a,b)
            if a.name==b.name then return a.n<b.n end
            return a.name<b.name
        end)
    elseif op=="Page" then
        polls+=1
        if polls==1 then return "pending" end
        pages+=1
        local ids={tostring(#worker)}
        for i=tonumber(k),math.min(#worker,tonumber(k)+95) do table.insert(ids,worker[i].id) end
        return table.concat(ids," ")
    else error(op) end
end
local function compare(order,filter)
    local cursor={filter=filter,order=order,family=1,rank=1}
    local function query(first,limit)
        for _=1,300 do
            local rr,sz,busy=j:find({groups={North={label="North"}}},{},cursor,first,limit)
            if not busy then
                local ids={tostring(sz)}
                for _,item in ipairs(rr) do table.insert(ids,tostring(item.uid)) end
                return table.concat(ids,",")
            end
        end
        error("stalled query")
    end
    local windows={{1,16},{2,16},{89,28},{501,200},{j.total-1,8},{1,16}}
    j.search=nil store.order=nil
    local expected={}
    for i,pos in ipairs(windows) do expected[i]=query(pos[1],pos[2]) end
    j.search=nil store.order=send
    for i,pos in ipairs(windows) do
        local calls=pages
        assert(query(pos[1],pos[2])==expected[i])
        if i==2 and #worker>=17 then assert(pages==calls) end
    end
    assert(j.search.stream and #j.search.keys==0)
    bounded(j)
end
compare(2,1) compare(3,2) compare(4,1)
assert(packets>100)
store.order=nil j.search=nil
print("PASS worker parity, ties, filters, packet boundaries and delayed results")
-- Missing cold blocks must stop writes instead of becoming empty rows.
local uid,cold
for id=1,j.total do
    local b=j.index[id]
    if b and not rawget(b,"data") then uid,cold=id,b break end
end
assert(cold)
rows["people."..cold.id]=nil
assert(not pcall(j.lookup,j,uid) and j.locked and not j:save())
print("PASS missing cold page locks writes")
