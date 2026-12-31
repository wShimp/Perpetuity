-- VISE 1.2.2 counts compact JSON across every Story slot, including
-- pre-sharing copies. It exposes keys, but neither usage nor the chosen
-- quota. Measure each loaded value once and update estimates on writes.
local B={}
local MAX,DEFAULT=1048576,65536
local NEWS,REPORTS,JOURNAL="worldNews","encounterReports","inPerpetuityJournalV1"
local rolling={[NEWS]=true,[REPORTS]=true,[JOURNAL]=true}

local function quoted(s)
    if not s:find('[%c"\\]') then return #s+2 end
    local _,esc=s:gsub('[%c"\\]',"")
    local _,hex=s:gsub('[%z\1-\7\11\14-\31]',"")
    return #s+2+esc+4*hex
end
local function size(v)
    local kind=type(v)
    if kind=="string" then return quoted(v),1 end
    if kind~="table" then return #tostring(v),1 end
    local n,nodes=1,1
    for k,x in pairs(v) do
        if type(k)=="string" then n+=quoted(k)+1 end
        local bytes,count=size(x)
        n+=bytes+1
        nodes+=count
    end
    return math.max(2,n),nodes
end
B.size=size

-- One journal block may contain 128 people. Cut only at a record
-- boundary, including when the first block alone exceeds its share.
local function recent(block,space)
    local last=0
    for pos in block:gmatch("()~") do
        if pos>space+1 then break end
        last=pos-1
    end
    if last<2 then return end
    local part=block:sub(1,last)
    if part:sub(1,1)=="!" and not part:find("~%d+!") then part=part:sub(2) end
    if quoted(part)<=space+2 then return part end
end

-- Every rolling collection is newest first. Keep the full session in RAM.
local function fit(name,rows,bytes)
    local n,nodes=1,1
    for i,row in ipairs(rows) do
        local cost,count=size(row)
        if nodes+count>1024 or n+cost+1>bytes then
            local kept=table.move(rows,1,i-1,1,{})
            if name==JOURNAL and type(row)=="string" and nodes<1024 then
                local part=recent(row,bytes-n-3)
                if part then kept[i]=part n+=quoted(part)+1 end
            end
            return kept,math.max(2,n)
        end
        n+=cost+1
        nodes+=count
    end
    return rows,math.max(2,n)
end

function B.open(db,prefix,key,log)
    local sizes={}
    local state={used=2,ceiling=MAX}
    local ok,queue=pcall(db.keys)
    if not ok or type(queue)~="table" then queue={} end
    local function remember(k,bytes)
        local total=if bytes then bytes+#k+4 else 0
        state.used+=total-(sizes[k] or 0)
        sizes[k]=total
    end
    function state.read(k,value)
        remember(k,if value~=nil then size(value) else nil)
    end
    -- At most one previously unseen value per callback. Other campaigns
    -- and archives are only measured. They are never candidates for eviction.
    local function scan()
        while #queue>0 do
            local k=table.remove(queue)
            if sizes[k]==nil then
                local read,v=pcall(db.get,k)
                if read then state.read(k,v) end
                return
            end
        end
        state.scan=nil
    end
    state.scan=scan
    function state.refresh()
        local listed,all=pcall(db.keys)
        if listed and type(all)=="table" then
            queue=all
            remember("PerpetuitySharing1",nil)
            sizes.PerpetuitySharing1=nil
            state.scan=scan
        end
    end
    local function notice()
        if state.rolling then return end
        state.rolling=true
        log("Saving recent history first / "..prefix:sub(1,-2).. " / "..math.ceil(state.used/1024).." KiB estimated across this runner. Check [luau] max_storage_bytes = 1048576 in vise.ini.")
    end
    function state.summary()
        local msg="~"..math.ceil(state.used/1024).." KiB across saves"
        if state.scan then return "Measuring saved data" end
        if state.rolling then return msg.." / rolling history" end
        return msg
    end
    local function write(k,v,n)
        if db.set(k,v)~=true then return false end
        remember(k,n)
        return true
    end
    local function pool()
        local free=state.ceiling-state.used
        for h in pairs(rolling) do free+=(sizes[prefix..h] or 0)-#prefix-#h-4 end
        return free
    end
    local function reserve()
        return math.clamp(math.floor(pool()/5),2048,65536)
    end
    local function available(k)
        return state.ceiling-state.used+(sizes[k] or 0)-#k-4-reserve()
    end
    -- A refusal alone is ambiguous. Require a growing write and enough
    -- measured data to plausibly fill a stock store before adapting.
    local function pressure(k,bytes)
        local before=state.used-(sizes[k] or 0)
        local projected=before+bytes+#k+4
        return projected>state.used and projected>=DEFAULT-512
    end
    -- Reserve half of a tight history budget for People and a quarter
    -- each for news and detailed reports. Unused shares are borrowable.
    local function share(name,growth)
        local free=pool()-reserve()-(growth or 0)
        return math.max(0,math.floor(free/(if name==JOURNAL then 2 else 4)))
    end
    -- Shrink only committed rolling windows on this campaign. The active
    -- session keeps its full lists. Restore prior windows if a refusal
    -- persists, e.g. a key-specific failure unrelated to free space.
    local function rebalance(k,v,n)
        local changed={}
        local growth=if k==prefix..key then n+#k+4-(sizes[k] or 0) else 0
        if growth>0 then
            local room=state.ceiling-state.used
            for h in pairs(rolling) do
                room+=math.max(0,(sizes[prefix..h] or 0)-#prefix-#h-6)
            end
            if room<growth then return false end
        end
        local function attempt()
            if state.ready then
                for _,name in ipairs({NEWS,JOURNAL,REPORTS}) do
                    if available(k)>=n then break end
                    local h=prefix..name
                    local bytes=(sizes[h] or 0)-#h-4
                    local limit=share(name,growth)
                    if h==k or bytes<=limit then continue end
                    local rows=db.get(h)
                    if type(rows)~="table" or #rows==0 or size(rows)~=bytes then continue end
                    local smaller,m=fit(name,rows,math.max(limit,bytes-(n-available(k))))
                    if m<bytes and write(h,smaller,m) then
                        table.insert(changed,{h,rows,bytes})
                    end
                end
            end
            return write(k,v,n)
        end
        local ok,done=pcall(attempt)
        if ok and done then notice() return true end
        for _,prior in ipairs(changed) do
            local restored,result=pcall(write,table.unpack(prior))
            if not restored or not result then log("History restore failed / "..prior[1]) end
        end
        if not ok then error(done) end
        return false
    end
    local function history(name,k,rows)
        local function window()
            return fit(name,rows,math.max(available(k),share(name)))
        end
        local value,n=window()
        if n>available(k) and n>2 then
            return rebalance(k,value,n)
        end
        if write(k,value,n) then
            if value~=rows then notice() end
            return true
        end
        if not pressure(k,n) then return false end
        local old=state.ceiling
        state.ceiling=math.min(old,math.max(DEFAULT,state.used))
        local less,m=window()
        if rebalance(k,less,m) then return true end
        state.ceiling=old
        return false
    end
    function state.set(name,v)
        local k=prefix..name
        if rolling[name] and type(v)=="table" then return history(name,k,v) end
        local n,nodes=size(v)
        if write(k,v,n) then return true end
        if name==key and nodes<=1024 and state.ready and pressure(k,n) then
            local previous=state.ceiling
            state.ceiling=math.min(previous,math.max(DEFAULT,state.used))
            if rebalance(k,v,n) then return true end
            state.ceiling=previous
        end
        return false
    end
    return state
end
return B
