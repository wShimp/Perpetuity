-- Localize output only. Never use translated strings for persistence,
-- hotkey detection, journal lookup, combat flags or event routing.
local L={code="en"}
local words,stories,letters=catalogs[1],catalogs[2],catalogs[3].entries or catalogs[3]
local lengths=catalogs[3].lengths or {}
local slot=nil
local protected,cache={},{}
local cached=0
local function entry(s)
    return (if #s<38 then words[s] else stories[s]) or letters[s]
end
local function reset()
    table.clear(cache)
    cached=0
end
function L.protect(name)
    if type(name)=="string" and #name>0 and not protected[name] then
        protected[name]=true
    end
end
function L.select(lang,C)
    local code=if lang=="fr" or lang=="es" then lang else "en"
    L.code=code
    slot=if code=="fr" then 1 elseif code=="es" then 2 else nil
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
    if not slot or type(s)~="string" or s=="" or protected[s] then return s end
    local pair=entry(s)
    if pair then return pair[slot] end
    local known=cache[s]
    if known then return known end
    if not s:find("%a") or #s>1800 then return s end
    local i,last,parts=1,1,{}
    while i<=#s do
        local a,b,word=s:find("([%a][%w']*)",i)
        if not a then break end
        i=b+1
        local bucket=lengths[word]
        if not bucket or (a>1 and s:sub(a-1,a-1):find("[%w_\128-\255]")) then continue end
        for _,length in ipairs(bucket) do
            local stop=a+length
            if stop>#s+1 then continue end
            local k=s:sub(a,stop-1)
            local translation=entry(k)
            if not translation then continue end
            if k:sub(-1):find("%w") and s:sub(stop,stop):find("[%w_\128-\255]") then continue end
            table.insert(parts,s:sub(last,a-1))
            table.insert(parts,translation[slot])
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
