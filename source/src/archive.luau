-- SQLite archive. A stream's hot page stays small regardless of the length
-- of a campaign. Frozen pages never need to be decoded to append an entry.
-- No live handles or session objects are attached to the campaign table.
local A={}
local sessions=setmetatable({},{__mode="k"})
local PAGE=18
function A.enabled(w)
    return sessions[w]~=nil
end
local function balances(w)
    return {cash=w.pending or 0,paid=w.banked or 0,reserve=w.families.Crew.funds,receipt=w.receipt}
end
function A.bind(w,storage)
    sessions[w]=if storage.native then {db=storage,cache={},dirty={},cold={},fifo={},size=0,
        wallet="cash."..storage.slot,prior=balances(w)} else nil
end
local function event(topic,r)
    if type(r)~="table" or type(r.at)~="number" or r.at~=r.at then return false end
    if topic=="bond" then
        return (r.kind=="friend" or r.kind=="loss" or r.kind=="dead")
            and type(r.uid)=="number" and type(r.name)=="string"
            and (r.killer==nil or type(r.killer)=="number")
            and (r.by==nil or type(r.by)=="string")
            and (r.owner==nil or type(r.owner)=="string")
            and (r.player==nil or type(r.player)=="boolean")
    elseif topic=="vehicle" then
        return type(r.kind)=="string" and type(r.text)=="string"
            and (r.id==nil or type(r.id)=="string")
    elseif topic=="family" then
        return type(r.kind)=="string" and type(r.count)=="number" and r.count>=0
            and type(r.site)=="number" and r.site>=0 and r.site%1==0
            and type(r.peak)=="number" and r.peak>=r.count
            and type(r.gain)=="number" and r.gain>=0 and type(r.loss)=="number" and r.loss>=0
            and (r.name==nil or type(r.name)=="string") and (r.uid==nil or type(r.uid)=="number")
            and (r.other==nil or type(r.other)=="string")
    elseif topic=="pocket" then
        return type(r.text)=="string" and type(r.cash)=="number" and r.cash>=0 and r.cash<=60
            and (r.due==nil or (type(r.due)=="number" and type(r.name)=="string" and type(r.cause)=="string"))
    end
    return false
end
local function read(s,key)
    local ok,page=pcall(s.db.get,key)
    if not ok then s.failed=true return end
    if page==nil then return {id=0,rows={}} end
    if type(page)~="table" or type(page.id)~="number" or page.id<0 or page.id%1~=0
        or type(page.rows)~="table" or #page.rows>PAGE then s.failed=true return end
    local topic=key:match("^archive%.(%w+)")
    for _,r in ipairs(page.rows) do
        if type(r)~="table" or type(r.at)~="number" then s.failed=true return end
        if topic=="bond" or topic=="vehicle" or topic=="family" or topic=="pocket" then
            if not event(topic,r) then s.failed=true return end
        elseif topic=="person" then
            if type(r.text)~="string" then s.failed=true return end
        elseif topic=="site" then
            if type(r.owner)~="string" or type(r.uid)~="number" or (r.uid~=0 and type(r.name)~="string") then s.failed=true return end
        elseif topic=="fleet" then
            if type(r.kind)~="string" or type(r.model)~="string" or type(r.label)~="string" then s.failed=true return end
        elseif type(r.delta)~="number" or type(r.balance)~="number" or type(r.label)~="string" then
            s.failed=true return
        end
    end
    return page
end
local function stream(s,k)
    local key="archive."..k
    if s.cache[key] then return s.cache[key],key end
    local p=read(s,key)
    if not p then return end
    if s.size>=96 then
        -- Scrolling People must not retain one database page per resident.
        for name in pairs(s.cache) do
            if not s.dirty[name] then s.cache[name]=nil s.size-=1 break end
        end
    end
    s.size+=1
    s.cache[key]=p
    return p,key
end
local function push(s,page,key,row)
    if #page.rows==PAGE then
        s.dirty[key.."."..page.id]={id=page.id,rows=page.rows}
        page.id+=1
        page.rows={}
    end
    table.insert(page.rows,1,row)
    s.dirty[key]=page
end
local function window(s,k,first,len)
    local page,key=stream(s,k)
    if not page then return {},0,0 end
    local n=#page.rows+page.id*PAGE
    local offset=math.clamp(first or 0,0,math.max(0,n-len))
    local rows={}
    for i=offset+1,math.min(n,offset+len) do
        local j=i-#page.rows-1
        if j<0 then table.insert(rows,page.rows[i]) continue end
        local id=page.id-1-math.floor(j/PAGE)
        local h=key.."."..id
        local block=s.dirty[h] or s.cold[h]
        if not block then
            block=read(s,h)
            if not block or block.id~=id or #block.rows~=PAGE then s.failed=true break end
            -- Adjacent pages across all the recent views stay hot.
            if #s.fifo==12 then s.cold[table.remove(s.fifo,1)]=nil end
            table.insert(s.fifo,h)
            s.cold[h]=block
        end
        table.insert(rows,block.rows[j%PAGE+1])
    end
    return rows,n,offset
end
function A.append(w,topic,id,row)
    local s=sessions[w]
    if not s or not id or not event(topic,row) then return false end
    local page,key=stream(s,topic.."."..id)
    if not page then return false end
    push(s,page,key,table.clone(row))
    return true
end
function A.page(w,topic,id,offset,len)
    local s=sessions[w]
    if not s or not id then return {},0,0 end
    return window(s,topic.."."..id,offset,len)
end
-- Use committed changes, never quotes. An action whose save was refused
-- rolls back its balances, so the next attempt must recompute its draft.
local function ledger(s,k,items,storage)
    if #items==0 then return true end
    local old,key=stream(s,k)
    if not old then return false end
    local page={id=old.id,rows=table.clone(old.rows)}
    for _,entry in ipairs(items) do
        if #page.rows==PAGE then
            if not storage.set(key.."."..page.id,page) then return false end
            page={id=page.id+1,rows={}}
        end
        table.insert(page.rows,1,entry)
    end
    if not storage.set(key,page) then return false end
    s.draft.pages[key]=page
    return true
end
function A.save(w)
    local s=sessions[w]
    if not s then return true end
    if s.failed then return false end
    local now,prior=balances(w),s.prior
    s.draft={balance=now,pages={}}
    for key,p in pairs(s.dirty) do if not s.db.set(key,p) then return false end end
    local at=math.floor(w.world)
    local reserves=now.reserve-prior.reserve
    if reserves~=0 then
        local f=w.families.Crew
        local reason=if f.change==reserves and f.reason then f.reason else "Net reserve change"
        if not ledger(s,"reserves",{{at=at,label=reason,delta=reserves,balance=now.reserve}},s.db) then return false end
    end
    local entries={}
    local credit=now.paid-prior.paid
    local earnings=now.cash-prior.cash+credit
    if earnings~=0 then
        local label=if earnings==-reserves then (if reserves>0 then "To reserves" else "From reserves")
            elseif earnings>0 then "Earnings" else "Earnings adjustment"
        table.insert(entries,{at=at,label=label,delta=earnings,balance=now.cash+credit})
    end
    if credit~=0 then
        local confirmed=now.receipt and now.receipt~=prior.receipt and now.receipt.amount==credit
        table.insert(entries,{at=at,label=if confirmed then "BuckMe deposit" else "Transfer unverified",
            delta=-credit,balance=now.cash,confirmed=confirmed==true})
    end
    return ledger(s,s.wallet,entries,s.db)
end
function A.saved(w)
    local s=sessions[w]
    if not s or not s.draft then return end
    for key,p in pairs(s.draft.pages) do s.cache[key]=p end
    s.prior=s.draft.balance
    s.draft=nil
    table.clear(s.dirty)
    -- A burst of unsaved events can pin more pages than normal. Release
    -- excess pages only after the encompassing SQL transaction commits.
    if s.size>96 then
        for key in pairs(s.cache) do
            s.cache[key]=nil s.size-=1
            if s.size<=96 then break end
        end
    end
end
function A.funds(w,personal,first,len)
    local s=sessions[w]
    if not s then return end
    return window(s,if personal then s.wallet else "reserves",first,len)
end
-- Seed from extant history once, before the legacy six-row window rolls.
-- Older saves do not contain enough data to reconstruct prior leadership.
function A.track(w,i,lookup,at,b)
    local s=sessions[w]
    if not s then return end
    local page,key=stream(s,"site."..i)
    if not page then return end
    if #page.rows==0 then
        local old=lookup(w,i)
        for n=#old,1,-1 do push(s,page,key,old[n]) end
    end
    local empty=b.head.due or b.owner=="Vacant"
    local uid=if empty then 0 else b.head.uid
    local last=page.rows[1]
    if not last or last.owner~=b.owner or last.uid~=uid then
        push(s,page,key,{at=math.floor(at),owner=b.owner,uid=uid,name=if uid~=0 then b.head.name else nil})
    end
end
function A.site(w,i,C,lookup,offset)
    local s=sessions[w]
    if s then
        local rows,total,first=window(s,"site."..i,offset,6)
        if total>0 then
            for n,r in ipairs(rows) do
                rows[n]=table.clone(r)
                rows[n].label=(C.groups[r.owner] or {}).label or r.owner
            end
            return rows,total,first
        end
    end
    local rows=lookup(w,i)
    return rows,#rows,0
end
function A.contact(w,id,text,old)
    local s=sessions[w]
    if not s or not id or not text then return end
    local page,key=stream(s,"person."..id)
    if not page then return end
    if #page.rows==0 then
        for _,field in ipairs({"first","turn","latest"}) do
            local line=old[field]
            if line then push(s,page,key,{at=-1,text=line}) end
        end
    end
    local last=page.rows[1]
    local at=math.floor(w.world)
    if last and last.text==text and at-last.at<60 then return end
    push(s,page,key,{at=at,text=text})
end
function A.contacts(w,id,first,len)
    local s=sessions[w]
    if s then return window(s,"person."..id,first,len or 4) end
end
-- The game exposes no verified unique registration or legal ownership
-- getter. Persist model and observed driver, or a mod-issued assignment.
-- Never serialize an entity handle or identify two vehicles by hash alone.
local names={
    BF0A70C52349C98F="Stanier G2",AC66DA55BED1EB5F="Baller",
    BBE573F0B7DA49A8="Double-T",["10D323D555AC74DB"]="Sanchez",
    CA0D7CD291657C2A="Dingus Como",["10880FEC5B245C35"]="Airgator",
    ["7261F9EAA39B720E"]="Maverick"
}
function A.vehicle(w,who,model,kind,place,id)
    local s=sessions[w]
    if not s or not who or type(model)~="string" then return end
    local code=model:upper():match("^0X(%x+)$")
    if not code or #code~=16 or code=="0000000000000000" then return end
    local page,key=stream(s,"fleet."..who)
    if not page then return end
    local r=page.rows[1]
    if r and r.id==id and r.model==code and r.kind==kind and r.place==place and w.world-r.at<600 then return end
    push(s,page,key,{at=math.floor(w.world),model=code,kind=kind,place=place,
        id=id,label=(names[code] or ("Model "..code:sub(-8)))..(if id then " #"..id else "")})
    return page.rows[1]
end
function A.driver(w,id,h,call,place)
    if not sessions[w] then return end
    local car=call("PED::GET_VEHICLE_PED_IS_USING","h,b->h",h,false)
    if type(car)~="string" or #car~=16 or car==string.rep("\0",16) then return end
    if call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",car,-1)~=h then return end
    A.vehicle(w,id,call("ENTITY::GET_ENTITY_MODEL","h->u64",car),"Driving",place)
end
function A.fleet(w,who)
    local s=sessions[w]
    if not s then return end
    local rows=window(s,"fleet."..who,0,1)
    return rows[1]
end
return A
