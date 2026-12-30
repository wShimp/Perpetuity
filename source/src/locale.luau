-- Localize output only. Never use translated strings for persistence,
-- hotkey detection, journal lookup, combat flags or event routing.
local L={code="en"}
local index,phrases,protected,cache={},nil,{},{}
local cached=0
local function add(k,v)
    local word=k:match("^([%a][%w']*)")
    if not word then return end
    local bucket=phrases[word]
    if not bucket then bucket={} phrases[word]=bucket end
    table.insert(bucket,{k,v})
end
local function reset()
    table.clear(cache)
    cached=0
end
function L.protect(name)
    if type(name)=="string" and #name>0 and not protected[name] then
        protected[name]=true
        reset()
    end
end
function L.select(lang,C)
    local code=if lang=="fr" or lang=="es" then lang else "en"
    if code~=L.code then
        L.code=code
        table.clear(index)
        phrases=nil
        if code~="en" then
            phrases={}
            local slot=if code=="fr" then 1 else 2
            for _,pack in ipairs(catalogs) do
                for source,translations in pairs(pack) do
                    local value=translations[slot]
                    if type(value)=="string" and value~="" then
                        index[source]=value
                        if #source<=300 then add(source,value) end
                    end
                end
            end
            for _,bucket in pairs(phrases) do
                table.sort(bucket,function(a,b) return #a[1]>#b[1] end)
            end
        end
    end
    reset()
    table.clear(protected)
    if C then
        for _,site in ipairs(C.sites) do
            L.protect(site.label) L.protect(site.storefront)
        end
        for id,g in pairs(C.groups) do
            if id~="Vacant" and id~="Independent" and g.label~="Your crew" then L.protect(g.label) end
        end
    end
end
-- Composite bulletins contain numeric values, place names and live records.
-- Greedy phrase matches use word boundaries, not a sequence of substitutions.
function L.text(s)
    if not phrases or type(s)~="string" or s=="" or protected[s] then return s end
    if index[s] then return index[s] end
    local known=cache[s]
    if known then return known end
    if not s:find("%a") or #s>1800 then return s end
    local i,last,parts=1,1,{}
    while i<=#s do
        local a,b,word=s:find("([%a][%w']*)",i)
        if not a then break end
        i=b+1
        local bucket=phrases[word]
        if not bucket or (a>1 and s:sub(a-1,a-1):find("[%w_\128-\255]")) then continue end
        for _,entry in ipairs(bucket) do
            local k,v=entry[1],entry[2]
            local stop=a+#k
            if stop>#s+1 or s:sub(a,stop-1)~=k then continue end
            if k:sub(-1):find("%w") and s:sub(stop,stop):find("[%w_\128-\255]") then continue end
            table.insert(parts,s:sub(last,a-1))
            table.insert(parts,v)
            i=stop last=i
            break
        end
    end
    table.insert(parts,s:sub(last))
    local result=table.concat(parts)
    if cached>=1200 then reset() end
    cache[s]=result cached+=1
    return result
end
return L
