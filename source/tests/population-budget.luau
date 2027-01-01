-- Real itemset bridge contract, offline. Keep full lists for exact ownership
-- and director probes while rotating only the requested slices for combat.
local services=require("../release/Perpetuity/scripts/lib/inperpetuity_content").services
local rt={ready=true,me="player",x=0,y=0,z=0}
local active,items,reads,opens,closes,lookups,missing,malformed=nil,{rt.me},0,0,0,0,{},nil
local function native(k,_,x,y,z,r,set,kind)
    if k=="ITEMSETS::CREATE_ITEMSET" then
        assert(not active)
        opens+=1
        if malformed=="create" then return nil end
        active=opens
        return active
    end
    assert(active)
    if k=="ENTITY::_GET_ENTITIES_NEAR_POINT" then
        assert(x==0 and y==0 and z==0 and set==active and kind==1 and r<=16)
        if malformed=="query" then return nil end
        return #items
    elseif k=="ITEMSETS::GET_ITEMSET_SIZE" then
        assert(x==active)
        if malformed=="size" then return -1 end
        return #items
    elseif k=="ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET" then
        assert(y==active and x>=0 and x<#items and x%1==0)
        reads+=1
        if malformed=="index" then return nil end
        return x+1000
    elseif k=="MISC::_GET_PED_FROM_INDEXED_ITEM" then
        lookups+=1
        if malformed=="lookup" then error("unknown item") end
        return items[x-999]
    elseif k=="ITEMSETS::DESTROY_ITEMSET" then
        assert(active==x)
        active=nil closes+=1
    else error("unexpected native "..k) end
end
local function exists(h) return not missing[h] end
services.population(rt,native,exists,function() end,function() end)
assert(not rt.candidates(0,0,0,16,0,6) and opens==0)
rt.testPopulation(0)
assert(rt.asyncCandidates and reads==1 and opens==closes)
local function probe(offset,count)
    local r,p=reads,lookups
    local list,nextAt,total=rt.candidates(0,0,0,16,offset,count)
    assert(not active and reads-r<=count and lookups-p<=count,"over budget or leaked itemset")
    return list,nextAt,total
end
for n=0,24 do
    table.clear(items)
    for i=1,n do items[i]="actor-"..i end
    for _,limit in ipairs({6,8}) do
        local seen={}
        local offset=91
        for _=1,math.max(1,math.ceil(n/limit)) do
            local list,nextAt,total=probe(offset,limit)
            assert(total==n and #list==math.min(limit,n))
            for i,h in ipairs(list) do
                assert(h==items[(offset+i-1)%n+1],"non-contiguous page")
                seen[h]=true
            end
            assert(nextAt==(if n==0 then 0 else (offset+#list)%n))
            offset=nextAt
        end
        for _,h in ipairs(items) do assert(seen[h],"starved "..h) end
    end
end
-- A duplicate or stale handle consumes its original position in the page.
items[2]=items[1] missing[items[4]]=true
local a,offset,total=probe(0,6)
assert(total==24 and offset==6 and #a==4 and a[2]==items[3] and a[3]==items[5])
local b,nextAt=probe(offset,6)
assert(b[1]==items[7] and nextAt==12)
local all,page=rt.candidates(0,0,0,16)
assert(#all==22 and not page and #rt.asyncCandidates(0,0,0,2)==22)
local before=reads
items[25]="overflow"
assert(not probe(0,6) and reads==before and opens==closes)
items[25]=nil
assert(not probe(-1,6) and not probe(0,0) and not probe(2.5,8) and not probe(0,25) and reads==before)
for _,bad in ipairs({"query","size","index","lookup","create"}) do
    malformed=bad
    assert(not probe(0,6) and opens-closes==(if bad=="create" then 1 else 0),"cleanup on "..bad)
end
print("PASS paged itemsets, raw coverage from 0 to 24, legacy lists, duplicates, invalid handles, overflow and cleanup")
